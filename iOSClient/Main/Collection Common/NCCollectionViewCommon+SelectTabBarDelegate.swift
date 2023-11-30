//
//  NCCollectionViewCommon+SelectTabBar.swift
//  Nextcloud
//
//  Created by Milen on 01.03.24.
//  Copyright © 2024 Marino Faggiana. All rights reserved.
//
//  Author Marino Faggiana <marino.faggiana@nextcloud.com>
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

import UIKit
import Foundation
import NextcloudKit
import LucidBanner

extension NCCollectionViewCommon: NCCollectionViewCommonSelectTabBarDelegate {
    func selectAll() {
        if !fileSelect.isEmpty, self.dataSource.getMetadatas().count == fileSelect.count {
            fileSelect = []
        } else {
            fileSelect = self.dataSource.getMetadatas().compactMap({ $0.ocId })
        }
        tabBarSelect?.update(fileSelect: fileSelect, metadatas: getSelectedMetadatas(), userId: session.userId)
        self.collectionView.reloadData()
    }

    func delete() {
        let ocIds = fileSelect
        let account = session.account
        guard !ocIds.isEmpty else { return }

        Task { @MainActor in
            let metadatas = await database.getMetadatasFromOcIdsAsync(ocIds)
            guard !metadatas.isEmpty,
                  isEditMode,
                  fileSelect == ocIds,
                  session.account == account,
                  viewIfLoaded?.window != nil,
                  presentedViewController == nil else { return }

            let metadatasById = Dictionary(uniqueKeysWithValues: metadatas.map { ($0.ocId, $0) })
            confirmDelete(metadatas: ocIds.compactMap { metadatasById[$0] })
        }
    }

    @MainActor
    private func confirmDelete(metadatas: [tableMetadata]) {
        var alertStyle = UIAlertController.Style.actionSheet
        if UIDevice.current.userInterfaceIdiom == .pad { alertStyle = .alert }
        let alertController = UIAlertController(title: NSLocalizedString("_confirm_delete_selected_", comment: ""), message: nil, preferredStyle: alertStyle)
        let canDeleteServer = metadatas.allSatisfy { !$0.lock }

        if canDeleteServer {
            alertController.addAction(UIAlertAction(title: NSLocalizedString("_yes_", comment: ""), style: .destructive) { _ in
                Task {
                    await self.setEditMode(false)
                    var metadatasPlain: [tableMetadata] = []
                    var metadatasE2EE: [tableMetadata] = []
                    var encryptedFolders: [String: [String: Bool]] = [:]

                    for metadata in metadatas {
                        let isEncrypted: Bool
                        if let cached = encryptedFolders[metadata.account]?[metadata.serverUrl] {
                            isEncrypted = cached
                        } else {
                            isEncrypted = await self.utilityFileSystem.isDirectoryE2EEAsync(serverUrl: metadata.serverUrl,
                                                                                          urlBase: metadata.urlBase,
                                                                                          userId: metadata.userId,
                                                                                          account: metadata.account)
                            encryptedFolders[metadata.account, default: [:]][metadata.serverUrl] = isEncrypted
                        }

                        if isEncrypted {
                            metadatasE2EE.append(metadata)
                        } else {
                            metadatasPlain.append(metadata)
                        }
                    }

                    if !metadatasPlain.isEmpty {
                        let error = await self.networking.setStatusWaitDelete(metadatas: metadatasPlain)
                        if error != .success {
                            await showErrorBanner(windowScene: self.windowScene, error: error)
                        }
                    }

                    if !metadatasE2EE.isEmpty {
                        if self.networking.isOffline {
                            await showErrorBanner(windowScene: self.windowScene,
                                                  text: "_offline_not_allowed_",
                                                  errorCode: self.global.errorOfflineNotAllowed)
                        } else {
                            var cancelOnTap = false
                            var num: Float = 0
                            let total = Float(metadatasE2EE.count)

                            let bannerResults = showHudBanner(
                                windowScene: self.windowScene,
                                title: "_delete_in_progress_",
                                stage: .button) {
                                    cancelOnTap = true
                                }
                            for metadata in metadatasE2EE {
                                let error = await NCNetworkingE2EEDelete().delete(metadata: metadata)
                                num += 1
                                bannerResults.banner?.update(
                                    payload: LucidBannerPayload.Update(progress: Double(num) / Double(total)),
                                    for: bannerResults.token
                                )
                                if cancelOnTap || error != .success {
                                    break
                                }
                            }

                            if let banner = bannerResults.banner {
                                banner.dismiss(for: bannerResults.token)
                            }
                        }
                    }
                    await self.reloadDataSource()
                }
            })
        }

        alertController.addAction(UIAlertAction(title: NSLocalizedString("_remove_local_file_", comment: ""), style: .default) { (_: UIAlertAction) in
            Task { @MainActor in
                await self.setEditMode(false)

                if metadatas.contains(where: \.directory) {
                    let (banner, token) = showHudBanner(windowScene: self.windowScene,
                                                        title: "_delete_in_progress_",
                                                        blocksTouches: false)
                    await self.networking.deleteCache(metadatas) { progress in
                        banner?.update(payload: LucidBannerPayload.Update(progress: progress), for: token)
                    }
                    // Also removes the HUD if it is still queued.
                    banner?.dismiss(for: token)
                } else {
                    await self.networking.deleteCache(metadatas)
                }
            }
        })

        alertController.addAction(UIAlertAction(title: NSLocalizedString("_cancel_", comment: ""), style: .cancel) { (_: UIAlertAction) in })
        self.present(alertController, animated: true, completion: nil)
    }

    func move() {
        Task {
            let metadatas = getSelectedMetadatas()
            await setEditMode(false)

            NCSelectOpen.shared.openView(items: metadatas, controller: self.controller)
        }
    }

    func share() {
        Task {
            let metadatas = getSelectedMetadatas()
            await setEditMode(false)
            await NCCreate().createActivityViewController(
                selectedMetadata: metadatas,
                controller: self.controller,
                presentViewController: self,
                sender: nil)
        }
    }

    func saveAsAvailableOffline(isAnyOffline: Bool) {
        let metadatas = getSelectedMetadatas()
        if !isAnyOffline, metadatas.count > 3 {
            let alert = UIAlertController(
                title: NSLocalizedString("_set_available_offline_", comment: ""),
                message: NSLocalizedString("_select_offline_warning_", comment: ""),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: NSLocalizedString("_continue_", comment: ""), style: .default, handler: { _ in
                Task {
                    for metadata in metadatas {
                        await NCNetworking.shared.setMetadataAvalableOffline(metadata, isOffline: isAnyOffline)
                    }
                    await  self.setEditMode(false)
                }

            }))
            alert.addAction(UIAlertAction(title: NSLocalizedString("_cancel_", comment: ""), style: .cancel))
            self.present(alert, animated: true)
        } else {
            Task {
                for metadata in metadatas {
                    await NCNetworking.shared.setMetadataAvalableOffline(metadata, isOffline: isAnyOffline)
                }
                await setEditMode(false)
            }
        }
    }

    func lock(isAnyLocked: Bool) {
        Task {
            let metadatas = getSelectedMetadatas()
            for metadata in metadatas where metadata.lock == isAnyLocked {
                let error = await self.networking.lockUnlockFile(metadata, shouldLock: !isAnyLocked)
                if error != .success {
                    await showErrorBanner(windowScene: self.windowScene, error: error)
                }
            }
            await setEditMode(false)
        }
    }

    func getSelectedMetadatas() -> [tableMetadata] {
        var selectedMetadatas: [tableMetadata] = []
        for ocId in fileSelect {
            guard let metadata = database.getMetadataFromOcId(ocId) else { continue }
            selectedMetadatas.append(metadata)
        }
        return selectedMetadatas
    }

    @MainActor
    func setEditMode(_ editMode: Bool) async {
        isEditMode = editMode
        fileSelect.removeAll()

        navigationItem.hidesBackButton = editMode
        navigationController?.interactivePopGestureRecognizer?.isEnabled = !editMode
        searchController(enabled: !editMode)

        // (+)
        mainNavigationController?.menuPlus?.updatePlusButtonVisibility()

        if editMode {
            navigationItem.leftBarButtonItems = nil
        } else {
           ///Magentacloud branding changes hide user account button on left navigation bar
//            setNavigationLeftItems()
        }
        (self.navigationController as? NCMainNavigationController)?.setNavigationRightItems()

        self.collectionView.reloadData()
    }

    func convertLivePhoto(metadataFirst: tableMetadata?, metadataLast: tableMetadata?) {
        if let metadataFirst, let metadataLast {
            Task {
                await self.networking.setLivePhoto(metadataFirst: metadataFirst, metadataLast: metadataLast)
            }
        }
        setEditMode(false)
    }
    
    /// If explicit `isOn` is not set, it will invert `isEditMode`
    func toggleSelect(isOn: Bool? = nil) {
        DispatchQueue.main.async {
            self.isEditMode = isOn ?? !self.isEditMode
            self.selectOcId.removeAll()
            self.setNavigationLeftItems()
            self.setNavigationRightItems()
            self.collectionView.reloadData()
        }
        await (self.navigationController as? NCMainNavigationController)?.setNavigationRightItems()

        self.collectionView.reloadData()
    }

    func createMenuActions() -> [NCMenuAction] {
        var actions = [NCMenuAction]()

        actions.append(.cancelAction {
            self.toggleSelect()
        })
        if selectOcId.count != dataSource.getMetadataSourceForAllSections().count {
            actions.append(.selectAllAction(action: selectAll))
        }

        guard !selectOcId.isEmpty else { return actions }

        actions.append(.seperator(order: 0))

        var selectedMetadatas: [tableMetadata] = []
        var selectedMediaMetadatas: [tableMetadata] = []
        var isAnyOffline = false
        var isAnyFolder = false
        var isAnyLocked = false
        var canUnlock = true
        var canOpenIn = false
        var isDirectoryE2EE = false

        for ocId in selectOcId {
            guard let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId) else { continue }
            if metadata.e2eEncrypted {
                selectOcId.removeAll(where: {$0 == metadata.ocId})
            } else {
                selectedMetadatas.append(metadata)
            }

            if [NKCommon.TypeClassFile.image.rawValue, NKCommon.TypeClassFile.video.rawValue].contains(metadata.classFile) {
                selectedMediaMetadatas.append(metadata)
            }
            if metadata.directory { isAnyFolder = true }
            if metadata.lock {
                isAnyLocked = true
                if metadata.lockOwner != appDelegate.userId {
                    canUnlock = false
                }
            }

            guard !isAnyOffline else { continue }
            if metadata.directory,
               let directory = NCManageDatabase.shared.getTableDirectory(predicate: NSPredicate(format: "account == %@ AND serverUrl == %@", appDelegate.account, metadata.serverUrl + "/" + metadata.fileName)) {
                isAnyOffline = directory.offline
            } else if let localFile = NCManageDatabase.shared.getTableLocalFile(predicate: NSPredicate(format: "ocId == %@", metadata.ocId)) {
                isAnyOffline = localFile.offline
            } // else: file is not offline, continue

            if !metadata.directory {
                canOpenIn = true
            }

            if metadata.isDirectoryE2EE {
                isDirectoryE2EE = true
            }
        }
        
        if canOpenIn {
            actions.append(.share(selectedMetadatas: selectedMetadatas, viewController: self, completion: { self.toggleSelect() }))
        }

        if !isAnyFolder, canUnlock, !NCGlobal.shared.capabilityFilesLockVersion.isEmpty {
            actions.append(.lockUnlockFiles(shouldLock: !isAnyLocked, metadatas: selectedMetadatas, completion: { self.toggleSelect() }))
        }

        if !selectedMediaMetadatas.isEmpty {
            var title: String = NSLocalizedString("_save_selected_files_", comment: "")
            var icon = NCUtility().loadImage(named: "save_files",colors: [NCBrandColor.shared.iconImageColor])
            if selectedMediaMetadatas.allSatisfy({ NCManageDatabase.shared.getMetadataLivePhoto(metadata: $0) != nil }) {
                title = NSLocalizedString("_livephoto_save_", comment: "")
                icon = NCUtility().loadImage(named: "livephoto")
            }

            actions.append(NCMenuAction(
                title: title,
                icon: icon,
                order: 0,
                action: { _ in
                    for metadata in selectedMediaMetadatas {
                        if let metadataMOV = NCManageDatabase.shared.getMetadataLivePhoto(metadata: metadata) {
                            NCNetworking.shared.saveLivePhotoQueue.addOperation(NCOperationSaveLivePhoto(metadata: metadata, metadataMOV: metadataMOV, hudView: self.view))
                        } else {
                            if NCUtilityFileSystem().fileProviderStorageExists(metadata) {
                                NCActionCenter.shared.saveAlbum(metadata: metadata, controller: self.tabBarController as? NCMainTabBarController)
                            } else {
                                if NCNetworking.shared.downloadQueue.operations.filter({ ($0 as? NCOperationDownload)?.metadata.ocId == metadata.ocId }).isEmpty {
                                    NCNetworking.shared.downloadQueue.addOperation(NCOperationDownload(metadata: metadata, selector: NCGlobal.shared.selectorSaveAlbum))
                                }
                            }
                        }
                    }
                    self.toggleSelect()
                }
            )
            )
        }
        actions.append(.setAvailableOfflineAction(selectedMetadatas: selectedMetadatas, isAnyOffline: isAnyOffline, viewController: self, completion: {
            self.reloadDataSource()
            self.toggleSelect()
        }))
        
        if !isDirectoryE2EE {
            actions.append(.moveOrCopyAction(selectedMetadatas: selectedMetadatas, viewController: self, indexPath: [], completion: { self.toggleSelect() }))
            actions.append(.copyAction(selectOcId: selectOcId, viewController: self, completion: { self.toggleSelect() }))
        }
        actions.append(.deleteAction(selectedMetadatas: selectedMetadatas, indexPaths: [], viewController: self, completion: { self.toggleSelect() }))
        return actions
    }

}
