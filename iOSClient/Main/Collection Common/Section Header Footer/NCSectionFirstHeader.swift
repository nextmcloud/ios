//
//  NCSectionFirstHeader.swift
//  Nextcloud
//
//  Created by Marino Faggiana on 09/10/2018.
//  Copyright © 2018 Marino Faggiana. All rights reserved.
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
import MarkdownKit
import NextcloudKit

protocol NCSectionFirstHeaderDelegate: AnyObject {
    func tapButtonSwitch(_ sender: Any)
    func tapButtonOrder(_ sender: Any)
    func tapButtonMore(_ sender: Any)
    func tapButtonTransfer(_ sender: Any)
    func tapRichWorkspace(_ sender: Any)
    func tapRecommendations(with metadata: tableMetadata)
    func tapRecommendationsButtonMenu(with metadata: tableMetadata, image: UIImage?, sender: Any?)
}

extension NCSectionFirstHeaderDelegate {
    func tapButtonSwitch(_ sender: Any) {}
    func tapButtonOrder(_ sender: Any) {}
    func tapButtonMore(_ sender: Any) {}
}

extension NCSectionFirstHeaderDelegate {
    func tapButtonSwitch(_ sender: Any) {}
    func tapButtonOrder(_ sender: Any) {}
    func tapButtonMore(_ sender: Any) {}
}

class NCSectionFirstHeader: UICollectionReusableView, UIGestureRecognizerDelegate {

    @IBOutlet weak var buttonSwitch: UIButton!
    @IBOutlet weak var buttonOrder: UIButton!
    @IBOutlet weak var buttonMore: UIButton!
    @IBOutlet weak var buttonTransfer: UIButton!
    @IBOutlet weak var imageButtonTransfer: UIImageView!
    @IBOutlet weak var labelTransfer: UILabel!
    @IBOutlet weak var progressTransfer: UIProgressView!
    @IBOutlet weak var transferSeparatorBottom: UIView!
    @IBOutlet weak var textViewRichWorkspace: UITextView!
    @IBOutlet weak var labelSection: UILabel!
    @IBOutlet weak var viewTransfer: UIView!
    @IBOutlet weak var viewRichWorkspace: UIView!
    @IBOutlet weak var viewRecommendations: UIView!
    @IBOutlet weak var viewSection: UIView!
    @IBOutlet weak var viewButtonsView: UIView!
    @IBOutlet weak var viewSeparator: UIView!

    @IBOutlet weak var viewTransferHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var viewButtonsViewHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var viewSeparatorHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var viewRichWorkspaceHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var viewRecommendationsHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var viewSectionHeightConstraint: NSLayoutConstraint!
    @IBOutlet weak var transferSeparatorBottomHeightConstraint: NSLayoutConstraint!

    @IBOutlet weak var collectionViewRecommendations: UICollectionView!
    @IBOutlet weak var labelRecommendations: UILabel!

    private weak var delegate: NCSectionFirstHeaderDelegate?
    private let utility = NCUtility()
    private var markdownParser = MarkdownParser()
    private var richWorkspaceText: String?
    private let richWorkspaceGradient: CAGradientLayer = CAGradientLayer()
    private var recommendations: [tableRecommendedFiles] = []
    private var viewController: UIViewController?
    private var sceneIdentifier: String = ""
    private var recommendationsIdentity: [String] = []
    private var contentRequestID = UUID()

#if !EXTENSION
    @MainActor
    internal var controller: NCMainTabBarController? {
        viewController?.tabBarController as? NCMainTabBarController
    }
#endif

#if !EXTENSION
    @MainActor
    internal var controller: NCMainTabBarController? {
        viewController?.tabBarController as? NCMainTabBarController
    }
#endif

    override func awakeFromNib() {
        super.awakeFromNib()

        // The carousel shares the list's safe-area width, including in split layouts.
        clipsToBounds = true
        //
        // RichWorkspace
        //
        richWorkspaceGradient.startPoint = CGPoint(x: 0, y: 0.8)
        richWorkspaceGradient.endPoint = CGPoint(x: 0, y: 0.9)
        viewRichWorkspace.layer.addSublayer(richWorkspaceGradient)
        backgroundColor = .clear
        
        //Button
        buttonSwitch.setImage(UIImage(systemName: "list.bullet")!.image(color: NCBrandColor.shared.iconColor, size: 25), for: .normal)

        buttonOrder.setTitle("", for: .normal)
        buttonOrder.setTitleColor(NCBrandColor.shared.brand, for: .normal)
        buttonMore.setImage(UIImage(named: "more")!.image(color: NCBrandColor.shared.iconColor, size: 25), for: .normal)

        // Gradient
//        gradient.startPoint = CGPoint(x: 0, y: 0.8)
//        gradient.endPoint = CGPoint(x: 0, y: 0.9)
//        viewRichWorkspace.layer.addSublayer(gradient)

        let tap = UITapGestureRecognizer(target: self, action: #selector(touchUpInsideViewRichWorkspace(_:)))
        tap.delegate = self
        viewRichWorkspace?.addGestureRecognizer(tap)
        viewSeparatorHeightConstraint.constant = 0.5
        viewSeparator.backgroundColor = .separator
        
        markdownParser = MarkdownParser(font: UIFont.systemFont(ofSize: 15), color: NCBrandColor.shared.textColor)
        markdownParser.header.font = UIFont.systemFont(ofSize: 25)
        if let richWorkspaceText = richWorkspaceText {
            textViewRichWorkspace.attributedText = markdownParser.parse(richWorkspaceText)
        }

        //
        // Recommendations
        //
        viewRecommendationsHeightConstraint.constant = 0
        let layout = UICollectionViewFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        layout.scrollDirection = .horizontal

        collectionViewRecommendations.collectionViewLayout = layout
        collectionViewRecommendations.register(UINib(nibName: "NCRecommendationsCell", bundle: nil), forCellWithReuseIdentifier: "cell")
        labelRecommendations.text = NSLocalizedString("_recommended_files_", comment: "")

        //
        // Section
        //
        labelSection.text = ""
        viewSectionHeightConstraint.constant = 0

        buttonTransfer.backgroundColor = .clear
        buttonTransfer.setImage(nil, for: .normal)
        buttonTransfer.layer.cornerRadius = 6
        buttonTransfer.layer.masksToBounds = true
        imageButtonTransfer.image = UIImage(systemName: "stop.circle")
        imageButtonTransfer.tintColor = .white
        labelTransfer.text = ""
        progressTransfer.progress = 0
        progressTransfer.tintColor = NCBrandColor.shared.brand
        progressTransfer.trackTintColor = NCBrandColor.shared.brand.withAlphaComponent(0.2)
        transferSeparatorBottom.backgroundColor = .separator
        transferSeparatorBottomHeightConstraint.constant = 0.5
    }

    override func layoutSublayers(of layer: CALayer) {
        super.layoutSublayers(of: layer)

        richWorkspaceGradient.frame = viewRichWorkspace.bounds
        setRichWorkspaceColor()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        setRichWorkspaceColor()
    }

    // MARK: - View

    func setStatusButtonsView(enable: Bool) {

        buttonSwitch.isEnabled = enable
        buttonOrder.isEnabled = enable
        buttonMore.isEnabled = enable
    }

    func buttonMoreIsHidden(_ isHidden: Bool) {
        buttonMore.isHidden = isHidden
    }
    
    func setImageSwitchList() {
        buttonSwitch.setImage(UIImage(systemName: "list.bullet")!.image(color: NCBrandColor.shared.iconColor, width: 20, height: 15), for: .normal)
    }

    func setImageSwitchGrid() {
        buttonSwitch.setImage(UIImage(systemName: "square.grid.2x2")!.image(color: NCBrandColor.shared.iconColor, size: 20), for: .normal)
    }

    func setButtonsView(height: CGFloat) {

        viewButtonsViewHeightConstraint.constant = height
        if height == 0 {
            viewButtonsView.isHidden = true
        } else {
            viewButtonsView.isHidden = false
        }
    }

    func setSortedTitle(_ title: String) {

        let title = NSLocalizedString(title, comment: "")
        buttonOrder.setTitle(title, for: .normal)
    }

    // MARK: - RichWorkspace
    func setContent(heightHeaderRichWorkspace: CGFloat,
                    richWorkspaceText: String?,
                    heightHeaderRecommendations: CGFloat,
                    recommendations: [tableRecommendedFiles],
                    heightHeaderSection: CGFloat,
                    sectionText: String?,
                    viewController: UIViewController?,
                    sceneItentifier: String,
                    delegate: NCSectionFirstHeaderDelegate?) {
        viewRichWorkspaceHeightConstraint.constant = heightHeaderRichWorkspace
        viewRecommendationsHeightConstraint.constant = heightHeaderRecommendations
        viewSectionHeightConstraint.constant = heightHeaderSection
        
        if let richWorkspaceText, richWorkspaceText != self.richWorkspaceText {
            textViewRichWorkspace.attributedText = markdownParser.parse(richWorkspaceText)
            self.richWorkspaceText = richWorkspaceText
        }
        setRichWorkspaceColor()
        let recommendationsChanged = self.recommendations.count != recommendations.count || self.recommendations.first?.account != recommendations.first?.account
        contentRequestID = UUID()
        let requestID = contentRequestID
        self.recommendations = recommendations
        self.labelSection.text = sectionText
        self.viewController = viewController
        self.sceneIdentifier = sceneItentifier
        self.delegate = delegate

        let recommendationsVisible = heightHeaderRecommendations != 0 && !recommendations.isEmpty
        parentCollectionView?.clipsToBounds = true
        if heightHeaderRichWorkspace != 0, let richWorkspaceText, !richWorkspaceText.isEmpty {
            viewRichWorkspace.isHidden = false
        } else {
            viewRichWorkspace.isHidden = true
        }
    }
    
    func setRichWorkspaceText(_ text: String?) {
        guard let text = text else { return }

        if text != self.richWorkspaceText {
            textViewRichWorkspace.attributedText = markdownParser.parse(text)
            self.richWorkspaceText = text
        }

        if heightHeaderRecommendations != 0 && !recommendations.isEmpty {
            viewRecommendations.isHidden = false
        } else {
            var image: UIImage?
            if let ocId,
               let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId) {
//                image = utility.getIcon(metadata: metadata)?.darken()
//                if image == nil {
//                    image = utility.loadImage(named: metadata.iconName, useTypeIconFile: true)
                image = utility.getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt256)?.darken()
                if image == nil {
                    image = UIImage(named: metadata.iconName)
                    buttonTransfer.backgroundColor = .lightGray
                } else {
                    buttonTransfer.backgroundColor = .clear
                }
            }
            viewTransferHeightConstraint.constant = NCGlobal.shared.heightHeaderTransfer
            if let progress {
                progressTransfer.progress = progress
            }
        }

//        if heightHeaderSection == 0 {
//            viewSection.isHidden = true
//        } else {
//            viewSection.isHidden = false
//        }

        if recommendationsChanged {
            recommendationsIdentity = []
            collectionViewRecommendations.reloadData()
        }

#if EXTENSION
        self.collectionViewRecommendations.reloadData()
#else
        Task {
            let isPause = await (viewController as? NCCollectionViewCommon)?.debouncerReloadDataSource.isPausedNow() ?? false
            if !isPause {
                self.collectionViewRecommendations.reloadData()
            }
        }
#endif
    }

    // MARK: - RichWorkspace

    private func setRichWorkspaceColor() {
        if traitCollection.userInterfaceStyle == .dark {
            richWorkspaceGradient.colors = [UIColor(white: 0, alpha: 0).cgColor, UIColor.black.cgColor]
        } else {
            richWorkspaceGradient.colors = [UIColor(white: 1, alpha: 0).cgColor, UIColor.white.cgColor]
        }
    }
        
    // MARK: - Action
    
    @IBAction func touchUpInsideSwitch(_ sender: Any) {
        delegate?.tapButtonSwitch(sender)
    }

    @IBAction func touchUpInsideOrder(_ sender: Any) {
        delegate?.tapButtonOrder(sender)
    }
    
    @IBAction func touchUpInsideMore(_ sender: Any) {
        delegate?.tapButtonMore(sender)
    }

    @IBAction func touchUpTransfer(_ sender: Any) {
       delegate?.tapButtonTransfer(sender)
    }

    @objc func touchUpInsideViewRichWorkspace(_ sender: Any) {
        delegate?.tapRichWorkspace(sender)
    }
}

extension NCSectionFirstHeader: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        self.recommendations.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as? NCRecommendationsCell else {
            fatalError("Unable to dequeue NCRecommendationsCell")
        }

        guard recommendations.indices.contains(indexPath.item) else {
            cell.imageRequestID = UUID()
            cell.metadata = nil
            cell.image.image = nil
            cell.labelInfo.text = nil
            cell.labelFilename.text = nil
            return cell
        }

        let recommendedFile = recommendations[indexPath.item]

        cell.representedFileId = recommendedFile.id
        cell.representedAccount = recommendedFile.account
        cell.imageRequestID = UUID()
        cell.metadata = nil
        let imageRequestID = cell.imageRequestID
        cell.labelInfo.text = recommendedFile.reason
        cell.delegate = self
        cell.image.image = nil
        cell.image.contentMode = .scaleAspectFit
        cell.setImageCorner(withBorder: false)

        let fileId = recommendedFile.id
        let account = recommendedFile.account

        Task { [weak self, weak cell] in
            guard let self,
                  let metadata = await NCManageDatabase.shared.getMetadataFromFileIdAsync(fileId, account: account),
                  !Task.isCancelled else {
                return
            }

            await MainActor.run {
                guard let cell,
                      cell.representedFileId == fileId,
                      cell.representedAccount == account,
                      cell.imageRequestID == imageRequestID else {
                    return
                }

                cell.metadata = metadata
                cell.labelFilename.setFilename(metadata.fileNameView, isDirectory: metadata.directory)

                let hasDocumentPreview = metadata.hasPreview &&
                metadata.classFile == NKTypeClassFile.document.rawValue

                cell.setImageCorner(withBorder: hasDocumentPreview)
            }
        }

        if let metadata = NCManageDatabase.shared.getMetadataFromFileId(recommendedFile.id) {
            let imagePreview = self.utility.getImage(ocId: metadata.ocId, etag: metadata.etag, ext: global.previewExt512, userId: metadata.userId, urlBase: metadata.urlBase)

            if metadata.directory {
                cell.image.image = self.utility.loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
                cell.image.contentMode = .scaleAspectFit
            } else if let image = imagePreview {
                cell.image.image = image
                cell.image.contentMode = .scaleAspectFill
            } else {
//                cell.image.image = self.utility.loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
                cell.image.image = self.utility.previewIcon(for: metadata)
                cell.image.contentMode = .scaleAspectFit
                if recommendedFiles.hasPreview {
                    Task {
                        let resultsPreview = await NextcloudKit.shared.downloadPreviewAsync(fileId: metadata.fileId, etag: metadata.etag, account: metadata.account) { task in
                            Task {
                                let identifier = await NCNetworking.shared.networkingTasks.createIdentifier(account: metadata.account,
                                                                                                            path: metadata.fileId,
                                                                                                            name: "DownloadPreview")
                                await NCNetworking.shared.networkingTasks.track(identifier: identifier, task: task)
                            }
                        }
                        if resultsPreview.error == .success, let data = resultsPreview.responseData?.data {
                            self.utility.createImageFileFrom(data: data, ocId: metadata.ocId, etag: metadata.etag, userId: metadata.userId, urlBase: metadata.urlBase)
                            if let image = self.utility.getImage(ocId: metadata.ocId, etag: metadata.etag, ext: self.global.previewExt512, userId: metadata.userId, urlBase: metadata.urlBase) {
                                Task { @MainActor in
                                    for case let cell as NCRecommendationsCell in self.collectionViewRecommendations.visibleCells {
                                        if cell.metadata?.fileId == recommendedFiles.id {
                                            cell.image.contentMode = .scaleAspectFill
                                            if metadata.classFile == NKTypeClassFile.document.rawValue {
                                                cell.setImageCorner(withBorder: true)
                                            }
                                            UIView.transition(with: cell.image, duration: 0.75, options: .transitionCrossDissolve, animations: {
                                                cell.image.image = image
                                            }, completion: nil)
                                            break
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if metadata.hasPreview, metadata.classFile == NKTypeClassFile.document.rawValue, imagePreview != nil {
                cell.setImageCorner(withBorder: true)
            } else {
                cell.setImageCorner(withBorder: false)
            }

            cell.setBidiSafeFilename(metadata.fileNameView, isDirectory: metadata.directory, titleLabel: cell.labelFilename, extensionLabel: cell.labelExtensionFilename)
            cell.labelInfo.text = recommendedFiles.reason

            cell.delegate = self
            cell.metadata = metadata
            cell.recommendedFiles = recommendedFiles
            cell.id = recommendedFiles.id
        }

        return cell
    }
}

extension NCSectionFirstHeader: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let recommendedFiles = self.recommendations[indexPath.row]
        guard let metadata = NCManageDatabase.shared.getMetadataFromFileId(recommendedFiles.id) else {
            return
        }

        self.delegate?.tapRecommendations(with: metadata)
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let recommendedFiles = self.recommendations[indexPath.row]
        guard let metadata = NCManageDatabase.shared.getMetadataFromFileId(recommendedFiles.id),
              metadata.classFile != NKTypeClassFile.url.rawValue,
              let viewController else {
            return nil
        }
        let identifier = indexPath as NSCopying
        let image = utility.getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal().previewExt1024)

#if EXTENSION
        return nil
#else
        return UIContextMenuConfiguration(identifier: identifier, previewProvider: {
            return NCViewerProviderContextMenu(metadata: metadata, image: image, sceneIdentifier: self.sceneIdentifier, sourceView: viewController.view)
        }, actionProvider: { _ in
            let cell = collectionView.cellForItem(at: indexPath)
            let contextMenu = NCContextMenuMain(metadata: metadata.detachedCopy(), viewController: viewController, controller: self.controller, sender: cell)
            return contextMenu.viewMenu(showViewInFolder: true)
        })
#endif
    }

    // Report long-press menus to the monitor, so reloads wait until the menu is closed.
    func collectionView(_ collectionView: UICollectionView, willDisplayContextMenu configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        NCMenuPresentationMonitor.shared.menuWillShow(collectionView)
    }

    func collectionView(_ collectionView: UICollectionView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        if let animator {
            animator.addCompletion {
                NCMenuPresentationMonitor.shared.menuDidHide(collectionView)
            }
        } else {
            NCMenuPresentationMonitor.shared.menuDidHide(collectionView)
        }
    }
}

extension NCSectionFirstHeader: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let cellHeight = collectionView.bounds.height - 20

        return CGSize(width: cellHeight, height: cellHeight)
    }
}

extension NCSectionFirstHeader: NCRecommendationsCellDelegate {
    func openContextMenu(with metadata: tableMetadata?, button: UIButton, sender: Any) {
#if !EXTENSION
        Task {
            guard let viewController = self.viewController, let metadata else {
                return
            }
            button.menu = NCContextMenuMain(metadata: metadata, viewController: viewController, controller: self.controller, sender: sender).viewMenu(showViewInFolder: true)
        }
#endif
    }

    func contextMenu(with metadata: tableMetadata?, button: UIButton, sender: Any) {
#if !EXTENSION
        guard let viewController = self.viewController, let metadata else {
            button.menu = nil
            return
        }
        button.menu = NCContextMenuMain(metadata: metadata.detachedCopy(), viewController: viewController, controller: self.controller, sender: sender).viewMenu(showViewInFolder: true)
#endif
    }

    func onMenuIntent(with metadata: tableMetadata?) {
#if !EXTENSION
        Task {
            let collectionViewCommon = (self.viewController as? NCCollectionViewCommon)
            await collectionViewCommon?.debouncerReloadData.pause()
        }
#endif
    }

    func touchUpInsideButtonMenu(with metadata: tableMetadata, image: UIImage?, sender: Any?) {
        self.delegate?.tapRecommendationsButtonMenu(with: metadata, image: image, sender: sender)
    }
}
