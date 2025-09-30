// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2020 Marino Faggiana
// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import SwiftUI
import Realm
import RealmSwift
import NextcloudKit
import EasyTipView
import LucidBanner
import MoEngageInApps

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
    // whether the displayed folder is E2EE; refreshed on each collection view data-source pass
    internal var isCurrentDirectoryE2EE = false
    // whether the displayed E2EE folder was decoded with active or archived keys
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
    internal var syncMetadataNetworkTask: URLSessionTask?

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

    // DECLARE
    //
    internal var layoutKey = ""
    internal var titleCurrentFolder = ""
    internal var titlePreviusFolder: String?
    internal var enableSearchBar: Bool = false
    internal var headerRichWorkspaceDisable: Bool = false

    internal var emptyImageName: String?
    internal var emptyImageColors: [UIColor]?
    internal var emptyTitle: String = ""

    internal var emptyDescription: String = ""
    internal var emptyDataPortaitOffset: CGFloat = 0
    internal var emptyDataLandscapeOffset: CGFloat = -20

    internal let columnsPinchTransition = NCColumnsPinchTransition()
    internal var maxColumns: Int {
        max(1, Int(collectionView.bounds.width / 55))
    }
    internal var numberOfColumns: Int = 0

    internal let heightHeaderRecommendations: CGFloat = 160
    internal let heightHeaderSection: CGFloat = 30
    var isTransitioning: Bool = false
    var selectableDataSource: [RealmSwiftObject] { dataSource.getMetadataSourceForAllSections() }
    var pushed: Bool = false
    var emptyDataSet: NCEmptyDataSet?

    internal var isLayoutPhoto: Bool {
        layoutForView?.layout == global.layoutPhotoRatio || layoutForView?.layout == global.layoutPhotoSquare
    }

    internal var isLayoutGrid: Bool {
        layoutForView?.layout == global.layoutGrid
    }

    internal var isLayoutList: Bool {
        layoutForView?.layout == global.layoutList
    }

    internal var showDescription: Bool {
        !headerRichWorkspaceDisable && NCPreferences().showDescription
    }

    internal var isRecommendationActived: Bool {
        let capabilities = NCNetworking.shared.capabilities[session.account] ?? NKCapabilities.Capabilities()
        return self.serverUrl == self.utilityFileSystem.getHomeServer(session: self.session) && capabilities.recommendations
    }

    internal var infoLabelsSeparator: String {
        layoutForView?.layout == global.layoutList ? " - " : ""
    }

    @MainActor
    internal var session: NCSession.Session {
        NCSession.shared.getSession(controller: tabBarController)
    }

    @MainActor
    internal var controller: NCMainTabBarController? {
        self.tabBarController as? NCMainTabBarController
    }

    @MainActor
    internal var mainNavigationController: NCMainNavigationController? {
        self.navigationController as? NCMainNavigationController
    }

    @MainActor
    internal var sceneIdentifier: String {
        (self.tabBarController as? NCMainTabBarController)?.sceneIdentifier ?? ""
    }

    @MainActor
    internal var windowScene: UIWindowScene? {
       SceneManager.shared.getWindowScene(controller: self.tabBarController as? NCMainTabBarController)
    }

    var defaultPredicate: NSPredicate {
        let predicate = NSPredicate(format: "account == %@ AND serverUrl == %@ AND NOT (status IN %@) AND NOT (livePhotoFile != '' AND classFile == %@)", session.account, self.serverUrl, NCGlobal.shared.metadataStatusHideInView, NKCommon.TypeClassFile.video.rawValue)
        return predicate
    }

    var personalFilesOnlyPredicate: NSPredicate {
        let predicate = NSPredicate(format: "account == %@ AND serverUrl == %@ AND (ownerId == %@ || ownerId == '') AND mountType == '' AND NOT (status IN %@) AND NOT (livePhotoFile != '' AND classFile == %@)", session.account, self.serverUrl, session.userId, global.metadataStatusHideInView, NKCommon.TypeClassFile.video.rawValue)
        return predicate
    }
    
    var isNumberOfItemsInAllSectionsNull: Bool {
        var totalItems = 0
        for section in 0..<self.collectionView.numberOfSections {
            totalItems += self.collectionView.numberOfItems(inSection: section)
        }
        return totalItems == 0
    }

    internal var numberOfItemsInAllSections: Int {
        var totalItems = 0
        for section in 0..<self.collectionView.numberOfSections {
            totalItems += self.collectionView.numberOfItems(inSection: section)
        }
        return totalItems
    }

    internal var isPinchGestureActive: Bool {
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

    // MARK: - View Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tabBarSelect = NCCollectionViewCommonSelectTabBar(controller: self.controller, delegate: self)
        self.navigationController?.presentationController?.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.accessibilityIdentifier = "NCCollectionViewCommon"

        view.backgroundColor = .systemBackground
        collectionView.backgroundColor = .systemBackground
        refreshControl.tintColor = .clear
        definesPresentationContext = true

        if enableSearchBar {
            searchController = UISearchController(searchResultsController: nil)
            searchController?.searchResultsUpdater = self
            searchController?.obscuresBackgroundDuringPresentation = false
            searchController?.delegate = self

            let searchBar = searchController?.searchBar
            searchBar?.delegate = self
            searchBar?.autocapitalizationType = .none

            navigationItem.searchController = searchController
            navigationItem.hidesSearchBarWhenScrolling = false
            navigationItem.preferredSearchBarPlacement = .inline
            navigationItem.backBarButtonItem = UIBarButtonItem(title: NSLocalizedString("_back_", comment: ""), style: .plain, target: nil, action: nil)
        }

        let interaction = UIEditMenuInteraction(delegate: self)
        collectionView.addInteraction(interaction)
        self.editMenuInteraction = interaction

        // Cell
        collectionView.register(UINib(nibName: "NCListCell", bundle: nil), forCellWithReuseIdentifier: "listCell")
        collectionView.register(UINib(nibName: "NCGridCell", bundle: nil), forCellWithReuseIdentifier: "gridCell")
        collectionView.register(UINib(nibName: "NCPhotoCell", bundle: nil), forCellWithReuseIdentifier: "photoCell")
        collectionView.register(UINib(nibName: "NCTransferCell", bundle: nil), forCellWithReuseIdentifier: "transferCell")

        // Header
        collectionView.register(UINib(nibName: "NCSectionHeaderMenu", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "sectionHeaderMenu")
//        collectionView.register(UINib(nibName: "NCSectionFirstHeader", bundle: nil), forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "sectionFirstHeader")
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
            self.dataSource.removeAll()
            self.getServerData()

            Task { @MainActor in
                // Perform async server forced
                await self.getServerData(forced: true)

                // Stop the refresh control after data is loaded
                self.refreshControl.endRefreshing()
            }
            
            //            if self.isRecommendationActived {
//                Task.detached {
//                    await NCNetworking.shared.createRecommendations(session: self.session)
//                }
//            }
        }
        
        // Empty
        emptyDataSet = NCEmptyDataSet(view: collectionView, offset: getHeaderHeight(), delegate: self)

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
            sectionFirstHeader?.setRichWorkspaceColor(style: view.traitCollection.userInterfaceStyle)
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

        NotificationCenter.default.addObserver(self, selector: #selector(changeTheming(_:)), name: NSNotification.Name(rawValue: global.notificationCenterChangeTheming), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadDataSource(_:)), name: NSNotification.Name(rawValue: global.notificationCenterReloadDataSource), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(getServerData(_:)), name: NSNotification.Name(rawValue: global.notificationCenterGetServerData), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadHeader(_:)), name: NSNotification.Name(rawValue: global.notificationCenterReloadHeader), object: nil)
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

        AnalyticsHelper.shared.displayInAppNotification()

        if titlePreviusFolder != nil {
            navigationController?.navigationBar.topItem?.title = titlePreviusFolder
        }
        navigationItem.title = titleCurrentFolder
        updateReadOnlyIndicator(announce: false)
        navigationController?.setNavigationBarAppearance()
        navigationController?.navigationBar.prefersLargeTitles = true
        navigationController?.setNavigationBarHidden(false, animated: true)

        appDelegate.activeViewController = self
        appDelegate.account = session.account
        appDelegate.urlBase = session.urlBase
        appDelegate.userId = session.userId
        appDelegate.user = session.user

        NCKeychain().setAccountName(account: session.account)
        if tabBarSelect == nil {
            tabBarSelect = NCCollectionViewCommonSelectTabBar(controller: self.controller, viewController: self, delegate: self)
        }

        isEditMode = false

        Task {
            await NCNetworking.shared.transferDispatcher.addDelegate(self)

            await (self.navigationController as? NCMainNavigationController)?.setNavigationLeftItems()
            await (self.navigationController as? NCMainNavigationController)?.setNavigationRightItems()
        }

        /// Magentacloud branding changes hide user account button on left navigation bar
        //        setNavigationLeftItems()
        setNavigationRightItems()

        layoutForView = database.getLayoutForView(account: session.account, key: layoutKey, serverUrl: serverUrl)
        gridLayout.column = CGFloat(layoutForView?.columnGrid ?? 3)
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

        // Re-evaluate in-app messages after viewDidAppear
        MoEngageAnalytics.shared.displayInAppNotificationSafely(reason: "viewDidAppear")

        Task {
            await NCNetworking.shared.transferDispatcher.addDelegate(self)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(applicationWillResignActive(_:)), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeRichWorkspaceWebView), name: NSNotification.Name(rawValue: global.notificationCenterCloseRichWorkspaceWebView), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(changeStatusFolderE2EE(_:)), name: NSNotification.Name(rawValue: global.notificationCenterChangeStatusFolderE2EE), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(changeLayout(_:)), name: NSNotification.Name(rawValue: global.notificationCenterChangeLayout), object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(deleteFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterDeleteFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(copyMoveFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterCopyMoveFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(renameFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterRenameFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(createFolder(_:)), name: NSNotification.Name(rawValue: global.notificationCenterCreateFolder), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(favoriteFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterFavoriteFile), object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(downloadStartFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterDownloadStartFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(downloadedFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterDownloadedFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(downloadCancelFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterDownloadCancelFile), object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(uploadStartFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterUploadStartFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(uploadedFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterUploadedFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(uploadedLivePhoto(_:)), name: NSNotification.Name(rawValue: global.notificationCenterUploadedLivePhoto), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(uploadCancelFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterUploadCancelFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateShare(_:)), name: NSNotification.Name(rawValue: global.notificationCenterUpdateShare), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(triggerProgressTask(_:)), name: NSNotification.Name(rawValue: global.notificationCenterProgressTask), object: nil)

        // FIXME: iPAD PDF landscape mode iOS 16
        DispatchQueue.main.async {
            self.collectionView?.collectionViewLayout.invalidateLayout()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let layoutSize = collectionView.bounds.size
        guard layoutSize != collectionViewLayoutSize else { return }

        collectionViewLayoutSize = layoutSize
        if let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            // A split-column resize must recalculate item widths as well as their positions.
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

        // Cancel Properties
        pushed = false
        toggleSelect(isOn: false)
        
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

        NCNetworking.shared.transferDelegate = nil

        NotificationCenter.default.removeObserver(self, name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterCloseRichWorkspaceWebView), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterChangeStatusFolderE2EE), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterChangeLayout), object: nil)

        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterDeleteFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterCopyMoveFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterCopyFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterMoveFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterRenameFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterCreateFolder), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterFavoriteFile), object: nil)

        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterDeleteFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterMoveFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterCopyFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterCreateFolder), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: NCGlobal.shared.notificationCenterFavoriteFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterDownloadStartFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterDownloadedFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterDownloadCancelFile), object: nil)

        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterUploadStartFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterUploadedFile), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterUploadedLivePhoto), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterUploadCancelFile), object: nil)

        NotificationCenter.default.removeObserver(self, name: NSNotification.Name(rawValue: global.notificationCenterUpdateShare), object: nil)

        dataSource.removeImageCache()
        removeImageCache(metadatas: self.dataSource.getMetadatas())
    }
    
    func isApplicationUpdated() -> Bool {
        let appVersion = Bundle.main.infoDictionary?["CFBundleInfoDictionaryVersion"] as? String ?? ""
        let currentVersion = UserDefaults.standard.string(forKey: "CurrentAppVersion")
        return currentVersion != appVersion
    }

    func redirectToPrivacyViewController() {
        let storyBoard: UIStoryboard = UIStoryboard(name: "NCSettings", bundle: nil)
        let newViewController = storyBoard.instantiateViewController(withIdentifier: "privacySettingsNavigation") as! UINavigationController
        newViewController.modalPresentationStyle = .fullScreen
        self.present(newViewController, animated: true, completion: nil)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        coordinator.animate(alongsideTransition: { _ in
            self.collectionView?.collectionViewLayout.invalidateLayout()
        }, completion: { _ in
            self.collectionView?.collectionViewLayout.invalidateLayout()
            self.collectionView?.layoutIfNeeded()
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
        collectionView.reloadData()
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

    func presentationControllerDidDismiss( _ presentationController: UIPresentationController) {
        let viewController = presentationController.presentedViewController

        if viewController is NCViewerRichWorkspaceWebView {
            closeRichWorkspaceWebView()
        }
    }

    // MARK: - NotificationCenter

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
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()

        if let frame = tabBarController?.tabBar.frame {
            tabBarSelect?.hostingController?.view.frame = frame
        }
    }

    // MARK: - NotificationCenter

//    @objc func applicationWillResignActive(_ notification: NSNotification) {
//        self.resetPlusButtonAlpha()
//        self.refreshControl.endRefreshing()
//    }

    @objc func reloadAvatar(_ notification: NSNotification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.showTipAccounts()
        }
        guard let userInfo = notification.userInfo as NSDictionary?,
              let error = userInfo["error"] as? NKError,
              error.errorCode != global.errorNotModified else { return }
        /// Magentacloud branding changes hide user account button on left navigation bar
        setNavigationLeftItems()
    }

    @objc func changeTheming(_ notification: NSNotification) {
        self.reloadDataSource()
    }

    @objc func changeLayout(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let account = userInfo["account"] as? String,
              let serverUrl = userInfo["serverUrl"] as? String,
              let layoutForView = userInfo["layoutForView"] as? NCDBLayoutForView,
              account == session.account,
              serverUrl == self.serverUrl
        else { return }

        if self.layoutForView?.layout == layoutForView.layout {
            self.layoutForView = self.database.setLayoutForView(layoutForView: layoutForView)
            self.reloadDataSource()
            return
        }

        self.layoutForView = self.database.setLayoutForView(layoutForView: layoutForView)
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

        self.collectionView.collectionViewLayout.invalidateLayout()

//        (self.navigationController as? NCMainNavigationController)?.setNavigationRightItems()
    }

    @objc func reloadDataSource(_ notification: NSNotification) {
        if let userInfo = notification.userInfo as? NSDictionary {
            if let serverUrl = userInfo["serverUrl"] as? String {
                if serverUrl != self.serverUrl {
                    return
                }
            }

            if let clearDataSource = userInfo["clearDataSource"] as? Bool, clearDataSource {
                self.dataSource.removeAll()
            }
        }

        reloadDataSource()
    }

    @objc func getServerData(_ notification: NSNotification) {
        if let userInfo = notification.userInfo as NSDictionary?,
           let serverUrl = userInfo["serverUrl"] as? String {
            if serverUrl != self.serverUrl {
                return
            }
        }

        getServerData()
    }

    @objc func reloadHeader(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let account = userInfo["account"] as? String,
              account == session.account
        else { return }

        self.collectionView.reloadData()
    }

    @objc func changeStatusFolderE2EE(_ notification: NSNotification) {
        reloadDataSource()
    }

    @objc func closeRichWorkspaceWebView() {
        reloadDataSource()
    }

    @objc func deleteFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let error = userInfo["error"] as? NKError else { return }

        if error == .success {
            if isSearchingMode {
                return networkSearch()
            }

            if isRecommendationActived {
                Task.detached {
                    await NCNetworking.shared.createRecommendations(session: self.session)
                }
            }
        } else {
            NCContentPresenter().showError(error: error)
        }

        reloadDataSource()
    }

    @objc func copyMoveFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String,
              account == session.account else { return }

        if isSearchingMode {
            return networkSearch()
        }

        if isRecommendationActived {
            Task.detached {
                await NCNetworking.shared.createRecommendations(session: self.session)
            }
        }

        if serverUrl == self.serverUrl {
            reloadDataSource()
        }
    }

    @objc func renameFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let account = userInfo["account"] as? String,
              let serverUrl = userInfo["serverUrl"] as? String,
              let error = userInfo["error"] as? NKError,
              account == session.account
        else { return }

        if error == .success {
            if isSearchingMode {
                return networkSearch()
            }

            if isRecommendationActived {
                Task.detached {
                    await NCNetworking.shared.createRecommendations(session: self.session)
                }
            }
        }

        if serverUrl == self.serverUrl {
            if error != .success {
                NCContentPresenter().showError(error: error)
            }
            reloadDataSource()
        } else {
            collectionView.reloadData()
        }
    }

    @objc func createFolder(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let ocId = userInfo["ocId"] as? String,
              let account = userInfo["account"] as? String,
              account == session.account,
              let withPush = userInfo["withPush"] as? Bool,
              let metadata = database.getMetadataFromOcId(ocId)
        else { return }

        if isSearchingMode {
            return networkSearch()
        }

        if metadata.serverUrl + "/" + metadata.fileName == self.serverUrl {
            reloadDataSource()
        } else if withPush, metadata.serverUrl == self.serverUrl {
            reloadDataSource()
            if let sceneIdentifier = userInfo["sceneIdentifier"] as? String {
                if sceneIdentifier == controller?.sceneIdentifier {
                    pushMetadata(metadata)
                }
            } else {
                pushMetadata(metadata)
            }
        }
    }

    @objc func favoriteFile(_ notification: NSNotification) {
        if isSearchingMode {
            return networkSearch()
        }

        if self is NCFavorite {
            return reloadDataSource()
        }

        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              serverUrl == self.serverUrl
        else { return }

        reloadDataSource()
    }

    @objc func downloadStartFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func downloadedFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func downloadCancelFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func uploadStartFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let ocId = userInfo["ocId"] as? String,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String,
              !isSearchingMode,
              let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId)
        else { return }

        // Header view trasfer
        if metadata.isTransferInForeground {
            NCNetworking.shared.transferInForegorund = NCNetworking.TransferInForegorund(ocId: ocId, progress: 0)
            DispatchQueue.main.async { self.collectionView?.reloadData() }
        }
        
        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func uploadedFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func uploadedLivePhoto(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }

    @objc func uploadCancelFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let serverUrl = userInfo["serverUrl"] as? String,
              let account = userInfo["account"] as? String
        else { return }

        if account == self.session.account, serverUrl == self.serverUrl {
            reloadDataSource()
        } else {
            collectionView?.reloadData()
        }
    }
    
    @objc func triggerProgressTask(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let progressNumber = userInfo["progress"] as? NSNumber,
              let totalBytes = userInfo["totalBytes"] as? Int64,
              let totalBytesExpected = userInfo["totalBytesExpected"] as? Int64,
              let ocId = userInfo["ocId"] as? String,
              let ocIdTransfer = userInfo["ocIdTransfer"] as? String,
              let session = userInfo["session"] as? String
        else { return }

        let chunk: Int = userInfo["chunk"] as? Int ?? 0
        let e2eEncrypted: Bool = userInfo["e2eEncrypted"] as? Bool ?? false

        let transfer = NCTransferProgress.shared.append(NCTransferProgress.Transfer(ocId: ocId, ocIdTransfer: ocIdTransfer, session: session, chunk: chunk, e2eEncrypted: e2eEncrypted, progressNumber: progressNumber, totalBytes: totalBytes, totalBytesExpected: totalBytesExpected))
        
//        DispatchQueue.main.async {
            if self.headerMenuTransferView && (chunk > 0 || e2eEncrypted) {
                if NCNetworking.shared.transferInForegorund?.ocId == ocId {
                    NCNetworking.shared.transferInForegorund?.progress = progressNumber.floatValue
                } else {
                    NCNetworking.shared.transferInForegorund = NCNetworking.TransferInForegorund(ocId: ocId, progress: progressNumber.floatValue)
                    self.collectionView.reloadData()
                }
                self.headerMenu?.progressTransfer.progress = transfer.progressNumber.floatValue
            } else {
                guard let indexPath = self.dataSource.getIndexPathMetadata(ocId: ocId),
                      let cell = self.collectionView?.cellForItem(at: indexPath),
                      let cell = cell as? NCCellProtocol else { return }
                if progressNumber.floatValue == 1 && !(cell is NCTransferCell) {
                    cell.fileProgressView?.isHidden = true
                    cell.fileProgressView?.progress = .zero
                    cell.setButtonMore(named: NCGlobal.shared.buttonMoreMore, image: NCImageCache.images.buttonMore)
                    if let metadata = NCManageDatabase.shared.getMetadataFromOcId(ocId) {
                        cell.writeInfoDateSize(date: metadata.date, size: metadata.size)
                    } else {
                        cell.fileInfoLabel?.text = ""
                        cell.fileSubinfoLabel?.text = ""
                    }
                } else {
                    cell.fileProgressView?.isHidden = false
                    cell.fileProgressView?.progress = progressNumber.floatValue
                    cell.setButtonMore(named: NCGlobal.shared.buttonMoreStop, image: NCImageCache.images.buttonStop)
                    let status = userInfo["status"] as? Int ?? NCGlobal.shared.metadataStatusNormal
                    if status == NCGlobal.shared.metadataStatusDownloading {
                        cell.fileInfoLabel?.text = self.utilityFileSystem.transformedSize(totalBytesExpected)
                        cell.fileSubinfoLabel?.text = self.infoLabelsSeparator + "↓ " + self.utilityFileSystem.transformedSize(totalBytes)
                    } else if status == NCGlobal.shared.metadataStatusUploading {
                        if totalBytes > 0 {
                            cell.fileInfoLabel?.text = self.utilityFileSystem.transformedSize(totalBytesExpected)
                            cell.fileSubinfoLabel?.text = self.infoLabelsSeparator + "↑ " + self.utilityFileSystem.transformedSize(totalBytes)
                        } else {
                            cell.fileInfoLabel?.text = self.utilityFileSystem.transformedSize(totalBytesExpected)
                            cell.fileSubinfoLabel?.text = self.infoLabelsSeparator + "↑ …"
                        }
                    }
                }
            }
//        }
    }

    @objc func updateShare(_ notification: NSNotification) {
        if isSearchingMode {
            networkSearch()
        } else {
//            self.dataSource.removeAll()
            getServerData()
        }
    }

    @objc func updateIcons() {
        collectionView.reloadData()
//        reloadDataSource()
    }
    
    // MARK: - Layout

    func setNavigationLeftItems() {
        navigationItem.title = titleCurrentFolder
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
    
    func accountSettingsDidDismiss(tableAccount: tableAccount?, controller: NCMainTabBarController?) { }

    func resetPlusButtonAlpha(animated: Bool = true) { }

    func isHiddenPlusButton(_ isHidden: Bool) { }

    // MARK: - Empty

    func emptyDataSetView(_ view: NCEmptyView) {

        self.emptyDataSet?.setOffset(getHeaderHeight())
        if isSearchingMode {
            view.emptyImage.image = UIImage(named: "search")?.image(color: .gray, size: UIScreen.main.bounds.width)
            if self.dataSourceTask?.state == .running {
                view.emptyTitle.text = NSLocalizedString("_search_in_progress_", comment: "")
            } else {
                view.emptyTitle.text = NSLocalizedString("_search_no_record_found_", comment: "")
            }
            view.emptyDescription.text = NSLocalizedString("_search_instruction_", comment: "")
        } else if self.dataSourceTask?.state == .running {
            view.emptyImage.image = UIImage(named: "networkInProgress")?.image(color: .gray, size: UIScreen.main.bounds.width)
            view.emptyTitle.text = NSLocalizedString("_request_in_progress_", comment: "")
            view.emptyDescription.text = ""
        } else {
            if serverUrl.isEmpty {
                view.emptyImage.image = emptyImage
                view.emptyTitle.text = NSLocalizedString(emptyTitle, comment: "")
                view.emptyDescription.text = NSLocalizedString(emptyDescription, comment: "")
            } else {
                view.emptyImage.image = UIImage(named: "folder_nmcloud")
                view.emptyTitle.text = NSLocalizedString("_files_no_files_", comment: "")
                view.emptyDescription.text = NSLocalizedString("_no_file_pull_down_", comment: "")
            }
        }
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
        // Refresh inline-search/overflow sizing after UIKit completes its presentation transition.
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

        // (+)
        self.mainNavigationController?.menuPlus?.updatePlusButtonVisibility()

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

    // MARK: - TAP EVENT

    func tapRecommendations(with metadata: tableMetadata) {
        didSelectMetadata(metadata, withOcIds: false)
    }

    func tapButtonSwitch(_ sender: Any) {
        guard !isTransitioning else { return }
        isTransitioning = true

        guard let layoutForView = NCManageDatabase.shared.getLayoutForView(account: session.account, key: layoutKey, serverUrl: serverUrl) else { return }

        if layoutForView.layout == NCGlobal.shared.layoutGrid {
            layoutForView.layout = NCGlobal.shared.layoutList
        } else {
            layoutForView.layout = NCGlobal.shared.layoutGrid
        }
        self.layoutForView = NCManageDatabase.shared.setLayoutForView(layoutForView: layoutForView)
        self.collectionView.reloadData()
        self.collectionView.collectionViewLayout.invalidateLayout()
        self.collectionView.setCollectionViewLayout(layoutForView.layout == NCGlobal.shared.layoutList ? self.listLayout : self.gridLayout, animated: true) {_ in self.isTransitioning = false }
    }

    func tapButtonOrder(_ sender: Any) {
        let sortMenu = NCSortMenu()
        sortMenu.toggleMenu(viewController: self, account: session.account, key: layoutKey, sortButton: sender as? UIButton, serverUrl: serverUrl)
    }

    func tapButtonTransfer(_ sender: Any) { }
    
    func longPressListItem(with objectId: String, indexPath: IndexPath, gestureRecognizer: UILongPressGestureRecognizer) {
        }
    func longPressListItem(with ocId: String, ocIdTransfer: String, namedButtonMore: String, gestureRecognizer: UILongPressGestureRecognizer) { }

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

    // MARK: - Transfer Delegate

    func transferProgressDidUpdate(progress: Float, totalBytes: Int64, totalBytesExpected: Int64, fileName: String, serverUrl: String) { }

    func tranferChange(status: String, metadata: tableMetadata, error: NKError) { }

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
            let scene = SceneManager.shared.getWindow(controller: controller)?.windowScene
            let token = showHudBanner(
                scene: scene,
                title: NSLocalizedString("_upload_in_progress_", comment: ""))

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
                            LucidBanner.shared.update(progress: fractionCompleted, for: token)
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
                                delegate.transferReloadData(serverUrl: serverUrl, requestData: true, status: nil)
                            }
                        }
                    } else {
                        Task {@MainActor in
                            await showErrorBanner(scene: scene,
                                                  errorDescription: resultsUpload.error.errorDescription,
                                                  errorCode: resultsUpload.error.errorCode)
                        }
                    }
                }
            }
            LucidBanner.shared.dismiss()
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

        await mainNavigationController?.updateMenuOption()
    }

    func getServerData(forced: Bool = false) async { }

    /// Pauses `debouncerReloadData` while a menu is open and resumes it when all menus are closed.
    ///
    /// Pausing and resuming hop to the debouncer actor, so a menu can open or close
    /// in between. The loop checks the state again afterwards until both agree.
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

    /// Pushes or reuses the folder view controller associated with the provided metadata.
    ///
    /// - Parameter metadata: The metadata representing the selected folder.
    @MainActor
    func pushMetadata(_ metadata: tableMetadata) async {
        guard !isNavigatingMetadata,
              let navigationController = self.navigationController,
              let navigationCollectionViewCommon = self.controller?.navigationCollectionViewCommon else {
            return
        }

        isNavigatingMetadata = true
        defer {
            isNavigatingMetadata = false
        }

        let serverUrlPush = utilityFileSystem.createServerUrl(
            serverUrl: metadata.serverUrl,
            fileName: metadata.fileName
        )

        // Update the last opening date without blocking the main flow.
        Task.detached(priority: .utility) { [database] in
            await database.setDirectoryLastOpeningDateAsync(ocId: metadata.ocId)
        }

        guard navigationController.transitionCoordinator == nil else {
            return
        }

        if let existingEntry = navigationCollectionViewCommon.first(where: {
            $0.navigationController === navigationController && $0.serverUrl == serverUrlPush
        }) {
            let viewController = existingEntry.viewController
            viewController.endToEndKeySetAccess = endToEndKeySetAccess

            if navigationController.topViewController === viewController {
                return
            }

            viewController.metadataFolder = metadata.detachedCopy()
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

    func isHeaderMenuTransferViewEnabled() -> [tableMetadata]? {
        if headerMenuTransferView,
           NCNetworking.shared.isOnline,
           let results = database.getResultsMetadatas(predicate: NSPredicate(format: "status IN %@", [global.metadataStatusWaitUpload, global.metadataStatusUploading])),
           !results.isEmpty {
            return Array(results)
        }
        return nil
    }

    func sizeForHeaderInSection(section: Int) -> CGSize {
        var height: CGFloat = 0
        let isLandscape = view.bounds.width > view.bounds.height
        let isIphone = UIDevice.current.userInterfaceIdiom == .phone
        let hasCompactWidth = traitCollection.horizontalSizeClass == .compact

        if self.dataSource.isEmpty() {
            height = utility.getHeightHeaderEmptyData(view: view, portraitOffset: emptyDataPortaitOffset, landscapeOffset: emptyDataLandscapeOffset)
        } else if isEditMode || (isLandscape && isIphone && hasCompactWidth) {
            return CGSize.zero
        } else {
            let (heightHeaderCommands, heightHeaderRichWorkspace, heightHeaderSection) = getHeaderHeight(section: section)
            height = heightHeaderCommands + heightHeaderRichWorkspace + heightHeaderSection
        }

        return CGSize(width: collectionView.frame.width, height: height)
    }

    // MARK: - Footer size

    func sizeForFooterInSection(section: Int) -> CGSize {
        guard controller != nil else {
            return CGSize.zero
        }
        let sections = dataSource.numberOfSections()
        let height = NCCollectionViewCommonSelectTabBar.height

        if isEditMode {
            return CGSize(width: collectionView.frame.width, height: 90 + height)
        }

        if isSearchingMode {
            return CGSize(width: collectionView.frame.width, height: 50)
        }

        if section == sections - 1 {
            size.height += 85
        } else {
            size.height += 1
        }

        if isSearchingMode && isPaginated && metadatasCount > 0 {
            size.height += 30
        }
        return size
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

    func tapRecommendations(with metadata: tableMetadata, viewerTransitionSource: NCMediaViewerTransitionSource?) {
        Task {
            await didSelectMetadata(metadata, withOcIds: false, viewerTransitionSource: viewerTransitionSource)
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

// MARK: - Transfer Delegate

extension NCCollectionViewCommon: NCTransferDelegate {
    func transferProgressDidUpdate(progress: Float, totalBytes: Int64, totalBytesExpected: Int64, fileName: String, serverUrl: String) { }

    func transferReloadData(serverUrl: String?) {
        Task {
            await self.debouncerReloadData.call({
                self.collectionView.reloadData()
            }, immediate: true)
        }
    }

    func transferChange(networkingStatus: String,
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
                await showErrorBanner(windowScene: windowScene, error: error, context: NCErrorContext(networkingStatus: networkingStatus, fileName: fileName))
            }

            guard session.account == account else {
                return
            }

            if self.isSearchingMode {
                await self.debouncerNetworkSearch.call {
                    await self.search()
                }
                return
            }

            switch networkingStatus {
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
