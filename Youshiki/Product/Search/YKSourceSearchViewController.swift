import UIKit

/// One source catalogue: Popular, Latest and Search with real source filters, pagination that
/// never repeats an item, all four display modes and the hide-in-library rule.
@MainActor
final class YKSourceSearchViewController: YKViewController, UICollectionViewDataSource,
    UICollectionViewDelegate, UITextFieldDelegate, UIGestureRecognizerDelegate {
    enum Listing: Equatable {
        case popular
        case latest
        case search(String)
    }

    @MainActor
    private enum DisplayMode: String, CaseIterable {
        case compact = "COMPACT_GRID"
        case comfortable = "COMFORTABLE_GRID"
        case coverOnly = "COVER_ONLY_GRID"
        case list = "LIST"

        var title: String {
            switch self {
            case .compact: YKText("Compact grid", key: "action_display_grid")
            case .comfortable: YKText("Comfortable grid", key: "action_display_comfortable_grid")
            case .coverOnly: YKText("Cover-only grid", key: "action_display_cover_only_grid")
            case .list: YKText("List", key: "action_display_list")
            }
        }

        var coverStyle: YKCoverStyle {
            switch self {
            case .comfortable: .comfortable
            case .compact, .list: .compact
            case .coverOnly: .coverOnly
            }
        }

        var isList: Bool { self == .list }
    }

    private enum FirstLoad {
        case loading
        case loaded
        case empty
        case failed(String)
    }

    private let context: YKAppContext
    private let source: YKSource
    private var listing: Listing
    private var submittedQuery = ""
    /// Komikku saved searches for this source, sorted by name.
    private var savedSearches: [YKSavedSearch] = []
    /// The saved search whose chip is active, if any.
    private var activeSavedSearchID: String?
    /// Komikku bulk selection: the ids of the chosen results and the run state.
    private var isBulkSelecting = false
    private var bulkSelection: Set<String> = []
    private var bulkBusy = false
    private let bulkBar = YKBulkSelectionBar()

    private let backButton: YKIconButton
    private let searchButton: YKIconButton
    private let closeSearchButton: YKIconButton
    private let moreButton: YKIconButton
    private let titleLabel = UILabel()
    private let urlLabel = UILabel()
    private let field = UITextField()
    private let clearButton = UIButton(type: .system)
    private let pills: YKCataloguePills
    private var titlePillsTop: NSLayoutConstraint?
    private var searchPillsTop: NSLayoutConstraint?
    private let collectionView: UICollectionView
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let stateHost = UIView()
    private var stateView: UIView?

    private var mangas: [YKManga] = []
    private var libraryIDs: Set<String> = []
    private var filters: [YKFilter] = []
    private var filterDefaults: [YKFilter] = []
    private var filterError: String?
    private var filtersTask: Task<Void, Never>?
    private var loadGeneration = 0
    private var page = 0
    private var hasNextPage = false
    private var isLoadingPage = false
    private var emptyPageStreak = 0
    private var firstLoad: FirstLoad = .loading
    private var footerState: YKCatalogueFooter.State = .idle
    private var displayMode: DisplayMode
    private var searchMode = false

    private static let maximumEmptyPages = 3
    private static let gridSpacing: CGFloat = 12

    init(context: YKAppContext, source: YKSource, initialQuery: String = "", listing: Listing? = nil) {
        let resolved = listing ?? (initialQuery.isEmpty ? .popular : .search(initialQuery))
        self.context = context
        self.source = source
        self.listing = resolved
        submittedQuery = {
            if case .search(let query) = resolved { return query }
            return initialQuery
        }()
        displayMode = DisplayMode(
            rawValue: context.preferences.string("pref_display_mode_catalogue", default: DisplayMode.compact.rawValue)
        ) ?? .compact

        backButton = YKIconButton(symbol: "chevron.left", label: YKText("Back"),
                                  identifier: "catalogue.back", handler: {})
        searchButton = YKIconButton(symbol: "magnifyingglass", label: YKText("Search", key: "action_search"),
                                    identifier: "catalogue.search", handler: {})
        closeSearchButton = YKIconButton(symbol: "xmark", label: YKText("Close search"),
                                         identifier: "catalogue.closeSearch", handler: {})
        moreButton = YKIconButton(symbol: "ellipsis", label: YKText("More"),
                                  identifier: "catalogue.more", handler: {})
        var items: [YKCataloguePills.Item] = [.popular]
        if source.supportsLatest { items.append(.latest) }
        pills = YKCataloguePills(items: items)

        let layout = YKGridFlowLayout()
        layout.scrollDirection = .vertical
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(nibName: nil, bundle: nil)
        if case .search(let query) = resolved {
            searchMode = !query.isEmpty
        }
        backButton.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        searchButton.addAction(UIAction { [weak self] _ in self?.enterSearch() }, for: .touchUpInside)
        closeSearchButton.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        moreButton.addAction(UIAction { [weak self] _ in
            Task { await self?.showMenu() }
        }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configureHeader()
        configurePills()
        configureCollection()
        installListingSwipes()
        configureState()
        updateHeaderMode()

        if !YKExtensionSettings.isIncognito(packageName: source.packageName, preferences: context.preferences) {
            context.preferences.set(source.id, for: "last_catalogue_source")
        }

        Task { [weak self] in
            guard let self else { return }
            await refreshLibraryIDs()
            await loadFirstPage()
        }
        loadFilters()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: YKSourceSearchViewController, _) in
            controller.updateLayoutMetrics()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(libraryChanged),
                                               name: .ykLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged),
                                               name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appForegrounded),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if searchMode { field.resignFirstResponder() }
        reloadSavedSearches()
        Task { [weak self] in await self?.refreshLibraryIDs() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateLayoutMetrics()
        field.layer.cornerRadius = field.bounds.height / 2
    }

    // MARK: Header

    private func configureHeader() {
        titleLabel.text = source.name
        titleLabel.font = YKFont.title(20, .semibold, maximumPointSize: 44)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.lineBreakMode = .byWordWrapping

        urlLabel.text = source.baseURL
        urlLabel.font = YKFont.caption(13)
        urlLabel.adjustsFontForContentSizeCategory = true
        urlLabel.textColor = YKTokens.textTertiary
        urlLabel.numberOfLines = 1
        urlLabel.lineBreakMode = .byTruncatingMiddle
        urlLabel.isAccessibilityElement = false
        urlLabel.accessibilityElementsHidden = true

        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = 22
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = YKTokens.separator.cgColor
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.font = YKFont.body(17)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: YKText("Search \(source.name)"),
            attributes: [.foregroundColor: YKTokens.faint]
        )
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.delegate = self
        field.text = submittedQuery
        field.accessibilityLabel = YKText("Search \(source.name)")
        field.addTarget(self, action: #selector(queryEdited), for: .editingChanged)
        field.addTarget(self, action: #selector(searchFieldFocusChanged(_:)), for: [.editingDidBegin, .editingDidEnd])

        let magnifier = UIImageView(image: UIImage(
            systemName: "magnifyingglass",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        ))
        magnifier.tintColor = YKTokens.faint
        magnifier.contentMode = .center
        magnifier.frame = CGRect(x: 0, y: 0, width: 38, height: 24)
        field.leftView = magnifier
        field.leftViewMode = .always

        clearButton.setImage(UIImage(
            systemName: "xmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        ), for: .normal)
        clearButton.tintColor = YKTokens.faint
        clearButton.accessibilityLabel = YKText("Clear search")
        clearButton.addTarget(self, action: #selector(clearQuery), for: .touchUpInside)
        field.installTrailingControl(clearButton)

        for view in [backButton, titleLabel, urlLabel, field, searchButton, closeSearchButton, moreButton] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(view)
        }
        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            titleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            titleLabel.topAnchor.constraint(equalTo: backButton.topAnchor),
            titleLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: searchButton.leadingAnchor, constant: -8),
            urlLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            urlLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor),
            urlLabel.trailingAnchor.constraint(lessThanOrEqualTo: searchButton.leadingAnchor, constant: -8),
            field.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            field.trailingAnchor.constraint(equalTo: searchButton.leadingAnchor, constant: -8),
            field.topAnchor.constraint(equalTo: backButton.topAnchor),
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            searchButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            searchButton.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -YKSpace.sm),
            closeSearchButton.centerYAnchor.constraint(equalTo: searchButton.centerYAnchor),
            closeSearchButton.centerXAnchor.constraint(equalTo: searchButton.centerXAnchor),
            moreButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            moreButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    private func configurePills() {
        pills.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pills)
        pills.onSelect = { [weak self] item in
            guard let self else { return }
            switch item {
            case .popular:
                selectListing(.popular)
            case .latest:
                selectListing(.latest)
            case .filter:
                pills.setSelection(currentSelection)
                openFilters()
            case .savedSearch(let id, let name):
                runSavedSearch(id: id, name: name)
            }
        }
        pills.onLongPress = { [weak self] item in
            guard let self, case .savedSearch(let id, let name) = item else { return }
            self.confirmDeleteSavedSearch(id: id, name: name)
        }
        titlePillsTop = pills.topAnchor.constraint(equalTo: urlLabel.bottomAnchor, constant: 4)
        searchPillsTop = pills.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 4)
        NSLayoutConstraint.activate([
            pills.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pills.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        pills.setSelection(currentSelection)

        bulkBar.isHidden = true
        bulkBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bulkBar)
        NSLayoutConstraint.activate([
            bulkBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bulkBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bulkBar.topAnchor.constraint(equalTo: pills.topAnchor),
            bulkBar.heightAnchor.constraint(equalTo: pills.heightAnchor),
        ])
        bulkBar.onClose = { [weak self] in self?.endBulkSelection() }
        bulkBar.onSelectAll = { [weak self] in self?.selectAllResults() }
        bulkBar.onSelectInverse = { [weak self] in self?.invertSelection() }
        bulkBar.onAdd = { [weak self] in self?.presentAddCategories() }
    }

    private func configureCollection() {
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.disableOverscroll()
        collectionView.register(YKCoverCell.self, forCellWithReuseIdentifier: YKCoverCell.reuseIdentifier)
        collectionView.register(YKMangaCollectionRowCell.self,
                                forCellWithReuseIdentifier: YKMangaCollectionRowCell.reuseIdentifier)
        collectionView.register(YKCatalogueFooter.self,
                                forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter,
                                withReuseIdentifier: YKCatalogueFooter.reuseIdentifier)
        // The section insets carry the safe area per edge, so the scroll view must not add it again.
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        primaryScrollView = collectionView
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: pills.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        collectionView.isHidden = true
    }

    private func configureState() {
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        stateHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stateHost)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stateHost.topAnchor.constraint(equalTo: pills.bottomAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private var currentSelection: YKCataloguePills.Item? {
        if let active = activeSavedSearchID,
           let search = savedSearches.first(where: { $0.id == active }) {
            return .savedSearch(id: search.id, name: search.name)
        }
        switch listing {
        case .popular: return .popular
        case .latest: return .latest
        case .search: return filterDefaults.isEmpty ? nil : .filter
        }
    }

    private func updateHeaderMode(animated: Bool = false) {
        titleLabel.isHidden = searchMode
        urlLabel.isHidden = searchMode
        field.isHidden = !searchMode
        searchButton.isHidden = searchMode
        closeSearchButton.isHidden = !searchMode
        updateClearButton()
        titlePillsTop?.isActive = false
        searchPillsTop?.isActive = false
        (searchMode ? searchPillsTop : titlePillsTop)?.isActive = true
        if !searchMode {
            field.resignFirstResponder()
        }
        let incoming: [UIView] = searchMode ? [field, closeSearchButton] : [titleLabel, urlLabel, searchButton]
        guard animated, view.window != nil else {
            for view in incoming { view.alpha = 1; view.transform = .identity }
            view.layoutIfNeeded()
            return
        }
        let reduceMotion = YKMotion.reduceMotion
        for view in incoming {
            view.alpha = 0
            view.transform = reduceMotion ? .identity : CGAffineTransform(translationX: 0, y: 8)
        }
        UIView.animate(withDuration: reduceMotion ? 0.15 : 0.25, delay: 0,
                       options: [.curveEaseOut, .beginFromCurrentState], animations: {
            self.view.layoutIfNeeded()
            for view in incoming { view.alpha = 1; view.transform = .identity }
        }, completion: { _ in
            for view in incoming { view.alpha = 1; view.transform = .identity }
        })
    }

    private func updateClearButton() {
        let show = !(field.text ?? "").isEmpty
        let wasHidden = clearButton.isHidden
        clearButton.isHidden = !show
        guard show, wasHidden, clearButton.window != nil else {
            if !show { clearButton.transform = .identity }
            return
        }
        if YKMotion.reduceMotion {
            clearButton.alpha = 1; clearButton.transform = .identity; return
        }
        clearButton.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            self.clearButton.transform = .identity
        }, completion: { _ in self.clearButton.transform = .identity })
    }

    @objc private func searchFieldFocusChanged(_ sender: UITextField) {
        let focused = sender.isFirstResponder
        let color = focused ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            sender.layer.borderColor = color.cgColor
        })
    }

    private func enterSearch() {
        searchMode = true
        field.text = ""
        updateHeaderMode(animated: true)
        // A new search is the only time the keyboard opens. Returning from a manga keeps it closed.
        let delay = YKMotion.reduceMotion ? 0.15 : 0.25
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.searchMode else { return }
            self.field.becomeFirstResponder()
        }
    }

    private func exitSearch() {
        guard searchMode else { return }
        searchMode = false
        updateHeaderMode(animated: true)
    }

    private func goBack() {
        if searchMode, !isUserQuery {
            exitSearch()
        } else {
            navigationController?.popViewController(animated: true)
        }
    }

    private var isUserQuery: Bool {
        if case .search(let query) = listing { return !query.isEmpty }
        return false
    }

    @objc private func clearQuery() {
        field.text = ""
        updateHeaderMode()
        field.becomeFirstResponder()
    }

    @objc private func queryEdited() {
        updateClearButton()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let query = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return false }
        textField.resignFirstResponder()
        guard query != submittedQuery || !isUserQuery else { return true }
        submittedQuery = query
        activeSavedSearchID = nil
        listing = .search(query)
        if filters.isEmpty { filters = filterDefaults }
        pills.setSelection(currentSelection)
        Task { [weak self] in await self?.loadFirstPage() }
        return true
    }

    // MARK: Listing

    // MARK: - Listing swipes

    private var listingSlide: UIView?
    private var listingSlideDirection = 0

    /// Popular and Latest are the two pages of this screen. A horizontal drag moves between them
    /// with the finger, the way Mihon's source pager does.
    private func installListingSwipes() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleListingPan(_:)))
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        collectionView.addGestureRecognizer(pan)
    }

    /// The other listing and the side it comes from: +1 from the right, -1 from the left.
    private var neighbourListing: (Listing, Int)? {
        switch listing {
        case .popular: return (.latest, 1)
        case .latest: return (.popular, -1)
        case .search: return nil
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: collectionView)
        return abs(velocity.x) > abs(velocity.y)
    }

    @objc private func handleListingPan(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: view)
        let velocity = pan.velocity(in: view)
        let horizontal = abs(translation.x) > abs(translation.y)
        switch pan.state {
        case .began, .changed:
            guard horizontal, canSwipeListings else {
                if listingSlideDirection != 0 { endListingSlide(commit: false) }
                return
            }
            if listingSlideDirection == 0 {
                guard abs(translation.x) > 8 else { return }
                let direction = translation.x < 0 ? 1 : -1
                guard let (next, side) = neighbourListing, side == direction else { return }
                listingSlideDirection = direction
                beginListingSlide(next: next, direction: direction)
            }
            slideListings(to: translation.x)
        case .ended, .cancelled:
            guard listingSlideDirection != 0 else {
                // A fast fling can arrive with no changed step. It still turns the page.
                let far = abs(translation.x) > 60 || abs(velocity.x) > 500
                if pan.state == .ended, horizontal, far, canSwipeListings,
                   let (next, side) = neighbourListing, side == (translation.x < 0 ? 1 : -1) {
                    selectListing(next)
                }
                return
            }
            let width = max(1, view.bounds.width)
            let fast = abs(velocity.x) > 500 && (velocity.x < 0) == (translation.x < 0)
            let commit = pan.state == .ended && (abs(translation.x) > width * 0.3 || fast)
            endListingSlide(commit: commit, velocity: velocity.x)
        default:
            break
        }
    }

    /// A selection, search or a running load owns the screen.
    private var canSwipeListings: Bool {
        guard neighbourListing != nil else { return false }
        return !collectionView.isHidden
    }

    private func beginListingSlide(next: Listing, direction: Int) {
        collectionView.isScrollEnabled = false
        if !YKMotion.reduceMotion,
           let snapshot = collectionView.snapshotView(afterScreenUpdates: false) {
            snapshot.frame = collectionView.frame
            view.insertSubview(snapshot, aboveSubview: collectionView)
            listingSlide = snapshot
        }
        selectListing(next)
        // Reduce Motion: no translation; endListingSlide crossfades instead.
        if !YKMotion.reduceMotion {
            collectionView.transform = CGAffineTransform(
                translationX: CGFloat(direction) * view.bounds.width, y: 0)
        }
    }

    private func slideListings(to dx: CGFloat) {
        let width = max(1, view.bounds.width)
        let clamped = min(max(dx, -width), width)
        listingSlide?.transform = CGAffineTransform(translationX: clamped, y: 0)
        collectionView.transform = CGAffineTransform(
            translationX: CGFloat(listingSlideDirection) * width + clamped, y: 0)
    }

    private func endListingSlide(commit: Bool, velocity: CGFloat = 0) {
        let direction = listingSlideDirection
        listingSlideDirection = 0
        let width = max(1, view.bounds.width)
        guard direction != 0 else { return }
        let snapshot = listingSlide
        listingSlide = nil
        collectionView.isScrollEnabled = true
        if YKMotion.reduceMotion {
            snapshot?.removeFromSuperview()
            collectionView.transform = .identity
            collectionView.alpha = 0
            UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut], animations: {
                self.collectionView.alpha = 1
            }, completion: { _ in self.collectionView.alpha = 1 })
            return
        }
        let current = collectionView.transform.tx
        let target = commit ? 0 : CGFloat(direction) * width
        let remaining = abs(target - current) / width
        var duration = min(max(remaining * YKMotion.standard, 0.12), YKMotion.standard)
        if abs(velocity) > 500 { duration = max(0.12, duration * 0.6) }
        let animator = YKMotion.spring(duration: duration)
        animator.addAnimations {
            snapshot?.transform = commit
                ? CGAffineTransform(translationX: -CGFloat(direction) * width, y: 0) : .identity
            self.collectionView.transform = target == 0 ? .identity
                : CGAffineTransform(translationX: target, y: 0)
        }
        animator.addCompletion { _ in
            snapshot?.removeFromSuperview()
            self.collectionView.transform = .identity
        }
        animator.startAnimation()
    }

    private func selectListing(_ next: Listing) {
        listing = next
        submittedQuery = ""
        activeSavedSearchID = nil
        filters = filterDefaults
        exitSearch()
        pills.setSelection(currentSelection)
        Task { [weak self] in await self?.loadFirstPage() }
    }

    private func fetch(page: Int) async throws -> YKCatalogue {
        switch listing {
        case .popular:
            return try await YKEngineAPI.popular(sourceID: source.id, page: page)
        case .latest:
            return try await YKEngineAPI.latest(sourceID: source.id, page: page)
        case .search(let query):
            return try await YKEngineAPI.search(sourceID: source.id, query: query, page: page, filters: filters)
        }
    }

    @discardableResult
    private func loadFirstPage() async -> Error? {
        loadGeneration += 1
        let generation = loadGeneration
        page = 0
        hasNextPage = true
        isLoadingPage = true
        emptyPageStreak = 0
        footerState = .idle
        if mangas.isEmpty { firstLoad = .loading }
        renderFeedState()

        do {
            let catalogue = try await fetch(page: 1)
            try Task.checkCancellation()
            guard generation == loadGeneration else { return nil }
            page = 1
            hasNextPage = catalogue.hasNextPage
            mangas = deduplicate(catalogue.mangas, existing: [])
            emptyPageStreak = 0
            isLoadingPage = false
            firstLoad = mangas.isEmpty ? .empty : .loaded
            footerState = endFooterState()
            await refreshLibraryIDs()
            renderFeedState()
            updateFooter()
            autoAdvanceIfHidden()
            return nil
        } catch {
            guard generation == loadGeneration else { return nil }
            isLoadingPage = false
            // A Cloudflare check offers the WebView path, then this page loads again.
            if YKCloudflare.offer(for: error, from: view, retry: { [weak self] in
                Task { _ = await self?.loadFirstPage() }
            }) {
                firstLoad = mangas.isEmpty ? .empty : .loaded
                renderFeedState()
                updateFooter()
                return error
            }
            if mangas.isEmpty {
                firstLoad = .failed(error.localizedDescription)
            } else {
                footerState = .error(error.localizedDescription)
            }
            await refreshLibraryIDs()
            renderFeedState()
            updateFooter()
            return error
        }
    }

    private func loadNextPage() {
        guard !isLoadingPage, hasNextPage, page > 0 else { return }
        if case .error = footerState { return }
        isLoadingPage = true
        footerState = .loading
        updateFooter()
        let generation = loadGeneration
        let next = page + 1
        Task { [weak self] in
            guard let self else { return }
            do {
                let catalogue = try await fetch(page: next)
                try Task.checkCancellation()
                guard generation == loadGeneration else { return }
                let fresh = deduplicate(catalogue.mangas, existing: mangas)
                page = next
                mangas.append(contentsOf: fresh)
                hasNextPage = catalogue.hasNextPage
                emptyPageStreak = fresh.isEmpty ? emptyPageStreak + 1 : 0
                if emptyPageStreak >= Self.maximumEmptyPages { hasNextPage = false }
                isLoadingPage = false
                footerState = endFooterState()
            } catch {
                guard generation == loadGeneration else { return }
                isLoadingPage = false
                footerState = .error(error.localizedDescription)
            }
            renderFeedState()
            updateFooter()
            autoAdvanceIfHidden()
        }
    }

    private func endFooterState() -> YKCatalogueFooter.State {
        guard !hasNextPage else { return .idle }
        switch listing {
        case .popular, .latest:
            return .end(YKText("Page \(page) · sorted by the source"))
        case .search:
            return .idle
        }
    }

    private func deduplicate(_ incoming: [YKManga], existing: [YKManga]) -> [YKManga] {
        var seen = Set(existing.map(\.url))
        return incoming.filter { seen.insert($0.url).inserted }
    }

    private func autoAdvanceIfHidden() {
        guard hideInLibrary, visibleMangas.isEmpty, hasNextPage, !isLoadingPage, mangas.count > 0 else { return }
        if case .error = footerState { return }
        loadNextPage()
    }

    // MARK: Library hiding

    private var hideInLibrary: Bool {
        context.preferences.bool("browse_hide_in_library_items", default: false)
    }

    private var visibleMangas: [YKManga] {
        guard hideInLibrary else { return mangas }
        return mangas.filter { !libraryIDs.contains($0.id) }
    }

    private func refreshLibraryIDs() async {
        do {
            let entries = try await context.library.entries()
            libraryIDs = Set(entries.map(\.id))
        } catch {
            libraryIDs = []
        }
        if hideInLibrary {
            collectionView.reloadData()
            if case .loaded = firstLoad, visibleMangas.isEmpty, hasNextPage {
                loadNextPage()
            }
        }
    }

    @objc private func libraryChanged() {
        Task { [weak self] in await self?.refreshLibraryIDs() }
    }

    @objc private func preferencesChanged() {
        collectionView.reloadData()
    }

    @objc private func appForegrounded() {
        Task { [weak self] in await self?.refreshLibraryIDs() }
    }

    // MARK: Filters

    private func loadFilters() {
        filtersTask?.cancel()
        filtersTask = Task { [weak self] in
            guard let self else { return }
            do {
                let list = try await YKEngineAPI.filters(sourceID: source.id)
                filterDefaults = list
                filterError = nil
                if filters.isEmpty { filters = list }
            } catch {
                filterError = error.localizedDescription
            }
            rebuildPills()
        }
    }

    private func rebuildPills() {
        var items: [YKCataloguePills.Item] = [.popular]
        if source.supportsLatest { items.append(.latest) }
        if !filterDefaults.isEmpty { items.append(.filter) }
        items.append(contentsOf: savedSearches.map { .savedSearch(id: $0.id, name: $0.name) })
        pills.setItems(items)
        pills.setSelection(currentSelection)
    }

    // MARK: Bulk selection (Komikku)

    /// Reloads only the items whose chosen rendering changed, keeping scroll position.
    private func reloadItem(for manga: YKManga) {
        guard let index = visibleMangas.firstIndex(where: { $0.id == manga.id }),
              collectionView.numberOfItems(inSection: 0) > index else { return }
        UIView.performWithoutAnimation {
            collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
        }
    }

    private func reloadAllItems() {
        let count = min(visibleMangas.count, collectionView.numberOfItems(inSection: 0))
        let paths = (0..<count).map { IndexPath(item: $0, section: 0) }
        guard !paths.isEmpty else { return }
        UIView.performWithoutAnimation { collectionView.reloadItems(at: paths) }
    }

    private func beginBulkSelection() {
        guard !visibleMangas.isEmpty else { return }
        isBulkSelecting = true
        bulkSelection.removeAll()
        bulkBusy = false
        pills.isHidden = true
        bulkBar.isHidden = false
        updateBulkBar()
        reloadAllItems()
        UIAccessibility.post(notification: .announcement,
                             argument: YKText("Bulk selection mode", key: "action_bulk_select"))
    }

    /// Komikku leaves selection mode when the last entry goes or the close button runs.
    private func endBulkSelection() {
        guard isBulkSelecting else { return }
        isBulkSelecting = false
        bulkSelection.removeAll()
        bulkBusy = false
        bulkBar.isHidden = true
        pills.isHidden = false
        reloadAllItems()
    }

    private func toggleBulk(_ manga: YKManga) {
        if bulkSelection.contains(manga.id) {
            bulkSelection.remove(manga.id)
        } else {
            bulkSelection.insert(manga.id)
        }
        YKHaptics.selection()
        if bulkSelection.isEmpty {
            endBulkSelection()
            return
        }
        updateBulkBar()
        reloadItem(for: manga)
    }

    private func selectAllResults() {
        bulkSelection = Set(visibleMangas.map(\.id))
        updateBulkBar()
        reloadAllItems()
    }

    private func invertSelection() {
        let all = Set(visibleMangas.map(\.id))
        bulkSelection = all.subtracting(bulkSelection)
        if bulkSelection.isEmpty {
            endBulkSelection()
            return
        }
        updateBulkBar()
        reloadAllItems()
    }

    private func updateBulkBar() {
        bulkBar.setCount(bulkSelection.count, busy: bulkBusy)
    }

    /// Komikku asks which categories the new entries join. The chooser is the library sheet, so
    /// the app keeps one category control.
    private func presentAddCategories() {
        guard !bulkSelection.isEmpty, !bulkBusy else { return }
        Task { [weak self] in
            guard let self else { return }
            guard let state = try? await self.context.reading.snapshot() else { return }
            let categories = state.categories.sorted { $0.order < $1.order }
            guard !categories.isEmpty else {
                self.addSelectionToLibrary(categories: [])
                return
            }
            let sheet = YKLibraryCategorySheet(
                categories: categories.map {
                    YKLibraryCategoryInfo(id: $0.id, name: $0.name, order: $0.order, sort: nil)
                },
                states: categories.map { _ in .disabled })
            sheet.onConfirm = { [weak self] include, _ in
                self?.addSelectionToLibrary(categories: include)
            }
            sheet.onEditCategories = { [weak self] in
                guard let self else { return }
                self.navigationController?.pushViewController(
                    YKCategoriesViewController(context: self.context), animated: true)
            }
            YKSheetController.present(sheet, from: self)
        }
    }

    /// Komikku writes the chosen categories, adds the title when it is missing, and leaves the
    /// category list of an entry already in the library alone.
    private func addSelectionToLibrary(categories chosenCategories: [String]) {
        guard !bulkSelection.isEmpty, !bulkBusy else { return }
        let chosen = visibleMangas.filter { bulkSelection.contains($0.id) }
        guard !chosen.isEmpty else { return }
        bulkBusy = true
        updateBulkBar()
        Task { [weak self] in
            guard let self else { return }
            do {
                let existing = try await self.context.library.entries()
                let existingIDs = Set(existing.map(\.id))
                let state = try await self.context.reading.snapshot()
                let rawCategory = self.context.preferences.string("default_category", default: "-1")
                let category = state.categories.contains(where: { $0.id == rawCategory }) ? rawCategory : ""
                let targets = chosenCategories.isEmpty && !category.isEmpty
                    ? [category] : chosenCategories
                for manga in chosen where !existingIDs.contains(manga.id) {
                    if !targets.isEmpty {
                        let id = manga.id
                        let categories = targets
                        try await self.context.reading.update { state in
                            state.categoryIDs[id] = categories
                        }
                    }
                    let entry = LibraryEntry(
                        sourceID: manga.sourceID, mangaURL: manga.url, title: manga.title,
                        author: manga.author, thumbnailURL: manga.thumbnailURL, status: .reading,
                        lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 0, addedAt: Date())
                    try await self.context.library.upsert(entry)
                    try? await self.context.tracking.bindEnhancedIfPossible(manga: manga)
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.bulkBusy = false
                self.endBulkSelection()
                await self.refreshLibraryIDs()
                UIAccessibility.post(
                    notification: .announcement,
                    argument: "\(chosen.count) " + YKText("added to library"))
            } catch {
                self.bulkBusy = false
                self.updateBulkBar()
                YKAlert.present(
                    title: YKText("Cannot add to the library."), message: error.localizedDescription,
                    actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: self.view)
            }
        }
    }

    // MARK: Saved searches

    private func reloadSavedSearches() {
        savedSearches = YKSavedSearches.list(sourceID: source.id, preferences: context.preferences)
        rebuildPills()
    }

    /// Komikku resets the filters to the source defaults and runs the stored query.
    private func runSavedSearch(id: String, name: String) {
        guard let search = savedSearches.first(where: { $0.id == id }) else { return }
        activeSavedSearchID = search.id
        submittedQuery = search.query
        field.text = search.query
        filters = filterDefaults
        listing = .search(search.query)
        exitSearch()
        pills.setSelection(currentSelection)
        Task { [weak self] in await self?.loadFirstPage() }
        _ = name
    }

    private func saveCurrentSearch() {
        let query = submittedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let taken = Set(savedSearches.map(\.name))
        let sheet = YKSavedSearchSheet(query: query, isNameTaken: { taken.contains($0) })
        sheet.onResult = { [weak self] result in
            guard let self, let result else { return }
            YKSavedSearches.save(result, sourceID: self.source.id, preferences: self.context.preferences)
            self.reloadSavedSearches()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func confirmDeleteSavedSearch(id: String, name: String) {
        let message = YKText("Are you sure you wish to delete your saved search query: '%s'?", key: "save_search_delete_message")
            .replacingOccurrences(of: "%s", with: name)
        YKAlert.present(
            title: YKText("Delete saved search query?", key: "save_search_delete"),
            message: message,
            actions: [
                YKAlertAction(YKText("Delete"), style: .destructive) { [weak self] in
                    guard let self else { return }
                    YKSavedSearches.remove(id: id, sourceID: self.source.id,
                                           preferences: self.context.preferences)
                    if self.activeSavedSearchID == id { self.activeSavedSearchID = nil }
                    self.reloadSavedSearches()
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    private func openFilters() {
        if let filterError {
            YKAlert.present(
                title: YKText("Filters didn't load"),
                message: filterError,
                actions: [
                    YKAlertAction(YKText("Retry", key: "action_retry")) { [weak self] in self?.loadFilters() },
                    YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                ],
                from: view
            )
            return
        }
        if filterDefaults.isEmpty {
            loadFilters()
            return
        }
        let sheet = YKSourceFilterSheetController(
            filters: filters.isEmpty ? filterDefaults : filters,
            onReset: { [source] in
                try await YKEngineAPI.filters(sourceID: source.id)
            },
            onApply: { [weak self] list in
                guard let self else { return }
                try await self.applyFilters(list)
            }
        )
        YKSheetController.present(sheet, from: self)
    }

    private func applyFilters(_ list: [YKFilter]) async throws {
        filters = list
        listing = .search(submittedQuery)
        exitSearch()
        pills.setSelection(currentSelection)
        _ = await loadFirstPage()
        if let error = firstPageError() {
            throw error
        }
    }

    private func firstPageError() -> Error? {
        // A filter tree the source rejects throws before any network call. Load failures
        // stay in the feed, so the sheet closes only for a real filter error.
        if case .failed(let message) = firstLoad, message.lowercased().contains("filter") {
            return FilterApplyError(message: message)
        }
        return nil
    }

    private struct FilterApplyError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Menu

    /// The menu never waits for the engine. Asking whether the source is configurable meant a JVM
    /// round trip, and a slow one left the button with no menu at all. The settings screen shows
    /// its own "no settings" state instead.
    private func showMenu() async {
        moreButton.isEnabled = false
        defer { moreButton.isEnabled = true }
        guard viewIfLoaded?.window != nil else { return }
        var items: [YKMenuItem] = []
        if !visibleMangas.isEmpty {
            items.append(YKMenuItem(YKText("Bulk selection mode", key: "action_bulk_select"),
                                    icon: UIImage(systemName: "checklist")) { [weak self] in
                self?.beginBulkSelection()
            })
        }
        if !submittedQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.append(YKMenuItem(YKText("Save current search query?", key: "save_search"),
                                    icon: UIImage(systemName: "bookmark")) { [weak self] in
                self?.saveCurrentSearch()
            })
        }
        if let url = webURL {
            items.append(YKMenuItem(YKText("Open in web view", key: "action_open_in_web_view"),
                                    icon: UIImage(systemName: "safari")) { [weak self] in
                guard let self else { return }
                navigationController?.pushViewController(
                    YKSourceWebViewController(urlString: url, title: source.name),
                    animated: true
                )
            })
        }
        items.append(contentsOf: DisplayMode.allCases.map { mode in
            YKMenuItem(mode.title, isChecked: displayMode == mode) { [weak self] in
                self?.setDisplayMode(mode)
            }
        })
        items.append(YKMenuItem(
            YKText("Source settings", key: "source_settings"),
            icon: UIImage(systemName: "gearshape")) { [weak self] in
            guard let self else { return }
            navigationController?.pushViewController(
                YKSourcePreferencesViewController(context: context, source: source),
                animated: true
            )
        })
        YKMenu.present(items, from: moreButton)
    }

    /// `true` only for a public website. A local source has no site, as in Mihon.
    private var webURL: String? {
        guard source.language != "other" else { return nil }
        let value = source.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return value
    }

    private func setDisplayMode(_ mode: DisplayMode) {
        guard displayMode != mode else { return }
        displayMode = mode
        context.preferences.set(mode.rawValue, for: "pref_display_mode_catalogue")
        updateLayoutMetrics()
        collectionView.collectionViewLayout.invalidateLayout()
        collectionView.reloadData()
    }

    /// Measures the grid for this layout pass: safe area per edge, the active band, and the cell height for the width.
    private func updateLayoutMetrics() {
        guard let layout = collectionView.collectionViewLayout as? YKGridFlowLayout else { return }
        layout.minimumLineSpacing = displayMode.isList ? 0 : YKSpace.base
        let geometry = YKGridGeometry.measure(
            in: collectionView,
            configuration: displayMode.isList ? 1 : 0,
            spacing: Self.gridSpacing,
            maximum: traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 2 : 10,
            top: 8, bottom: YKSpace.xl)
        let width = geometry.metrics.itemWidth
        let height: CGFloat
        if displayMode.isList {
            height = max(76, YKFont.body(16, .semibold).lineHeight * 2 + YKFont.caption(13).lineHeight + 18)
        } else {
            let cover = width * YoushikiPolicy.coverAspectRatio
            let title = displayMode == .comfortable ? max(36, YKFont.caption(11).lineHeight * 2 + 6) : 0
            height = cover + title
        }
        layout.apply(geometry, height: height)
        layout.footerReferenceSize = footerState == .idle
            ? .zero
            : CGSize(width: geometry.contentWidth, height: 64)
    }

    // MARK: Rendering

    private func renderFeedState() {
        switch firstLoad {
        case .loading:
            spinner.startAnimating()
            stateHost.isHidden = false
            stateView?.removeFromSuperview()
            stateView = nil
            collectionView.isHidden = true
        case .loaded:
            spinner.stopAnimating()
            stateHost.isHidden = true
            collectionView.isHidden = false
            updateLayoutMetrics()
            collectionView.reloadData()
        case .empty:
            spinner.stopAnimating()
            collectionView.isHidden = true
            collectionView.reloadData()
            showState(
                symbol: "books.vertical",
                title: YKText("No results found", key: "no_results_found"),
                body: emptyMessage,
                actionTitle: YKText("Retry", key: "action_retry")
            ) { [weak self] in
                Task { [weak self] in await self?.loadFirstPage() }
            }
        case .failed(let message):
            spinner.stopAnimating()
            collectionView.isHidden = true
            collectionView.reloadData()
            showSourceError(message)
        }
    }

    /// A failed source never looks like an empty result. The face, the reason, three actions and
    /// one troubleshooting sentence stay on a scrollable surface, so large text still fits.
    private func showSourceError(_ message: String) {
        let timedOut = message.localizedCaseInsensitiveContains("timeout")
            || message.localizedCaseInsensitiveContains("timed out")
        let errorView = YKSourceErrorView(
            headline: timedOut
                ? YKText("Request timeout. Please refresh or check website in WebView")
                : YKText("Couldn't load \(source.name)"),
            detail: message,
            troubleshooting: YKText(
                "A slow connection or an offline website causes this. The extension may need an update."),
            retryTitle: YKText("Retry", key: "action_retry"),
            webTitle: YKText("Web View"),
            helpTitle: YKText("Help"),
            onRetry: { [weak self] in
                Task { [weak self] in _ = await self?.loadFirstPage() }
            },
            onWeb: webURL.map { url in
                { [weak self] in
                    guard let self else { return }
                    navigationController?.pushViewController(
                        YKSourceWebViewController(urlString: url, title: source.name),
                        animated: true
                    )
                }
            },
            onHelp: { [weak self] in self?.showSourceHelp() }
        )
        stateView?.removeFromSuperview()
        stateHost.isHidden = false
        errorView.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(errorView)
        NSLayoutConstraint.activate([
            errorView.topAnchor.constraint(equalTo: stateHost.topAnchor),
            errorView.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            errorView.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = errorView
    }

    private func showSourceHelp() {
        YKAlert.present(
            title: YKText("Help"),
            message: YKText(
                "Open the website in a browser first. A slow or blocked request shows this state. "
                    + "If the site works, update the extension or load the feed again later."),
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
            from: view
        )
    }

    private var emptyMessage: String {
        switch listing {
        case .popular:
            YKText("\(source.name) returned no titles in Popular.")
        case .latest:
            YKText("\(source.name) returned no titles in Latest.")
        case .search(let query):
            YKText("No title in \(source.name) matches “\(query)” and these filters.")
        }
    }

    private func showState(symbol: String, title: String, body: String,
                           actionTitle: String? = nil, action: (() -> Void)? = nil) {
        stateView?.removeFromSuperview()
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                    actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.isHidden = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = state
    }

    private func updateFooter() {
        updateLayoutMetrics()
        collectionView.collectionViewLayout.invalidateLayout()
        for view in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter) {
            (view as? YKCatalogueFooter)?.configure(footerState)
        }
    }

    // MARK: Collection

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        visibleMangas.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
        -> UICollectionViewCell {
        let mangas = visibleMangas
        guard mangas.indices.contains(indexPath.item) else { return UICollectionViewCell() }
        let manga = mangas[indexPath.item]
        let chosen = isBulkSelecting && bulkSelection.contains(manga.id)
        if displayMode.isList {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: YKMangaCollectionRowCell.reuseIdentifier, for: indexPath)
            (cell as? YKMangaCollectionRowCell)?.configure(
                manga: manga, imageLoader: context.images, isChosen: chosen)
            return cell
        }
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: YKCoverCell.reuseIdentifier, for: indexPath)
        (cell as? YKCoverCell)?.configure(
            manga: manga,
            imageLoader: context.images,
            style: displayMode.coverStyle,
            badges: .none,
            isInLibrary: libraryIDs.contains(manga.id),
            isSelected: chosen
        )
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        let mangas = visibleMangas
        guard mangas.indices.contains(indexPath.item) else { return }
        let manga = mangas[indexPath.item]
        if isBulkSelecting {
            toggleBulk(manga)
            return
        }
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                         seed: manga),
            animated: true
        )
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard !visibleMangas.isEmpty else { return }
        if indexPath.item >= visibleMangas.count - 4 {
            loadNextPage()
        }
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        guard kind == UICollectionView.elementKindSectionFooter else { return UICollectionReusableView() }
        let footer = collectionView.dequeueReusableSupplementaryView(
            ofKind: kind, withReuseIdentifier: YKCatalogueFooter.reuseIdentifier, for: indexPath)
        (footer as? YKCatalogueFooter)?.configure(footerState)
        (footer as? YKCatalogueFooter)?.onRetry = { [weak self] in self?.loadNextPage() }
        return footer
    }
}

/// The failed-source surface: a face, the reason, one troubleshooting sentence and the three
/// actions Retry, Web View and Help. It scrolls, so the largest text size keeps every part
/// readable. It is never used for an empty result.
@MainActor
private final class YKSourceErrorView: UIView {
    private let actionsStack = UIStackView()

    private func updateActionsLayout() {
        // At accessibility sizes the three actions stack vertically instead of squeezing
        // into ~112 pt columns.
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        actionsStack.axis = largeText ? .vertical : .horizontal
    }

    init(
        headline: String, detail: String, troubleshooting: String,
        retryTitle: String, webTitle: String, helpTitle: String,
        onRetry: @escaping () -> Void, onWeb: (() -> Void)?, onHelp: @escaping () -> Void
    ) {
        super.init(frame: .zero)

        let face = UILabel()
        face.text = "(´･_･`)"
        face.font = YKFont.body(20)
        face.adjustsFontForContentSizeCategory = true
        face.textColor = YKTokens.muted
        face.textAlignment = .center
        face.isAccessibilityElement = false
        face.accessibilityElementsHidden = true

        let faceBox = UIView()
        faceBox.backgroundColor = YKTokens.surface
        faceBox.layer.cornerRadius = 20
        faceBox.layer.cornerCurve = .continuous
        faceBox.isAccessibilityElement = false
        faceBox.accessibilityElementsHidden = true
        face.translatesAutoresizingMaskIntoConstraints = false
        faceBox.addSubview(face)
        NSLayoutConstraint.activate([
            face.topAnchor.constraint(equalTo: faceBox.topAnchor, constant: 6),
            face.bottomAnchor.constraint(equalTo: faceBox.bottomAnchor, constant: -6),
            face.leadingAnchor.constraint(equalTo: faceBox.leadingAnchor, constant: 12),
            face.trailingAnchor.constraint(equalTo: faceBox.trailingAnchor, constant: -12),
            faceBox.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
        ])

        let headlineLabel = UILabel()
        headlineLabel.text = headline
        headlineLabel.font = YKFont.preferredFont(forTextStyle: .title3)
        headlineLabel.adjustsFontForContentSizeCategory = true
        headlineLabel.textColor = YKTokens.text
        headlineLabel.textAlignment = .center
        headlineLabel.numberOfLines = 0
        headlineLabel.accessibilityTraits = .header

        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = YKFont.preferredFont(forTextStyle: .subheadline)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0

        let helpLabel = UILabel()
        helpLabel.text = troubleshooting
        helpLabel.font = YKFont.preferredFont(forTextStyle: .footnote)
        helpLabel.adjustsFontForContentSizeCategory = true
        helpLabel.textColor = YKTokens.muted
        helpLabel.textAlignment = .center
        helpLabel.numberOfLines = 0

        let actions = actionsStack
        actions.spacing = YKSpace.sm
        actions.distribution = .fillEqually
        actions.addArrangedSubview(
            Self.actionButton(title: retryTitle, emphasized: true, handler: onRetry))
        if let onWeb {
            actions.addArrangedSubview(
                Self.actionButton(title: webTitle, emphasized: false, handler: onWeb))
        }
        actions.addArrangedSubview(
            Self.actionButton(title: helpTitle, emphasized: false, handler: onHelp))
        updateActionsLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: YKSourceErrorView, _) in
            view.updateActionsLayout()
        }

        let stack = UIStackView(arrangedSubviews: [faceBox, headlineLabel, detailLabel, helpLabel, actions])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = YKSpace.md
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.disableOverscroll()
        addSubview(scrollView)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: stack.heightAnchor,
                                            constant: 2 * YKSpace.xl),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: YKSpace.xl),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -YKSpace.xl),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            actions.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            actions.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func actionButton(title: String, emphasized: Bool,
                                     handler: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(emphasized ? YKTokens.accent : YKTokens.textSecondary, for: .normal)
        button.titleLabel?.font = emphasized ? YKFont.body(15, .semibold) : YKFont.body(15)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.titleLabel?.textAlignment = .center
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
        return button
    }
}
