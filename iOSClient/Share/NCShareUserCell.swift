// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2021 Henrik Storch
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import DropDown
import NextcloudKit

class NCShareUserCell: UITableViewCell, NCCellProtocol {

    // MARK: - IBOutlets
    @IBOutlet weak var labelTitle: UILabel!
    @IBOutlet weak var buttonMenu: NCMenuButton!
    @IBOutlet weak var btnQuickStatus: UIButton!
    @IBOutlet weak var imageStatus: UIImageView!
    @IBOutlet weak var status: UILabel!
    @IBOutlet weak var btnQuickStatus: UIButton!
    @IBOutlet weak var imageStatus: UIImageView!
    @IBOutlet weak var status: UILabel!
    @IBOutlet weak var stackViewQuickStatus: UIStackView!
    @IBOutlet weak var labelQuickStatus: UILabel!
    @IBOutlet weak var imageDownArrow: UIImageView!
    @IBOutlet weak var imagePermissionType: UIImageView!
    @IBOutlet weak var imageRightArrow: UIImageView!
    @IBOutlet weak var imageExpiredDateSet: UIImageView!
    @IBOutlet weak var imagePasswordSet: UIImageView!
    @IBOutlet weak var imageAllowedPermission: UIImageView!
    @IBOutlet weak var leadingContraintofImageRightArrow: NSLayoutConstraint!

    var index = IndexPath()
    var avatarButton: NCMenuButton!
    @IBOutlet weak var labelCanEdit: UILabel!
    @IBOutlet weak var switchCanEdit: UISwitch!

    // MARK: - Properties
    private var indexPathInternal = IndexPath()
    var tableShare: tableShare? {
        didSet {
            updatePermissionUI()
            if let share = tableShare {
                labelTitle.text = share.shareWithDisplayname
                applyIconsIfNeeded()
            }
        }
    }
    var isDirectory: Bool = false
    let utility = NCUtility()
    weak var delegate: NCShareUserCellDelegate?

    var indexPath: IndexPath {
        get { indexPathInternal }
        set { indexPathInternal = newValue }
    }
    var avatarImageView: UIImageView? {
        return imageItem
    }
    var fileUser: String? {
        get { return tableShare?.shareWith }
        set {}
    }

    func setupCellUI(userId: String, session: NCSession.Session, metadata: tableMetadata) {
        guard let tableShare = tableShare else {
            return
        }
        labelTitle.text = tableShare.shareWithDisplayname.isEmpty ? tableShare.shareWith : tableShare.shareWithDisplayname

        let type = getTypeString(tableShare)
        if !type.isEmpty {
            labelTitle.text?.append(" (\(type))")
        }

        labelTitle.lineBreakMode = .byTruncatingMiddle
        labelTitle.textColor = NCBrandColor.shared.label
        contentView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        let permissions = NCPermissions()
        isUserInteractionEnabled = true
        switchCanEdit.isHidden = true
        labelCanEdit.isHidden = true
        buttonMenu.isHidden = false
        buttonMenu.accessibilityLabel = NSLocalizedString("_more_", comment: "")
        imageItem.image = NCShareCommon.getImageShareType(shareType: tableShare.shareType)

        let status = utility.getUserStatus(userIcon: tableShare.userIcon, userStatus: tableShare.userStatus, userMessage: tableShare.userMessage)
        imageStatus.image = status.onlineStatus
        self.status.text = status.statusMessage

        switchCanEdit.setOn(permissions.isAnyPermissionToEdit(tableShare.permissions), animated: false)

        if tableShare.uidOwner != userId && tableShare.uidFileOwner != userId {
            isUserInteractionEnabled = false
            switchCanEdit.isHidden = true
            labelCanEdit.isHidden = true
            buttonMenu.isHidden = true
        }

        btnQuickStatus.accessibilityHint = NSLocalizedString("_user_sharee_footer_", comment: "")
        btnQuickStatus.setTitle("", for: .normal)
        btnQuickStatus.contentHorizontalAlignment = .left
        btnQuickStatus.isEnabled = true
        labelQuickStatus.textColor = NCBrandColor.shared.brand
        imageDownArrow.image = UIImage(named: "downArrow")?.imageColor(NCBrandColor.shared.brand)

        if NCSharePermissions.canEdit(tableShare.permissions, isDirectory: isDirectory) {
            labelQuickStatus.text = NSLocalizedString("_share_editing_", comment: "")
        } else if tableShare.permissions == NKShare.Permission.read.rawValue {
            labelQuickStatus.text = NSLocalizedString("_share_read_only_", comment: "")
        } else {
            labelQuickStatus.text = NSLocalizedString("_custom_permissions_", comment: "")
        }

        stackViewQuickStatus.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openQuickStatus)))

        buttonMenu.menu = nil
        buttonMenu.showsMenuAsPrimaryAction = true
        avatarButton.menu = delegate?.tapProfileMenu(with: tableShare)
    }

    private func getTypeString(_ tableShare: tableShareV2) -> String {
        switch tableShare.shareType {
        case NKShare.ShareType.federatedCloud.rawValue:
            return NSLocalizedString("_remote_", comment: "")
        case NKShare.ShareType.federatedGroup.rawValue:
            return NSLocalizedString("_remote_group_", comment: "")
        case NKShare.ShareType.talkConversation.rawValue:
            return NSLocalizedString("_conversation_", comment: "")
        default:
            return ""
        }
    }

    // MARK: - Lifecycle
    override func awakeFromNib() {
        super.awakeFromNib()

        avatarButton = NCMenuButton(type: .system)
        avatarButton.translatesAutoresizingMaskIntoConstraints = false
        avatarButton.backgroundColor = .clear
        contentView.addSubview(avatarButton)
        NSLayoutConstraint.activate([
            avatarButton.topAnchor.constraint(equalTo: imageItem.topAnchor),
            avatarButton.bottomAnchor.constraint(equalTo: imageItem.bottomAnchor),
            avatarButton.leadingAnchor.constraint(equalTo: imageItem.leadingAnchor),
            avatarButton.trailingAnchor.constraint(equalTo: imageItem.trailingAnchor)
        ])
        avatarButton.showsMenuAsPrimaryAction = true

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(tapAvatarImage(_:)))
        imageItem?.addGestureRecognizer(tapGesture)
        buttonMenu.setImage(UIImage.init(named: "shareMenu")!.image(color: NCBrandColor.shared.customer, size: 24), for: .normal)
        setupCellUIAppearance()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            setupCellUIAppearance()
        }
    }

    // MARK: - Configure
    func configure(with share: tableShare?, at indexPath: IndexPath, isDirectory: Bool, userId: String) {
        self.indexPath = indexPath
        self.tableShare = share
        self.isDirectory = isDirectory
        setupCellUI(userId: userId)
        applyIconsIfNeeded()
    }

    func refresh(with share: tableShare?, userId: String) {
        self.tableShare = share
        setupCellUI(userId: userId)
        applyIconsIfNeeded()
    }

    // MARK: - UI Setup
    
    private func setupCellUI(userId: String) {
        guard let tableShare = tableShare else { return }

        labelTitle.text = tableShare.shareWithDisplayname

        let isOwner = tableShare.uidOwner == userId || tableShare.uidFileOwner == userId
        isUserInteractionEnabled = isOwner
        buttonMenu.isHidden = !isOwner
        buttonMenu.accessibilityLabel = NSLocalizedString("_more_", comment: "")

        btnQuickStatus.setTitle("", for: .normal)
        btnQuickStatus.isEnabled = true
        btnQuickStatus.accessibilityHint = NSLocalizedString("_user_sharee_footer_", comment: "")
        btnQuickStatus.contentHorizontalAlignment = .left

        imageExpiredDateSet.isHidden = true
        imagePasswordSet.isHidden = true
        
        setupCellUIAppearance()
        updatePermissionUI()
    }
    
    private func setupCellUIAppearance() {
        labelQuickStatus.textColor = NCBrandColor.shared.shareBlueColor
        labelTitle.textColor = NCBrandColor.shared.label
        imageRightArrow.image = UIImage(named: "rightArrow")?.image(color: NCBrandColor.shared.shareBlueColor)
        imageExpiredDateSet.image = UIImage(named: "calenderNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        imagePasswordSet.image = UIImage(named: "lockNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        buttonMenu.setImage(NCImageCache.shared.getImageButtonMore().image(color: NCBrandColor.shared.brand, size: 24), for: .normal)

        imagePermissionType.image = imagePermissionType.image?.image(color: NCBrandColor.shared.shareBlueColor)
        // Permission UI is updated via tableShare didSet or explicit refresh
    }

    private func updatePermissionUI() {
        guard let tableShare = tableShare else { return }

        let permissions = NCPermissions()

        if tableShare.permissions == permissions.permissionCreateShare {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_just_upload_", comment: "")
            imagePermissionType.image = UIImage(named: "upload")?.image(color: NCBrandColor.shared.shareBlueColor)
        } else if permissions.isAnyPermissionToEdit(tableShare.permissions) {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_edit_", comment: "")
            imagePermissionType.image = UIImage(named: "editNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        } else {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_only_view_", comment: "")
            imagePermissionType.image = UIImage(named: "showPasswordNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        }

        applyIconsIfNeeded()
    }
    
    // Ensures calendar icon visibility is correctly applied after configure/refresh
    func applyIconsIfNeeded() {
        guard let tableShare = tableShare else { return }
        imagePasswordSet.isHidden = tableShare.password.isEmpty
        // Show calendar icon when an expiration date is set
        imageExpiredDateSet.isHidden = (tableShare.expirationDate == nil)
        // Adjust spacing accordingly
        leadingContraintofImageRightArrow.constant = (imagePasswordSet.isHidden && imageExpiredDateSet.isHidden) ? 0 : 5
    }

    private func getTypeString(_ tableShare: tableShareV2) -> String {
        switch tableShare.shareType {
        case NKShare.ShareType.federatedCloud.rawValue:
            return NSLocalizedString("_remote_", comment: "")
        case NKShare.ShareType.federatedGroup.rawValue:
            return NSLocalizedString("_remote_group_", comment: "")
        case NKShare.ShareType.talkConversation.rawValue:
            return NSLocalizedString("_conversation_", comment: "")
        default:
            return ""
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            setupCellUIAppearance()
        }
    }

    // MARK: - Configure
    func configure(with share: tableShare?, at indexPath: IndexPath, isDirectory: Bool, userId: String) {
        self.indexPath = indexPath
        self.tableShare = share
        self.isDirectory = isDirectory
        setupCellUI(userId: userId)
    }

    // MARK: - UI Setup
    private func setupCellUIAppearance() {
//        contentView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        buttonMenu.contentMode = .scaleAspectFill
//        buttonMenu.setImage(NCImageCache.images.buttonMore.image(color: NCBrandColor.shared.brand, size: 24), for: .normal)
        buttonMenu.setImage(NCImageCache.shared.getImageButtonMore().image(color: NCBrandColor.shared.brand, size: 24), for: .normal)
        labelQuickStatus.textColor = NCBrandColor.shared.shareBlueColor
        labelTitle.textColor = NCBrandColor.shared.label
        imageRightArrow.image = UIImage(named: "rightArrow")?.image(color: NCBrandColor.shared.shareBlueColor)
        imageExpiredDateSet.image = UIImage(named: "calenderNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        imagePasswordSet.image = UIImage(named: "lockNew")?.image(color: NCBrandColor.shared.shareBlueColor)

        imagePermissionType.image = imagePermissionType.image?.image(color: NCBrandColor.shared.shareBlueColor)
        updatePermissionUI()
    }

    private func updatePermissionUI() {
        guard let tableShare = tableShare else { return }

        let permissions = NCPermissions()

        if tableShare.permissions == permissions.permissionCreateShare {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_just_upload_", comment: "")
            imagePermissionType.image = UIImage(named: "upload")?.image(color: NCBrandColor.shared.shareBlueColor)
        } else if permissions.isAnyPermissionToEdit(tableShare.permissions) {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_edit_", comment: "")
            imagePermissionType.image = UIImage(named: "editNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        } else {
            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_only_view_", comment: "")
            imagePermissionType.image = UIImage(named: "showPasswordNew")?.image(color: NCBrandColor.shared.shareBlueColor)
        }

        imagePasswordSet.isHidden = tableShare.password.isEmpty
        imageExpiredDateSet.isHidden = (tableShare.expirationDate == nil)
        
        leadingContraintofImageRightArrow.constant = (imagePasswordSet.isHidden && imageExpiredDateSet.isHidden) ? 0 : 5
    }

    private func setupCellUI(userId: String) {
        guard let tableShare = tableShare else { return }

        let permissions = NCPermissions()
        labelTitle.text = tableShare.shareWithDisplayname

        let isOwner = tableShare.uidOwner == userId || tableShare.uidFileOwner == userId
        isUserInteractionEnabled = isOwner
        buttonMenu.isHidden = !isOwner
        buttonMenu.accessibilityLabel = NSLocalizedString("_more_", comment: "")

        btnQuickStatus.setTitle("", for: .normal)
        btnQuickStatus.isEnabled = true
        btnQuickStatus.accessibilityHint = NSLocalizedString("_user_sharee_footer_", comment: "")
        btnQuickStatus.contentHorizontalAlignment = .left

        setupCellUIAppearance()
//        let permissionValue = tableShare.permissions
//
//        if permissionValue == permissions.permissionCreateShare {
//            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_just_upload_", comment: "")
//            imagePermissionType.image = UIImage(named: "upload")?.imageColor(NCBrandColor.shared.shareBlueColor)
//        } else if permissions.isAnyPermissionToEdit(permissionValue) {
//            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_edit_", comment: "")
//            imagePermissionType.image = UIImage(named: "editNew")?.imageColor(NCBrandColor.shared.shareBlueColor)
//        } else {
//            labelQuickStatus.text = NSLocalizedString("_share_quick_permission_everyone_can_only_view_", comment: "")
//            imagePermissionType.image = UIImage(named: "showPasswordNew")?.imageColor(NCBrandColor.shared.shareBlueColor)
//        }
    }

    // MARK: - Actions
    @IBAction func touchUpInsideMenu(_ sender: Any) {
        delegate?.tapMenu(with: tableShare, sender: sender)
    }

    @IBAction func quickStatusClicked(_ sender: Any) {
        delegate?.tapQuickStatus(with: tableShare, sender: sender)
    }
    
    @objc func openQuickStatus(_ sender: UIGestureRecognizer) {
        delegate?.tapQuickStatus(with: tableShare, sender: sender.view ?? sender)
    }

    @objc func tapAvatarImage(_ sender: UITapGestureRecognizer) {
        delegate?.showProfile(with: tableShare, sender: sender)
    }
}

protocol NCShareUserCellDelegate: AnyObject {
    func tapMenu(with tableShare: tableShare?, sender: Any)
    func tapProfileMenu(with tableShare: tableShare?) -> UIMenu?
    func tapQuickStatus(with tableShare: tableShare?, sender: Any)
}

// MARK: - NCSearchUserDropDownCell

class NCSearchUserDropDownCell: DropDownCell, NCCellProtocol {

    @IBOutlet weak var imageItem: UIImageView!
    @IBOutlet weak var imageStatus: UIImageView!
    @IBOutlet weak var statusLabel: UILabel!
    @IBOutlet weak var imageShareeType: UIImageView!
    @IBOutlet weak var centerTitleConstraint: NSLayoutConstraint!

    private var user: String = ""
    private var index = IndexPath()
    private let utilityFileSystem = NCUtilityFileSystem()

    var indexPath: IndexPath {
        get { return index }
        set { index = newValue }
    }
    var avatarImageView: UIImageView? {
        return imageItem
    }
    var fileAvatarImageView: UIImageView? {
        return imageItem
    }
    var fileUser: String? {
        get { return user }
        set { user = newValue ?? "" }
    }


    func setupCell(sharee: NKSharee, session: NCSession.Session) {
        let utility = NCUtility()
        imageShareeType.image = NCShareCommon.getImageShareType(shareType: sharee.shareType, isDropDown: true)

        let userStatus = utility.getUserStatus(userIcon: sharee.userIcon,
                                               userStatus: sharee.userStatus,
                                               userMessage: sharee.userMessage)

        if let statusImage = userStatus.statusImage {
            imageStatus.image = statusImage
            imageStatus.makeCircularBackground(withColor: .systemBackground)
        }

        statusLabel.text = userStatus.statusMessage
        centerTitleConstraint.constant = (statusLabel.text?.isEmpty == false) ? -5 : 0
    }
}

