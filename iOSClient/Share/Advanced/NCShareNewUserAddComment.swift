// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2006 TSI-mc
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import NextcloudKit

class NCShareNewUserAddComment: UIViewController, NCShareNavigationTitleSetting {

    @IBOutlet weak var headerContainerView: UIView!
    @IBOutlet weak var sharingLabel: UILabel!
    @IBOutlet weak var noteTextField: UITextView!
    @IBOutlet weak var btnCancel: UIButton!
    @IBOutlet weak var btnSendShare: UIButton!
    @IBOutlet weak var buttonContainerView: UIView!

    let contentInsets: CGFloat = 16
    public var share: Shareable!
    public var metadata: tableMetadata!
    var isNewShare: Bool { share is TransientShare }
    var networking: NCShareNetworking?

    var isNewShare: Bool { share is NCTableShareOptions }
    var networking: NCShareNetworking?

    var isFromMenu: Bool = false
    ///
    /// The possible download limit associated with this share.
    ///
    /// This can only be created after the share has been actually created due to its requirement of the share token provided by the server.
    ///
    var downloadLimit: DownloadLimitViewModel = .unlimited
    var downloadLimitChanged: Bool = false

    var controller: NCMainTabBarController?
    var windowScene: UIWindowScene? {
        SceneManager.shared.getWindowScene(controller: controller)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.setNavigationTitle()

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
//        NotificationCenter.default.addObserver(self, selector: #selector(adjustForKeyboard), name: UIResponder.keyboardWillHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(adjustForKeyboard), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)

//        NotificationCenter.default.addObserver(self, selector: #selector(handleShareCountsUpdate), name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterShareCountsUpdated), object: nil)

        changeTheming()
        setupHeader()
    }
    
    @objc func changeTheming() {
        self.view.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        self.commentTextView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        commentTextView.textColor = NCBrandColor.shared.label
        btnCancel.setTitleColor(NCBrandColor.shared.label, for: .normal)
        btnCancel.layer.borderColor = NCBrandColor.shared.label.cgColor
        btnCancel.backgroundColor = .clear
        buttonContainerView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        btnSendShare.backgroundColor = NCBrandColor.shared.customer //setBackgroundColor(NCBrandColor.shared.customer, for: .normal)
        btnSendShare.setTitleColor(.white, for: .normal)


        btnCancel.setTitle(NSLocalizedString("_cancel_", comment: ""), for: .normal)
        btnCancel.layer.cornerRadius = 10
        btnCancel.layer.masksToBounds = true
        btnCancel.layer.borderWidth = 1
        btnSendShare.setTitle(NSLocalizedString("_send_share_", comment: ""), for: .normal)
        btnSendShare.layer.cornerRadius = 10
        btnSendShare.layer.masksToBounds = true

        if !self.isFromMenu {
            buttonContainerView.isHidden = true
        }
        
        sharingLabel.text = NSLocalizedString("_share_note_recipient_", comment: "")

        noteTextField.textContainerInset = UIEdgeInsets(top: contentInsets, left: contentInsets, bottom: contentInsets, right: contentInsets)
        noteTextField.text = share.note
        let toolbar = UIToolbar.toolbar {
            self.noteTextField.resignFirstResponder()
            self.noteTextField.text = ""
            self.share.note = ""
        } onDone: {
            self.noteTextField.resignFirstResponder()
            self.share.note = self.noteTextField.text
            if !self.isFromMenu {
                self.navigationController?.popViewController(animated: true)
            }
        }
    }
    
    func setupHeader(){
        guard let headerView = (Bundle.main.loadNibNamed("NCShareAdvancePermissionHeader", owner: self, options: nil)?.first as? NCShareAdvancePermissionHeader) else { return }
        headerView.ocId = metadata.ocId
        headerContainerView.addSubview(headerView)
        headerView.frame = headerContainerView.frame
        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.topAnchor.constraint(equalTo: headerContainerView.topAnchor).isActive = true
        headerView.bottomAnchor.constraint(equalTo: headerContainerView.bottomAnchor).isActive = true
        headerView.leftAnchor.constraint(equalTo: headerContainerView.leftAnchor).isActive = true
        headerView.rightAnchor.constraint(equalTo: headerContainerView.rightAnchor).isActive = true
        headerView.setupUI(with: metadata)
    }
    
//    @objc private func handleShareCountsUpdate(notification: Notification) {
//        guard let userInfo = notification.userInfo,
//              let links = userInfo["links"] as? Int,
//              let emails = userInfo["emails"] as? Int else {
//            return
//        }
//
//        updateHeader(linkCount: links, emailCount: emails)
//    }
//
//    private func updateHeader(linkCount: Int, emailCount: Int) {
//        // If header already exists, just update it
//        if let header = headerContainerView.subviews.first(where: { $0 is NCShareAdvancePermissionHeader }) as? NCShareAdvancePermissionHeader {
//            header.setupUI(with: metadata, linkCount: linkCount, emailCount: emailCount)
//        } else {
//            // Otherwise create and attach
//            setupHeader(linkCount: linkCount, emailCount: emailCount)
//        }
//    }
//
//    private func setupHeader(linkCount: Int = 0, emailCount: Int = 0) {
//        // Clear old header if any
//        headerContainerView.subviews.forEach { $0.removeFromSuperview() }
//
//        guard let headerView = Bundle.main.loadNibNamed("NCShareAdvancePermissionHeader", owner: self, options: nil)?
//            .first as? NCShareAdvancePermissionHeader else {
//            return
//        }
//
//        headerView.ocId = metadata.ocId
//        headerContainerView.addSubview(headerView)
//
//        headerView.translatesAutoresizingMaskIntoConstraints = false
//        NSLayoutConstraint.activate([
//            headerView.topAnchor.constraint(equalTo: headerContainerView.topAnchor),
//            headerView.bottomAnchor.constraint(equalTo: headerContainerView.bottomAnchor),
//            headerView.leadingAnchor.constraint(equalTo: headerContainerView.leadingAnchor),
//            headerView.trailingAnchor.constraint(equalTo: headerContainerView.trailingAnchor)
//        ])
//
//        // Initial setup
//        headerView.setupUI(with: metadata, linkCount: linkCount, emailCount: emailCount)
//    }

    @IBAction func cancelClicked(_ sender: Any) {
        self.navigationController?.popToRootViewController(animated: true)
    }

    @IBAction func sendShareClicked(_ sender: Any) {
        share.note = commentTextView.text
        if isNewShare {
            networking?.createShare(share, downloadLimit: downloadLimit)
        } else {
            networking?.updateShare(share, downloadLimit: downloadLimit)
        }
        self.navigationController?.popToRootViewController(animated: true)
    }

    @IBAction func cancelClicked(_ sender: Any) {
        self.navigationController?.popToRootViewController(animated: true)
    }

    @IBAction func sendShareClicked(_ sender: Any) {
        share.note = noteTextField.text
        if !share.note.isEmpty {
            if isNewShare {
                networking?.createShare(share, downloadLimit: self.downloadLimit)
            } else {
                networking?.updateShare(share, downloadLimit: self.downloadLimit, changeDownloadLimit: downloadLimitChanged)
            }
        } else {
            Task {
                await showErrorBanner(windowScene: self.windowScene,
                                      text: "_share_note_should_not_be_empty_",
                                      errorCode: 0)
            }
        }
    
        self.navigationController?.popToRootViewController(animated: true)
    }
    
    @objc func adjustForKeyboard(notification: Notification) {
        guard let keyboardValue = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue,
              let globalTextViewFrame = commentTextView.superview?.convert(commentTextView.frame, to: nil) else { return }
        let keyboardScreenEndFrame = keyboardValue.cgRectValue
        let portionCovoredByLeyboard = globalTextViewFrame.maxY - keyboardScreenEndFrame.minY

        if notification.name == UIResponder.keyboardWillHideNotification || portionCovoredByLeyboard < 0 {
            commentTextView.contentInset = .zero
        } else {
            commentTextView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: portionCovoredByLeyboard, right: 0)
        }
        commentTextView.scrollIndicatorInsets = commentTextView.contentInset
    }

    @objc func keyboardWillShow(notification: Notification) {
        if UIScreen.main.bounds.width <= 375 {
            if view.frame.origin.y == 0 {
                self.view.frame.origin.y -= 200
            }
        }
    }
    
    @objc func keyboardWillHide(notification: Notification) {
        if view.frame.origin.y != 0 {
            self.view.frame.origin.y = 0
        }
    }
    
    @objc func keyboardWillShow(notification: Notification) {
        if UIScreen.main.bounds.width <= 375 {
            if view.frame.origin.y == 0 {
                self.view.frame.origin.y -= 200
            }
        }
    }
    
    @objc func keyboardWillHide(notification: Notification) {
        if view.frame.origin.y != 0 {
            self.view.frame.origin.y = 0
        }
    }
}
