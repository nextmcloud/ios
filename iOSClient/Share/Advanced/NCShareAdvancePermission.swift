// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2022 Henrik Storch
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import NextcloudKit
//import SVGKit
import CloudKit
import XLForm

class NCShareAdvancePermission: UITableViewController, NCShareAdvanceFotterDelegate, NCShareNavigationTitleSetting {
    let database = NCManageDatabase.shared

    var oldTableShare: tableShare?

    ///
    /// View model for the share link user interface.
    ///
    var share: (any Shareable)!

    ///
    /// Determining whether the currently represented share is new based on its concrete type.
    ///
    var isNewShare: Bool { share is TransientShare }

    ///
    /// The subject to share.
    ///
    var metadata: tableMetadata!

    ///
    /// The possible download limit associated with this share.
    ///
    /// This can only be created after the share has been actually created due to its requirement of the share token provided by the server.
    ///
    var downloadLimit: DownloadLimitViewModel = .unlimited
    var downloadLimitChanged: Bool = false

    var shareConfig: NCShareConfig!
    var networking: NCShareNetworking?

    var controller: NCMainTabBarController?
    var windowScene: UIWindowScene? {
        SceneManager.shared.getWindowScene(controller: controller)
    }
    
    var shares: (firstShareLink: tableShare?, share: [tableShare]?) = (nil, nil)
    var shareLinks: [tableShare] = []
    var shareEmails: [tableShare] = []
    
    private weak var headerView: NCShareAdvancePermissionHeader?

    let tableViewBottomInset: CGFloat = 80.0
    lazy var shareType: Int = {
        isNewShare ? share.shareType : oldTableShare?.shareType ?? NCShareCommon().SHARE_TYPE_USER
    }()
    static let displayDateFormat = "dd. MMM. yyyy"
    var permission: Int?
    
    ///
    /// Default value for limits as possibly provided by the server capabilities.
    ///
    var defaultLimit: Int {
        NCCapabilities.shared.getCapabilities(account: metadata.account).capabilityFileSharingDownloadLimitDefaultLimit
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.shareConfig = NCShareConfig(parentMetadata: metadata, share: share)

        // Default UI selection for new shares: View-only (read) by default
        if isNewShare {
            // For link or email shares, default to read-only so only the Read option is selected initially.
            if (share.shareType == NKShare.ShareType.publicLink.rawValue) || (share.shareType == NKShare.ShareType.email.rawValue) {
                let readOnly = NCSharePermissions.getPermissionValue(
                    canCreate: false,
                    canEdit: false,
                    canDelete: false,
                    canShare: false,
                    isDirectory: metadata.directory
                )
                share.permissions = readOnly
                // Also default the expiration date to today so the UI shows the calendar icon and date.
                if share.expirationDate == nil {
                    if let nextYear = Calendar.current.date(byAdding: .year, value: 1, to: Date()) {
                        share.expirationDate = nextYear as NSDate
                    }
                }
            }
        }

        // Only persisted shares have tokens which are provided by the server.
        // A download limit requires a token to exist.
        // Hence it can only be looked up if the share is already persisted at this point.
        if isNewShare == false {
            if let persistedShare = share as? tableShare {
                do {
                    if let limit = try database.getDownloadLimit(byAccount: metadata.account, shareToken: persistedShare.token) {
                        self.downloadLimit = .limited(limit: limit.limit, count: limit.count)
                    }
                } catch {
                    nkLog(error: "There was an error while fetching the download limit for share with token \\(persistedShare.token)!")
                }
            }
        }

        tableView.estimatedRowHeight = tableView.rowHeight
        tableView.rowHeight = UITableView.automaticDimension

        self.setNavigationTitle()
        // disbale pull to dimiss
        isModalInPresentation = true

        self.tableView.reloadData()
        self.refreshHeaderView()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Ensure header and cells reflect latest favorite/share state when returning to this screen
        self.refreshHeaderView()
        self.tableView.reloadData()
        self.tableView.separatorStyle = UITableViewCell.SeparatorStyle.none
        changeTheming()
        NotificationCenter.default.addObserver(self, selector: #selector(changeTheming), name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterChangeTheming), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard tableView.tableHeaderView == nil, tableView.tableFooterView == nil else { return }
        setupHeaderView()
        refreshHeaderView()
        setupFooterView()
    }
    
//    override func viewWillLayoutSubviews() {
//        super.viewWillLayoutSubviews()
//
//        if tableView.tableHeaderView == nil {
//            setupHeaderView()
//        }
//        if tableView.tableFooterView == nil {
//            setupFooterView()
//        }
//    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        if (UIDevice.current.userInterfaceIdiom == .phone), UIDevice().hasNotch {
            let isLandscape = UIDevice.current.orientation.isLandscape
            let tableViewWidth = isLandscape ? view.bounds.width - 80 : view.bounds.width
            tableView.frame = CGRect(x: isLandscape ? 40 : 0, y: tableView.frame.minY, width: tableViewWidth, height: tableView.bounds.height)
            tableView.layoutIfNeeded()
        }
    }

    @objc func keyboardWillShow(_ notification: Notification) {
        guard let userInfo = notification.userInfo else { return }
        
        // Use the end frame for the keyboard
        if let keyboardFrame = (userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            
            // Adjust the content inset of the table view
            let keyboardHeight = keyboardFrame.height
            let extraPadding: CGFloat = 60
            
            // Animate the content inset change to match the keyboard's animation
            UIView.animate(withDuration: 0.3, animations: {
                self.tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: keyboardHeight + extraPadding, right: 0)
                self.tableView.scrollIndicatorInsets = self.tableView.contentInset
            })
        }
    }

    @objc func keyboardWillHide(_ notification: Notification) {
        guard let userInfo = notification.userInfo else { return }
        
        // Reset the content inset when the keyboard is hidden
        if let _ = (userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue) {
            UIView.animate(withDuration: 0.3, animations: {
                self.tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: self.tableViewBottomInset, right: 0)
                self.tableView.scrollIndicatorInsets = self.tableView.contentInset
            })
        }
    }

    @objc func changeTheming() {
        tableView.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        self.view.backgroundColor = NCBrandColor.shared.secondarySystemGroupedBackground
        self.navigationController?.navigationBar.tintColor = NCBrandColor.shared.customer
        tableView.reloadData()
    }
    
    func setupFooterView() {
        guard let footerView = (Bundle.main.loadNibNamed("NCShareAdvancePermissionFooter", owner: self, options: nil)?.first as? NCShareAdvancePermissionFooter) else { return }
        footerView.setupUI(delegate: self, account: metadata.account)

        // tableFooterView can't use auto layout directly
        footerView.frame = CGRect(x: 0, y: 0, width: self.view.frame.size.width, height: 100)
        self.view.addSubview(footerView)
        footerView.translatesAutoresizingMaskIntoConstraints = false
        footerView.bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
        footerView.leftAnchor.constraint(equalTo: view.leftAnchor).isActive = true
        footerView.rightAnchor.constraint(equalTo: view.rightAnchor).isActive = true
        footerView.heightAnchor.constraint(equalToConstant: 100).isActive = true
        tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: tableViewBottomInset, right: 0)
        
    }

    func setupHeaderView() {
        guard let headerView = (Bundle.main.loadNibNamed("NCShareAdvancePermissionHeader", owner: self, options: nil)?.first as? NCShareAdvancePermissionHeader) else { return }
        self.headerView = headerView
        headerView.ocId = metadata.ocId
        headerView.shares = self.shares
        headerView.setupUI(with: metadata, linkCount: shareLinks.count, emailCount: shareEmails.count)

        let container = UIView(frame: CGRect(x: 0, y: 0, width: view.frame.width, height: 200))
        container.addSubview(headerView)
        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.topAnchor.constraint(equalTo: container.topAnchor).isActive = true
        headerView.heightAnchor.constraint(equalTo: container.heightAnchor).isActive = true
        headerView.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
        container.layoutIfNeeded()
        tableView.tableHeaderView = container
    }
    
    private func refreshHeaderView() {
        guard let headerView = self.headerView else { return }
        headerView.ocId = metadata.ocId
        headerView.shares = self.shares
        headerView.setupUI(with: metadata, linkCount: shareLinks.count, emailCount: shareEmails.count)
        // Force the table header to resize after content changes
        if let headerContainer = tableView.tableHeaderView {
            headerContainer.setNeedsLayout()
            headerContainer.layoutIfNeeded()
            tableView.tableHeaderView = headerContainer
        }
    }

        override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 0 {
            return NSLocalizedString("_custom_permissions_", comment: "")
        } else if section == 1 {
            return NSLocalizedString("_advanced_", comment: "")
        } else { return nil }
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return 2
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 {
            // check reshare permission, if restricted add note
            let maxPermission = metadata.directory ? NCSharePermissions.permissionMaxFolderShare : NCSharePermissions.permissionMaxFileShare
            return shareConfig.sharePermission != maxPermission ? shareConfig.permissions.count + 1 : shareConfig.permissions.count
        } else if section == 1 {
            return shareConfig.advanced.count
        } else { return 0 }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = shareConfig.cellFor(indexPath: indexPath) else {
            let noteCell = UITableViewCell(style: .subtitle, reuseIdentifier: "noteCell")
            noteCell.detailTextLabel?.text = NSLocalizedString("_share_reshare_restricted_", comment: "")
            noteCell.detailTextLabel?.isEnabled = false
            noteCell.isUserInteractionEnabled = false
            noteCell.detailTextLabel?.numberOfLines = 0
            return noteCell
        }
        if let cell = cell as? NCShareDateCell {
            cell.onReload = { [weak self, weak tableView] in
                tableView?.reloadData()
                self?.refreshHeaderView()
            }
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let cellConfig = shareConfig.config(for: indexPath) else { return }
        guard let cellConfig = cellConfig as? NCAdvancedPermission else {
            return
        }

        switch cellConfig {
        case .limitDownload:
            let storyboard = UIStoryboard(name: "NCShare", bundle: nil)
            guard let viewController = storyboard.instantiateViewController(withIdentifier: "NCShareDownloadLimit") as? NCShareDownloadLimitViewController else { return }
            viewController.downloadLimit = self.downloadLimit
            viewController.metadata = self.metadata
            viewController.share = self.share
            viewController.shareDownloadLimitTableViewControllerDelegate = self
            viewController.onDismiss = tableView.reloadData
            self.navigationController?.pushViewController(viewController, animated: true)
        case .hideDownload:
            share.hideDownload.toggle()
            tableView.reloadData()
            self.refreshHeaderView()
        case .expirationDate:
            // If no expiration date set yet, default to one year from now so the date cell shows a value
            if share.expirationDate == nil {
                if let nextYear = Calendar.current.date(byAdding: .year, value: 1, to: Date()) {
                    share.expirationDate = nextYear as NSDate
                }
            }
            let cell = tableView.cellForRow(at: indexPath) as? NCShareDateCell
            cell?.textField.becomeFirstResponder()
            cell?.checkMaximumDate(account: metadata.account)
            self.refreshHeaderView()
        case .password:
            guard share.password.isEmpty else {
                share.password = ""
                tableView.reloadData()
                self.refreshHeaderView()
                return
            }
            let alertController = UIAlertController.password(titleKey: "_share_password_") { password in
                let newPassword = password ?? ""
                
                // Enforce identical rules: minimum 6 characters
                if newPassword.count >= 6 {
                    self.share.password = newPassword
                    tableView.reloadData()
                    self.refreshHeaderView()
                } else if !newPassword.isEmpty {
                    Task {
                        await showErrorBanner(windowScene: self.windowScene,
                                              text: "_share_password_must_be_at_least_6_chars",
                                              errorCode: 0)
                    }
                }
            }
            self.present(alertController, animated: true)
        case .note:
            let storyboard = UIStoryboard(name: "NCShare", bundle: nil)
            guard let viewNewUserComment = storyboard.instantiateViewController(withIdentifier: "NCShareNewUserAddComment") as? NCShareNewUserAddComment else { return }
            viewNewUserComment.metadata = self.metadata
            viewNewUserComment.share = self.share
            viewNewUserComment.onDismiss = { [weak self, weak tableView] in
                tableView?.reloadData()
                self?.refreshHeaderView()
            }
            viewNewUserComment.networking = self.networking
            self.navigationController?.pushViewController(viewNewUserComment, animated: true)
        case .label:
            let alertController = UIAlertController.withTextField(titleKey: "_share_link_name_") { textField in
                textField.placeholder = cellConfig.title
                textField.text = self.share.label
            } completion: { newValue in
                self.share.label = newValue ?? ""
                self.setNavigationTitle()
                tableView.reloadData()
                self.refreshHeaderView()
            }
            self.present(alertController, animated: true)
        case .downloadAndSync:
            share.downloadAndSync.toggle()
            tableView.reloadData()
            self.refreshHeaderView()
        }
    }

    func dismissShareAdvanceView(shouldSave: Bool) {
        guard shouldSave else {
            guard oldTableShare?.hasChanges(comparedTo: share) != false else {
                self.refreshHeaderView()
                navigationController?.popViewController(animated: true)
                return
            }

            let alert = UIAlertController(
                title: NSLocalizedString("_cancel_request_", comment: ""),
                message: NSLocalizedString("_discard_changes_info_", comment: ""),
                preferredStyle: .alert)

            alert.addAction(UIAlertAction(
                title: NSLocalizedString("_discard_changes_", comment: ""),
                style: .destructive,
                handler: { _ in
                    self.refreshHeaderView()
                    self.navigationController?.popViewController(animated: true)
                }))

            alert.addAction(UIAlertAction(title: NSLocalizedString("_continue_editing_", comment: ""), style: .default))
            self.present(alert, animated: true)

            return
        }

        Task {
            if (share.shareType == NKShare.ShareType.publicLink.rawValue) && NCSharePermissions.hasPermissionToShare(share.permissions) {
                share.permissions = share.permissions - NKShare.Permission.share.rawValue
            }
            
            if isNewShare {

                if (share.shareType == NKShare.ShareType.publicLink.rawValue) || (share.shareType == NKShare.ShareType.email.rawValue) {
                    share.permissions = NKShare.Permission.read.rawValue
                }
                let capabilities = await NKCapabilities.shared.getCapabilities(for: metadata.account)

                if share.shareType != NKShare.ShareType.publicLink.rawValue, metadata.e2eEncrypted,
                   NCGlobal.shared.isE2eeVersion2(capabilities.e2EEApiVersion) {

                    if await NCNetworkingE2EE().isInUpload(account: metadata.account, serverUrl: metadata.serverUrlFileName) {
                        await showErrorBanner(windowScene: windowScene,
                                              text: "_e2e_in_upload_",
                                              errorCode: NCGlobal.shared.errorE2EEUploadInProgress)
                        return
                    }

                    let error = await NCNetworkingE2EE().uploadMetadata(serverUrl: metadata.serverUrlFileName, addUserId: share.shareWith, removeUserId: nil, account: metadata.account)

                    if error != .success {
                        await showErrorBanner(windowScene: windowScene, error: error)
                    }
                }

                networking?.createShare(share, downloadLimit: self.downloadLimit)
            } else {
                networking?.updateShare(share, downloadLimit: self.downloadLimit, changeDownloadLimit: downloadLimitChanged)
            }
        }

        self.refreshHeaderView()
        navigationController?.popViewController(animated: true)
    }
    
    func getDownloadLimit() async {
        NCActivityIndicator.shared.start(backgroundView: view)

        do {
            // First, try to fetch download limits from the server.
            try await networking?.readDownloadLimits(account: metadata.account, tokens: [oldTableShare?.token ?? ""])
            NCActivityIndicator.shared.stop() // Stop the activity indicator

            if !isNewShare, let persistedShare = share as? tableShare {
                // If not a new share and share exists, fetch the limit for that persisted share
                do {
                    if let limit = try database.getDownloadLimit(byAccount: metadata.account, shareToken: persistedShare.token) {
                        DispatchQueue.main.async {
                            NCActivityIndicator.shared.stop() // Stop the activity indicator
                            self.downloadLimit = .limited(limit: limit.limit, count: limit.count)
                            self.updateDownloadLimitUI()
                        }
                    }
                } catch {
                    // Handle the error for the persisted share token lookup
                    DispatchQueue.main.async {
                        NextcloudKit.shared.nkCommonInstance.writeLog("[ERROR] Error fetching the download limit for share with token \(persistedShare.token).")
                        NCActivityIndicator.shared.stop() // Stop the activity indicator
                    }
                }
            }
        } catch {
            // Handle error for fetching download limits from the server
            DispatchQueue.main.async {
                print("Error fetching download limit: \(error)")
                NCActivityIndicator.shared.stop() // Stop the activity indicator
            }
        }
    }

    func setDownloadLimit(deleteLimit: Bool, limit: String) {
        networking?.setShareDownloadLimit(Int(limit) ?? 0, token: oldTableShare?.token ?? "")
    }
    
    func showDownloadLimitError(message: String) {
        let alertController = UIAlertController(title: "", message: message, preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: NSLocalizedString("_ok_", comment: ""), style: .default, handler: { action in }))
        self.present(alertController, animated: true)
    }
}

// MARK: - NCShareDownloadLimitTableViewControllerDelegate

extension NCShareAdvancePermission: NCShareDownloadLimitTableViewControllerDelegate {
    func didSetDownloadLimit(_ downloadLimit: DownloadLimitViewModel) {
        self.downloadLimit = downloadLimit
        self.downloadLimitChanged = true
    }
}

extension Date {
    static var dayNextYear: Date {
        return Calendar.current.date(byAdding: .year, value: 1, to: Date())!
    }
}
