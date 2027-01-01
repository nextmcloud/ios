// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2022 Henrik Storch
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import TagListView
import SwiftUI
import NextcloudKit

class NCShareHeader: UIView {
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var fileName: UILabel!
    @IBOutlet weak var fileNameExtension: UILabel!
    @IBOutlet weak var info: UILabel!
    @IBOutlet weak var fullWidthImageView: UIImageView!
    @IBOutlet weak var fileNameTopConstraint: NSLayoutConstraint!
    @IBOutlet weak var tagListView: TagListView!

    private var metadata = tableMetadata()

    private var heightConstraintWithImage: NSLayoutConstraint?
    private var heightConstraintWithoutImage: NSLayoutConstraint?

    func setupUI(with metadata: tableMetadata) {
        self.metadata = metadata.detachedCopy()
        let utilityFileSystem = NCUtilityFileSystem()
        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.image = fullWidthImageView.image
            imageView.isHidden = true
        } else {
            if metadata.directory {
                imageView.image = metadata.e2eEncrypted ? NCImageCache.shared.getFolderEncrypted() : NCImageCache.shared.getFolder()
            } else if !metadata.iconName.isEmpty {
//                imageView.image = NCUtility().loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
                imageView.image = NCUtility().previewIcon(for: metadata)
            } else {
                imageView.image = NCImageCache.shared.getImageFile()
            }

            fileNameTopConstraint.constant -= 45
        }

        fileName?.numberOfLines = 1
        fileNameExtension?.numberOfLines = 1
        setBidiSafeFilename(metadata.fileNameView, isDirectory: metadata.directory, titleLabel: fileName, extensionLabel: fileNameExtension)

        fileName.textColor = NCBrandColor.shared.textColor
        fileNameExtension?.textColor = NCBrandColor.shared.textColor
        info.textColor = NCBrandColor.shared.textColor2
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + NCUtility().getRelativeDateTitle(metadata.date as Date)

        tagListView.marginY = 8
        tagListView.backgroundColor = .clear
        refreshTags(metadata.tagNames, tagModels: metadata.tags.map(\.nkTag))

        setNeedsLayout()
        layoutIfNeeded()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        if fullWidthImageView.image != nil {
            imageView.isHidden = traitCollection.verticalSizeClass != .compact
        }
    }

    func presentTagEditor(from sourceViewController: UIViewController, onApplied: (([NKTag]) -> Void)? = nil) {
        let editor = NCTagEditorView(
            metadata: metadata.detachedCopy(),
            windowScene: sourceViewController.view.window?.windowScene,
            onApplied: { [weak self] tags in
                guard let self else { return }
                self.metadata.tags.removeAll()
                self.metadata.tags.append(objectsIn: tags, account: self.metadata.account)
                self.refreshTags(tags.map(\.name), tagModels: tags)
                onApplied?(tags)
            }
        )

        let hosting = UIHostingController(rootView: editor)
        hosting.title = NSLocalizedString("_tags_", comment: "")
        hosting.isModalInPresentation = true

        if let sheet = hosting.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            sheet.prefersGrabberVisible = true
        }

        sourceViewController.present(hosting, animated: true)
    }

    private func refreshTags(_ tags: [String], tagModels: [NKTag]? = nil) {
        let tagModels = tagModels ?? []

        tagListView.removeAllTags()

        for tagName in tags {
            let matchedTag = tagModels.first { $0.name == tagName }
            let displayName = matchedTag?.name ?? tagName
            let tagView = tagListView.addTag(displayName)

            if let colorHex = matchedTag?.color, let color = UIColor(hex: colorHex) {
                tagView.tagBackgroundColor = .clear
                tagView.borderColor = color
                tagView.textColor = color
                tagView.selectedTextColor = color
            } else {
                tagView.tagBackgroundColor = .clear
                tagView.borderColor = .systemGray
                tagView.textColor = .systemGray
                tagView.selectedTextColor = .systemGray
            }

            tagView.textFont = UIFont.boldSystemFont(ofSize: 12)
        }
    }

}

class NCShareAdvancePermissionHeader: UITableViewHeaderFooterView {
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var fileName: UILabel!
    @IBOutlet weak var info: UILabel!
    @IBOutlet weak var favorite: UIButton!
    @IBOutlet weak var fullWidthImageView: UIImageView!
    @IBOutlet weak var fileNameTopConstraint: NSLayoutConstraint!
    @IBOutlet weak var tagListView: TagListView!

    private var heightConstraintWithImage: NSLayoutConstraint?
    private var heightConstraintWithoutImage: NSLayoutConstraint?

    var ocId = ""
    let utility = NCUtility()
    let utilityFileSystem = NCUtilityFileSystem()
    
    func setupUI(with metadata: tableMetadata) {
        let utilityFileSystem = NCUtilityFileSystem()
        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            if metadata.directory {
                imageView.image = UIImage.init(named: "folder")
            } else if !metadata.iconName.isEmpty {
                imageView.image = UIImage.init(named: metadata.iconName)
            } else {
                imageView.image = UIImage.init(named: "file")
            }
        }

        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.textColor
        info.textColor = NCBrandColor.shared.textColor2
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + NCUtility().getRelativeDateTitle(metadata.date as Date)

        tagListView.addTags(Array(metadata.tags))

        setNeedsLayout()
        layoutIfNeeded()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        if fullWidthImageView.image != nil {
            imageView.isHidden = traitCollection.verticalSizeClass != .compact
        }
    }
}

class NCShareAdvancePermissionHeader: UITableViewHeaderFooterView {
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var fileName: UILabel!
    @IBOutlet weak var fileNameExtension: UILabel!
    @IBOutlet weak var info: UILabel!
    @IBOutlet weak var favorite: UIButton!
    @IBOutlet weak var fullWidthImageView: UIImageView!
    @IBOutlet weak var fileNameTopConstraint: NSLayoutConstraint!
    @IBOutlet weak var tagListView: TagListView!

    private var metadata = tableMetadata()

    private var heightConstraintWithImage: NSLayoutConstraint?
    private var heightConstraintWithoutImage: NSLayoutConstraint?

    static let reuseIdentifier = "NCShareAdvancePermissionHeader"

    var ocId = ""
    let utility = NCUtility()
    let utilityFileSystem = NCUtilityFileSystem()
    var shares: (firstShareLink: tableShare?, share: [tableShare]?) = (nil, nil)
    var shareLinks: [tableShare] = []
    var shareEmails: [tableShare] = []

    func setupUI(with metadata: tableMetadata) {
        fileName.textColor = NCBrandColor.shared.label
        info.textColor = NCBrandColor.shared.textInfo

        let isShare = metadata.permissions.contains(NCPermissions().permissionShared)

        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            imageView.isHidden = false
            if metadata.e2eEncrypted {
                imageView.image = NCImageCache.shared.getFolderEncrypted()
            } else if isShare || !metadata.shareType.isEmpty {
                imageView.image = NCImageCache.shared.getFolderPublic()
            } else if !metadata.shareType.isEmpty {
                imageView.image = metadata.shareType.contains(3)
                    ? NCImageCache.shared.getFolderPublic()
                    : NCImageCache.shared.getFolderSharedWithMe()
            } else if metadata.permissions.contains("S"), (metadata.permissions.range(of: "S") != nil) {
                imageView.image = NCImageCache.shared.getImageSharedWithMe()
            } else if metadata.directory {
                imageView.image = NCImageCache.shared.getFolder()
            } else if !metadata.iconName.isEmpty {
                imageView.image = NCUtility().previewIcon(for: metadata)
            } else {
                imageView.image = NCImageCache.shared.getImageFile()
            }
        }

        fileName?.numberOfLines = 1
        fileNameExtension?.numberOfLines = 1
        setBidiSafeFilename(metadata.fileNameView, isDirectory: metadata.directory, titleLabel: fileName, extensionLabel: fileNameExtension)

        fileName.textColor = NCBrandColor.shared.textColor
        fileNameExtension?.textColor = NCBrandColor.shared.textColor
        info.textColor = NCBrandColor.shared.textColor2
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + NCUtility().getRelativeDateTitle(metadata.date as Date)

        tagListView.marginY = 8
        tagListView.backgroundColor = .clear
        refreshTags(metadata.tagNames, tagModels: metadata.tags.map(\.nkTag))

        setNeedsLayout()
        layoutIfNeeded()
        favorite.setNeedsUpdateConstraints()
        favorite.layoutIfNeeded()
        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.fileFolderName

        updateFavoriteIcon(isFavorite: metadata.favorite)
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + utility.getRelativeDateTitle(metadata.date as Date)
    }
    
    func setupUI(with metadata: tableMetadata, linkCount: Int, emailCount: Int) {
        fileName.textColor = NCBrandColor.shared.label
        info.textColor = NCBrandColor.shared.textInfo
        
        let isShare = metadata.permissions.contains(NCPermissions().permissionShared)
        let isMounted = metadata.permissions.contains(NCPermissions().permissionMounted)
        let hasEmailAndLinkShares = (linkCount > 0 && emailCount > 0)
        
        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            imageView.isHidden = false
            if metadata.directory {
                
                if metadata.e2eEncrypted {
                    imageView.image = NCImageCache.shared.getFolderEncrypted()
//                } else if metadata.permissions.contains("S"), (metadata.permissions.range(of: "S") != nil) {
//                    imageView.image = NCImageCache.shared.getFolderSharedWithMe()
                } else if (!metadata.shareType.isEmpty || !(shares.share?.isEmpty ?? true) || (shares.firstShareLink != nil)) || isShare || hasEmailAndLinkShares {
                    imageView.image = NCImageCache.shared.getFolderPublic()
                } else if metadata.mountType == "group" {
                    imageView.image = NCImageCache.shared.getFolderGroup()
                } else if isMounted {
                    imageView.image = NCImageCache.shared.getFolderExternal()
                } else {
                    imageView.image = NCImageCache.shared.getFolder()
                }
            } else {
                if metadata.iconName.isEmpty {
                    imageView.image = NCImageCache.shared.getImageFile()
                } else {
//                    imageView.image = NCUtility().loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
                    imageView.image = NCUtility().previewIcon(for: metadata)
                }
            }
        }

        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.fileFolderName

        updateFavoriteIcon(isFavorite: metadata.favorite)
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + utility.getRelativeDateTitle(metadata.date as Date)
    }
    
    private func updateFavoriteIcon(isFavorite: Bool) {
        favorite.setImage(NCUtility().loadImage(named: !isFavorite ? "star" : "star.fill", colors: [NCBrandColor.shared.yellowFavorite], size: 24), for: .normal)
    }
    
    @IBAction func touchUpInsideFavorite(_ sender: UIButton) {
        guard let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId) else { return }
        Task {
            let error = await NCNetworking.shared.setStatusWaitFavorite(metadata)
            if error == .success {
                if let updated = NCManageDatabase.shared.getMetadataFromOcId(metadata.ocId) {
                    await MainActor.run {
                        self.updateFavoriteIcon(isFavorite: updated.favorite)
                    }
                    // Broadcast favorite change so other screens can update their headers
//                    NotificationCenter.default.post(name: NSNotification.Name("NCMetadataFavoriteDidChange"), object: updated, userInfo: ["ocId": updated.ocId])
                }
            } else {
                await MainActor.run {
                    NCContentPresenter().showError(error: error)
                }
            }
        }
    }
}

class NCShareAdvancePermissionHeader: UITableViewHeaderFooterView {
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var fileName: UILabel!
    @IBOutlet weak var info: UILabel!
    @IBOutlet weak var favorite: UIButton!
    @IBOutlet weak var fullWidthImageView: UIImageView!
    @IBOutlet weak var fileNameTopConstraint: NSLayoutConstraint!
    @IBOutlet weak var tagListView: TagListView!

    private var heightConstraintWithImage: NSLayoutConstraint?
    private var heightConstraintWithoutImage: NSLayoutConstraint?

    var ocId = ""
    let utility = NCUtility()
    let utilityFileSystem = NCUtilityFileSystem()
    
    func setupUI(with metadata: tableMetadata) {
        let utilityFileSystem = NCUtilityFileSystem()
        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            if metadata.directory {
                imageView.image = UIImage.init(named: "folder")
            } else if !metadata.iconName.isEmpty {
                imageView.image = UIImage.init(named: metadata.iconName)
            } else {
                imageView.image = UIImage.init(named: "file")
            }
        }

        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.textColor
        info.textColor = NCBrandColor.shared.textColor2
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + NCUtility().getRelativeDateTitle(metadata.date as Date)

        tagListView.addTags(Array(metadata.tags))

        setNeedsLayout()
        layoutIfNeeded()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        if fullWidthImageView.image != nil {
            imageView.isHidden = traitCollection.verticalSizeClass != .compact
        }
    }
}

class NCShareAdvancePermissionHeader: UITableViewHeaderFooterView {
    @IBOutlet weak var imageView: UIImageView!
    @IBOutlet weak var fileName: NCFilenameUILabel!
    @IBOutlet weak var info: UILabel!
    @IBOutlet weak var favorite: UIButton!
    @IBOutlet weak var fullWidthImageView: UIImageView!
    @IBOutlet weak var fileNameTopConstraint: NSLayoutConstraint!
    @IBOutlet weak var tagListView: TagListView!

    private var metadata = tableMetadata()

    private var heightConstraintWithImage: NSLayoutConstraint?
    private var heightConstraintWithoutImage: NSLayoutConstraint?

    static let reuseIdentifier = "NCShareAdvancePermissionHeader"

    var ocId = ""
    let utility = NCUtility()
    let utilityFileSystem = NCUtilityFileSystem()
    var shares: (firstShareLink: tableShare?, share: [tableShare]?) = (nil, nil)
    var shareLinks: [tableShare] = []
    var shareEmails: [tableShare] = []

    func setupUI(with metadata: tableMetadata) {
        fileName.textColor = NCBrandColor.shared.label
        info.textColor = NCBrandColor.shared.textInfo

        let isShare = metadata.permissions.contains(NCPermissions().permissionShared)

        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            imageView.isHidden = false
            if metadata.e2eEncrypted {
                imageView.image = NCImageCache.shared.getFolderEncrypted()
            } else if isShare || !metadata.shareType.isEmpty {
                imageView.image = NCImageCache.shared.getFolderPublic()
            } else if !metadata.shareType.isEmpty {
                imageView.image = metadata.shareType.contains(3)
                    ? NCImageCache.shared.getFolderPublic()
                    : NCImageCache.shared.getFolderSharedWithMe()
            } else if metadata.permissions.contains("S"), (metadata.permissions.range(of: "S") != nil) {
                imageView.image = NCImageCache.shared.getImageSharedWithMe()
            } else if metadata.directory {
                imageView.image = NCImageCache.shared.getFolder()
            } else if !metadata.iconName.isEmpty {
                imageView.image = NCUtility().loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
            } else {
                imageView.image = NCImageCache.shared.getImageFile()
            }
        }

        fileName?.numberOfLines = 1
        fileName.setFilename(metadata.fileNameView, isDirectory: metadata.directory)

        fileName.textColor = NCBrandColor.shared.textColor
        info.textColor = NCBrandColor.shared.textColor2
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + NCUtility().getRelativeDateTitle(metadata.date as Date)

        tagListView.marginY = 8
        tagListView.backgroundColor = .clear
        refreshTags(metadata.tagNames, tagModels: metadata.tags.map(\.nkTag))

        setNeedsLayout()
        layoutIfNeeded()
        favorite.setNeedsUpdateConstraints()
        favorite.layoutIfNeeded()
        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.fileFolderName

        updateFavoriteIcon(isFavorite: metadata.favorite)
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + utility.getRelativeDateTitle(metadata.date as Date)
    }
    
    func setupUI(with metadata: tableMetadata, linkCount: Int, emailCount: Int) {
        fileName.textColor = NCBrandColor.shared.label
        info.textColor = NCBrandColor.shared.textInfo
        
        let isShare = metadata.permissions.contains(NCPermissions().permissionShared)
        let isMounted = metadata.permissions.contains(NCPermissions().permissionMounted)
        let hasEmailAndLinkShares = (linkCount > 0 && emailCount > 0)
        
        if let image = NCUtility().getImage(ocId: metadata.ocId, etag: metadata.etag, ext: NCGlobal.shared.previewExt1024, userId: metadata.userId, urlBase: metadata.urlBase) {
            fullWidthImageView.image = image
            fullWidthImageView.contentMode = .scaleAspectFill
            imageView.isHidden = true
        } else {
            imageView.isHidden = false
            if metadata.directory {
                
                if metadata.e2eEncrypted {
                    imageView.image = NCImageCache.shared.getFolderEncrypted()
//                } else if metadata.permissions.contains("S"), (metadata.permissions.range(of: "S") != nil) {
//                    imageView.image = NCImageCache.shared.getFolderSharedWithMe()
                } else if (!metadata.shareType.isEmpty || !(shares.share?.isEmpty ?? true) || (shares.firstShareLink != nil)) || isShare || hasEmailAndLinkShares {
                    imageView.image = NCImageCache.shared.getFolderPublic()
                } else if metadata.mountType == "group" {
                    imageView.image = NCImageCache.shared.getFolderGroup()
                } else if isMounted {
                    imageView.image = NCImageCache.shared.getFolderExternal()
                } else {
                    imageView.image = NCImageCache.shared.getFolder()
                }
            } else {
                if metadata.iconName.isEmpty {
                    imageView.image = NCImageCache.shared.getImageFile()
                } else {
//                    imageView.image = NCUtility().loadImage(named: metadata.iconName, useTypeIconFile: true, account: metadata.account)
                    imageView.image = NCUtility().previewIcon(for: metadata)
                }
            }
        }

        fileName.text = metadata.fileNameView
        fileName.textColor = NCBrandColor.shared.fileFolderName

        updateFavoriteIcon(isFavorite: metadata.favorite)
        info.text = utilityFileSystem.transformedSize(metadata.size) + ", " + utility.getRelativeDateTitle(metadata.date as Date)
    }
    
    private func updateFavoriteIcon(isFavorite: Bool) {
        favorite.setImage(NCUtility().loadImage(named: !isFavorite ? "star" : "star.fill", colors: [NCBrandColor.shared.yellowFavorite], size: 24), for: .normal)
    }
    
    @IBAction func touchUpInsideFavorite(_ sender: UIButton) {
        guard let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId) else { return }
        Task {
            let error = await NCNetworking.shared.setStatusWaitFavorite(metadata)
            if error == .success {
                if let updated = NCManageDatabase.shared.getMetadataFromOcId(metadata.ocId) {
                    await MainActor.run {
                        self.updateFavoriteIcon(isFavorite: updated.favorite)
                    }
                    // Broadcast favorite change so other screens can update their headers
//                    NotificationCenter.default.post(name: NSNotification.Name("NCMetadataFavoriteDidChange"), object: updated, userInfo: ["ocId": updated.ocId])
                }
            } else {
                await MainActor.run {
                    NCContentPresenter().showError(error: error)
                }
            }
        }
    }
}
