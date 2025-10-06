// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2019 Marino Faggiana
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import DropDown
import NextcloudKit

enum NCShareCommon {
    static let itemTypeFile = "file"
    static let itemTypeFolder = "folder"
}

class NCShareCommon: NSObject {

    // swiftlint:disable identifier_name
    let SHARE_TYPE_USER = 0
    let SHARE_TYPE_GROUP = 1
    let SHARE_TYPE_LINK = 3
    let SHARE_TYPE_EMAIL = 4
    let SHARE_TYPE_CONTACT = 5
    let SHARE_TYPE_REMOTE = 6
    let SHARE_TYPE_CIRCLE = 7
    let SHARE_TYPE_GUEST = 8
    let SHARE_TYPE_REMOTE_GROUP = 9
    let SHARE_TYPE_ROOM = 10
    // swiftlint:enable identifier_name

    func createLinkAvatar(imageName: String, colorCircle: UIColor) -> UIImage? {

    // swiftlint:disable identifier_name
    let SHARE_TYPE_USER = 0
    let SHARE_TYPE_GROUP = 1
    let SHARE_TYPE_LINK = 3
    let SHARE_TYPE_EMAIL = 4
    let SHARE_TYPE_CONTACT = 5
    let SHARE_TYPE_REMOTE = 6
    let SHARE_TYPE_CIRCLE = 7
    let SHARE_TYPE_GUEST = 8
    let SHARE_TYPE_REMOTE_GROUP = 9
    let SHARE_TYPE_ROOM = 10
    // swiftlint:enable identifier_name


    static func createLinkAvatar(imageName: String, colorCircle: UIColor) -> UIImage? {
        let size: CGFloat = 200

        let bottomImage = UIImage(named: "circle_fill")!.image(color: colorCircle, size: size / 2)
        let topImage = NCUtility().loadImage(named: imageName, colors: [NCBrandColor.shared.iconImageColor])
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(scale, 1)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        return renderer.image { _ in
            bottomImage.draw(in: CGRect(origin: .zero, size: CGSize(width: size, height: size)))
            topImage.draw(in: CGRect(origin: CGPoint(x: size / 4, y: size / 4), size: CGSize(width: size / 2, height: size / 2)))
        }
    }

    func copyLink(link: String, viewController: UIViewController, sender: Any) {
        let objectsToShare = [link]

        let activityViewController = UIActivityViewController(activityItems: objectsToShare, applicationActivities: nil)

        if UIDevice.current.userInterfaceIdiom == .pad {
            if activityViewController.responds(to: #selector(getter: UIViewController.popoverPresentationController)) {
                activityViewController.popoverPresentationController?.sourceView = sender as? UIView
                activityViewController.popoverPresentationController?.sourceRect = (sender as AnyObject).bounds
            }
        }
        DispatchQueue.main.async {
            viewController.present(activityViewController, animated: true, completion: nil)
        }
    }

    static func getImageShareType(shareType: Int) -> UIImage? {
        typealias type = NKShare.ShareType

        switch shareType {
        case type.group.rawValue:
            return UIImage(named: "shareTypeGroup")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        case type.publicLink.rawValue:
            return UIImage(named: "shareTypeLink")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        case type.email.rawValue:
            return UIImage(named: "shareTypeEmail")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        case type.team.rawValue:
            return UIImage(named: "shareTypeTeam")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        case type.federatedGroup.rawValue:
            return UIImage(named: "shareTypeGroup")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        case type.talkConversation.rawValue:
            return UIImage(named: "shareTypeRoom")?.withTintColor(NCBrandColor.shared.textColor, renderingMode: .alwaysOriginal)
        default:
            return UIImage(named: "shareTypeUser")?.imageColor(NCBrandColor.shared.label)
        }
    }
    
    func isLinkShare(shareType: Int) -> Bool {
        return shareType == SHARE_TYPE_LINK
    }
    
    func isExternalUserShare(shareType: Int) -> Bool {
        return shareType == SHARE_TYPE_EMAIL
    }
    
    func isInternalUser(shareType: Int) -> Bool {
        return shareType == SHARE_TYPE_USER
    }
    
    func isFileTypeAllowedForEditing(fileExtension: String, shareType: Int) -> Bool {
        if fileExtension == "md" || fileExtension == "txt" {
            return true
        } else {
            return isInternalUser(shareType: shareType)
        }
    }
    
    func isEditingEnabled(isDirectory: Bool, fileExtension: String, shareType: Int) -> Bool {
        if !isDirectory {//file
            return isFileTypeAllowedForEditing(fileExtension: fileExtension, shareType: shareType)
        } else {
            return true
        }
    }
    
    func isFileDropOptionVisible(isDirectory: Bool, shareType: Int) -> Bool {
        return (isDirectory && (isLinkShare(shareType: shareType) || isExternalUserShare(shareType: shareType)))
    }
    
    func isCurrentUserIsFileOwner(fileOwnerId: String) -> Bool {
        if let currentUser = NCManageDatabase.shared.getActiveTableAccount(), currentUser.userId == fileOwnerId {
            return true
        }
        return false
    }
    
    func canReshare(withPermission permission: String) -> Bool {
        return permission.contains(NCPermissions().permissionCanShare)
    }
}
