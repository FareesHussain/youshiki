import Photos
import UIKit

/// The reader. One chapter at a time, with adjacent chapters for transitions, bounded prefetch,
/// real progress after a page displays, and exact Mihon incognito behavior.
@MainActor
final class YKReaderViewController: YKViewController, YKReaderViewerDelegate, YKReaderViewerDataSource {
    private let context: YKAppContext
    private let manga: YKManga
    /// The source site from the registry, used to resolve a relative chapter URL.
    private var webBaseURL: URL?
    private let initialChapter: YKChapter

    private var settings: YKReaderSettings
    private var mangaOptions: [String: YKValue] = [:]
    private var categories: [YKCategory] = []
    private var chapters: [YKChapter] = []
    private var chapterIndex = 0
    private var progress: [String: YKChapterProgress] = [:]
    private var bookmarked: Set<String> = []
    private var categoryIDs: [String] = []

    private let pageSource: YKReaderPageSource
    private var pageLists: [String: [String]] = [:]
    private var items: [YKReaderItem] = []
    private var widePages: Set<YKReaderPageID> = []
    private var naturalSizes: [YKReaderPageID: CGSize] = [:]
    private var activePageViews: [YKReaderPageID: YKReaderPageView] = [:]
    private var activeStripViews: [YKReaderPageID: YKReaderStripPageView] = [:]

    private var currentPageID: YKReaderPageID?
    private var currentPageIndex = 0
    private var didCompleteChapter = false
    private var didRequestDownloadAhead = false
    private var isRebuilding = false
    private var suppressAutoHide = false
    private var pageChanges = 0
    private var didHandleFirstDisplay = false
    private var currentPageHasError = false
    private var lastDisplayedPageID: YKReaderPageID?
    private var lastRecordedPageID: YKReaderPageID?

    private var progressTask: Task<Void, Never>?
    private var adjacentTask: Task<Void, Never>?
    /// One edge load at a time. The grid asks again after it lands.
    private var neighbourTask: Task<Void, Never>?
    private var autoScrollStopTask: Task<Void, Never>?
    private var swipeBackGesture: UIPanGestureRecognizer?
    private var sessionSeconds: Double = 0
    private var timeMark: CFTimeInterval?
    private var hasShownNewUserHint = false

    private let pageContainer = UIView()
    private let dimView = UIView()
    private let chrome = YKReaderChromeView()
    private let overlay = YKReaderOverlayView()
    private let loadingView = UIView()
    private let loadingSpinner = UIActivityIndicatorView(style: .large)
    private let loadingLabel = UILabel()
    private var failureView: YKEmptyStateView?
    private var pager: YKReaderPagerView?
    private var strip: YKReaderStripView?
    private var brightness: YKReaderBrightness?
    private var navigator: YKReaderChapterNavigatorView?
    private var isChromeVisible = true
    private var isStarted = false
    /// Pending auto-hide (item 6 grace) and settings-card toast text (item 11).
    private var chromeAutoHideWork: DispatchWorkItem?
    private var chromeShownAt: Date?
    private var pendingCardToast: String?

    init(context: YKAppContext, manga: YKManga, chapter: YKChapter) {
        self.context = context
        self.manga = manga
        self.initialChapter = chapter
        self.pageSource = YKReaderPageSource(context: context, manga: manga)
        self.settings = YKReaderSettings.load(preferences: context.preferences, mangaOptions: [:], manga: manga)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        loadWebBaseURL()
        view.backgroundColor = settings.readerBackground
        pageContainer.clipsToBounds = true
        pageContainer.isAccessibilityElement = true
        pageContainer.accessibilityTraits = .image
        view.addSubview(pageContainer)

        dimView.backgroundColor = .clear
        dimView.isUserInteractionEnabled = false
        dimView.isHidden = true
        view.addSubview(dimView)

        overlay.isUserInteractionEnabled = false
        view.addSubview(overlay)

        chrome.isHidden = true
        chrome.onBack = { [weak self] in self?.closeReader() }
        chrome.onTitle = { [weak self] in self?.openDetail() }
        chrome.onBookmark = { [weak self] in self?.toggleBookmark() }
        chrome.onMore = { [weak self] in self?.showMoreMenu() }
        chrome.onPreviousChapter = { [weak self] in self?.goToChapter(offset: -1) }
        chrome.onNextChapter = { [weak self] in self?.goToChapter(offset: 1) }
        chrome.onSeek = { [weak self] page in self?.seek(toPage: page) }
        chrome.onReadingMode = { [weak self] in self?.showSettings(tab: 0) }
        chrome.onOrientation = { [weak self] in self?.showOrientationMenu() }
        chrome.onCrop = { [weak self] in self?.toggleCrop() }
        chrome.onSettings = { [weak self] in self?.showSettings(tab: 1) }
        view.addSubview(chrome)

        loadingView.backgroundColor = .clear
        loadingSpinner.color = .white
        loadingLabel.font = YKFont.preferredFont(forTextStyle: .subheadline)
        loadingLabel.adjustsFontForContentSizeCategory = true
        loadingLabel.textColor = .white
        loadingLabel.text = YKRText("Loading chapter…")
        loadingLabel.textAlignment = .center
        loadingView.addSubview(loadingSpinner)
        loadingView.addSubview(loadingLabel)
        view.addSubview(loadingView)

        brightness = YKReaderBrightness(overlay: dimView)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferencesChanged),
            name: .ykPreferencesChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(memoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )

        chrome.isHidden = false
        chrome.setVisible(true, animated: false, fullscreen: settings.fullscreen)

        let swipe = UIPanGestureRecognizer(target: self, action: #selector(handleSwipeBack(_:)))
        swipe.delegate = self
        swipe.maximumNumberOfTouches = 1
        view.addGestureRecognizer(swipe)
        swipeBackGesture = swipe

        loadInitialState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
        applyTheme()
        applyOrientation()
        setNeedsStatusBarAppearanceUpdate()
        startReadingClock()
        applyAutoScroll()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        brightness?.apply(enabled: settings.customBrightness, value: settings.customBrightnessValue)
        becomeFirstResponder()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        flushProgress()
        pauseReadingClock()
        stopAutoScroll()
        pageSource.cancelAll()
        brightness?.restore()
        UIApplication.shared.isIdleTimerDisabled = false
        setNeedsStatusBarAppearanceUpdate()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let insets = (settings.fullscreen && settings.drawUnderCutout)
            ? UIEdgeInsets.zero
            : view.safeAreaInsets
        pageContainer.frame = view.bounds.inset(by: insets)
        dimView.frame = view.bounds
        overlay.frame = view.bounds
        chrome.frame = view.bounds
        loadingView.frame = view.bounds
        loadingSpinner.center = CGPoint(x: loadingView.bounds.midX, y: loadingView.bounds.midY - 16)
        loadingLabel.frame = CGRect(
            x: 24,
            y: loadingSpinner.center.y + 24,
            width: loadingView.bounds.width - 48,
            height: 24
        )
        failureView?.frame = view.bounds
        pager?.frame = pageContainer.bounds
        strip?.frame = pageContainer.bounds
        navigator?.frame = view.bounds
    }

    override var prefersStatusBarHidden: Bool {
        settings.fullscreen && !isChromeVisible && !settings.showStatusBar
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        var white: CGFloat = 0
        settings.readerBackground.getWhite(&white, alpha: nil)
        return white > 0.5 ? .darkContent : .lightContent
    }


    override var prefersHomeIndicatorAutoHidden: Bool {
        settings.fullscreen && !isChromeVisible && settings.homeIndicatorAutoHide
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        Self.mask(for: settings.orientation)
    }

    static func mask(for orientation: YKReaderOrientation) -> UIInterfaceOrientationMask {
        switch orientation {
        case .defaultOrientation, .free:
            return .allButUpsideDown
        case .portrait:
            return [.portrait, .portraitUpsideDown]
        case .landscape:
            return .landscape
        case .lockedPortrait:
            return .portrait
        case .lockedLandscape:
            return .landscapeRight
        case .reversePortrait:
            return .portraitUpsideDown
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        let page = currentPageID
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            guard let self else { return }
            self.pager?.setNeedsLayout()
            self.strip?.setNeedsLayout()
            if let page { self.pager?.show(pageID: page, animated: false) }
            self.applyScaleTypeOnly()
        }
    }

    // MARK: - Keyboard (documented iOS limit: no public volume-button API)

    override var canBecomeFirstResponder: Bool { true }

    override var keyCommands: [UIKeyCommand]? {
        var commands: [UIKeyCommand] = [
            UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [], action: #selector(keyNext)),
            UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(keyNext)),
            UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(keyPrevious)),
            UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(keyPrevious)),
            UIKeyCommand(input: UIKeyCommand.inputPageDown, modifierFlags: [], action: #selector(keyNext)),
            UIKeyCommand(input: UIKeyCommand.inputPageUp, modifierFlags: [], action: #selector(keyPrevious)),
        ]
        // A held space scrolls the strip, so the command must not swallow the press.
        if !holdsSpaceToScroll {
            commands.append(UIKeyCommand(input: " ", modifierFlags: [], action: #selector(keyChrome)))
        }
        for command in commands {
            command.wantsPriorityOverSystemBehavior = true
        }
        return commands
    }

    private var holdsSpaceToScroll: Bool {
        settings.holdToScroll && settings.mode.isWebtoon
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard holdsSpaceToScroll, presses.contains(where: { $0.key?.keyCode == .keyboardSpacebar }) else {
            super.pressesBegan(presses, with: event)
            return
        }
        strip?.startAutoScroll(pointsPerSecond: YKReaderStripView.holdScrollSpeed)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard holdsSpaceToScroll, presses.contains(where: { $0.key?.keyCode == .keyboardSpacebar }) else {
            super.pressesEnded(presses, with: event)
            return
        }
        strip?.stopAutoScroll()
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard holdsSpaceToScroll, presses.contains(where: { $0.key?.keyCode == .keyboardSpacebar }) else {
            super.pressesCancelled(presses, with: event)
            return
        }
        strip?.stopAutoScroll()
    }

    @objc private func keyNext() {
        goToNextPage()
    }

    @objc private func keyPrevious() {
        goToPreviousPage()
    }

    @objc private func keyChrome() {
        toggleChrome()
    }

    // MARK: - Startup

    private func loadInitialState() {
        showLoading(true)
        Task { [weak self] in
            guard let self else { return }
            do {
                let state = try await self.context.reading.snapshot()
                self.progress = state.progress
                self.bookmarked = Set(state.progress.compactMap { $0.value.isBookmarked ? $0.key : nil })
                self.categoryIDs = state.categoryIDs[self.manga.id] ?? []
                self.categories = state.categories
                // Priority: this manga, then a category, then the source, then the app default.
                self.mangaOptions = YKReaderModeResolver.apply(
                    mangaOptions: state.mangaOptions[self.manga.id] ?? [:],
                    categoryIDs: self.categoryIDs,
                    categories: state.categories,
                    sourceID: self.manga.sourceID,
                    preferences: self.context.preferences)
                self.settings = YKReaderSettings.load(
                    preferences: self.context.preferences,
                    mangaOptions: self.mangaOptions,
                    manga: self.manga
                )
                var list = state.chapters[self.manga.id] ?? []
                if list.isEmpty {
                    if self.manga.sourceID == YKLocalSource.sourceID {
                        let service = YKLocalSourceService(context: self.context)
                        list = try await service.chapters(mangaURL: self.manga.url)
                    } else {
                        list = try await YKEngineAPI.chapters(sourceID: self.manga.sourceID, mangaURL: self.manga.url)
                    }
                    try? await self.context.reading.save(manga: self.manga, chapters: list)
                }
                try await self.prepareFeed(list)
                self.isStarted = true
                self.showLoading(false)
                self.chrome.isHidden = false
                self.installViewer()
                self.applyTheme()
                self.applyOrientation()
                self.applyKeepScreenOn()
                self.applyBrightnessAndFilters()
                self.applyAutoScroll()
                self.updateChrome()
                self.pager?.reload(keeping: self.currentPageID)
                if let page = self.currentPageID {
                    self.pager?.show(pageID: page, animated: false)
                    self.strip?.show(pageID: page)
                }
                self.showChromeIfNeeded()
                self.enforceNewUserHint()
                if self.settings.incognito {
                    self.showTransientMessage(YKRText("Incognito: progress is not saved"))
                }
                self.startReadingClock()
            } catch {
                self.showFailure(self.message(for: error), retry: { [weak self] in self?.loadInitialState() })
            }
        }
    }

    private func prepareFeed(_ list: [YKChapter]) async throws {
        var ordered = YKReaderChapterOrder.readingOrder(list, settings: settings)
        if settings.downloadedOnly || (settings.skipFiltered && settings.filterDownloaded != 0) {
            await pageSource.refreshDownloadStates(chapters: ordered)
        }
        ordered = YKReaderChapterOrder.applyingSkipRules(
            ordered,
            current: initialChapter,
            settings: settings,
            progress: progress,
            bookmarked: bookmarked,
            isDownloaded: { pageSource.isDownloaded(chapterID: $0) }
        )
        if settings.skipDupe {
            ordered = YKReaderChapterOrder.removingDuplicates(ordered, keeping: initialChapter)
        }
        guard let index = ordered.firstIndex(where: { $0.id == initialChapter.id }) else {
            throw YKReaderError.chapterMissing(initialChapter.name)
        }
        chapters = ordered
        chapterIndex = index
        let chapter = chapters[index]
        let pages = try await pageSource.loadPageList(chapter: chapter)
        guard !pages.isEmpty else { throw YKReaderError.emptyPageList }
        pageLists[chapter.id] = pages
        let pageIndex = resumePageIndex(for: chapter, pageCount: pages.count)
        currentPageIndex = pageIndex
        currentPageID = YKReaderPageID(chapterID: chapter.id, pageIndex: pageIndex)
        rebuildItems(keeping: currentPageID)
        preloadAdjacent()
    }

    private func resumePageIndex(for chapter: YKChapter, pageCount: Int) -> Int {
        YKReaderFeed.resumePageIndex(saved: progress[chapter.id], pending: nil, pageCount: pageCount)
    }

    // MARK: - Viewer

    private func installViewer() {
        pager?.removeFromSuperview()
        pager = nil
        strip?.removeFromSuperview()
        strip = nil
        pageContainer.subviews.forEach { $0.removeFromSuperview() }
        activePageViews.removeAll()
        activeStripViews.removeAll()

        if settings.mode.isPager {
            let view = YKReaderPagerView()
            view.dataSource = self
            view.delegate = self
            view.frame = pageContainer.bounds
            pageContainer.addSubview(view)
            pager = view
        } else {
            let view = YKReaderStripView()
            view.dataSource = self
            view.delegate = self
            view.compactTransitions = settings.mode == .gallery
            view.gridColumns = settings.mode == .gallery ? 3 : 1
            view.frame = pageContainer.bounds
            pageContainer.addSubview(view)
            strip = view
        }
    }

    private func rebuildItems(keeping pageID: YKReaderPageID?) {
        let input = YKReaderFeed.Input(
            chapters: chapters,
            chapterIndex: chapterIndex,
            pageLists: pageLists,
            settings: settings,
            widePages: widePages,
            continuousChapters: settings.mode == .gallery
        )
        items = YKReaderFeed.items(input)
        isRebuilding = true
        if let pageID { currentPageID = pageID }
        pager?.reload(keeping: currentPageID)
        strip?.reload(keeping: currentPageID)
        isRebuilding = false
    }

    private var currentChapter: YKChapter? { chapters[safeIndex: chapterIndex] }
    private var currentPageCount: Int { currentChapter.flatMap { pageLists[$0.id]?.count } ?? 0 }

    // MARK: - YKReaderViewerDataSource

    var viewerItems: [YKReaderItem] { items }
    var viewerSettings: YKReaderSettings { settings }

    func viewerPageView(for id: YKReaderPageID) -> YKReaderPageView {
        let view = YKReaderPageView()
        view.apply(scaleType: settings.imageScaleType, layout: pageContainer.bounds)
        activePageViews[id] = view
        loadImage(id, into: view)
        return view
    }

    func viewerStripPageView(for id: YKReaderPageID) -> YKReaderStripPageView {
        let view = YKReaderStripPageView()
        view.assign(id)
        activeStripViews[id] = view
        loadStripImage(id, into: view)
        return view
    }

    func viewerTransitionView(for transition: YKReaderTransition) -> YKReaderTransitionView {
        let view = YKReaderTransitionView()
        view.configure(
            transition: transition,
            destinationName: destinationChapter(for: transition)?.name,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        ) { [weak self] in
            self?.activate(transition)
        }
        return view
    }

    func viewerNaturalSize(_ id: YKReaderPageID) -> CGSize? {
        naturalSizes[YKReaderPageID(chapterID: id.chapterID, pageIndex: id.pageIndex)]
    }

    func viewerReleasePage(_ id: YKReaderPageID) {
        activePageViews[id] = nil
        activeStripViews[id] = nil
        pageSource.cancel(id)
    }

    private func loadImage(_ id: YKReaderPageID, into view: YKReaderPageView) {
        view.showLoading()
        let requestedStyle = imageStyle
        pageSource.loadImage(for: id, style: requestedStyle) { [weak self, weak view] result in
            guard let self, let view, self.imageStyle == requestedStyle else { return }
            switch result {
            case .success(let image):
                view.show(image: image, pageID: id, animationURL: self.pageSource.immediateFileURL(for: id))
                if self.currentPageID?.chapterID == id.chapterID && self.currentPageID?.pageIndex == id.pageIndex {
                    self.currentPageHasError = false
                }
                self.noteSize(id, image.size)
                self.pageDidRender(id)
            case .failure(let message):
                view.showError(message.localizedDescription, retry: { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.retry(id, into: view)
                }, openPage: message.isWebOnlyPage ? { [weak self] in
                    self?.presentPageWeb(id)
                } : nil)
                if self.currentPageID == nil
                    || (self.currentPageID?.chapterID == id.chapterID && self.currentPageID?.pageIndex == id.pageIndex) {
                    self.currentPageHasError = true
                    self.updateChrome()
                }
            }
        }
    }

    private func loadStripImage(_ id: YKReaderPageID, into view: YKReaderStripPageView) {
        view.showLoading()
        let requestedStyle = imageStyle
        pageSource.loadImage(for: id, style: requestedStyle) { [weak self, weak view] result in
            guard let self, let view, self.imageStyle == requestedStyle else { return }
            switch result {
            case .success(let image):
                view.show(image: image, pageID: id, animationURL: self.pageSource.immediateFileURL(for: id))
                self.noteSize(id, image.size)
                self.pageDidRender(id)
            case .failure(let message):
                view.showError(message.localizedDescription, retry: { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.retryStrip(id, into: view)
                }, openPage: message.isWebOnlyPage ? { [weak self] in
                    self?.presentPageWeb(id)
                } : nil)
            }
        }
    }

    private func retry(_ id: YKReaderPageID, into view: YKReaderPageView) {
        view.showLoading()
        let requestedStyle = imageStyle
        pageSource.loadImage(for: id, style: requestedStyle, completion: { [weak self, weak view] result in
            guard let view, view.pageID == nil || view.pageID == id,
                  self?.imageStyle == requestedStyle else { return }
            switch result {
            case .success(let image):
                view.show(image: image, pageID: id, animationURL: self?.pageSource.immediateFileURL(for: id))
                if let self, self.currentPageID == id { self.pageDidRender(id) }
            case .failure(let message):
                view.showError(message.localizedDescription, retry: { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.retry(id, into: view)
                }, openPage: message.isWebOnlyPage ? { [weak self] in
                    self?.presentPageWeb(id)
                } : nil)
            }
        })
    }

    private func retryStrip(_ id: YKReaderPageID, into view: YKReaderStripPageView) {
        view.showLoading()
        let requestedStyle = imageStyle
        pageSource.loadImage(for: id, style: requestedStyle, completion: { [weak self, weak view] result in
            guard let view, self?.imageStyle == requestedStyle else { return }
            switch result {
            case .success(let image):
                view.show(image: image, pageID: id, animationURL: self?.pageSource.immediateFileURL(for: id))
                if let self, self.currentPageID == id { self.pageDidRender(id) }
            case .failure(let message):
                view.showError(message.localizedDescription, retry: { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.retryStrip(id, into: view)
                }, openPage: message.isWebOnlyPage ? { [weak self] in
                    self?.presentPageWeb(id)
                } : nil)
            }
        })
    }

    private func noteSize(_ id: YKReaderPageID, _ size: CGSize) {
        let whole = YKReaderPageID(chapterID: id.chapterID, pageIndex: id.pageIndex)
        naturalSizes[whole] = size
        guard !isRebuilding, settings.usesDualPageSplit, !widePages.contains(whole),
              size.width > size.height, size.height > 0 else { return }
        widePages.insert(whole)
        // The report can arrive while the viewer iterates its pages; rebuild on the next tick.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.rebuildItems(keeping: self.currentPageID)
        }
    }

    private var imageStyle: YKReaderImageStyle {
        var style = settings.imageStyle
        if settings.mode == .gallery {
            // Three columns of small tiles: a page-sized decode is wasted work on every scroll.
            style.maximumPixel = max(320, Int(view.bounds.width * 2.5))
        }
        if settings.usesDualPageRotate {
            let clockwise = settings.mode.isRightToLeft
                ? !settings.dualPageRotateInverted
                : settings.dualPageRotateInverted
            style.rotateDegrees = clockwise ? 90 : -90
        }
        return style
    }


    // MARK: - HTML page


    private func presentPageWeb(_ id: YKReaderPageID) {
        guard let url = pageSource.pageURL(for: id) else { return }
        let sheet = YKWebSheet(title: pageSource.mangaTitle, url: url)
        YKSheetController.present(sheet, from: self)
    }

    // MARK: - YKReaderViewerDelegate

    func viewerDidDisplay(_ item: YKReaderItem, index: Int, forward: Bool) {
        if let transition = item.transition {
            preload(destination: transition)
            return
        }
        guard let page = item.pageID else { return }
        if page.chapterID != currentChapter?.id {
            adopt(page)
            return
        }
        let samepage = page.pageIndex == currentPageIndex && currentPageID?.chapterID == page.chapterID
        let isFirstDisplay = !didHandleFirstDisplay
        didHandleFirstDisplay = true
        currentPageID = page
        currentPageIndex = page.pageIndex
        updateChrome()
        overlay.setCounter(
            current: currentPageIndex + 1,
            total: currentPageCount,
            visible: !isChromeVisible && settings.showPageNumber,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        )
        // VoiceOver page-turn announcement at settle (item 8; pager and strip both land here).
        if UIAccessibility.isVoiceOverRunning, isFirstDisplay || !samepage {
            UIAccessibility.post(notification: .announcement,
                                 argument: YKRText("Page") + " \(currentPageIndex + 1) / \(max(1, currentPageCount))")
        }
        if !isRebuilding, isFirstDisplay || !samepage,
           isChromeVisible, !suppressAutoHide, !settings.isWebtoonMode {
            scheduleChromeAutoHide(page: page)
        }
        refreshPrefetch()
        if pageSource.cachedImage(for: page) != nil {
            pageDidRender(page)
        }
        if let view = activePageViews[page] {
            view.pageDidDisplay(
                forward: forward,
                settings: settings,
                isLandscape: view.bounds.width > view.bounds.height
            )
        }
    }

    func viewerDidRequest(_ region: YKReaderNavRegion, item: YKReaderItem) {
        hideHintIfNeeded()
        switch YKReaderTapZones.pageDirection(region, mode: settings.mode) {
        case .menu:
            toggleChrome()
        case .next:
            goToNextPage()
        case .prev:
            goToPreviousPage()
        case .left, .right:
            // A screen zone is resolved to next or prev before this switch.
            break
        }
    }

    func viewerDidLongPress(_ item: YKReaderItem, at point: CGPoint) {
        guard isChromeVisible || settings.longTap else { return }
        guard let page = item.pageID else { return }
        showPageActions(page, at: point)
    }

    func viewerDidActivate(_ transition: YKReaderTransition) {
        activate(transition)
    }

    func viewerDidChangeZoom(_ isZoomed: Bool) {
        // A zoomed page owns panning; the pager turns its own scrolling off.
    }

    /// Gallery: one page, fullscreen, swipe between pages, like the Photos viewer. The grid joins
    /// chapters, so the page itself decides the chapter: the tapped cell always opens as itself.
    func viewerDidOpenPreview(_ page: YKReaderPageID) {
        guard let chapter = chapters.first(where: { $0.id == page.chapterID }),
              let pages = pageLists[page.chapterID], !pages.isEmpty else { return }
        let ids = (0..<pages.count).map { YKReaderPageID(chapterID: page.chapterID, pageIndex: $0) }
        let start = min(max(0, page.pageIndex), pages.count - 1)
        let preview = YKGalleryPreviewController(
            pages: ids,
            startIndex: start,
            chapterTitle: chapter.name,
            pageSource: pageSource,
            style: imageStyle
        )
        present(preview, animated: true)
    }

    func viewerPageDidLoad(_ id: YKReaderPageID, size: CGSize) {
        noteSize(id, size)
    }

    func viewerDidScroll(by delta: CGFloat) {
        hideHintIfNeeded()
        if delta > 0, isChromeVisible {
            setChromeVisible(false, animated: true)
        } else if delta < 0, !isChromeVisible {
            setChromeVisible(true, animated: true)
        }
    }

    func viewerDidStopAutoScroll() {
        guard settings.autoScroll else { return }
        stopAutoScroll()
        setReaderFlag(false, key: YKReaderKey.autoScroll)
    }

    func viewerNeedsChapter(forward: Bool) {
        loadNeighbour(forward: forward)
    }

    /// Progress, flash and download-ahead wait until the page image is on screen.
    private func pageDidRender(_ id: YKReaderPageID) {
        guard id.chapterID == currentChapter?.id, id.pageIndex == currentPageIndex else { return }
        guard lastRecordedPageID != id else { return }
        lastRecordedPageID = id
        lastDisplayedPageID = id
        var entry = progress[id.chapterID] ?? YKChapterProgress()
        entry.page = id.pageIndex
        entry.pageCount = max(entry.pageCount, currentPageCount)
        progress[id.chapterID] = entry
        pageChanges += 1
        flashIfNeeded()
        scheduleProgress(page: id.pageIndex, pageCount: currentPageCount)
        maybeDownloadAhead()
    }

    // MARK: - Navigation

    private func goToNextPage() {
        hideHintIfNeeded()
        suppressAutoHide = false
        if let pager {
            _ = pager.advance()
        } else if let strip {
            strip.scrollPage(1)
        }
    }

    private func goToPreviousPage() {
        hideHintIfNeeded()
        suppressAutoHide = false
        if let pager {
            if pager.retreat() { return }
        } else if let strip {
            strip.scrollPage(-1)
        }
    }

    /// A chrome arrow opens page 1 of the adjacent chapter. Mihon `ChapterNavigator` then
    /// `moveToPageIndex(0)`. The arrow is disabled when that neighbour does not exist.
    private func goToChapter(offset: Int) {
        hideHintIfNeeded()
        let index = chapterIndex + offset
        guard chapters.indices.contains(index) else { return }
        // Gallery already holds the neighbour's pages, so an arrow scrolls the grid to them.
        if settings.mode == .gallery, let strip,
           let pages = pageLists[chapters[index].id], !pages.isEmpty {
            strip.show(pageID: YKReaderPageID(chapterID: chapters[index].id, pageIndex: 0))
            return
        }
        flushProgress()
        switchChapter(to: chapters[index], pageIndex: 0)
    }

    private func seek(toPage number: Int) {
        guard let chapter = currentChapter else { return }
        let count = currentPageCount
        guard count > 0 else { return }
        let pageIndex = min(max(0, number - 1), count - 1)
        suppressAutoHide = true
        let id = YKReaderPageID(chapterID: chapter.id, pageIndex: pageIndex)
        if let pager {
            pager.show(pageID: id, animated: false)
        } else if let strip {
            strip.show(pageID: id)
        }
        currentPageIndex = pageIndex
        currentPageID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.suppressAutoHide = false
        }
    }

    private func activate(_ transition: YKReaderTransition) {
        guard let destination = destinationChapter(for: transition) else {
            setChromeVisible(true, animated: true)
            return
        }
        flushProgress()
        switchChapter(to: destination, pageIndex: transition.isNext ? 0 : nil, atLastPage: !transition.isNext)
    }

    /// Moves to a page of an adjacent chapter that the viewer already scrolled into.
    private func adopt(_ page: YKReaderPageID) {
        guard let index = chapters.firstIndex(where: { $0.id == page.chapterID }),
              let count = pageLists[page.chapterID]?.count, count > 0 else { return }
        guard index != chapterIndex else { return }
        flushProgress()
        chapterIndex = index
        didCompleteChapter = false
        didRequestDownloadAhead = false
        currentPageIndex = min(page.pageIndex, count - 1)
        currentPageID = YKReaderPageID(chapterID: page.chapterID, pageIndex: currentPageIndex)
        updateChrome()
        lastRecordedPageID = nil
        preloadAdjacent()
        refreshPrefetch()
    }

    private func switchChapter(to chapter: YKChapter, pageIndex: Int?, atLastPage: Bool = false) {
        guard let index = chapters.firstIndex(where: { $0.id == chapter.id }) else { return }
        chapterIndex = index
        didCompleteChapter = false
        didRequestDownloadAhead = false
        Task { [weak self] in
            guard let self else { return }
            do {
                let pages: [String]
                if let loaded = self.pageLists[chapter.id] {
                    pages = loaded
                } else {
                    pages = try await self.pageSource.loadPageList(chapter: chapter)
                    guard !pages.isEmpty else { throw YKReaderError.emptyPageList }
                    self.pageLists[chapter.id] = pages
                }
                let target: Int
                if atLastPage {
                    target = pages.count - 1
                } else if let pageIndex {
                    target = pageIndex
                } else {
                    // Mihon ChapterLoader resumes lastPageRead for any unread chapter.
                    target = self.resumePageIndex(for: chapter, pageCount: pages.count)
                }
                let clamped = min(max(0, target), pages.count - 1)
                self.currentPageIndex = clamped
                self.currentPageID = YKReaderPageID(chapterID: chapter.id, pageIndex: clamped)
                self.rebuildItems(keeping: self.currentPageID)
                if let id = self.currentPageID {
                    self.pager?.show(pageID: id, animated: false)
                    self.strip?.show(pageID: id)
                }
                self.updateChrome()
                self.lastRecordedPageID = nil
                self.preloadAdjacent()
                self.refreshPrefetch()
            } catch {
                self.setChromeVisible(true, animated: true)
                self.showTransientMessage(self.message(for: error))
            }
        }
    }

    private func destinationChapter(for transition: YKReaderTransition) -> YKChapter? {
        // The transition's anchor, never chapterIndex ± 1: after `adopt` moves the current
        // chapter inside the same feed, index math resolves a stale transition view (already
        // labelled for its anchor) to the wrong neighbour.
        YKReaderFeed.destinationChapter(for: transition, in: chapters)
    }

    private func preload(destination transition: YKReaderTransition) {
        guard let chapter = destinationChapter(for: transition), pageLists[chapter.id] == nil else { return }
        adjacentTask?.cancel()
        adjacentTask = Task { [weak self] in
            guard let self else { return }
            guard let pages = try? await self.pageSource.loadPageList(chapter: chapter), !pages.isEmpty else { return }
            guard !Task.isCancelled else { return }
            self.pageLists[chapter.id] = pages
            self.rebuildItems(keeping: self.currentPageID)
        }
    }

    /// Gallery: the grid reached an end, so load that neighbour now and extend the list.
    private func loadNeighbour(forward: Bool) {
        let index = chapterIndex + (forward ? 1 : -1)
        guard chapters.indices.contains(index) else { return }
        let chapter = chapters[index]
        guard pageLists[chapter.id] == nil else { return }
        guard neighbourTask == nil else { return }
        neighbourTask = Task { [weak self] in
            guard let self else { return }
            defer { self.neighbourTask = nil }
            guard let pages = try? await self.pageSource.loadPageList(chapter: chapter),
                  !pages.isEmpty, !Task.isCancelled else { return }
            self.pageLists[chapter.id] = pages
            self.rebuildItems(keeping: self.currentPageID)
        }
    }

    private func preloadAdjacent() {
        // Gallery scrolls into the neighbours, so it needs their page lists like every strip mode.
        // A running load is never cancelled here: a cancel used to drop the list it had already
        // fetched, and the grid then stayed one chapter long.
        guard adjacentTask == nil else { return }
        adjacentTask = Task { [weak self] in
            guard let self else { return }
            defer { self.adjacentTask = nil }
            for offset in [-1, 1] {
                let index = self.chapterIndex + offset
                guard self.chapters.indices.contains(index) else { continue }
                let chapter = self.chapters[index]
                guard self.pageLists[chapter.id] == nil else { continue }
                guard let pages = try? await self.pageSource.loadPageList(chapter: chapter), !pages.isEmpty else { continue }
                guard !Task.isCancelled else { return }
                self.pageLists[chapter.id] = pages
                // One neighbour is enough to extend the grid, so it rebuilds on each list, not
                // at the end: a cancelled second call used to leave the list loaded but not drawn.
                self.rebuildItems(keeping: self.currentPageID)
            }
        }
    }

    // MARK: - Prefetch

    private func refreshPrefetch() {
        guard let chapter = currentChapter else { return }
        let count = currentPageCount
        guard count > 0 else { return }
        let ahead = !settings.loadAheadOnlyOverWiFi || YKReaderNetwork.shared.allowsLoadAhead
        guard let window = YKReaderPrefetchWindow.range(
            current: currentPageIndex,
            pageCount: count,
            allowsAhead: ahead
        ) else { return }
        let ids = window.map { YKReaderPageID(chapterID: chapter.id, pageIndex: $0) }
        pageSource.prefetch(ids, style: imageStyle)
    }

    // MARK: - Progress and completion

    private func scheduleProgress(page: Int, pageCount: Int) {
        guard !settings.incognito else { return }
        guard let chapter = currentChapter, pageCount > 0 else { return }
        progressTask?.cancel()
        let isLast = page >= pageCount - 1
        if isLast {
            saveProgress(chapter: chapter, page: page, pageCount: pageCount)
            complete(chapter: chapter)
            return
        }
        progressTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(YoushikiPolicy.progressSaveDebounce))
            guard !Task.isCancelled, let self else { return }
            self.saveProgress(chapter: chapter, page: page, pageCount: pageCount)
        }
    }

    private func saveProgress(chapter: YKChapter, page: Int, pageCount: Int) {
        guard !settings.incognito else { return }
        let seconds = drainReadingSeconds()
        let manga = self.manga
        Task { [context] in
            do {
                try await context.reading.record(
                    manga: manga,
                    chapter: chapter,
                    page: page,
                    pageCount: pageCount,
                    seconds: seconds,
                    incognito: false
                )
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            } catch {
                // A failed write keeps the in-memory page; the next page change retries.
            }
        }
    }

    private func flushProgress() {
        progressTask?.cancel()
        progressTask = nil
        guard isStarted, !settings.incognito, let chapter = currentChapter, currentPageCount > 0 else { return }
        guard let displayed = lastDisplayedPageID, displayed.chapterID == chapter.id else { return }
        saveProgress(chapter: chapter, page: displayed.pageIndex, pageCount: currentPageCount)
    }

    /// Mihon marks the chapter read, syncs tracking per policy, marks duplicates and queues deletes.
    private func complete(chapter: YKChapter) {
        guard !settings.incognito, !didCompleteChapter else { return }
        didCompleteChapter = true
        var completed = progress[chapter.id] ?? YKChapterProgress()
        completed.isRead = true
        completed.page = max(completed.page, currentPageIndex)
        completed.pageCount = max(completed.pageCount, currentPageCount)
        progress[chapter.id] = completed
        let isBookmarked = bookmarked.contains(chapter.id)
        let categories = categoryIDs
        let manga = self.manga
        let context = self.context
        let duplicates = duplicateChapters(of: chapter)
        let slots = settings.removeAfterReadSlots
        let chapterIndexSnapshot = chapterIndex
        let chapterList = chapters
        let policy = settings.autoUpdateOnMarkRead.uppercased()
        let autoTrack = settings.autoUpdateTrack
        let markDuplicates = settings.markDuplicateReadChapterRead.contains("existing")

        // Never block the page turn: all persistence runs on its own task.
        Task { [weak self] in
            if markDuplicates {
                try? await context.reading.markRead(chapters: duplicates, isRead: true)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            }
            try? await context.downloads.deleteAfterRead(
                manga: manga,
                chapter: chapter,
                isBookmarked: isBookmarked,
                categoryIDs: categories,
                trigger: .markedRead
            )
            if let target = YKReaderDownloadPolicy.slotTarget(
                index: chapterIndexSnapshot, slots: slots, chapters: chapterList) {
                let targetRead = (try? await context.reading.snapshot())?.progress[target.id]?.isRead ?? false
                if targetRead {
                    try? await context.downloads.deleteAfterRead(
                        manga: manga,
                        chapter: target,
                        isBookmarked: (try? await context.reading.snapshot())?.progress[target.id]?.isBookmarked ?? false,
                        categoryIDs: categories,
                        trigger: .readSlots
                    )
                }
            }
            guard autoTrack, policy != "NEVER" else { return }
            if policy == "ASK" {
                self?.askTracking(chapter: chapter)
            } else {
                try? await context.tracking.record(manga: manga, chapter: chapter, manual: false)
            }
        }
    }

    private func askTracking(chapter: YKChapter) {
        _ = YKAlert.present(
            title: YKRText("Update tracking?"),
            message: YKRText("Mark chapter as read on connected services?"),
            actions: [
                YKAlertAction(YKRText("Not now"), style: .cancel) {},
                YKAlertAction(YKRText("Update"), style: .default) { [context = self.context, manga = self.manga] in
                    Task { try? await context.tracking.record(manga: manga, chapter: chapter, manual: true) }
                },
            ],
            from: view
        )
    }

    private func duplicateChapters(of chapter: YKChapter) -> [YKChapter] {
        guard YKReaderChapterOrder.isRecognizedNumber(chapter) else { return [] }
        return chapters.filter {
            $0.id != chapter.id
                && YKReaderChapterOrder.isRecognizedNumber($0)
                && $0.number == chapter.number
        }
    }

    private func maybeDownloadAhead() {
        let amount = settings.autoDownloadWhileReading
        guard amount > 0, !didRequestDownloadAhead else { return }
        guard currentPageCount > 0,
              Double(currentPageIndex + 1) / Double(currentPageCount) > 0.25 else { return }
        guard chapterIndex + 1 < chapters.count else { return }
        // Start the chain too: the next chapter downloads while the current one is open, not only
        // when the next one already had a file. Chapters with a file are skipped.
        let targets = YKReaderDownloadPolicy.ahead(
            after: chapterIndex, chapters: chapters, amount: amount,
            isDownloaded: { pageSource.isDownloaded(chapterID: $0.id) })
        guard !targets.isEmpty else { return }
        didRequestDownloadAhead = true
        let manga = self.manga
        Task { [context] in
            try? await context.downloads.enqueue(manga: manga, chapters: targets)
            NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
        }
    }

    // MARK: - Reading clock

    private func startReadingClock() {
        guard timeMark == nil else { return }
        timeMark = CACurrentMediaTime()
    }

    private func pauseReadingClock() {
        _ = drainReadingSeconds()
        timeMark = nil
    }

    private func drainReadingSeconds() -> Double {
        guard let mark = timeMark else { return 0 }
        let now = CACurrentMediaTime()
        let delta = max(0, now - mark)
        timeMark = now
        sessionSeconds += delta
        let drained = sessionSeconds
        sessionSeconds = 0
        return drained
    }

    // MARK: - Chrome and theme

    private func applyTheme() {
        view.backgroundColor = settings.readerBackground
        pageContainer.backgroundColor = settings.readerBackground
        chrome.updateTheme(background: settings.readerBackground)
        applyChromeToolbar()
        let ink = YKReaderPalette.ink(on: settings.readerBackground)
        loadingLabel.textColor = ink
        loadingSpinner.color = ink
        chrome.setCropOn(settings.mode.isWebtoon ? settings.cropBordersWebtoon : settings.cropBorders)
        chrome.setTitles(manga: manga.title, chapter: currentChapter?.name ?? initialChapter.name)
        chrome.setBookmarked(currentChapter.map { bookmarked.contains($0.id) } ?? false)
        overlay.setCounter(
            current: currentPageIndex + 1,
            total: max(1, currentPageCount),
            visible: !isChromeVisible && settings.showPageNumber,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        )
    }

    /// The bottom bar is one viewer-wide control, so it follows the global keys that the sheet and
    /// Settings show. A stale per-series override must not replace the chosen layout. Classic
    /// ignores the button list.
    private func applyChromeToolbar() {
        let stored = context.preferences.int(
            YKReaderKey.bottomToolbar,
            default: YKReaderBottomToolbar.classic.rawValue
        )
        let layout = YKReaderBottomToolbar(rawValue: stored) ?? .classic
        let buttons: [YKReaderToolbarButton]
        switch layout {
        case .classic:
            buttons = []
        case .compact:
            buttons = YKReaderToolbarButton.compact
        case .custom:
            buttons = YKReaderSettings.toolbarButtons(
                context.preferences.strings(YKReaderKey.bottomToolbarButtons, default: [])
            )
        }
        chrome.applyToolbar(layout: layout, buttons: buttons)
    }

    private func updateChrome() {
        chrome.setPages(current: currentPageIndex + 1, total: max(1, currentPageCount))
        chrome.setSeekAvailable(currentPageCount > 1)
        chrome.setRightToLeft(settings.mode.isRightToLeft)
        chrome.setChapterNavigation(canGoPrevious: chapterIndex > 0,
                                    canGoNext: chapterIndex + 1 < chapters.count)
        // The gallery is the navigation: no page seek and no chapter arrows.
        chrome.setPageControlsHidden(settings.mode == .gallery)
        chrome.setBookmarked(currentChapter.map { bookmarked.contains($0.id) } ?? false)
        chrome.setTitles(manga: manga.title, chapter: currentChapter?.name ?? initialChapter.name)
        overlay.setCounter(
            current: currentPageIndex + 1,
            total: max(1, currentPageCount),
            visible: !isChromeVisible && settings.showPageNumber,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        )
        pageContainer.accessibilityLabel = YKRText("Page") + " \(currentPageIndex + 1) / \(max(1, currentPageCount))"
        pageContainer.accessibilityValue = currentChapter?.name
        pageContainer.accessibilityCustomActions = accessibilityActions()
    }

    private func showChromeIfNeeded() {
        setChromeVisible(true, animated: false)
    }

    private func toggleChrome() {
        hideHintIfNeeded()
        setChromeVisible(!isChromeVisible, animated: true)
    }

    /// Auto-hide waits out a 0.8 s grace after the chrome was manually shown (item 6),
    /// so a freshly opened chapter does not lose its bars before the reader can aim.
    private func scheduleChromeAutoHide(page: YKReaderPageID) {
        chromeAutoHideWork?.cancel()
        let elapsed = chromeShownAt.map { Date().timeIntervalSince($0) } ?? .greatestFiniteMagnitude
        let delay = max(0, 0.8 - elapsed)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isChromeVisible, self.currentPageID == page else { return }
            self.setChromeVisible(false, animated: true)
        }
        chromeAutoHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func setChromeVisible(_ visible: Bool, animated: Bool) {
        chromeAutoHideWork?.cancel()
        chromeAutoHideWork = nil
        if visible { chromeShownAt = Date() }
        isChromeVisible = visible
        chrome.setVisible(visible, animated: animated, fullscreen: settings.fullscreen)
        chrome.layoutIfNeeded()
        updateGalleryInsets()
        chrome.setPages(current: currentPageIndex + 1, total: max(1, currentPageCount))
        overlay.setCounter(
            current: currentPageIndex + 1,
            total: max(1, currentPageCount),
            visible: !visible && settings.showPageNumber,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        )
        setNeedsStatusBarAppearanceUpdate()
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }

    /// Gallery mode only: the grid clears the bars while they are on screen, and uses the whole
    /// screen while they are hidden.
    private func updateGalleryInsets() {
        guard let strip else { return }
        strip.chromeInsets = settings.mode == .gallery && isChromeVisible
            ? chrome.reservedInsets : .zero
    }

    private func showLoading(_ visible: Bool) {
        loadingView.isHidden = !visible
        if visible {
            loadingSpinner.startAnimating()
        } else {
            loadingSpinner.stopAnimating()
        }
    }

    /// The chapter's own page on the source site. A video-only post has no page list, so this is
    /// the only way to watch it: the site's player runs in the app's web sheet.
    private func chapterWebURL() -> URL? {
        guard manga.sourceID != "local", manga.stableSourceID != "0" else { return nil }
        let chapter = chapters.indices.contains(chapterIndex) ? chapters[chapterIndex] : nil
        let raw = (chapter?.url.isEmpty == false) ? (chapter?.url ?? "") : manga.url
        guard !raw.isEmpty else { return nil }
        if let url = URL(string: raw), url.scheme != nil { return url }
        let base = YKSourcesCache.load(paths: context.paths)?.sources
            .first { $0.id == manga.sourceID }?.baseURL
        guard let base, let baseURL = URL(string: base) else { return nil }
        return URL(string: raw, relativeTo: baseURL)?.absoluteURL
    }

    private func presentChapterWeb() {
        guard let url = chapterWebURL() else { return }
        YKSheetController.present(YKWebSheet(title: manga.title, url: url), from: self)
    }

    private func showFailure(_ message: String, retry: @escaping () -> Void) {
        showLoading(false)
        chrome.isHidden = true
        failureView?.removeFromSuperview()
        let webURL = chapterWebURL()
        let view = YKEmptyStateView(
            symbol: "exclamationmark.triangle",
            title: YKRText("This chapter did not load"),
            body: message,
            actionTitle: webURL == nil ? YKRText("Retry") : YKText("Open page"),
            action: { [weak self] in
                self?.failureView?.removeFromSuperview()
                self?.failureView = nil
                if webURL != nil {
                    self?.presentChapterWeb()
                } else {
                    retry()
                }
            }
        )
        view.frame = self.view.bounds
        self.view.addSubview(view)
        failureView = view
        UIAccessibility.post(notification: .screenChanged, argument: view)
    }

    private func showTransientMessage(_ text: String) {
        chrome.showToast(text, ink: YKReaderPalette.ink(on: settings.readerBackground))
    }

    private func showPageActions(_ page: YKReaderPageID, at point: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        let items = [
            YKMenuItem(YKRText("Save image"), icon: UIImage(systemName: "square.and.arrow.down")) { [weak self] in
                self?.saveImage(page)
            },
            YKMenuItem(YKRText("Share image"), icon: UIImage(systemName: "square.and.arrow.up")) { [weak self] in
                self?.shareImage(page)
            },
            YKMenuItem(YKRText("Copy image"), icon: UIImage(systemName: "doc.on.doc")) { [weak self] in
                self?.copyImage(page)
            },
            YKMenuItem(YKRText("Set as cover"), icon: UIImage(systemName: "photo")) { [weak self] in
                self?.setAsCover(page)
            },
        ]
        // The card hangs beside the finger, not at the screen edge.
        let bounds = pageContainer.bounds
        let anchor = CGRect(
            x: bounds.width * min(max(point.x, 0), 1) - 1,
            y: bounds.height * min(max(point.y, 0), 1) - 1,
            width: 2, height: 2)
        YKMenu.present(items, from: pageContainer, rect: anchor)
    }

    private func loadWebBaseURL() {
        Task { [weak self] in
            guard let self, !self.manga.sourceID.isEmpty else { return }
            guard let sources = try? await YKEngineAPI.sources(paths: self.context.paths),
                  let source = sources.first(where: { $0.id == self.manga.sourceID }),
                  let base = URL(string: source.baseURL), base.host != nil else { return }
            self.webBaseURL = base
        }
    }

    /// Resolves the chapter page, or the title page, against the source base URL. A source may
    /// answer with a relative path, so a bare URL string is not enough.
    private func webTarget(_ chapter: YKChapter) -> URL? {
        for candidate in [chapter.url, chapter.mangaURL] {
            let text = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if let url = URL(string: text), let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https", url.host != nil {
                return url
            }
            if let base = webBaseURL,
               let url = URL(string: text, relativeTo: base)?.absoluteURL,
               let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
               url.host != nil {
                return url
            }
        }
        return nil
    }

    private func showMoreMenu() {
        var items: [YKMenuItem] = [
            YKMenuItem(YKRText("Chapters"), icon: UIImage(systemName: "list.bullet")) { [weak self] in
                self?.showChapterNavigator()
            },
            YKMenuItem(
                currentChapter.map { bookmarked.contains($0.id) } == true ? YKRText("Remove bookmark") : YKRText("Bookmark chapter"),
                icon: UIImage(systemName: "bookmark")
            ) { [weak self] in
                self?.toggleBookmark()
            },
            YKMenuItem(YKRText("Reader settings"), icon: UIImage(systemName: "slider.horizontal.3")) { [weak self] in
                self?.showSettings(tab: 1)
            },
            YKMenuItem(YKRText("Tap zone map"), icon: UIImage(systemName: "rectangle.split.3x1")) { [weak self] in
                self?.showTapHint()
            },
            YKMenuItem(YKRText("Share chapter"), icon: UIImage(systemName: "square.and.arrow.up")) { [weak self] in
                self?.shareChapter()
            },
        ]
        if let chapter = currentChapter, let url = webTarget(chapter) {
            items.insert(
                YKMenuItem(YKRText("Open in web view", key: "action_open_in_web_view"),
                           icon: UIImage(systemName: "safari.fill")) { [weak self] in
                    guard let self else { return }
                    self.navigationController?.pushViewController(
                        YKSourceWebViewController(urlString: url.absoluteString,
                                                  title: chapter.name.isEmpty
                                                      ? YKRText("Chapter") : chapter.name),
                        animated: true)
                },
                at: 4
            )
            items.insert(
                YKMenuItem(YKRText("Open in browser"), icon: UIImage(systemName: "safari")) { [weak self] in
                    self?.openInBrowser(url)
                },
                at: 4
            )
        }
        if settings.mode.isWebtoon {
            items.append(YKMenuItem(
                settings.autoScroll ? YKRText("Stop auto scroll") : YKRText("Auto scroll"),
                icon: UIImage(systemName: "arrow.down.to.line"),
                isChecked: settings.autoScroll
            ) { [weak self] in
                guard let self else { return }
                self.setReaderFlag(!self.settings.autoScroll, key: YKReaderKey.autoScroll)
            })
        }
        if let previous = previousUnreadChapter {
            items.append(YKMenuItem(YKRText("Mark previous chapter read"), icon: UIImage(systemName: "checkmark.circle")) { [weak self] in
                self?.markRead(previous)
            })
        }
        if let chapter = currentChapter, pageSource.isDownloaded(chapterID: chapter.id) {
            items.append(YKMenuItem(
                YKRText("Delete download"),
                icon: UIImage(systemName: "trash"),
                isDestructive: true
            ) { [weak self] in
                self?.deleteDownload(chapter)
            })
        }
        YKMenu.present(items, from: chrome.anchorView(.more) ?? chrome)
    }

    /// The chapter before this one, only when it is not read yet.
    private var previousUnreadChapter: YKChapter? {
        guard chapterIndex > 0 else { return nil }
        let previous = chapters[chapterIndex - 1]
        return progress[previous.id]?.isRead == true ? nil : previous
    }

    private func markRead(_ chapter: YKChapter) {
        let context = self.context
        Task { [weak self] in
            do {
                try await context.reading.markRead(chapters: [chapter], isRead: true)
                guard let self else { return }
                var entry = self.progress[chapter.id] ?? YKChapterProgress()
                entry.isRead = true
                self.progress[chapter.id] = entry
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.showTransientMessage(YKRText("Previous chapter marked read"))
            } catch {
                self?.showNotice(error.localizedDescription, title: YKRText("Chapter not marked read"))
            }
        }
    }

    private func deleteDownload(_ chapter: YKChapter) {
        let context = self.context
        Task { [weak self] in
            do {
                try await context.downloads.remove(chapterIDs: [chapter.id])
                guard let self else { return }
                self.pageSource.forgetDownload(chapterID: chapter.id)
                // Re-resolve the page list from the source, so the rest of the chapter stays readable.
                _ = try? await self.pageSource.loadPageList(chapter: chapter)
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                self.showTransientMessage(YKRText("Download deleted"))
            } catch {
                self?.showNotice(error.localizedDescription, title: YKRText("Download not deleted"))
            }
        }
    }

    /// Writes a reader flag where the current scope reads it: the series override when one
    /// exists, the global preference otherwise. Global writes notify and reload on their own.
    private func setReaderFlag(_ value: Bool, key: String) {
        if mangaOptions[key] != nil {
            var options = mangaOptions
            options[key] = .bool(value)
            persistReaderOptions(options)
        } else {
            context.preferences.set(value, for: key)
        }
    }

    private func showSettings(tab: Int) {
        // The categories and the source name feed the mode chain's scope picker.
        let ordered = categories.sorted { $0.order < $1.order }
        let modeContext = YKReaderSettingsSheet.ModeContext(
            categories: ordered.filter { categoryIDs.contains($0.id) }.map { ($0.id, $0.name) },
            categoryValues: Dictionary(
                ordered.compactMap { category in category.readingMode.map { (category.id, $0) } },
                uniquingKeysWith: { first, _ in first }),
            sourceName: manga.sourceName ?? "",
            writeCategory: { [weak self] id, raw in self?.writeCategoryMode(id: id, raw: raw) }
        )
        let sheet = YKReaderSettingsSheet(
            preferences: context.preferences,
            manga: manga,
            settings: settings,
            mangaOptions: mangaOptions,
            initialTab: tab,
            modeContext: modeContext
        ) { [weak self] options in
            self?.persistReaderOptions(options)
        }
        // Card choices toast on the reader once the settings sheet clears (item 11):
        // the chrome toast sits behind the sheet while it is up.
        sheet.onCardSelection = { [weak self] text in self?.pendingCardToast = text }
        sheet.onSheetDismissed = { [weak self] in
            guard let self, let text = pendingCardToast else { return }
            pendingCardToast = nil
            showTransientMessage(text)
        }
        YKSheetController.present(sheet, from: self)
    }

    /// Writes a category's reader mode and reloads the viewer with the new chain.
    private func writeCategoryMode(id: String, raw: Int) {
        Task { [weak self] in
            guard let self else { return }
            try? await self.context.reading.update { state in
                guard let index = state.categories.firstIndex(where: { $0.id == id }) else { return }
                state.categories[index].readingMode = raw == 0 ? nil : raw
            }
            self.categories = (try? await self.context.reading.snapshot())?.categories ?? self.categories
            self.mangaOptions = YKReaderModeResolver.apply(
                mangaOptions: self.mangaOptions,
                categoryIDs: self.categoryIDs,
                categories: self.categories,
                sourceID: self.manga.sourceID,
                preferences: self.context.preferences)
            self.settings = YKReaderSettings.load(
                preferences: self.context.preferences,
                mangaOptions: self.mangaOptions,
                manga: self.manga)
            self.installViewer()
        }
    }

    /// Saves the reader keys the sheet changed, then reloads and applies them.
    /// The global scope changes no series key, so it only reloads and applies.
    private func persistReaderOptions(_ options: [String: YKValue]) {
        let changed = YKReaderKey.perSeriesKeys.compactMap { key -> (key: String, value: YKValue?)? in
            options[key] == mangaOptions[key] ? nil : (key, options[key])
        }
        for change in changed {
            mangaOptions[change.key] = change.value
        }
        guard !changed.isEmpty else {
            applyCurrentPreferences()
            return
        }
        let mangaID = manga.id
        let context = self.context
        Task { [weak self] in
            do {
                try await context.reading.update { state in
                    var stored = state.mangaOptions[mangaID] ?? [:]
                    for change in changed {
                        stored[change.key] = change.value
                    }
                    state.mangaOptions[mangaID] = stored.isEmpty ? nil : stored
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self?.applyCurrentPreferences()
            } catch {
                self?.showNotice(error.localizedDescription, title: YKRText("Setting not saved"))
            }
        }
    }

    private func showOrientationMenu() {
        let orientations = YKReaderOrientation.allCases
        let items = orientations.map { orientation in
            YKMenuItem(
                orientation.displayName,
                icon: nil,
                isChecked: orientation == settings.orientation
            ) { [weak self] in
                guard let self else { return }
                var options = self.mangaOptions
                options[YKReaderKey.mangaOrientation] = .int(orientation.rawValue)
                self.persistReaderOptions(options)
                self.settings.orientation = orientation
                self.applyOrientation()
                self.setChromeVisible(true, animated: false)
            }
        }
        YKMenu.present(items, from: chrome.anchorView(.rotation) ?? chrome)
    }

    private func toggleCrop() {
        let isWebtoon = settings.mode.isWebtoon
        let key = isWebtoon ? YKReaderKey.cropBordersWebtoon : YKReaderKey.cropBorders
        let next = !(isWebtoon ? settings.cropBordersWebtoon : settings.cropBorders)
        if mangaOptions[key] != nil {
            // A series override masks the global key, so the toggle updates the override.
            var options = mangaOptions
            options[key] = .bool(next)
            persistReaderOptions(options)
        } else {
            context.preferences.set(next, for: key)
        }
        if isWebtoon {
            settings.cropBordersWebtoon = next
        } else {
            settings.cropBorders = next
        }
        applyPageSettings()
        chrome.setCropOn(next)
        showTransientMessage(next ? YKRText("Crop borders on") : YKRText("Crop borders off"))
    }

    private func toggleBookmark() {
        guard let chapter = currentChapter else { return }
        let next = !bookmarked.contains(chapter.id)
        if next { bookmarked.insert(chapter.id) } else { bookmarked.remove(chapter.id) }
        chrome.setBookmarked(next)
        let context = self.context
        Task {
            try? await context.reading.setBookmarked(chapters: [chapter], isBookmarked: next)
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
        }
    }

    private func openDetail() {
        let controller = YKMangaDetailViewController(
            context: context,
            sourceID: manga.sourceID,
            mangaURL: manga.url,
            seed: manga
        )
        navigationController?.pushViewController(controller, animated: true)
    }

    private func shareChapter() {
        guard let chapter = currentChapter else { return }
        var text = "\(manga.title) – \(chapter.name)"
        // A relative chapter path resolves against the source site, as the web items do.
        if let url = webTarget(chapter) {
            text += "\n\(url.absoluteString)"
        }
        let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = chrome
        controller.popoverPresentationController?.sourceRect = CGRect(
            x: chrome.bounds.midX, y: chrome.bounds.midY, width: 1, height: 1)
        present(controller, animated: true)
    }

    private func openInBrowser(_ url: URL) {
        UIApplication.shared.open(url)
    }

    // MARK: - Page actions

    private func saveImage(_ page: YKReaderPageID) {
        Task { [weak self] in
            guard let self else { return }
            guard let file = await self.pageSource.localFile(for: page) ?? self.temporaryFile(for: page) else {
                self.showNotice(YKRText("This page has no local file yet."), title: YKRText("Save failed"))
                return
            }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                self.showNotice(YKRText("Allow adding photos in Settings to save pages."), title: YKRText("Save failed"))
                return
            }
            let export = self.exportedFile(for: page, original: file)
            do {
                try await Self.addPhoto(fileURL: export)
                self.showTransientMessage(YKRText("Image saved"))
            } catch {
                self.showNotice(error.localizedDescription, title: YKRText("Save failed"))
            }
        }
    }

    /// Photos runs the change block on its own queue. Keep the block out of the main actor, or
    /// the Swift 6 runtime traps on the isolation check (EXC_BREAKPOINT in _swift_task_checkIsolatedSwift).
    nonisolated private static func addPhoto(fileURL: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, fileURL: fileURL, options: nil)
        }
    }

    private func shareImage(_ page: YKReaderPageID) {
        Task { [weak self] in
            guard let self else { return }
            guard let file = await self.pageSource.localFile(for: page) ?? self.temporaryFile(for: page) else {
                self.showNotice(YKRText("This page has no local file yet."), title: YKRText("Share failed"))
                return
            }
            let export = self.exportedFile(for: page, original: file)
            let controller = UIActivityViewController(activityItems: [export], applicationActivities: nil)
            if let popover = controller.popoverPresentationController {
                popover.sourceView = self.pageContainer
                popover.sourceRect = CGRect(x: self.pageContainer.bounds.midX, y: self.pageContainer.bounds.midY, width: 1, height: 1)
            }
            self.present(controller, animated: true)
        }
    }

    private func copyImage(_ page: YKReaderPageID) {
        Task { [weak self] in
            guard let self else { return }
            let image = self.pageSource.cachedImage(for: page)
            guard let image else {
                self.showNotice(YKRText("This page is not loaded yet."), title: YKRText("Copy failed"))
                return
            }
            UIPasteboard.general.image = image
            self.showTransientMessage(YKRText("Image copied"))
        }
    }

    private func setAsCover(_ page: YKReaderPageID) {
        Task { [weak self] in
            guard let self else { return }
            guard let file = await self.pageSource.localFile(for: page) ?? self.temporaryFile(for: page) else {
                self.showNotice(YKRText("This page has no local file yet."), title: YKRText("Cover failed"))
                return
            }
            do {
                try await self.context.images.setCustomCover(mangaID: self.manga.id, sourceURL: file)
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.showTransientMessage(YKRText("Cover updated"))
            } catch {
                self.showNotice(error.localizedDescription, title: YKRText("Cover failed"))
            }
        }
    }

    private func temporaryFile(for page: YKReaderPageID) -> URL? {
        guard let image = pageSource.cachedImage(for: page),
              let data = image.jpegData(compressionQuality: 0.95) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("reader-page-\(abs(page.pageIndex))-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// The file to save or share. With the watermark setting on it is a temporary copy with a
    /// small title mark. The on-screen page and the source file stay unchanged.
    private func exportedFile(for page: YKReaderPageID, original: URL) -> URL {
        // Photos accepts HEIC, JPEG and PNG. A cached page can be WebP, so always re-encode.
        guard let image = pageSource.cachedImage(for: page) ?? UIImage(contentsOfFile: original.path) else {
            return original
        }
        let output = settings.imageWatermark
            ? (Self.watermarked(image, title: manga.title) ?? image)
            : image
        guard let data = output.jpegData(compressionQuality: 0.95) else { return original }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("reader-page-export-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return original
        }
    }

    /// Draws the manga title in the bottom corner of the exported copy only.
    private static func watermarked(_ image: UIImage, title: String) -> UIImage? {
        guard !title.isEmpty, image.size.width > 0, image.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(at: .zero)
            let text = title as NSString
            let fontSize = max(10, image.size.width * 0.025)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9),
            ]
            let textSize = text.size(withAttributes: attributes)
            let padding = max(6, fontSize * 0.4)
            let margin = max(8, image.size.width * 0.02)
            let plate = CGRect(
                x: image.size.width - textSize.width - padding * 2 - margin,
                y: image.size.height - textSize.height - padding * 2 - margin,
                width: textSize.width + padding * 2,
                height: textSize.height + padding * 2
            )
            UIColor.black.withAlphaComponent(0.35).setFill()
            UIBezierPath(roundedRect: plate, cornerRadius: plate.height / 2).fill()
            text.draw(
                at: CGPoint(x: plate.minX + padding, y: plate.minY + padding),
                withAttributes: attributes
            )
        }
    }

    private func showNotice(_ message: String, title: String) {
        _ = YKAlert.present(
            title: title,
            message: message,
            actions: [YKAlertAction(YKRText("OK", key: "action_ok"), style: .cancel) {}],
            from: view
        )
    }

    // MARK: - Chapter navigator

    private func showChapterNavigator() {
        let view = YKReaderChapterNavigatorView(
            chapters: chapters,
            currentIndex: chapterIndex,
            readIDs: Set(progress.compactMap { $0.value.isRead ? $0.key : nil }),
            vertical: settings.verticalNavigatorModes.contains(settings.mode.rawValue),
            onLeft: settings.verticalNavigatorOnLeft,
            heightPercent: settings.verticalNavigatorHeight,
            rightToLeft: settings.mode.isRightToLeft,
            background: settings.readerBackground
        ) { [weak self] index in
            guard let self, self.chapters.indices.contains(index) else { return }
            self.dismissChapterNavigator()
            self.flushProgress()
            self.switchChapter(to: self.chapters[index], pageIndex: nil)
        } onDismiss: { [weak self] in
            self?.dismissChapterNavigator()
        }
        view.frame = self.view.bounds
        self.view.addSubview(view)
        navigator = view
    }

    private func dismissChapterNavigator() {
        navigator?.removeFromSuperview()
        navigator = nil
    }

    // MARK: - Reader extras

    @objc private func handleSwipeBack(_ gesture: UIPanGestureRecognizer) {
        let translation = max(0, gesture.translation(in: view).x)
        let width = max(1, view.bounds.width)
        let progress = min(1, translation / width)
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        switch gesture.state {
        case .changed:
            if reduceMotion {
                view.alpha = 1 - progress * 0.6
            } else {
                view.transform = CGAffineTransform(translationX: translation, y: 0)
            }
        case .ended, .cancelled:
            if progress > 0.3 || gesture.velocity(in: view).x > 800 {
                dismissBySwipe(reduceMotion: reduceMotion)
            } else {
                restoreAfterSwipe(reduceMotion: reduceMotion)
            }
        case .failed:
            restoreAfterSwipe(reduceMotion: reduceMotion)
        default:
            break
        }
    }

    private func dismissBySwipe(reduceMotion: Bool) {
        if reduceMotion {
            UIView.animate(withDuration: 0.2) {
                self.view.alpha = 0
            } completion: { [weak self] _ in
                MainActor.assumeIsolated { self?.finishSwipeDismiss() }
            }
        } else {
            UIView.animate(
                withDuration: 0.2,
                delay: 0,
                options: [.beginFromCurrentState, .curveEaseOut]
            ) {
                self.view.transform = CGAffineTransform(translationX: self.view.bounds.width, y: 0)
            } completion: { [weak self] _ in
                MainActor.assumeIsolated { self?.finishSwipeDismiss() }
            }
        }
    }

    private func finishSwipeDismiss() {
        view.transform = .identity
        view.alpha = 1
        closeReader(animated: false)
    }

    private func restoreAfterSwipe(reduceMotion: Bool) {
        if reduceMotion {
            UIView.animate(withDuration: 0.2) { self.view.alpha = 1 }
        } else {
            UIView.animate(
                withDuration: 0.25,
                delay: 0,
                usingSpringWithDamping: 0.85,
                initialSpringVelocity: 0.5,
                options: [.beginFromCurrentState, .allowUserInteraction],
                animations: {
                    self.view.transform = .identity
                },
                completion: nil
            )
        }
    }

    /// Starts or stops auto scroll from the stored flags. Webtoon and continuous only.
    private func applyAutoScroll() {
        guard settings.mode.isWebtoon, settings.autoScroll else {
            strip?.stopAutoScroll()
            autoScrollStopTask?.cancel()
            autoScrollStopTask = nil
            return
        }
        strip?.startAutoScroll(pointsPerSecond: settings.autoScrollPointsPerSecond)
        scheduleAutoScrollStop()
    }

    private func scheduleAutoScrollStop() {
        autoScrollStopTask?.cancel()
        let minutes = settings.autoScrollStopMinutes
        guard minutes > 0 else {
            autoScrollStopTask = nil
            return
        }
        autoScrollStopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled, let self else { return }
            self.stopAutoScroll()
            self.setReaderFlag(false, key: YKReaderKey.autoScroll)
        }
    }

    private func stopAutoScroll() {
        strip?.stopAutoScroll()
        autoScrollStopTask?.cancel()
        autoScrollStopTask = nil
    }

    // MARK: - Settings application

    @objc private func preferencesChanged() {
        let previous = settings
        // `load` resolves the mode and orientation from the series keys and viewerFlags.
        let updated = YKReaderSettings.load(
            preferences: context.preferences,
            mangaOptions: mangaOptions,
            manga: manga
        )
        settings = updated
        if previous.incognito && !updated.incognito {
            closeReader()
            return
        }
        if previous.mode != updated.mode {
            rebuildForModeChange()
        } else if previous.orientation != updated.orientation {
            applyOrientation()
        }
        if previous.theme != updated.theme || previous.fullscreen != updated.fullscreen
            || previous.drawUnderCutout != updated.drawUnderCutout {
            applyTheme()
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
            view.setNeedsLayout()
        }
        if previous.imageScaleType != updated.imageScaleType
            || previous.zoomStart != updated.zoomStart
            || previous.cropBorders != updated.cropBorders
            || previous.cropBordersWebtoon != updated.cropBordersWebtoon
            || previous.landscapeZoom != updated.landscapeZoom {
            applyPageSettings()
            chrome.setCropOn(settings.mode.isWebtoon ? settings.cropBordersWebtoon : settings.cropBorders)
        }
        if previous.usesDualPageSplit != updated.usesDualPageSplit
            || previous.usesDualPageRotate != updated.usesDualPageRotate
            || previous.dualPageInverted != updated.dualPageInverted
            || previous.dualPageRotateInverted != updated.dualPageRotateInverted {
            applyPageSettings()
            rebuildItems(keeping: currentPageID)
        }
        if previous.grayscale != updated.grayscale
            || previous.invertedColors != updated.invertedColors
            || previous.colorFilter != updated.colorFilter
            || previous.colorFilterValue != updated.colorFilterValue
            || previous.colorFilterMode != updated.colorFilterMode
            || previous.customBrightness != updated.customBrightness
            || previous.customBrightnessValue != updated.customBrightnessValue {
            applyBrightnessAndFilters()
        }
        if previous.showPageNumber != updated.showPageNumber {
            updateChrome()
        }
        // The bar reads the global keys, so apply it even when a series override masked a change.
        applyChromeToolbar()
        if previous.pageLayout != updated.pageLayout {
            // The pager rebuilds its slots and keeps the current page.
            pager?.applyPageLayout()
        }
        if previous.keepScreenOn != updated.keepScreenOn {
            applyKeepScreenOn()
        }
        if previous.alwaysShowChapterTransition != updated.alwaysShowChapterTransition {
            rebuildItems(keeping: currentPageID)
        }
        if previous.webtoonSidePadding != updated.webtoonSidePadding
            || previous.mode.insertsStripGaps != updated.mode.insertsStripGaps {
            strip?.setNeedsLayout()
        }
        if previous.activeTapLayout != updated.activeTapLayout
            || previous.activeTapInvert != updated.activeTapInvert {
            hideHintIfNeeded()
        }
        if previous.showStatusBar != updated.showStatusBar
            || previous.homeIndicatorAutoHide != updated.homeIndicatorAutoHide {
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
        }
        if previous.limitZoom != updated.limitZoom
            || previous.pinchZoom != updated.pinchZoom
            || previous.statusBarTapTop != updated.statusBarTapTop {
            pager?.applyZoomSettings()
            strip?.setNeedsLayout()
        }
        if previous.autoScroll != updated.autoScroll
            || previous.autoScrollSpeed != updated.autoScrollSpeed
            || previous.autoScrollStopMinutes != updated.autoScrollStopMinutes
            || previous.mode != updated.mode {
            applyAutoScroll()
        }
        if previous.holdToScroll != updated.holdToScroll || previous.mode != updated.mode {
            // The press allowance and the space bar both change with this flag.
            strip?.setNeedsLayout()
            reloadInputViews()
        }
    }

    private func applyCurrentPreferences() {
        preferencesChanged()
    }

    private func rebuildForModeChange() {
        flushProgress()
        let page = currentPageID
        installViewer()
        rebuildItems(keeping: page)
        applyTheme()
        // A mode change flips the slider direction and the two arrow labels.
        updateChrome()
        if let page {
            pager?.show(pageID: page, animated: false)
            strip?.show(pageID: page)
        }
        refreshPrefetch()
    }

    private func applyScaleTypeOnly() {
        pager?.applyScaleType()
        strip?.applyScaleType()
        for view in activePageViews.values {
            view.apply(scaleType: settings.imageScaleType, layout: pageContainer.bounds)
        }
    }

    private func applyPageSettings() {
        applyScaleTypeOnly()
        // Filters and rotation change the render cache key, so reload the visible pages.
        for (id, view) in activePageViews {
            loadImage(id, into: view)
        }
        for (id, view) in activeStripViews {
            loadStripImage(id, into: view)
        }
    }

    private func applyBrightnessAndFilters() {
        brightness?.apply(enabled: settings.customBrightness, value: settings.customBrightnessValue)
        for (id, view) in activePageViews {
            loadImage(id, into: view)
        }
        for (id, view) in activeStripViews {
            loadStripImage(id, into: view)
        }
    }

    private func applyOrientation() {
        setNeedsUpdateOfSupportedInterfaceOrientations()
        if #available(iOS 16.0, *) {
            guard let scene = view.window?.windowScene else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: Self.mask(for: settings.orientation)))
        }
    }

    private func applyKeepScreenOn() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
    }

    // MARK: - Flash and hints

    private func flashIfNeeded() {
        guard settings.flashOnPageChange, !UIAccessibility.isReduceMotionEnabled else { return }
        guard pageChanges % max(1, settings.flashInterval) == 0 else { return }
        overlay.flash(settings.flashColor, duration: Double(settings.flashDurationMilliseconds) / 1000)
    }

    private func enforceNewUserHint() {
        guard !hasShownNewUserHint else { return }
        hasShownNewUserHint = true
        if settings.navigationOverlayNewUser {
            context.preferences.set(false, for: YKReaderKey.navigationOverlayNewUser)
            showTapHint()
        } else if settings.navigationOverlayOnStart {
            showTapHint()
        }
    }

    private func showTapHint() {
        let layout = settings.activeTapLayout
        guard layout != .disabled else {
            showTransientMessage(YKRText("Tap zones are off"))
            return
        }
        overlay.showHint(
            layout: layout,
            invert: settings.activeTapInvert,
            mode: settings.mode,
            ink: YKReaderPalette.ink(on: settings.readerBackground)
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.overlay.hideHint()
        }
    }

    private func hideHintIfNeeded() {
        if overlay.isHintVisible {
            overlay.hideHint()
        }
    }

    // MARK: - Accessibility

    private func accessibilityActions() -> [UIAccessibilityCustomAction] {
        var actions: [UIAccessibilityCustomAction] = [
            UIAccessibilityCustomAction(name: YKRText("Next page")) { [weak self] _ in
                self?.goToNextPage()
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Previous page")) { [weak self] _ in
                self?.goToPreviousPage()
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Reader menu")) { [weak self] _ in
                self?.toggleChrome()
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Page actions")) { [weak self] _ in
                guard let self, let page = self.currentPageID else { return false }
                self.showPageActions(page)
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Chapter list")) { [weak self] _ in
                self?.showChapterNavigator()
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Next chapter")) { [weak self] _ in
                guard let self, chapterIndex + 1 < chapters.count else { return false }
                goToChapter(offset: 1)
                return true
            },
            UIAccessibilityCustomAction(name: YKRText("Previous chapter")) { [weak self] _ in
                guard let self, chapterIndex > 0 else { return false }
                goToChapter(offset: -1)
                return true
            },
        ]
        if currentPageHasError, let id = currentPageID, let view = activePageViews[id] {
            actions.insert(
                UIAccessibilityCustomAction(name: YKRText("Retry page")) { [weak self, weak view] _ in
                    guard let self, let view else { return false }
                    self.currentPageHasError = false
                    self.updateChrome()
                    self.retry(id, into: view)
                    return true
                },
                at: 0
            )
        }
        return actions
    }

    // MARK: - Close

    private func closeReader(animated: Bool = true) {
        flushProgress()
        stopAutoScroll()
        pageSource.cancelAll()
        brightness?.restore()
        UIApplication.shared.isIdleTimerDisabled = false
        if let navigation = navigationController, navigation.viewControllers.count > 1 {
            navigation.popViewController(animated: animated)
        } else {
            dismiss(animated: animated)
        }
    }

    @objc private func applicationDidEnterBackground() {
        flushProgress()
        pauseReadingClock()
    }

    @objc private func applicationWillEnterForeground() {
        startReadingClock()
    }

    /// Drop decoded pages, then re-request only the visible ones.
    @objc private func memoryWarning() {
        pageSource.clearMemory()
        applyPageSettings()
    }

    private func message(for error: any Error) -> String {
        if let reader = error as? YKReaderError {
            switch reader {
            case .chapterMissing(let name):
                return YKRText("This chapter is not in the series chapter list.") + " " + name
            case .emptyPageList:
                return YKRText("The source returned no pages for this chapter.")
            }
        }
        if let localized = (error as? LocalizedError)?.errorDescription { return localized }
        return error.localizedDescription.isEmpty ? YKRText("The chapter did not load.") : error.localizedDescription
    }
}

/// Reader failures. The controller turns these into localized text.
enum YKReaderError: Error {
    case chapterMissing(String)
    case emptyPageList
}

// MARK: - Swipe to close

extension YKReaderViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture === swipeBackGesture else { return true }
        guard settings.swipeBack, navigator == nil else { return false }
        // Start only on the page area, so a drag on the chrome, a sheet or the toast never closes.
        let point = gesture.location(in: view)
        guard let hit = view.hitTest(point, with: nil),
              hit === pageContainer || hit.isDescendant(of: pageContainer) else { return false }
        guard let pan = gesture as? UIPanGestureRecognizer else { return false }
        let translation = pan.translation(in: view)
        let velocity = pan.velocity(in: view)
        // At `shouldBegin` one of the two is set; use velocity when the translation is still zero.
        let dx = translation.x != 0 ? translation.x : velocity.x
        let dy = translation.x != 0 ? translation.y : velocity.y
        guard dx > 0, abs(dx) > abs(dy) else { return false }
        if settings.mode.isWebtoon {
            return strip?.hasZoom != true
        }
        guard let pager, !pager.isZoomed, pager.currentItemIndex == 0 else { return false }
        // In a right-to-left pager a right drag turns to the next page. That drag is not ours.
        return !settings.mode.isRightToLeft
    }

    func gestureRecognizer(
        _ gesture: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // A viewer scroll view keeps its own pan. The dismiss drag only starts where no page
        // turn exists, so both may run.
        other.view is UIScrollView
    }
}

