// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2020 Marino Faggiana
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import SwiftUI
import RealmSwift
import NextcloudKit
import EasyTipView
import LucidBanner

class NCCollectionViewCommon: UIViewController, NCAccountSettingsModelDelegate, UIGestureRecognizerDelegate, UISearchResultsUpdating, UISearchControllerDelegate, UISearchBarDelegate, UIAdaptivePresentationControllerDelegate, UIContextMenuInteractionDelegate {

    @IBOutlet weak var collectionView: UICollectionView!

    internal let database = NCManageDatabase.shared
    internal let global = NCGlobal.shared
    internal let utility = NCUtility()
    internal let utilityFileSystem = NCUtilityFileSystem()
    internal let imageCache = NCImageCache.shared
    internal var dataSource = NCCollectionViewDataSource()
    internal let networking = NCNetworking.shared
    internal let appDelegate = (UIApplication.shared.delegate as? AppDelegate)!
    internal var pinchGesture: UIPinchGestureRecognizer = UIPinchGestureRecognizer()
    private var isNavigatingMetadata = false
    private var collectionViewLayoutSize: CGSize = .zero

    internal var autoUploadFileName = ""
    internal var autoUploadDirectory = ""
    internal let refreshControl = UIRefreshControl()
    internal lazy var serverDataActivityIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.hidesWhenStopped = true
        return indicator
    }()
    internal lazy var serverDataActivityBarButtonItem = UIBarButtonItem(customView: serverDataActivityIndicator)
    internal var searchController: UISearchController?
    internal var backgroundImageView = UIImageView()
    internal var serverUrl: String = ""
    internal var isEditMode = false
    internal var isCurrentDirectoryE2EE = false
    internal var endToEndKeySetAccess: NCEndToEndKeySetAccess = .unavailable {
        didSet {
            guard endToEndKeySetAccess != oldValue else {
                return
            }
            updateReadOnlyIndicator(announce: !oldValue.isReadOnly)
        }
    }
    internal var fileSelect: [String] = []
    internal var metadataFolder: tableMetadata?
    internal var richWorkspaceText: String?
    internal var sectionFirstHeader: NCSectionFirstHeader?
    internal var sectionFirstHeaderEmptyData: NCSectionFirstHeaderEmptyData?

    var autoUploadFileName = ""
    var autoUploadDirectory = ""
    let refreshControl = UIRefreshControl()
    var searchController: UISearchController?
    var backgroundImageView = UIImageView()
    var serverUrl: String = ""
    var isEditMode = false
    var isDirectoryE2EE = false
    var fileSelect: [String] = []
    var metadataFolder: tableMetadata?
    var richWorkspaceText: String?
    var sectionFirstHeader: NCSectionFirstHeader?
    var sectionFirstHeaderEmptyData: NCSectionFirstHeaderEmptyData?
//    var isSearchingMode: Bool = false
//    var networkSearchInProgress: Bool = false
//    var layoutForView: NCDBLayoutForView?
//    var searchDataSourceTask: URLSessionTask?
    
    // Layout
    //
    internal var layoutForView: NCDBLayoutForView?
    internal var layoutForViewLayoutStore: String?
    internal var listLayout = NCListLayout()
    internal var gridLayout = NCGridLayout()
    internal var mediaLayout = NCMediaLayout()
    internal var layoutType = NCGlobal.shared.layoutList

    internal var tabBarSelect: NCCollectionViewCommonSelectTabBar?

    internal var attributesZoomIn: UIMenuElement.Attributes = []
    internal var attributesZoomOut: UIMenuElement.Attributes = []

    internal var tipViewAccounts: EasyTipView?
    internal var syncMetadatasTask: Task<Void, Never>?

    // Edit Menu
    //
    internal let dragDropMenuIdentifier = "dragdrop"
    internal var editMenuInteraction: UIEditMenuInteraction?
    internal var currentMenuObjectId: String?
    internal var currentMenuPoint: CGPoint = .zero

    // Search
    //
    internal var isSearchingMode: Bool = false
    internal var activeSearchID: UUID?
    internal var completedSearchText: String?
    internal var searchOperationHandle = NKOperationHandle()
    internal var searchTask: URLSessionTask?
    internal var searchResultText: String?
    internal var searchResultStore: String?
    var providers: [NKSearchProvider]?
    var searchResults: [NKSearchResult]?
//    var listLayout = NCListLayout()
//    var gridLayout = NCGridLayout()
//    var mediaLayout = NCMediaLayout()
//    var layoutType = NCGlobal.shared.layoutList
    var literalSearch: String?
    var tabBarSelect: NCCollectionViewCommonSelectTabBar?
    var attributesZoomIn: UIMenuElement.Attributes = []
    var attributesZoomOut: UIMenuElement.Attributes = []
    var tipViewAccounts: EasyTipView?
    var syncMetadatasTask: Task<Void, Never>?

    // DECLARE
    var layoutKey = ""
    var titleCurrentFolder = ""
    var titlePreviusFolder: String?
    var enableSearchBar: Bool = false
    var headerRichWorkspaceDisable: Bool = false

    var emptyImageName: String?
    var emptyImageColors: [UIColor]?
    var emptyTitle: String = ""

    var emptyDescription: String = ""
    var emptyDataPortaitOffset: CGFloat = 0
    var emptyDataLandscapeOffset: CGFloat = -20

    internal let columnsPinchTransition = NCColumnsPinchTransition()
    internal var maxColumns: Int {
        max(1, Int(collectionView.bounds.width / 55))
    }
    internal var numberOfColumns: Int = 0

    let heightHeaderRecommendations: CGFloat = 160
    let heightHeaderSection: CGFloat = 30

    @MainActor
    var session: NCSession.Session {
        NCSession.shared.getSession(controller: tabBarController)
    }

    var isLayoutPhoto: Bool {
        layoutForView?.layout == global.layoutPhotoRatio || layoutForView?.layout == global.layoutPhotoSquare
    }

    var isLayoutGrid: Bool {
        layoutForView?.layout == global.layoutGrid
    }

    var isLayoutList: Bool {
        layoutForView?.layout == global.layoutList
    }

    /// The preview size the cells of the current layout show.
    /// A list row has a 40 pt thumbnail: the 128 px preview fills it at any screen scale, and is a quarter
    /// of the pixels of the 256 px one to read and decode while scrolling.
    internal var previewExt: String {
        if isLayoutList {
            return global.previewExt128
        }
        return global.getSizeExtension(column: numberOfColumns, viewWidth: collectionView.bounds.width)
    }

    var showDescription: Bool {
        !headerRichWorkspaceDisable && NCPreferences().showDescription
    }

    var isRecommendationActived: Bool {
        let capabilities = NCNetworking.shared.capabilities[session.account] ?? NKCapabilities.Capabilities()
        return self.serverUrl == self.utilityFileSystem.getHomeServer(session: self.session) && capabilities.recommendations
    }

    var infoLabelsSeparator: String {
        layoutForView?.layout == global.layoutList ? " - " : ""
    }

    @MainActor
    var controller: NCMainTabBarController? {
        self.tabBarController as? NCMainTabBarController
    }

    var mainNavigationController: NCMainNavigationController? {
        self.navigationController as? NCMainNavigationController
    }

    var sceneIdentifier: String {
        (self.tabBarController as? NCMainTabBarController)?.sceneIdentifier ?? ""
    }

    var isNumberOfItemsInAllSectionsNull: Bool {
        var totalItems = 0
        for section in 0..<self.collectionView.numberOfSections {
            totalItems += self.collectionView.numberOfItems(inSection: section)
        }
        return totalItems == 0
    }

    var numberOfItemsInAllSections: Int {
        var totalItems = 0
        for section in 0..<self.collectionView.numberOfSections {
            totalItems += self.collectionView.numberOfItems(inSection: section)
        }
        return totalItems
    }

    var isPinchGestureActive: Bool {
        return pinchGesture.state == .began || pinchGesture.state == .changed
    }

    func isRecommendationActived() async -> Bool {
        let capabilities = await NKCapabilities.shared.getCapabilities(for: session.account)
        return self.serverUrl == self.utilityFileSystem.getHomeServer(session: self.session) && capabilities.recommendations
    }

    internal let debouncerReloadDataSource = NCDebouncer(maxEventCount: NCBrandOptions.shared.numMaximumProcess)
    internal let debouncerReloadData = NCDebouncer(maxEventCount: NCBrandOptions.shared.numMaximumProcess)
    internal let debouncerGetServerData = NCDebouncer(maxEventCount: NCBrandOptions.shared.numMaximumProcess)
    internal let debouncerNetworkSearch = NCDebouncer(maxEventCount: NCBrandOptions.shared.numMaximumProcess)

    @MainActor
    internal var windowScene: UIWindowScene? {
       SceneManager.shared.getWindowScene(controller: self.tabBarController as? NCMainTabBarController)
    }
    // MARK: - View Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        self.navigationController?.presentationController?.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.accessibilityIdentifier = "NCCollectionViewCommon"

        view.backgroundColor = .systemBackground
        collectionView.backgroundColor = .systemBackground
        refreshControl.tintColor = .clear

        if enableSearchBar {
            searchController = UISearchController(searchResultsController: nil)
            searchController?.searchResultsUpdater = self
            searchController?.obscuresBackgroundDuringPresentation = false
            searchController?.delegate = self
            searchController?.searchBar.delegate = self
            searchController?.searchBar.autocapitalizationType = .none
            navigationItem.searchController = searchController
            navigationItem.hidesSearchBarWhenScrolling = true
        }

        // Cell
        collectionView.register(UINib(nibName: "NCListCell", bundle: nil), forCellWithReuseIdentifier: "listCell")
        collectionView.register(UINib(nibName: "NCGridCell", bundle: nil), forCellWithReuseIdentifier: "gridCell")
        collectionView.register(UINib(nibName: "NCPhotoCell", bundle: nil), forCellWithReuseIdentifier: "photoCell")
        collectionView.register(UINib(nibName: "NCTransferCell", bundle: nil), forCellWithReuseIdentifier: "transferCell")

        // Header
        collectionView.register(UINib(nibName: "NCSectionFirstHeader", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "sectionFirstHeader")
        collectionView.register(UINib(nibName: "NCSectionFirstHeader", bundle: nil), forSupplementaryViewOfKind: mediaSectionHeader, withReuseIdentifier: "sectionFirstHeader")
        collectionView.register(UINib(nibName: "NCSectionHeader", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "sectionHeader")
        collectionView.register(UINib(nibName: "NCSectionHeader", bundle: nil), forSupplementaryViewOfKind: mediaSectionHeader, withReuseIdentifier: "sectionHeader")
        collectionView.register(UINib(nibName: "NCSectionFirstHeaderEmptyData", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "sectionFirstHeaderEmptyData")
        collectionView.register(UINib(nibName: "NCSectionFirstHeaderEmptyData", bundle: nil), forSupplementaryViewOfKind: mediaSectionHeader, withReuseIdentifier: "sectionFirstHeaderEmptyData")

        // Footer
        collectionView.register(UINib(nibName: "NCSectionFooter", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter, withReuseIdentifier: "sectionFooter")
        collectionView.register(UINib(nibName: "NCSectionFooter", bundle: nil), forSupplementaryViewOfKind: mediaSectionFooter, withReuseIdentifier: "sectionFooter")

        collectionView.refreshControl = refreshControl
        refreshControl.action(for: .valueChanged) { _ in
            Task { @MainActor in
                // Perform async server forced
                await self.getServerData(forced: true)

                // Stop the refresh control after data is loaded
                self.refreshControl.endRefreshing()

                // Wait 1.5 seconds before resetting the button alpha
                try? await Task.sleep(for: .seconds(1.5))
                self.mainNavigationController?.menuPlus?.resetPlusButtonAlpha()
            }
        }

        let longPressedGesture = UILongPressGestureRecognizer(target: self, action: #selector(longPressCollecationView(_:)))
        longPressedGesture.minimumPressDuration = 0.5
        longPressedGesture.delegate = self
        longPressedGesture.delaysTouchesBegan = true
        collectionView.addGestureRecognizer(longPressedGesture)

        collectionView.prefetchDataSource = self
        collectionView.dragInteractionEnabled = true
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self

        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinchGesture(_:)))
        collectionView.addGestureRecognizer(pinchGesture)

        let dropInteraction = UIDropInteraction(delegate: self)
        self.navigationController?.navigationItem.leftBarButtonItems?.first?.customView?.addInteraction(dropInteraction)

        if(!UserDefaults.standard.bool(forKey: "isInitialPrivacySettingsShowed") || isApplicationUpdated()){
            redirectToPrivacyViewController()
            
            //set current app version
            let appVersion = Bundle.main.infoDictionary?["CFBundleInfoDictionaryVersion"] as? String
            UserDefaults.standard.set(appVersion, forKey: "CurrentAppVersion")
        }
        
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (view: NCCollectionViewCommon, _) in
            guard let self else { return }

            self.sectionFirstHeader?.setRichWorkspaceColor(style: view.traitCollection.userInterfaceStyle)
        }

        NotificationCenter.default.addObserver(forName: NSNotification.Name(rawValue: self.global.notificationCenterChangeTheming), object: nil, queue: .main) { _ in
            let serverUrl = self.serverUrl
            Task {
                await NCNetworking.shared.transferDispatcher.notifyAllDelegates { delegate in
                    delegate.transferReloadData(serverUrl: serverUrl)
                }
            }
        }

        // A reload recreates the cells and would close a menu the user has open:
        // hold reloads back while any menu is open.
        for name in [NCMenuPresentationMonitor.menuWillShowNotification, NCMenuPresentationMonitor.menuDidHideNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.syncReloadDataWithOpenMenus()
                }
            }
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(updateIcons), name: NSNotification.Name(rawValue: global.notificationCenterUpdateIcons), object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(updateIcons), name: NSNotification.Name(rawValue: global.notificationCenterUpdateIcons), object: nil)

        DispatchQueue.main.async {
            self.collectionView?.collectionViewLayout.invalidateLayout()
        }
        
        Task {
            for await event in await searchOperationHandle.events() {
                switch event {
                case .didSetTask(let task):
                    searchTask = task
                    if dataSource.isEmpty() {
                        collectionView.reloadData()
                    }
                case .didSetRequest(let request):
                    print("Request available:", request)
                case .didCancel:
                    print("Operation cancelled")
                case .didClear:
                    print("Handle cleared")
                }
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

//        AnalyticsHelper.shared.displayInAppNotification()

        if titlePreviusFolder != nil {
            navigationController?.navigationBar.topItem?.title = titlePreviusFolder
        }
        navigationItem.title = titleCurrentFolder
        updateReadOnlyIndicator(announce: false)

        if tabBarSelect == nil {
            tabBarSelect = NCCollectionViewCommonSelectTabBar(controller: self.controller, viewController: self, delegate: self)
        }

        isEditMode = false

        Task {
            await NCNetworking.shared.transferDispatcher.addDelegate(self)

//            await (self.navigationController as? NCMainNavigationController)?.setNavigationLeftItems()
            await (self.navigationController as? NCMainNavigationController)?.setNavigationRightItems()
        }

        layoutForView = database.getLayoutForView(account: session.account, key: layoutKey, serverUrl: serverUrl)
        if isLayoutList {
            collectionView?.collectionViewLayout = listLayout
            self.layoutType = global.layoutList
        } else if isLayoutGrid {
            collectionView?.collectionViewLayout = gridLayout
            self.layoutType = global.layoutGrid
        } else if layoutForView?.layout == global.layoutPhotoRatio {
            collectionView?.collectionViewLayout = mediaLayout
            self.layoutType = global.layoutPhotoRatio
        } else if layoutForView?.layout == global.layoutPhotoSquare {
            collectionView?.collectionViewLayout = mediaLayout
            self.layoutType = global.layoutPhotoSquare
        }

        collectionView.reloadData()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        MoEngageAnalytics.shared.displayInAppNotificationSafely(reason: "viewDidAppear")
        NotificationCenter.default.addObserver(self, selector: #selector(applicationWillResignActive(_:)), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeRichWorkspaceWebView), name: NSNotification.Name(rawValue: global.notificationCenterCloseRichWorkspaceWebView), object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let layoutSize = collectionView.bounds.size
        guard layoutSize != collectionViewLayoutSize else { return }

        collectionViewLayoutSize = layoutSize
        if let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            let context = UICollectionViewFlowLayoutInvalidationContext()
            context.invalidateFlowLayoutDelegateMetrics = true
            context.invalidateFlowLayoutAttributes = true
            flowLayout.invalidateLayout(with: context)
        } else {
            collectionView.collectionViewLayout.invalidateLayout()
        }
        sectionFirstHeader?.viewRichWorkspaceHeightConstraint.constant = getHeaderHeight(section: 0).heightHeaderRichWorkspace
        sectionFirstHeader?.setNeedsLayout()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        dismissTip()

        // Cancel Queue & Retrieves Properties
        self.networking.downloadThumbnailQueue.cancelAll()
        Task {
            await searchOperationHandle.cancel()
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        Task {
            await NCNetworking.shared.transferDispatcher.removeDelegate(self)
        }

        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterCloseRichWorkspaceWebView), object: nil)

        removeImageCache(metadatas: self.dataSource.getMetadatas())
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        coordinator.animate(alongsideTransition: { _ in
            self.collectionView?.collectionViewLayout.invalidateLayout()
        })

        self.dismissTip()
    }

    override var canBecomeFirstResponder: Bool {
        return true
    }

    func presentationControllerDidDismiss( _ presentationController: UIPresentationController) {
        let viewController = presentationController.presentedViewController

        if viewController is NCViewerRichWorkspaceWebView {
            closeRichWorkspaceWebView()
        }
    }
    
    @objc func updateIcons() {
        Task {
            await self.reloadDataSource()
        }
    }

    func isApplicationUpdated() -> Bool {
        let appVersion = Bundle.main.infoDictionary?["CFBundleInfoDictionaryVersion"] as? String ?? ""
        let currentVersion = UserDefaults.standard.string(forKey: "CurrentAppVersion")
        return currentVersion != appVersion
    }

    func redirectToPrivacyViewController() {
        let storyBoard: UIStoryboard = UIStoryboard(name: "NCSettings", bundle: nil)
        let newViewController = storyBoard.instantiateViewController(withIdentifier: "privacySettingsNavigation") as? UINavigationController
        newViewController?.modalPresentationStyle = .fullScreen
        self.present(newViewController!, animated: true, completion: nil)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        coordinator.animate(alongsideTransition: { _ in
            let animator = UIViewPropertyAnimator(duration: 0.3, curve: .easeInOut) {
                self.collectionView?.collectionViewLayout.invalidateLayout()
            }
            animator.startAnimation()
        })

        self.dismissTip()
    }

    override var canBecomeFirstResponder: Bool {
        return true
    }
    
    @objc func updateIcons() {
//        collectionView.reloadData()
        Task {
            await self.reloadDataSource()
        }
    }

    func isApplicationUpdated() -> Bool {
        let appVersion = Bundle.main.infoDictionary?["CFBundleInfoDictionaryVersion"] as? String ?? ""
        let currentVersion = UserDefaults.standard.string(forKey: "CurrentAppVersion")
        return currentVersion != appVersion
    }
    
    func redirectToPrivacyViewController() {
        let storyBoard: UIStoryboard = UIStoryboard(name: "NCSettings", bundle: nil)
        let newViewController = storyBoard.instantiateViewController(withIdentifier: "privacySettingsNavigation") as? UINavigationController
        newViewController?.modalPresentationStyle = .fullScreen
        self.present(newViewController!, animated: true, completion: nil)
    }

    // MARK: - NotificationCenter

    @objc func applicationWillResignActive(_ notification: NSNotification) {
        self.mainNavigationController?.menuPlus?.resetPlusButtonAlpha()
    }


    @objc func closeRichWorkspaceWebView() {
        Task {
            await self.reloadDataSource()
        }
    }

    // MARK: - Layout

    func changeLayout(layoutForView: NCDBLayoutForView) {
        let homeServer = utilityFileSystem.getHomeServer(urlBase: session.urlBase, userId: session.userId)
        let numFoldersLayoutsForView = self.database.getLayoutsForView(keyStore: layoutForView.keyStore)?.count ?? 1

        if serverUrl == homeServer || numFoldersLayoutsForView == 1 {
            Task {
                await setLayout(layoutForView: layoutForView)
                await self.reloadDataSource()
            }
        } else {
            let alertController = UIAlertController(title: NSLocalizedString("_propagate_layout_", comment: ""), message: nil, preferredStyle: .alert)

            alertController.addAction(UIAlertAction(title: NSLocalizedString("_yes_", comment: ""), style: .default, handler: { _ in
                Task {
                    await self.setLayout(layoutForView: layoutForView, withSubFolders: true)
                    await self.reloadDataSource()
                }
            }))
            alertController.addAction(UIAlertAction(title: NSLocalizedString("_no_", comment: ""), style: .default, handler: { _ in
                Task {
                    await self.setLayout(layoutForView: layoutForView)
                    await self.reloadDataSource()
                }
            }))

            self.present(alertController, animated: true)
        }
    }

    internal func setLayout(layoutForView: NCDBLayoutForView, withSubFolders: Bool = false) async {
        self.layoutForView = self.database.setLayoutForView(layoutForView: layoutForView, withSubFolders: withSubFolders)
        layoutForView.layout = layoutForView.layout
        self.layoutType = layoutForView.layout

        collectionView.reloadData()

        switch layoutForView.layout {
        case global.layoutList:
            self.collectionView.setCollectionViewLayout(self.listLayout, animated: true)
        case global.layoutGrid:
            self.collectionView.setCollectionViewLayout(self.gridLayout, animated: true)
        case global.layoutPhotoSquare, global.layoutPhotoRatio:
            self.collectionView.setCollectionViewLayout(self.mediaLayout, animated: true)
        default:
            break
        }

        collectionView.collectionViewLayout.invalidateLayout()
    }

    func getNavigationTitle() -> String {
        let tblAccount = self.database.getTableAccount(predicate: NSPredicate(format: "account == %@", session.account))
        if let tblAccount,
           !tblAccount.alias.isEmpty {
            return tblAccount.alias
        }
        return NCBrandOptions.shared.brand
    }

    @MainActor
    func startGUIGetServerData() {
        self.dataSource.setGetServerData(false)

        // Don't show spinner on iPad root folder
        if UIDevice.current.userInterfaceIdiom == .pad,
           (self.serverUrl == self.utilityFileSystem.getHomeServer(session: self.session)) || self.serverUrl.isEmpty {
            return
        }

        serverDataActivityIndicator.startAnimating()
        if navigationController?.topViewController === self {
            (navigationController as? NCMainNavigationController)?.configureSidebarButton()
        }
    }

    @MainActor
    func stopGUIGetServerData() {
        self.dataSource.setGetServerData(true)
        serverDataActivityIndicator.stopAnimating()
        if navigationController?.topViewController === self {
            (navigationController as? NCMainNavigationController)?.configureSidebarButton()
        }
        self.navigationItem.title = self.titleCurrentFolder
    }

    // MARK: - READ-ONLY

    /// Tells the user that the folder is read-only without touching the cells:
    /// a navigation bar subtitle on iOS 26 and later, a one-time banner on earlier versions.
    func updateReadOnlyIndicator(announce: Bool) {
        if #available(iOS 26.0, *) {
            navigationItem.subtitle = endToEndKeySetAccess.navigationSubtitle
        } else if announce,
                  endToEndKeySetAccess.isReadOnly,
                  viewIfLoaded?.window != nil {
            Task {
                await showInfoBanner(windowScene: windowScene, text: "_e2ee_read_only_")
            }
        }
    }

    // MARK: - SEARCH

    func searchController(enabled: Bool) {
        guard enableSearchBar else {
            return
        }
        searchController?.searchBar.isUserInteractionEnabled = enabled

        if enabled {
            searchController?.searchBar.alpha = 1
        } else {
            searchController?.searchBar.alpha = 0.3
        }
    }

    func updateSearchResults(for searchController: UISearchController) {
        let text = searchController.searchBar.text
        guard searchResultText != text else { return }

        searchResultText = text
        if isSearchingMode, completedSearchText != nil, dataSource.isEmpty() {
            collectionView.reloadData()
        }
    }

    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        // TIP
        dismissTip()

        // (+)
        self.mainNavigationController?.menuPlus?.hiddenPlusButton(true)

        if !isSearchingMode {
            self.isSearchingMode = true
            self.activeSearchID = nil
            self.completedSearchText = nil
            setSearchBarLoading(false)
            self.dataSource.removeAll()
            self.collectionView.reloadData()
        }

        // (+)
        self.mainNavigationController?.menuPlus?.updatePlusButtonVisibility()
    }

    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
        if isSearchingMode,
           searchResultText?.count ?? 0 >= 2 {
            Task {
                await self.search()
            }
        }
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        // (+)
        self.mainNavigationController?.menuPlus?.hiddenPlusButton(false)

        self.isSearchingMode = false
        self.networkSearchInProgress = false
        self.searchResultText = nil
        self.searchResultStore = nil

        Task {
            await searchOperationHandle.cancel()
            await reloadDataSource()

            // Restore Layout
            if let layoutForViewLayoutStore {
                let layoutForView = database.getLayoutForView(account: session.account, key: layoutKey, serverUrl: serverUrl)
                layoutForView.layout = layoutForViewLayoutStore
                await setLayout(layoutForView: layoutForView)
            }
            layoutForViewLayoutStore = nil

            // update Option menu
            await mainNavigationController?.updateMenuOption()
        }
    }

    @MainActor
    func setSearchBarLoading(_ loading: Bool) {
        guard let textField = searchController?.searchBar.searchTextField else {
            return
        }
        if loading {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            textField.rightView = spinner
            textField.rightViewMode = .always
        } else {
            textField.rightView = nil
        }
    }

    func didPresentSearchController(_ searchController: UISearchController) {
        updateSearchNavigationLayout()
    }

    func didDismissSearchController(_ searchController: UISearchController) {
        updateSearchNavigationLayout()
    }

    private func updateSearchNavigationLayout() {
        if #available(iOS 26.0, *) { return }
        guard let navigationController = mainNavigationController,
              navigationController.topViewController === self else { return }
        navigationController.configureSidebarButton()
        navigationController.navigationBar.invalidateIntrinsicContentSize()
        navigationController.navigationBar.setNeedsLayout()
        navigationController.view.setNeedsLayout()
        navigationController.view.layoutIfNeeded()
    }

    func willDismissSearchController(_ searchController: UISearchController) {
        self.isSearchingMode = false
        self.activeSearchID = nil
        self.completedSearchText = nil
        self.searchResultText = nil
        self.searchResultStore = nil
        setSearchBarLoading(false)
        self.mainNavigationController?.menuPlus?.updatePlusButtonVisibility()
        Task {
            await searchOperationHandle.cancel()
            await reloadDataSource()
            if let layoutForViewLayoutStore {
                let layoutForView = database.getLayoutForView(account: session.account, key: layoutKey, serverUrl: serverUrl)
                layoutForView.layout = layoutForViewLayoutStore
                await setLayout(layoutForView: layoutForView)
            }
            layoutForViewLayoutStore = nil
            await mainNavigationController?.updateMenuOption()
        }
    }

    func tapMoreListItem(with ocId: String, ocIdTransfer: String, image: UIImage?, sender: Any) {
        tapMoreGridItem(with: ocId, ocIdTransfer: ocIdTransfer, image: image, sender: sender)
    }

    }

    func tapMorePhotoItem(with ocId: String, ocIdTransfer: String, image: UIImage?, sender: Any) {
        tapMoreGridItem(with: ocId, ocIdTransfer: ocIdTransfer, image: image, sender: sender)
    }

    func tapShareListItem(with ocId: String, ocIdTransfer: String, sender: Any) {
        guard let metadata = self.database.getMetadataFromOcId(ocId) else { return }
        TealiumHelper.shared.trackEvent(title: "magentacloud-app.filebrowser.sharing", data: ["": ""])
        appDelegate.adjust.trackEvent(TriggerEvent(Sharing.rawValue))
        NCCreate().createShare(viewController: self, metadata: metadata, page: .sharing)
    }

    func tapMoreGridItem(with ocId: String, ocIdTransfer: String, image: UIImage?, sender: Any) {
        guard let metadata = self.database.getMetadataFromOcId(ocId) else { return }
        toggleMenu(metadata: metadata, image: image, sender: sender)
    }

    func longPressListItem(with ocId: String, ocIdTransfer: String, gestureRecognizer: UILongPressGestureRecognizer) { }

    func longPressGridItem(with ocId: String, ocIdTransfer: String, gestureRecognizer: UILongPressGestureRecognizer) { }

    func longPressMoreListItem(with ocId: String, ocIdTransfer: String, gestureRecognizer: UILongPressGestureRecognizer) { }

    func longPressPhotoItem(with ocId: String, ocIdTransfer: String, gestureRecognizer: UILongPressGestureRecognizer) { }

    func longPressMoreGridItem(with ocId: String, ocIdTransfer: String, gestureRecognizer: UILongPressGestureRecognizer) { }

    @objc func longPressCollecationView(_ gestureRecognizer: UILongPressGestureRecognizer) {
        openMenuItems(with: nil, gestureRecognizer: gestureRecognizer)
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        return UIContextMenuConfiguration(identifier: nil, previewProvider: {
            return nil
        }, actionProvider: { _ in
            return nil
        })
    }

    func openMenuItems(with objectId: String?, gestureRecognizer: UILongPressGestureRecognizer) {
        if gestureRecognizer.state != .began { return }

        var listMenuItems: [UIMenuItem] = []
        let touchPoint = gestureRecognizer.location(in: collectionView)

        becomeFirstResponder()

        if !serverUrl.isEmpty {
            listMenuItems.append(UIMenuItem(title: NSLocalizedString("_paste_file_", comment: ""), action: #selector(pasteFilesMenu(_:))))
        }

        if !listMenuItems.isEmpty {
            UIMenuController.shared.menuItems = listMenuItems
            UIMenuController.shared.showMenu(from: collectionView, rect: CGRect(x: touchPoint.x, y: touchPoint.y, width: 0, height: 0))
        }
    }

    // MARK: - Menu Item

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if #selector(pasteFilesMenu(_:)) == action {
            if !UIPasteboard.general.items.isEmpty, !(metadataFolder?.e2eEncrypted ?? false) {
                return true
            }
        } else if #selector(copyMenuFile(_:)) == action {
            return true
        } else if #selector(moveMenuFile(_:)) == action {
            return true
        }

        return false
    }

    @objc func pasteFilesMenu(_ sender: Any?) {
        Task {@MainActor in
            guard let tblAccount = await NCManageDatabase.shared.getTableAccountAsync(account: session.account) else {
                return
            }
            let bannerResults = showHudBanner(
                windowScene: windowScene,
                title: "_upload_in_progress_")
            
            for (index, items) in UIPasteboard.general.items.enumerated() {
                for item in items {
                    let capabilities = await NKCapabilities.shared.getCapabilities(for: session.account)
                    let results = NKFilePropertyResolver().resolve(inUTI: item.key, capabilities: capabilities)
                    guard let data = UIPasteboard.general.data(forPasteboardType: item.key,
                                                               inItemSet: IndexSet([index]))?.first
                    else {
                        continue
                    }
                    let fileName = results.name + "_" + NCPreferences().incrementalNumber + "." + results.ext
                    let serverUrlFileName = utilityFileSystem.createServerUrl(serverUrl: serverUrl, fileName: fileName)
                    let ocIdUpload = UUID().uuidString
                    let fileNameLocalPath = utilityFileSystem.getDirectoryProviderStorageOcId(
                        ocIdUpload,
                        fileName: fileName,
                        userId: tblAccount.userId,
                        urlBase: tblAccount.urlBase
                    )
                    do {
                        try data.write(to: URL(fileURLWithPath: fileNameLocalPath))
                    } catch {
                        continue
                    }

                    let resultsUpload = await NCNetworking.shared.uploadFile(account: session.account,
                                                                             fileNameLocalPath: fileNameLocalPath,
                                                                             serverUrlFileName: serverUrlFileName) { _ in
                    } progressHandler: { _, _, fractionCompleted in
                        Task {@MainActor in
                            bannerResults.banner?.update(
                                payload: LucidBannerPayload.Update(progress: fractionCompleted),
                                for: bannerResults.token
                            )
                        }
                    }

                    if resultsUpload.error == .success,
                       let etag = resultsUpload.etag,
                       let ocId = resultsUpload.ocId {
                        let toPath = self.utilityFileSystem.getDirectoryProviderStorageOcId(
                            ocId,
                            fileName: fileName,
                            userId: tblAccount.userId,
                            urlBase: tblAccount.urlBase)
                        self.utilityFileSystem.moveFile(atPath: fileNameLocalPath, toPath: toPath)
                        NCManageDatabase.shared.addLocalFile(
                            account: session.account,
                            etag: etag,
                            ocId: ocId,
                            fileName: fileName)
                        Task {
                            await NCNetworking.shared.transferDispatcher.notifyAllDelegates { delegate in
                                delegate.transferReloadDataSource(serverUrl: self.serverUrl, requestData: true, status: nil)
                            }
                        }
                    } else {
                        Task {
                            await showErrorBanner(windowScene: windowScene,
                                                  text: resultsUpload.error.errorDescription,
                                                  errorCode: resultsUpload.error.errorCode)
                        }
                    }
                }
            }
            if let banner = bannerResults.banner {
                banner.dismiss()
            }
        }
    }

    // MARK: - DataSource

    @MainActor
    func reloadDataSource() async {
        if isSearchingMode {
            // Search results are not searched again: show their local changes (favorite, rename,
            // pending delete) from the database and sort them with the current options.
            let searchDataSource = dataSource
            let ocIds = searchDataSource.getMetadatas().map(\.ocId)
            let current = await database.getMetadatasAsync(predicate: NSPredicate(format: "ocId IN %@", ocIds)) ?? []
            // A search that ended meanwhile has its own, newer results.
            if isSearchingMode, dataSource === searchDataSource {
                dataSource.update(with: current)
                dataSource.sortAgain(layoutForView: layoutForView, account: session.account)
            }
        } else {
            Task.detached {
                if await self.isRecommendationActived() {
                    await self.networking.createRecommendations(session: self.session, serverUrl: self.serverUrl, collectionView: self.collectionView)
                }
            }
        }

        await NCNetworking.shared.transferDispatcher.notifyAllDelegates { delegate in
            delegate.transferReloadData(serverUrl: self.serverUrl)
        }

        await mainNavigationController?.updateRightMenu()
    }

    func getServerData(forced: Bool = false) async { }

    /// Pauses `debouncerReloadData` while a menu is open and resumes it when all menus are closed.
    @MainActor
    func syncReloadDataWithOpenMenus() async {
        while true {
            let isMenuVisible = NCMenuPresentationMonitor.shared.isMenuVisible
            if isMenuVisible {
                await debouncerReloadData.pause()
            } else {
                await debouncerReloadData.resume()
            }
            if NCMenuPresentationMonitor.shared.isMenuVisible == isMenuVisible {
                return
            }
        }
    }

    // MARK: - Push metadata

    @MainActor
    func pushMetadata(_ metadata: tableMetadata) async {
        guard !isNavigatingMetadata,
              let navigationController = self.navigationController,
              let navigationCollectionViewCommon = self.controller?.navigationCollectionViewCommon else {
            return
        }
        guard !session.account.isEmpty,
              let literalSearch = literalSearch,
              !literalSearch.isEmpty else {
            return
        }
        let capabilities = NCNetworking.shared.capabilities[session.account] ?? NKCapabilities.Capabilities()

        self.networkSearchInProgress = true
        self.dataSource.removeAll()
        Task {
            await self.reloadDataSource()
        }

        if capabilities.serverVersionMajor >= global.nextcloudVersion20 {
//            self.networking.unifiedSearchFiles(literal: literalSearch, account: session.account) { task in
//                self.searchDataSourceTask = task
//                Task {
//                    await self.reloadDataSource()
//                }
//            } providers: { account, searchProviders in
//                self.providers = searchProviders
//                self.searchResults = []
//                self.dataSource = NCCollectionViewDataSource(metadatas: [],
//                                                             layoutForView: self.layoutForView,
//                                                             providers: self.providers,
//                                                             searchResults: self.searchResults,
//                                                             account: account)
//            } update: { _, _, searchResult, metadatas in
//                guard let metadatas, !metadatas.isEmpty, self.isSearchingMode, let searchResult else { return }
//                self.networking.unifiedSearchQueue.addOperation(NCCollectionViewUnifiedSearch(collectionViewCommon: self, metadatas: metadatas, searchResult: searchResult))
//            } completion: { _, _ in
//                Task {
//                    await self.reloadDataSource()
//                }
//                self.networkSearchInProgress = false
//            }
        } else {
            self.networking.searchFiles(literal: literalSearch, account: session.account) { task in
                self.searchTask = task
                Task {
                    await self.reloadDataSource()
                }
            } completion: { metadatasSearch, error in
                Task {
                    guard let metadatasSearch,
                          error == .success,
                          self.isSearchingMode
                    else {
                        self.networkSearchInProgress = false
                        await self.reloadDataSource()
                        return
                    }
                    let ocId = metadatasSearch.map { $0.ocId }
                    let metadatas = await self.database.getMetadatasAsync(predicate: NSPredicate(format: "ocId IN %@", ocId),
                                                                          withLayout: self.layoutForView,
                                                                          withAccount: self.session.account)

                    self.dataSource = NCCollectionViewDataSource(metadatas: metadatas,
                                                                 layoutForView: self.layoutForView,
                                                                 providers: self.providers,
                                                                 searchResults: self.searchResults,
                                                                 account: self.session.account)
                    self.networkSearchInProgress = false
                    await self.reloadDataSource()
                }
            }
        }
    }

    func unifiedSearchMore(metadataForSection: NCMetadataForSection?) {
        guard let metadataForSection = metadataForSection, let lastSearchResult = metadataForSection.lastSearchResult, let cursor = lastSearchResult.cursor, let term = literalSearch else { return }

        metadataForSection.unifiedSearchInProgress = true
        Task {
            await NCNetworking.shared.transferDispatcher.notifyAllDelegates { delegate in
                delegate.transferReloadData(serverUrl: nil)
            }
        }

//        self.networking.unifiedSearchFilesProvider(id: lastSearchResult.id, term: term, limit: 5, cursor: cursor, account: session.account) { task in
//            self.searchDataSourceTask = task
//            Task {
//                await self.reloadDataSource()
//            }
//        } completion: { _, searchResult, metadatas, error in
//            if error != .success {
//                Task {
//                    await showErrorBanner(windowScene: self.windowScene,
//                                          text: error.errorDescription,
//                                          errorCode: error.errorCode)
//                }
//            }
//
//            metadataForSection.unifiedSearchInProgress = false
//            guard let searchResult = searchResult, let metadatas = metadatas else { return }
//            self.dataSource.appendMetadatasToSection(metadatas, metadataForSection: metadataForSection, lastSearchResult: searchResult)
//
//            Task {
//                await NCNetworking.shared.transferDispatcher.notifyAllDelegates { delegate in
//                    delegate.transferReloadData(serverUrl: nil)
//                }
//            }
//        }
    }
*/
    // MARK: - Push metadata

    func pushMetadata(_ metadata: tableMetadata) {
        guard let navigationCollectionViewCommon = self.controller?.navigationCollectionViewCommon else {
            return
        }
        let serverUrlPush = utilityFileSystem.createServerUrl(serverUrl: metadata.serverUrl, fileName: metadata.fileName)

        // Set Last Opening Date
        Task {
            await database.setDirectoryLastOpeningDateAsync(ocId: metadata.ocId)
        }

        if let viewController = navigationCollectionViewCommon.first(where: { $0.navigationController == self.navigationController && $0.serverUrl == serverUrlPush})?.viewController, viewController.isViewLoaded {
            navigationController?.pushViewController(viewController, animated: true)
        } else {
            if let viewController: NCFiles = UIStoryboard(name: "NCFiles", bundle: nil).instantiateInitialViewController() as? NCFiles {
                viewController.serverUrl = serverUrlPush
                viewController.titlePreviusFolder = navigationItem.title
                viewController.titleCurrentFolder = metadata.fileNameView

        if let existingEntry = navigationCollectionViewCommon.first(where: {
            $0.navigationController === navigationController && $0.serverUrl == serverUrlPush
        }) {
            let viewController = existingEntry.viewController
            viewController.metadataFolder = metadata.detachedCopy()
            viewController.endToEndKeySetAccess = endToEndKeySetAccess

                navigationController?.pushViewController(viewController, animated: true)
            }
            if navigationController.viewControllers.contains(where: { $0 === viewController }) {
                navigationController.popToViewController(viewController, animated: true)
                return
            }
            navigationController.pushViewController(viewController, animated: true)
            return
        }


        guard let viewController = UIStoryboard(name: "NCFiles", bundle: nil).instantiateInitialViewController() as? NCFiles else {
            return
        }

        viewController.serverUrl = serverUrlPush
        viewController.metadataFolder = metadata.detachedCopy()
        viewController.titlePreviusFolder = navigationItem.title
        viewController.titleCurrentFolder = metadata.fileNameView
        viewController.endToEndKeySetAccess = endToEndKeySetAccess

        navigationCollectionViewCommon.append(
            NavigationCollectionViewCommon(
                serverUrl: serverUrlPush,
                navigationController: navigationController,
                viewController: viewController
            )
        )

        navigationController.pushViewController(viewController, animated: true)
    }

    // MARK: - Header size

    func getHeaderHeight(section: Int) -> (heightHeaderRichWorkspace: CGFloat,
                                           heightHeaderRecommendations: CGFloat,
                                           heightHeaderSection: CGFloat) {
        var heightHeaderRichWorkspace: CGFloat = 0
        var heightHeaderRecommendations: CGFloat = 0
        var heightHeaderSection: CGFloat = 0

        if showDescription,
           !isSearchingMode,
           let richWorkspaceText = self.richWorkspaceText,
           !richWorkspaceText.trimmingCharacters(in: .whitespaces).isEmpty {
            heightHeaderRichWorkspace = collectionView.bounds.height / 6
        }

        if isRecommendationActived,
           !isSearchingMode,
           NCPreferences().showRecommendedFiles,
           !self.database.getRecommendedFiles(account: self.session.account).isEmpty {
            heightHeaderRecommendations = self.heightHeaderRecommendations
            heightHeaderSection = self.heightHeaderSection
        }

        if isSearchingMode || layoutForView?.groupBy != "none" || self.dataSource.numberOfSections() > 1 {
            if section == 0 {
                return (heightHeaderRichWorkspace, heightHeaderRecommendations, self.heightHeaderSection)
            } else {
                return (0, 0, self.heightHeaderSection)
            }
        } else {
            return (heightHeaderRichWorkspace, heightHeaderRecommendations, heightHeaderSection)
        }
    }

    func sizeForHeaderInSection(section: Int) -> CGSize {
        var height: CGFloat = 0
        let isLandscape = view.bounds.width > view.bounds.height
        let isIphone = UIDevice.current.userInterfaceIdiom == .phone

        if self.dataSource.isEmpty() {
            height = utility.getHeightHeaderEmptyData(view: view, portraitOffset: emptyDataPortaitOffset, landscapeOffset: emptyDataLandscapeOffset)
        } else if isEditMode || (isLandscape && isIphone) {
            return CGSize.zero
        } else {
            let (heightHeaderRichWorkspace, heightHeaderRecommendations, heightHeaderSection) = getHeaderHeight(section: section)
            height = heightHeaderRichWorkspace + heightHeaderRecommendations + heightHeaderSection
        }

        return CGSize(width: collectionView.frame.width, height: height)
    }

    // MARK: - Footer size

    func sizeForFooterInSection(section: Int) -> CGSize {
        guard let controller else {
            return CGSize.zero
        }
        let sections = dataSource.numberOfSections()
        let bottomAreaInsets: CGFloat = controller.tabBar.safeAreaInsets.bottom == 0 ? 34 : 0
        let height = controller.tabBar.frame.height + bottomAreaInsets

        if isEditMode {
            return CGSize(width: collectionView.frame.width, height: 90 + height)
        }

        if isSearchingMode {
            return CGSize(width: collectionView.frame.width, height: 50)
        }

        if section == sections - 1 {
            return CGSize(width: collectionView.frame.width, height: height)
        } else {
            return CGSize(width: collectionView.frame.width, height: 0)
        }
    }

    func accountSettingsDidDismiss(tblAccount: tableAccount?, controller: NCMainTabBarController?) { }
}

extension NCCollectionViewCommon: NCSectionFirstHeaderDelegate {
    func tapRichWorkspace(_ sender: Any) {
        if let navigationController = UIStoryboard(name: "NCViewerRichWorkspace", bundle: nil).instantiateInitialViewController() as? UINavigationController {
            if let viewerRichWorkspace = navigationController.topViewController as? NCViewerRichWorkspace {
                viewerRichWorkspace.richWorkspaceText = richWorkspaceText ?? ""
                viewerRichWorkspace.serverUrl = serverUrl
                viewerRichWorkspace.delegate = self

                navigationController.modalPresentationStyle = .fullScreen
                self.present(navigationController, animated: true, completion: nil)
            }
        }
    }

    func tapRecommendations(with metadata: tableMetadata) {
        Task {
            await didSelectMetadata(metadata, withOcIds: false)
        }
    }
}

extension NCCollectionViewCommon: NCSectionFooterDelegate {
    func tapButtonSection(_ sender: Any, metadataForSection: NCMetadataForSection?) {
        Task {
            await unifiedSearchMore(metadataForSection: metadataForSection)
        }
    }
}

extension NCCollectionViewCommon: NCTransferDelegate {
    func transferProgressDidUpdate(progress: Float, totalBytes: Int64, totalBytesExpected: Int64, fileName: String, serverUrl: String) { }

    func transferReloadData(serverUrl: String?) {
        Task {
            await self.debouncerReloadData.call({
                self.collectionView.reloadData()
            }, immediate: true)
        }
    }

    func transferChange(status: String,
                        account: String,
                        fileName: String,
                        serverUrl: String,
                        selector: String?,
                        ocId: String,
                        destination: String?,
                        error: NKError) {
        Task {
            if error != .success,
               error.errorCode != global.errorResourceNotFound {
                await showErrorBanner(windowScene: windowScene, account: account, error: error, context: NCErrorContext(networkingStatus: networkingStatus, fileName: fileName))
            }
            guard session.account == account else {
                return
            }
            guard session.account == account else {
                return
            }

            if status == self.global.networkingStatusCreateFolder {
                if serverUrl == self.serverUrl,
                   selector != self.global.selectorUploadAutoUpload,
                   let metadata = await NCManageDatabase.shared.getMetadataAsync(predicate: NSPredicate(format: "account == %@ AND serverUrl == %@ AND fileName == %@", account, serverUrl, fileName)) {
                    self.pushMetadata(metadata)
                }
                return
            }

            if self.isSearchingMode {
                await self.debouncerNetworkSearch.call {
                    await self.search()
                }
                return
            }

            switch status {
            case self.global.networkingStatusCreateFolder:
                if error == .success,
                   serverUrl == self.serverUrl,
                   selector != self.global.selectorUploadAutoUpload,
                   let metadata = await NCManageDatabase.shared.getMetadataAsync(predicate: NSPredicate(format: "account == %@ AND serverUrl == %@ AND fileName == %@", account, serverUrl, fileName)) {
                    if metadata.e2eEncrypted {
                        await self.reloadDataSource()
                    } else {
                        await self.pushMetadata(metadata)
                    }
                }
            default:
                if self.serverUrl == serverUrl || destination == self.serverUrl || self.serverUrl.isEmpty {
                    await self.debouncerReloadDataSource.call {
                        await self.reloadDataSource()
                    }
                }
            }
        }
    }

    func transferReloadDataSource(serverUrl: String?, requestData: Bool, status: Int?) {
        Task {
            if self.isSearchingMode {
                if requestData {
                    await self.debouncerNetworkSearch.call {
                        await self.search()
                    }
                } else {
                    await self.debouncerReloadDataSource.call {
                        await self.reloadDataSource()
                    }
                }
                return
            }

            if requestData && (self.serverUrl == serverUrl || serverUrl == nil) {
                await self.debouncerGetServerData.call {
                    await self.getServerData()
                }
                return
            }

            if self.serverUrl == serverUrl || serverUrl == nil {
                await self.debouncerReloadDataSource.call {
                    await self.reloadDataSource()
                }
            }
        }
    }
}
