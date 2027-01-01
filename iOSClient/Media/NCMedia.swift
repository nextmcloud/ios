// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2019 Marino Faggiana
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit
import NextcloudKit
import RealmSwift
import SwiftUI

class NCMedia: UIViewController {
    @IBOutlet weak var collectionView: UICollectionView!

    let layout = NCMediaLayout()
    var layoutType = NCGlobal.shared.mediaLayoutRatio
    var documentPickerViewController: NCDocumentPickerViewController?
    var tabBarSelect: NCMediaSelectTabBar!
    let utilityFileSystem = NCUtilityFileSystem()
    let global = NCGlobal.shared
    let utility = NCUtility()
    let database = NCManageDatabase.shared
    let imageCache = NCImageCache.shared
    let networking = NCNetworking.shared
    var dataSource = NCMediaDataSource()
    var isEditMode = false
    weak var selectionDelegate: NCMediaSelectionDelegate?
    var fileSelect: [String] = [] {
        didSet {
            selectionDelegate?.didUpdateSelection(files: fileSelect)
        }
    }
    var filter: NCMediaFilter = .all
    private var preferredDateSort: NCMediaNetwork.DateSort = .captured
    var supportsCaptureDateSort: Bool {
        guard let capabilities = networking.capabilities[session.account] else {
            return false
        }
        return NCBrandOptions.shared.isServerVersion(capabilities, greaterOrEqualTo: .v33)
    }
    var dateSort: NCMediaNetwork.DateSort {
        supportsCaptureDateSort ? preferredDateSort : .modified
    }
    var filesExists: ThreadSafeArray<String> = ThreadSafeArray()
    var ocIdDoNotExists: ThreadSafeArray<String> = ThreadSafeArray()
    var searchMediaInProgress: Bool = false
    private var didCompleteInitialPreload = false
    private var explicitPreloadTask: Task<Void, Never>?
    var attributesZoomIn: UIMenuElement.Attributes = []
    var attributesZoomOut: UIMenuElement.Attributes = []
    var showOnlyImages = false
    var showOnlyVideos = false
    var timeIntervalSearchNewMedia: TimeInterval = 2.0
    var timerSearchNewMedia: Timer?
    let livePhotoImage = NCUtility().loadImage(named: "livephoto", colors: [.white])
    let playImage = NCUtility().loadImage(named: "play.fill", colors: [.white])
    var pinchGesture: UIPinchGestureRecognizer = UIPinchGestureRecognizer()

    /// Media pinches through the same column counts on every device, up to 12: on a phone the last
    /// step is the densest overview, with cells of about 33 pt that show the 128 px preview.
    /// Only a window narrower than a phone (iPad or Mac) stops earlier.
    var maxColumns: Int {
        max(1, Int(collectionView.bounds.width / 32))
    }
    let columnsPinchTransition = NCColumnsPinchTransition(columnLevels: [1, 2, 3, 5, 8, 12])
    var numberOfColumns: Int = 0
    var loadingTask: Task<Void, any Error>?
    var mediaCommandView: NCMediaCommandView?
    var activeAccount = tableAccount()
    var lastContentOffsetY: CGFloat = 0
    let maxImageGrid: CGFloat = 7
    var hiddenCellMetadats: ThreadSafeArray<String> = ThreadSafeArray()
    var isInGeneralPhotosSelectionContext: Bool = false
    var imageLoadingTasks: [String: Task<Void, Never>] = [:]
    /// The photos whose preview download was started for a cell on screen: `didEndDisplaying` cancels only those.
    var previewDownloadsStarted = Set<String>()
    /// The grid moves faster than about two screens a second: cells show what is ready and load nothing.
    var isScrollingFast = false
    var lastScrollSample: (offset: CGFloat, time: CFTimeInterval)?
    var loadVisiblePreviewsWorkItem: DispatchWorkItem?
    let debouncerLoadDataSource = NCDebouncer(delay: .seconds(3), maxEventCount: 10)
    let debouncerSearch = NCDebouncer(delay: .seconds(2), maxEventCount: 10)

    var searchMediaTask: Task<Void, Never>?
    var buildDataSourceTask: Task<Void, Never>?
    private var notificationObservers: [NSObjectProtocol] = []

    var datasourceMediaInProgress: Bool = false {
        didSet {
            // Same as below: an empty timeline must not keep "Search in progress" once loading ends.
            if oldValue, !datasourceMediaInProgress, dataSource.isEmpty() {
                collectionViewReloadData()
            }
        }
    }
    /// A search was asked for while another was running.
    var searchMediaPending = false
    var searchMediaInProgress: Bool = false {
        didSet {
            guard oldValue != searchMediaInProgress else {
                return
            }

            updateLeftBarButtonItems(activity: searchMediaInProgress)
            // An empty timeline shows "Search in progress" or the empty message:
            // redraw it, or a search that finds nothing leaves "in progress" on screen.
            if dataSource.isEmpty() {
                collectionViewReloadData()
            }
        }
    }

    internal lazy var buttonDateBarItem: UIBarButtonItem = {
        let action = UIAction(title: NSLocalizedString("_select_date_", comment: ""), image: UIImage(systemName: "calendar")) { [weak self] _ in
            self?.presentMediaDatePicker()
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "calendar"), primaryAction: action)
        item.menuRepresentation = action
        item.accessibilityLabel = action.title
        if #available(iOS 27.1, *) {
            item.axisBehavior = .horizontalOnly
        }
        return item
    }()
    /// Places sits next to the Map, as the two views of Nextcloud Photos on the web.
    internal lazy var buttonPlacesBarItem: UIBarButtonItem = {
        let action = UIAction(title: NSLocalizedString("_places_", comment: ""), image: UIImage(systemName: "mappin.and.ellipse")) { [weak self] _ in
            self?.showPlaces()
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "mappin.and.ellipse"), primaryAction: action)
        item.menuRepresentation = action
        item.accessibilityLabel = action.title
        if #available(iOS 27.1, *) {
            item.axisBehavior = .horizontalOnly
        }
        return item
    }()
    internal lazy var buttonMapBarItem: UIBarButtonItem = {
        let action = UIAction(title: NSLocalizedString("_photo_map_", comment: ""), image: UIImage(systemName: "map")) { [weak self] _ in
            guard let self, let controller = self.controller else { return }
            self.navigationController?.pushViewController(PhotoMapViewController(controller: controller), animated: true)
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "map"), primaryAction: action)
        item.menuRepresentation = action
        item.accessibilityLabel = action.title
        if #available(iOS 27.1, *) {
            item.axisBehavior = .horizontalOnly
        }
        return item
    }()
    internal var lastVisibleDateRange: (first: IndexPath, last: IndexPath)?

    internal lazy var searchActivityIndicator: UIActivityIndicatorView = {
        let activityIndicator = UIActivityIndicatorView(style: .medium)
        activityIndicator.hidesWhenStopped = true
        return activityIndicator
    }()

    internal lazy var searchActivityBarButtonItem: UIBarButtonItem = {
        UIBarButtonItem(customView: searchActivityIndicator)
    }()

    @MainActor
    var session: NCSession.Session {
        NCSession.shared.getSession(controller: tabBarController)
    }

    @MainActor
    var controller: NCMainTabBarController? {
        self.tabBarController as? NCMainTabBarController
    }

    var isViewActived: Bool {
        return self.isViewLoaded && self.view.window != nil
    }

    // Album selection presents Media in a sheet and keeps searching while selecting.
    var allowsSearchWhileSelecting: Bool { false }

    var isMediaPresentationActive: Bool {
        isViewActived && tabBarController?.selectedViewController === navigationController
    }

    var isPinchGestureActive: Bool {
        return pinchGesture.state == .began || pinchGesture.state == .changed
    }

    @MainActor
    var sceneIdentifier: String {
        (self.tabBarController as? NCMainTabBarController)?.sceneIdentifier ?? ""
    }

    @MainActor
    internal var windowScene: UIWindowScene? {
       SceneManager.shared.getWindowScene(controller: self.tabBarController as? NCMainTabBarController)
    }

    // MARK: - View Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .systemBackground

        collectionView.register(UINib(nibName: "NCSectionFirstHeaderEmptyData", bundle: nil), forSupplementaryViewOfKind: mediaSectionHeader, withReuseIdentifier: "sectionFirstHeaderEmptyData")
        collectionView.register(UINib(nibName: "NCMediaSectionHeader", bundle: nil), forSupplementaryViewOfKind: mediaSectionHeader, withReuseIdentifier: "sectionHeader")
        collectionView.register(UINib(nibName: "NCSectionFooter", bundle: nil), forSupplementaryViewOfKind: mediaSectionFooter, withReuseIdentifier: "sectionFooter")
        collectionView.register(NCMediaCell.self, forCellWithReuseIdentifier: "mediaCell")
        collectionView.alwaysBounceVertical = true
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        collectionView.backgroundColor = .systemBackground
        collectionView.dragInteractionEnabled = true
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.accessibilityIdentifier = "NCMedia"

        layout.overlaysSectionHeader = true
        collectionView.collectionViewLayout = layout
        let mediaLayout = database.getLayoutForView(account: session.account, key: global.layoutViewMedia, serverUrl: "", layoutType: global.mediaLayoutRatio)
        layoutType = mediaLayout.layout
        preferredDateSort = NCMediaNetwork.DateSort(rawValue: mediaLayout.sort) ?? .captured

        titleDate.text = ""
        titleDate.isHidden = true
        isEditMode = isInGeneralPhotosSelectionContext

        // Gradient Layer
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0, y: 1)
        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0.55).cgColor,
            UIColor.black.withAlphaComponent(0.40).cgColor,
            UIColor.black.withAlphaComponent(0.25).cgColor,
            UIColor.black.withAlphaComponent(0.15).cgColor,
            UIColor.black.withAlphaComponent(0.08).cgColor,
            UIColor.black.withAlphaComponent(0.04).cgColor,
            UIColor.black.withAlphaComponent(0.015).cgColor,
            UIColor.clear.cgColor
        ]

        navigationItem.leftItemsSupplementBackButton = true
        navigationItem.leftBarButtonItem = nil
//        navigationController?.title = "Media"

        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinchGesture(_:)))
        collectionView.addGestureRecognizer(pinchGesture)

        Task {
            await loadDataSource()
        }

        let changeUserObserver = NotificationCenter.default.addObserver(forName: NSNotification.Name(rawValue: global.notificationCenterChangeUser), object: nil, queue: nil) { [weak self] notification in
            guard let self else {
                return
            }
            Task { @MainActor in
                guard let userInfo = notification.userInfo,
                   let account = userInfo["account"] as? String else {
                    return
                }

                // Another window changed its own account: this one keeps its account, layout and filter.
                let sourceController = userInfo["controller"] as? NCMainTabBarController
                guard sourceController == nil || sourceController === self.controller else {
                    return
                }

                // The map, the places and a place's photos belong to the previous account.
                self.navigationController?.popToRootViewController(animated: false)

                let mediaLayout = self.database.getLayoutForView(account: account, key: self.global.layoutViewMedia, serverUrl: "")
                self.layoutType = mediaLayout.layout
                self.preferredDateSort = NCMediaNetwork.DateSort(rawValue: mediaLayout.sort) ?? .captured
                // Columns are saved per account: read the new account's.
                self.numberOfColumns = 0
                self.collectionView.collectionViewLayout.invalidateLayout()

                // Stop the previous account's searches.
                await self.networkRemoveAll()

                // Leave selection mode: the selected photos belong to the previous account.
                if self.isEditMode {
                    self.setEditMode(false)
                }
                // The filter is a temporary view, not a setting: the new account starts on the whole timeline.
                self.filter = .all
                await (self.navigationController as? NCMediaNavigationController)?.updateNavigationMenu()

                self.imageCache.removeAll()
                self.dataSource.clearCompactMetadatas()
                self.updateVisibleDateRange()

                await self.loadDataSource(forced: true)
                await self.searchMediaUI(true)
            }
        }

        let backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else {
                return
            }

            Task {
                await self.networkRemoveAll()
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(fileExists(_:)), name: NSNotification.Name(rawValue: global.notificationCenterFileExists), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(deleteFile(_:)), name: NSNotification.Name(rawValue: global.notificationCenterDeleteFile), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadDataSource(_:)), name: NSNotification.Name(rawValue: global.notificationCenterReloadDataSource), object: nil)

        notificationObservers = [changeUserObserver, backgroundObserver]
    }

    deinit {
        // Block observers are not removed by the system when their owner goes away.
        notificationObservers.forEach(NotificationCenter.default.removeObserver)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        if tabBarSelect == nil {
            tabBarSelect = NCMediaSelectTabBar(
                controller: self.tabBarController,
                viewController: self,
                delegate: self
            )
        }

        Task { [weak self] in
            guard let self else {
                return
            }

            await (self.navigationController as? NCMediaNavigationController)?
                .setNavigationRightItems()

            if #unavailable(iOS 26.0) {
                (self.navigationController as? NCMediaNavigationController)?
                    .updateRightBarButtonsTint(to: .white)
            }
        }

        Task { [weak self] in
            guard let self else {
                return
            }

            await self.networking.transferDispatcher.addDelegate(self)

            guard !Task.isCancelled else {
                return
            }

            self.searchNewMedia()

            guard !Task.isCancelled else {
                return
            }

            self.collectionView.layoutIfNeeded()
            self.updateImageCacheWindow()
            self.updateVisibleDateRange()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // Re-evaluate in-app messages after viewDidAppear
        MoEngageAnalytics.shared.displayInAppNotificationSafely(reason: "viewDidAppear")

        NotificationCenter.default.addObserver(self, selector: #selector(enterForeground(_:)), name: UIApplication.willEnterForegroundNotification, object: nil)

        Task { [weak self] in
            await self?.loadDataSource()
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        searchMediaTask?.cancel()
        searchMediaTask = nil

        buildDataSourceTask?.cancel()
        buildDataSourceTask = nil

        imageCache.removeAll()

        Task { [weak self] in
            guard let self else {
                return
            }

            await self.debouncerSearch.cancel()
            await self.debouncerLoadDataSource.cancel()

            await self.networking.transferDispatcher.removeDelegate(self)
            await self.networkRemoveAll()
        }

        NotificationCenter.default.removeObserver(
            self,
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        updateVisibleDateRange()
        setTitleDate()
        gradientLayer.frame = gradientView.bounds
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        if traitCollection.userInterfaceStyle == .dark {
            return .lightContent
        } else if isTop {
            return .darkContent
        } else {
            return .lightContent
        }
    }

    // MARK: - Timer search media

    func setDateSort(_ dateSort: NCMediaNetwork.DateSort) async {
        guard supportsCaptureDateSort, self.dateSort != dateSort else { return }

        let account = session.account
        preferredDateSort = dateSort
        database.setLayoutForView(account: account, key: global.layoutViewMedia, serverUrl: "", sort: dateSort.rawValue)
        buildDataSourceTask?.cancel()
        await networkRemoveAll()
        guard session.account == account, self.dateSort == dateSort else { return }

        lastVisibleDateRange = nil
        collectionView.setContentOffset(CGPoint(x: collectionView.contentOffset.x, y: -collectionView.adjustedContentInset.top), animated: false)
        await loadDataSource()
        searchNewMedia()
    }

    func searchNewMedia() {
        timerSearchNewMedia?.invalidate()

        timerSearchNewMedia = Timer.scheduledTimer(withTimeInterval: timeIntervalSearchNewMedia, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.searchMediaTask?.cancel()
                self?.searchMediaTask = Task { [weak self] in
                    await self?.searchMediaUI()
                }
            }
        }
    }

    // MARK: - NotificationCenter

    func networkRemoveAll() async {
        searchMediaTask?.cancel()
        searchMediaTask = nil
        timerSearchNewMedia?.invalidate()
        timerSearchNewMedia = nil

        let tasks = await networking.getAllDataTask()
        for task in tasks.filter({ $0.taskDescription == global.taskDescriptionMediaSearch }) {
            task.cancel()
        }
    }

    @objc func enterForeground(_ notification: NSNotification) {
        Task { [weak self] in
            await self?.loadDataSource()
        }
        searchNewMedia()
    }

    @objc func fileExists(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let ocId = userInfo["ocId"] as? String,
              let fileExists = userInfo["fileExists"] as? Bool
        else {
            return
        }

        filesExists.append(ocId)
        if !fileExists {
            ocIdDoNotExists.append(ocId)
        }

        if NCNetworking.shared.fileExistsQueue.operationCount == 0,
           !ocIdDoNotExists.isEmpty,
           let ocIdDoNotExists = self.ocIdDoNotExists.getArray() {
            dataSource.removeMetadata(ocIdDoNotExists)
            database.deleteMetadataOcIds(ocIdDoNotExists)
            self.ocIdDoNotExists.removeAll()
            collectionViewReloadData()
        }
    }

    @objc func copyMoveFile(_ notification: NSNotification) {
        guard let userInfo = notification.userInfo as NSDictionary?,
              let dragDrop = userInfo["dragdrop"] as? Bool,
              dragDrop else { return }

        setEditMode(false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            Task {
                await self.loadDataSource()
                await self.searchMediaUI()
            }
        }
    }

    func buildMediaPhotoVideo(columnCount: Int) {
        var pointSize: CGFloat = 0
        switch columnCount {
        case 0...1: pointSize = 60
        case 2...3: pointSize = 30
        case 4...5: pointSize = 25
        default: pointSize = 20
        }
        if let image = UIImage(systemName: "photo.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize))?.withTintColor(.systemGray4, renderingMode: .alwaysOriginal) {
            photoImage = image
        }
        if let image = UIImage(systemName: "video.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize))?.withTintColor(.systemGray4, renderingMode: .alwaysOriginal) {
            videoImage = image
        }
    }
    @MainActor
    func updateImageCacheWindow(force: Bool = false) {
        guard !dataSource.compactMetadatas.isEmpty else {
            return
        }

        let visibleIndexPaths = collectionView.indexPathsForVisibleItems.sorted()

        let centerIndex: Int

        if !visibleIndexPaths.isEmpty {
            let centerIndexPath = visibleIndexPaths[visibleIndexPaths.count / 2]

            guard let visibleCenterIndex = dataSource.globalIndex(for: centerIndexPath) else {
                return
            }

            centerIndex = visibleCenterIndex
        } else {
            centerIndex = 0
        }

        imageCache.updateImageCacheWindow(
            imageCacheWindowItems: dataSource.imageCacheWindowItems,
            centerIndex: centerIndex,
            numberOfColumns: numberOfColumns,
            viewWidth: collectionView.bounds.width,
            session: session,
            force: force
        )
    }

    // MARK: - Places

    /// The places the photos were taken, as albums; a place opens its photos.
    private func showPlaces() {
        guard let controller else { return }
        let account = controller.account
        let screen = PlacesScreen(account: account) { [weak self, weak controller] place in
            guard let self, let controller, place.account == controller.account else { return }
            let detailController = AlbumsViewController()
            detailController.initialAlbum = place
            self.navigationController?.pushViewController(detailController, animated: true)
        }
        let hostingController = UIHostingController(rootView: screen.environment(\.localAccount, account))
        hostingController.title = NSLocalizedString("_places_", comment: "")
        hostingController.navigationItem.largeTitleDisplayMode = .never
        hostingController.view.tintColor = NCBrandColor.shared.getElement(account: account)
        navigationController?.pushViewController(hostingController, animated: true)
    }

    // MARK: - Command

    func setupMediaCommandView() {
        mediaCommandView?.title.text = ""
        mediaCommandView = Bundle.main.loadNibNamed("NCMediaCommandView", owner: self, options: nil)?.first as? NCMediaCommandView
        self.view.addSubview(mediaCommandView!)
        mediaCommandView?.mediaView = self
        mediaCommandView?.collapseControlButtonView(true)
        mediaCommandView?.translatesAutoresizingMaskIntoConstraints = false
        mediaCommandView?.topAnchor.constraint(equalTo: view.topAnchor, constant: 0).isActive = true
        mediaCommandView?.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0).isActive = true
        mediaCommandView?.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0).isActive = true
        mediaCommandView?.heightAnchor.constraint(equalToConstant: 150).isActive = true
        self.updateMediaControlVisibility()
    }

    private func setupForGeneralPhotosSelection() {
        if isInGeneralPhotosSelectionContext {
            gradientViewHeightContsraint.constant = 0
            mediaCommandView?.setupForGeneralPhotosSelection()
            isEditMode = true
        }
    }

    func updateMediaControlVisibility() {
        if let metadatas = self.metadatas, metadatas.isEmpty {
            if !self.showOnlyImages && !self.showOnlyVideos {
                self.mediaCommandView?.toggleEmptyView(isEmpty: true)
                self.mediaCommandView?.isHidden = false
            } else {
                self.mediaCommandView?.toggleEmptyView(isEmpty: true)
                self.mediaCommandView?.isHidden = false
            }
        } else {
            self.mediaCommandView?.toggleEmptyView(isEmpty: false)
            self.mediaCommandView?.isHidden = false
        }
    }
}
