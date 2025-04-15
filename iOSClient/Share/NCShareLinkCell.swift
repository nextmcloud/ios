// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2021 Henrik Storch
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

class NCShareLinkCell: UITableViewCell {
    @IBOutlet private weak var imageItem: UIImageView!
    @IBOutlet private weak var labelTitle: UILabel!
    @IBOutlet private weak var descriptionLabel: UILabel!

    @IBOutlet weak var labelQuickStatus: UILabel!
    @IBOutlet weak var statusStackView: UIStackView!
    @IBOutlet weak var menuButton: NCMenuButton!
    @IBOutlet private weak var copyButton: UIButton!
    @IBOutlet weak var imageDownArrow: UIImageView!

//    @IBOutlet weak var imageItem: UIImageView!
//    @IBOutlet weak var labelTitle: UILabel!
//    @IBOutlet weak var buttonCopy: UIButton!
//    @IBOutlet weak var buttonMenu: UIButton!
//    @IBOutlet weak var status: UILabel!
//    @IBOutlet weak var btnQuickStatus: UIButton!
//    @IBOutlet weak var imageDownArrow: UIImageView!
//    @IBOutlet weak var labelQuickStatus: UILabel!

    private let iconShare: CGFloat = 200
    var tableShare: tableShare?
    var isDirectory = false
    weak var delegate: NCShareLinkCellDelegate?
    var isInternalLink = false
    var indexPath = IndexPath()
    let utility = NCUtility()

    override func prepareForReuse() {
        super.prepareForReuse()
        isInternalLink = false
        tableShare = nil
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        buttonMenu.contentMode = .scaleAspectFill
        imageItem.image = UIImage(named: "sharebylink")?.image(color: NCBrandColor.shared.label, size: 30)
        buttonCopy.setImage(UIImage.init(named: "shareCopy")!.image(color: NCBrandColor.shared.customer, size: 24), for: .normal)
        buttonMenu.setImage(UIImage.init(named: "shareMenu")!.image(color: NCBrandColor.shared.customer, size: 24), for: .normal)
        labelQuickStatus.textColor = NCBrandColor.shared.customer
    }

    func setupCellUI() {
        let permissions = NCPermissions()
        guard let tableShare = tableShare else {
            return
        }
        contentView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        labelTitle.textColor = NCBrandColor.shared.label
        
        if tableShare.permissions == permissions.permissionCreateShare {
            labelQuickStatus.text = NSLocalizedString("_share_file_drop_", comment: "")
        } else {
            // Read Only
            if permissions.isAnyPermissionToEdit(tableShare.permissions) {
                labelQuickStatus.text = NSLocalizedString("_share_editing_", comment: "")
            } else {
                labelQuickStatus.text = NSLocalizedString("_share_read_only_", comment: "")
            }
        }
    }
    
    @IBAction func touchUpInsideCopy(_ sender: Any) {
        delegate?.tapCopy(with: tableShare, sender: sender)
    }
    
    @IBAction func touchUpInsideMenu(_ sender: Any) {
        delegate?.tapMenu(with: tableShare, sender: sender)
    }

    @objc func openQuickStatus(_ sender: UITapGestureRecognizer) {
        delegate?.tapQuickStatus(with: tableShare, sender: sender.view ?? sender)
    }
    
    @IBAction func quickStatusClicked(_ sender: UIButton) {
        delegate?.quickStatus(with: tableShare, sender: sender)
    }
}

protocol NCShareLinkCellDelegate: AnyObject {
    func tapCopy(with tableShare: tableShare?, sender: Any)
    func tapMenu(with tableShare: tableShare?, sender: Any)
    func tapQuickStatus(with tableShare: tableShare?, sender: Any)
}
