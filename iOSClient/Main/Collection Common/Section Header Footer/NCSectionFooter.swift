// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2024 Marino Faggiana
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

protocol NCSectionFooterDelegate: AnyObject {
    func tapButtonSection(_ sender: Any, metadataForSection: NCMetadataForSection?)
}

class NCSectionFooter: UICollectionReusableView {
    @IBOutlet weak var buttonSection: UIButton!
    @IBOutlet weak var activityIndicatorSection: UIActivityIndicatorView!
    @IBOutlet weak var labelSection: UILabel!
    @IBOutlet weak var buttonSectionHeightConstraint: NSLayoutConstraint!

    weak var delegate: NCSectionFooterDelegate?
    var metadataForSection: NCMetadataForSection?
    let utilityFileSystem = NCUtilityFileSystem()

    override func awakeFromNib() {
        super.awakeFromNib()

        self.backgroundColor = .clear
        labelSection.textColor = NCBrandColor.shared.textColor2
        labelSection.text = ""

        buttonSection.setTitleColor(NCBrandColor.shared.brand, for: .normal)
        buttonIsHidden(true)
        buttonSection.setTitleColor(NCBrandColor.shared.brand, for: .normal)

        activityIndicatorSection.isHidden = true
        activityIndicatorSection.color = NCBrandColor.shared.textColor
    }

    func setTitleLabel(directories: Int, files: Int, size: Int64) {
        var foldersText = ""
        var filesText = ""

        if directories > 0 {
            foldersText = String.localizedStringWithFormat(NSLocalizedString("_folders_count_", comment: ""), directories)
        }

        if files > 0 {
            filesText = String.localizedStringWithFormat(NSLocalizedString("_files_count_", comment: ""), files) + " • " + utilityFileSystem.transformedSize(size)
        }

        if foldersText.isEmpty {
            labelSection.text = filesText
        } else if filesText.isEmpty {
            labelSection.text = foldersText
        } else {
            labelSection.text = foldersText + " • " + filesText
        }
    }

    func setMediaTitleLabel(images: Int, videos: Int) {//}, size: Int64?) {
        var imagesText = ""
        var videosText = ""

        if images > 1 {
            imagesText = "\(images) " + NSLocalizedString("_images_", comment: "")
        } else if images == 1 {
            imagesText = "1 " + NSLocalizedString("_image_", comment: "")
        }

        if videos > 1 {
            videosText = "\(videos) " + NSLocalizedString("_videos_", comment: "")
        } else if videos == 1 {
            videosText = "1 " + NSLocalizedString("_video_", comment: "")
        }

//        // Attach size only to the "videos" segment if size is provided
//        if let size = size, !videosText.isEmpty {
//            videosText += " • " + utilityFileSystem.transformedSize(size)
//        }

        if imagesText.isEmpty {
            labelSection.text = videosText
        } else if videosText.isEmpty {
            labelSection.text = imagesText
        } else {
            labelSection.text = imagesText + " • " + videosText
        }
    }

    func setTitleLabel(_ text: String) {
        labelSection.text = text
    }

    func setButtonText(_ text: String) {
        buttonSection.setTitle(text, for: .normal)
    }

    func buttonIsHidden(_ isHidden: Bool) {
        buttonSection.isHidden = isHidden
        if isHidden {
            buttonSectionHeightConstraint.constant = 0
        } else {
            buttonSectionHeightConstraint.constant = 30
        }
    }

    func showActivityIndicatorSection() {
        buttonSection.isHidden = true
        buttonSectionHeightConstraint.constant = 30

        activityIndicatorSection.isHidden = false
        activityIndicatorSection.startAnimating()
    }

    func hideActivityIndicatorSection() {
        activityIndicatorSection.stopAnimating()
        activityIndicatorSection.isHidden = true
    }

    // MARK: - Action

    @IBAction func touchUpInsideButton(_ sender: Any) {
        delegate?.tapButtonSection(sender, metadataForSection: metadataForSection)
    }
}
