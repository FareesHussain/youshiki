import UIKit

/// Browse root: Sources and Extensions, with the real source list grouped by
/// last used, pinned and language. Sources come only from installed extensions.
@MainActor
final class YKBrowseViewController: YKViewController, UITableViewDataSource, UITableViewDelegate,
                                     UIGestureRecognizerDelegate {
    private enum Row {
        case source(YKSource)
        case missingSource(YKMissingSource)
        case failure(YKSourceFailure)
        case addExtension
        case note
    }

    private struct Section {
        let title: String?
        let rows: [Row]
    }

    private enum LoadState: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private enum Tab {
        case sources
        case feed
        case extensions
        case migrate
    }

    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)
    private let pills = YKPills(titles: [], style: .tab)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let stateHost = UIView()
    private let feedHost = UIView()
    private var feedController: YKFeedViewController?
    private let extensionHost = UIView()
    private let overflowAnchor = UIView()
    private var stateView: YKEmptyStateView?
    private var extensionsController: YKExtensionsViewController?
    private let migrationHost = UIView()
    private var migrationController: YKMigrationViewController?
    private var activeTab: Tab = .sources

    private var allSources: [YKSource] = []
    private var failures: [YKSourceFailure] = []
    private var missingSources: [YKMissingSource] = []
    private var sections: [Section] = []
    private var loadState: LoadState = .loading
    private var reloadTask: Task<Void, Never>?
    private var sourceIcons: [String: UIImage] = [:]
    private var sourceIconTask: Task<Void, Never>?
    private var suppressExtensionsNotification = false

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configurePills()
        installTabSwipes()
        configureTable()
        configureState()
        configureFeedHost()
        configureExtensionHost()
        configureMigrationHost()
        installTopBar(YKTopBar(
            style: .root,
            title: YKText("Browse", key: "browse"),
            actions: [
                YKTopBar.Action(id: "browse.globalSearch", symbol: "globe",
                                label: YKText("Global search", key: "action_global_search")) { [weak self] in
                    self?.openGlobalSearch()
                },
                YKTopBar.Action(id: "browse.filterSources", symbol: "line.3.horizontal.decrease",
                                label: YKText("Filter sources")) { [weak self] in
                    self?.openSourcesFilter()
                },
            ]
        ))
        rootRetapAction = { [weak self] in
            self?.openGlobalSearch()
            return true
        }
        configureOverflowAnchor()
        updatePills()
        updateTopBarActions()
        reloadSources()

        NotificationCenter.default.addObserver(self, selector: #selector(extensionsChanged),
                                               name: .ykExtensionsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged),
                                               name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(libraryChanged),
                                               name: .ykLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appForegrounded),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: YKBrowseViewController, _) in
            controller.textSizeChanged()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        pills.selectedIndex = tabIndex(activeTab)
        updateTopBarActions()
        rebuildFromCache()
    }

    // MARK: Chrome

    private func configurePills() {
        pills.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pills)
        pills.onSelect = { [weak self] index in
            self?.selectTab(index: index)
        }
        NSLayoutConstraint.activate([
            pills.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            pills.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pills.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    /// Anchors the Extensions overflow menu under the trailing top-bar button. The bar does not
    /// expose its buttons, so this invisible view sits in the same place.
    private func configureOverflowAnchor() {
        guard let bar = topBar else { return }
        overflowAnchor.isUserInteractionEnabled = false
        overflowAnchor.isAccessibilityElement = false
        overflowAnchor.accessibilityElementsHidden = true
        overflowAnchor.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(overflowAnchor)
        NSLayoutConstraint.activate([
            overflowAnchor.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -YKSpace.screen),
            overflowAnchor.topAnchor.constraint(equalTo: bar.topAnchor),
            overflowAnchor.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            overflowAnchor.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 36
        table.sectionHeaderTopPadding = 0
        table.register(YKSourceRowCell.self, forCellReuseIdentifier: YKSourceRowCell.reuseIdentifier)
        table.register(YKAddExtensionCell.self, forCellReuseIdentifier: YKAddExtensionCell.reuseIdentifier)
        table.register(YKNoteCell.self, forCellReuseIdentifier: YKNoteCell.reuseIdentifier)
        table.register(YKFailedSourceCell.self, forCellReuseIdentifier: YKFailedSourceCell.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        primaryScrollView = table
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: pills.bottomAnchor, constant: 4),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        table.isHidden = true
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

    private func configureExtensionHost() {
        extensionHost.backgroundColor = YKTokens.background
        extensionHost.isHidden = true
        extensionHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(extensionHost)
        NSLayoutConstraint.activate([
            extensionHost.topAnchor.constraint(equalTo: pills.bottomAnchor),
            extensionHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            extensionHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            extensionHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func tabIndex(_ tab: Tab) -> Int {
        switch tab {
        case .sources: return 0
        case .feed: return 1
        case .extensions: return 2
        case .migrate: return 3
        }
    }

    private func configureFeedHost() {
        feedHost.backgroundColor = YKTokens.background
        feedHost.isHidden = true
        feedHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(feedHost)
        NSLayoutConstraint.activate([
            feedHost.topAnchor.constraint(equalTo: pills.bottomAnchor),
            feedHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            feedHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            feedHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func configureMigrationHost() {
        migrationHost.backgroundColor = YKTokens.background
        migrationHost.isHidden = true
        migrationHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(migrationHost)
        NSLayoutConstraint.activate([
            migrationHost.topAnchor.constraint(equalTo: pills.bottomAnchor),
            migrationHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            migrationHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            migrationHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func updatePills() {
        let extensionCount = Set(allSources.map(\.packageName)).count
        // Komikku `BrowseTab`: Sources, Feed, Extensions and Migrate, four swipeable pages.
        pills.setTitles([
            YKText("Sources", key: "label_sources"),
            YKText("Feed", key: "label_feed"),
            "\(YKText("Extensions", key: "label_extensions")) · \(extensionCount)",
            YKText("Migrate", key: "label_migration"),
        ])
        pills.selectedIndex = tabIndex(activeTab)
    }

    // MARK: Data

    private func reloadSources() {
        loadState = .loading
        applySourcesVisibility()
        reloadTask?.cancel()
        // The last listing paints at once; the engine answer replaces it when it lands. Only an
        // extension change re-enumerates, so a tab switch or a foreground return is instant.
        if let cached = YKSourcesCache.load(paths: context.paths), !cached.sources.isEmpty {
            var sources = cached.sources
            sources.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            allSources = sources
            failures = cached.failures
            loadState = .ready
            updatePills()
            rebuildFromCache()
        }
        reloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let listing = try await YKEngineAPI.cachedSourceListing(paths: context.paths)
                YKSourcesCache.save(listing, paths: self.context.paths)
                var sources = listing.sources
                sources.sort {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
                allSources = sources
                failures = listing.failures
                missingSources = await loadMissingSources(installed: sources)
                loadState = .ready
                YKScreenTiming.mark("browse-data")
                updatePills()
                rebuildFromCache()
            } catch {
                loadState = .failed(error.localizedDescription)
                updatePills()
                rebuildFromCache()
            }
        }
    }

    /// A library title from an extension that is no longer installed. The reading state keeps
    /// the source name that the library entry itself does not store.
    private func loadMissingSources(installed: [YKSource]) async -> [YKMissingSource] {
        do {
            let entries = try await context.library.entries()
            let snapshot = try await context.reading.snapshot()
            let mangas = entries.map { snapshot.mangas[$0.id] ?? YKManga(entry: $0) }
            return YKSourceCatalog.missingSources(
                mangas: mangas,
                installedIDs: Set(installed.map(\.id))
            )
        } catch {
            return []
        }
    }

    private func rebuildFromCache() {
        updatePills()
        if activeTab == .feed { feedController?.reload(sources: allSources) }
        if loadState == .ready { sections = buildSections() }
        reloadSourceIcons()
        applySourcesVisibility()
    }

    /// The store icon of each source. The source id starts with the extension package, which is
    /// the catalog key. A cold launch fetches the store indexes once; the icons arrive after.
    private func reloadSourceIcons() {
        guard loadState == .ready else { return }
        let ids = Set(allSources.map(\.id))
        sourceIcons = sourceIcons.filter { ids.contains($0.key) }
        let pending = allSources.filter { sourceIcons[$0.id] == nil }
        guard !pending.isEmpty else { return }
        sourceIconTask?.cancel()
        sourceIconTask = Task { [weak self] in
            guard let self else { return }
            if YKExtensionIcons.isCatalogEmpty(paths: self.context.paths) {
                await YKExtensionIcons.refreshFromStores(paths: self.context.paths)
            }
            var changedIDs: [String] = []
            for source in pending {
                guard !Task.isCancelled else { return }
                guard let url = YKExtensionIcons.iconURL(forSourceID: source.id, paths: self.context.paths),
                      let image = await YKExtensionIcons.image(for: url) else { continue }
                self.sourceIcons[source.id] = image
                changedIDs.append(source.id)
            }
            // Only the rows whose icon just arrived reload; the rest of the list stays put.
            let paths = changedIDs.compactMap { id -> IndexPath? in
                for (sectionIndex, section) in sections.enumerated() {
                    for (rowIndex, row) in section.rows.enumerated() {
                        if case .source(let source) = row, source.id == id {
                            return IndexPath(row: rowIndex, section: sectionIndex)
                        }
                    }
                }
                return nil
            }.filter { table.numberOfSections > $0.section }
            if !paths.isEmpty {
                UIView.performWithoutAnimation { table.reloadRows(at: paths, with: .none) }
            }
        }
    }

    /// Shows the Sources content only when the Sources tab is active. The Extensions content is
    /// a hosted child controller and must not be covered by a source state or spinner.
    private func applySourcesVisibility() {
        feedHost.isHidden = activeTab != .feed
        guard activeTab == .sources else {
            table.isHidden = true
            stateHost.isHidden = true
            spinner.stopAnimating()
            extensionHost.isHidden = activeTab != .extensions
            migrationHost.isHidden = activeTab != .migrate
            return
        }
        extensionHost.isHidden = true
        migrationHost.isHidden = true
        switch loadState {
        case .loading:
            table.isHidden = true
            stateHost.isHidden = true
            spinner.startAnimating()
        case .failed(let message):
            spinner.stopAnimating()
            table.isHidden = true
            stateHost.isHidden = false
            showFailure(message)
        case .ready:
            spinner.stopAnimating()
            if eligibleSources.isEmpty, failures.isEmpty, missingSources.isEmpty {
                table.isHidden = true
                stateHost.isHidden = false
                showEmpty()
            } else {
                clearState()
                stateHost.isHidden = true
                table.isHidden = false
                table.reloadData()
            }
        }
    }

    private var eligibleSources: [YKSource] {
        let disabled = YKExtensionSettings.disabledSourceIDs(context.preferences)
        let languages = YKExtensionSettings.enabledLanguages(context.preferences)
        return allSources.filter { source in
            guard !disabled.contains(source.id) else { return false }
            return languages.contains(source.language) || YKSourceLanguage.isLocal(source)
        }
    }

    private func buildSections() -> [Section] {
        let sources = eligibleSources
        let pinned = YKExtensionSettings.pinnedSourceIDs(context.preferences)
        let lastID = context.preferences.string("last_catalogue_source")
        let lastUsed = sources.first { $0.id == lastID && !lastID.isEmpty }

        var result: [Section] = []
        if let lastUsed {
            result.append(Section(
                title: YKText("Last used", key: "last_used_source"),
                rows: [.source(lastUsed)]
            ))
        }

        let pinnedSources = sources
            .filter { pinned.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if !pinnedSources.isEmpty {
            result.append(Section(
                title: YKText("Pinned", key: "pinned_sources"),
                rows: pinnedSources.map { .source($0) }
            ))
        }

        // Komikku: owner-made source categories take over the grouping when any exist.
        let categoryNames = YKSourceCategoryStore.names(context.preferences)
        let remaining = sources.filter { !pinned.contains($0.id) }
        if categoryNames.isEmpty == false {
            var placed: Set<String> = []
            for category in categoryNames {
                let members = remaining
                    .filter { YKSourceCategoryStore.categories(of: $0.id, context.preferences).contains(category) }
                    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                guard members.isEmpty == false else { continue }
                placed.formUnion(members.map(\.id))
                result.append(Section(title: category, rows: members.map { .source($0) }))
            }
            let rest = remaining
                .filter { !placed.contains($0.id) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if rest.isEmpty == false {
                result.append(Section(title: YKText("Uncategorized"), rows: rest.map { .source($0) }))
            }
            if !failures.isEmpty {
                result.append(Section(title: YKText("Not loaded"), rows: failures.map { .failure($0) }))
            }
            if !missingSources.isEmpty {
                result.append(Section(title: YKText("Not installed"), rows: missingSources.map { .missingSource($0) }))
            }
            result.append(Section(title: nil, rows: [.addExtension]))
            result.append(Section(title: nil, rows: [.note]))
            return result
        }

        let byLanguage = Dictionary(grouping: remaining, by: \.language)
        for language in byLanguage.keys.sorted(by: { YKSourceLanguage.sortKey($0) < YKSourceLanguage.sortKey($1) }) {
            let rows = (byLanguage[language] ?? [])
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                .map { Row.source($0) }
            guard !rows.isEmpty else { continue }
            result.append(Section(
                title: language.isEmpty ? YKText("Other", key: "other_source")
                    : YKSourceLanguage.displayName(language),
                rows: rows
            ))
        }

        if !failures.isEmpty {
            result.append(Section(
                title: YKText("Not loaded"),
                rows: failures.map { .failure($0) }
            ))
        }

        if !missingSources.isEmpty {
            result.append(Section(
                title: YKText("Not installed"),
                rows: missingSources.map { .missingSource($0) }
            ))
        }

        result.append(Section(title: nil, rows: [.addExtension]))
        result.append(Section(title: nil, rows: [.note]))
        return result
    }

    private func showEmpty() {
        clearState()
        let body: String
        let actionTitle: String
        let action: () -> Void
        if allSources.isEmpty {
            body = YKText("Import an extension APK that you own. No repository is preloaded.")
            actionTitle = YKText("Extensions", key: "label_extensions")
            action = { [weak self] in self?.showExtensions() }
        } else {
            body = YKText("Every installed source is disabled or its language is off.")
            actionTitle = YKText("Sources", key: "label_sources")
            action = { [weak self] in self?.openSourcesFilter() }
        }
        showState(symbol: "globe", title: YKText("No sources"),
                  body: body, actionTitle: actionTitle, action: action)
    }

    private func showFailure(_ message: String) {
        clearState()
        showState(
            symbol: "exclamationmark.triangle",
            title: YKText("Couldn't read the sources"),
            body: message,
            actionTitle: YKText("Retry", key: "action_retry")
        ) { [weak self] in
            self?.reloadSources()
        }
    }

    private func showState(symbol: String, title: String, body: String,
                           actionTitle: String? = nil, action: (() -> Void)? = nil) {
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                    actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = state
    }

    private func clearState() {
        stateView?.removeFromSuperview()
        stateView = nil
    }

    @objc private func extensionsChanged() {
        guard !suppressExtensionsNotification else { return }
        reloadSources()
    }

    @objc private func preferencesChanged() {
        rebuildFromCache()
    }

    /// Only the "Not installed" rows depend on the library, so a library write reloads just them.
    @objc private func libraryChanged() {
        Task { [weak self] in
            guard let self, loadState == .ready else { return }
            missingSources = await loadMissingSources(installed: allSources)
            rebuildFromCache()
        }
    }

    /// A live text size change re-measures the rows and the section headers from the cached
    /// sections. It waits one main-actor turn so the cells take the new trait first, and it
    /// fetches no source listing again.
    private func textSizeChanged() {
        Task { [weak self] in
            guard let self, activeTab == .sources, loadState == .ready, !table.isHidden else { return }
            table.reloadData()
        }
    }

    @objc private func appForegrounded() {
        reloadSources()
    }

    // MARK: Navigation

    private func openGlobalSearch() {
        navigationController?.pushViewController(
            YKGlobalSearchViewController(context: context),
            animated: true
        )
    }

    private func openSourcesFilter() {
        navigationController?.pushViewController(
            YKSourcesFilterViewController(context: context),
            animated: true
        )
    }

    private func showFeed() {
        activeTab = .feed
        pills.selectedIndex = tabIndex(.feed)
        if feedController == nil {
            let controller = YKFeedViewController(context: context)
            controller.onContentChange = { [weak self] in self?.updateTopBarActions() }
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            feedHost.addSubview(controller.view)
            NSLayoutConstraint.activate([
                controller.view.topAnchor.constraint(equalTo: feedHost.topAnchor),
                controller.view.leadingAnchor.constraint(equalTo: feedHost.leadingAnchor),
                controller.view.trailingAnchor.constraint(equalTo: feedHost.trailingAnchor),
                controller.view.bottomAnchor.constraint(equalTo: feedHost.bottomAnchor),
            ])
            controller.didMove(toParent: self)
            feedController = controller
        }
        updateTopBarActions()
        applySourcesVisibility()
        feedController?.reload(sources: allSources)
        UIAccessibility.post(notification: .screenChanged, argument: feedHost)
    }

    private func showExtensions() {
        activeTab = .extensions
        pills.selectedIndex = tabIndex(.extensions)
        updateTopBarActions()
        if extensionsController == nil {
            let controller = YKExtensionsViewController(context: context)
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            extensionHost.addSubview(controller.view)
            NSLayoutConstraint.activate([
                controller.view.topAnchor.constraint(equalTo: extensionHost.topAnchor),
                controller.view.leadingAnchor.constraint(equalTo: extensionHost.leadingAnchor),
                controller.view.trailingAnchor.constraint(equalTo: extensionHost.trailingAnchor),
                controller.view.bottomAnchor.constraint(equalTo: extensionHost.bottomAnchor),
            ])
            controller.didMove(toParent: self)
            extensionsController = controller
        }
        applySourcesVisibility()
        updateTopBarActions()
        UIAccessibility.post(notification: .screenChanged, argument: extensionHost)
    }

    private func showMigration() {
        activeTab = .migrate
        pills.selectedIndex = tabIndex(.migrate)
        if migrationController == nil {
            let controller = YKMigrationViewController(context: context, mangas: [], showsTopBar: false)
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            migrationHost.addSubview(controller.view)
            NSLayoutConstraint.activate([
                controller.view.topAnchor.constraint(equalTo: migrationHost.topAnchor),
                controller.view.leadingAnchor.constraint(equalTo: migrationHost.leadingAnchor),
                controller.view.trailingAnchor.constraint(equalTo: migrationHost.trailingAnchor),
                controller.view.bottomAnchor.constraint(equalTo: migrationHost.bottomAnchor),
            ])
            controller.didMove(toParent: self)
            migrationController = controller
        }
        updateTopBarActions()
        applySourcesVisibility()
        UIAccessibility.post(notification: .screenChanged, argument: migrationHost)
    }

    private func showSources() {
        activeTab = .sources
        pills.selectedIndex = 0
        updateTopBarActions()
        applySourcesVisibility()
        UIAccessibility.post(notification: .screenChanged, argument: table)
    }

    /// A horizontal pan moves between the three tabs, the way Mihon's pager does. The outgoing
    /// page stays in place as a snapshot, so both pages follow the finger.
    private func installTabSwipes() {
        let pan = YKHorizontalPanGestureRecognizer(target: self, action: #selector(handleTabPan(_:)))
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
    }

    private var tabSlide: UIView?
    private var tabSlideDirection = 0

    private var tabHosts: [UIView] { [table, stateHost, feedHost, extensionHost, migrationHost] }

    /// The tab next to the active one in the swipe direction, or nil at an end tab.
    private func neighbourIndex(for dx: CGFloat) -> Int? {
        let next = tabIndex(activeTab) + (dx < 0 ? 1 : -1)
        return (0...3).contains(next) ? next : nil
    }

    private func selectTab(index: Int) {
        // A search field on the tab that leaves must not keep the keyboard over the new tab.
        view.endEditing(true)
        switch index {
        case 0: showSources()
        case 1: showFeed()
        case 2: showExtensions()
        default: showMigration()
        }
    }

    @objc private func handleTabPan(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: view)
        let velocity = pan.velocity(in: view)
        let horizontal = abs(translation.x) > abs(translation.y)
        switch pan.state {
        case .began, .changed:
            guard horizontal else { return }
            if tabSlideDirection == 0 {
                guard abs(translation.x) > 8, let next = neighbourIndex(for: translation.x) else { return }
                tabSlideDirection = next - tabIndex(activeTab)
                beginTabSlide(index: next)
            }
            slideTabs(to: translation.x)
        case .ended, .cancelled:
            guard tabSlideDirection != 0 else {
                // A fast flick can arrive with no changed step. It still turns the page.
                let far = abs(translation.x) > 60 || abs(velocity.x) > 500
                if pan.state == .ended, horizontal, far, let next = neighbourIndex(for: translation.x) {
                    selectTab(index: next)
                    pills.selectedIndex = next
                }
                return
            }
            let width = view.bounds.width
            let fast = abs(velocity.x) > 500 && (velocity.x < 0) == (translation.x < 0)
            endTabSlide(commit: pan.state == .ended && (abs(translation.x) > width * 0.3 || fast), velocity: velocity.x)
        default:
            break
        }
    }

    /// Shows the next tab under a snapshot of this one, then parks both off their resting places.
    private func beginTabSlide(index: Int) {
        let rect = CGRect(x: 0, y: pills.frame.maxY, width: view.bounds.width,
                          height: max(0, view.bounds.maxY - pills.frame.maxY))
        if !YKMotion.reduceMotion,
           let snapshot = view.resizableSnapshotView(from: rect, afterScreenUpdates: false,
                                                     withCapInsets: .zero) {
            snapshot.frame = rect
            snapshot.clipsToBounds = true
            view.addSubview(snapshot)
            tabSlide = snapshot
        }
        selectTab(index: index)
        // Reduce Motion: no translation; endTabSlide crossfades instead.
        if !YKMotion.reduceMotion {
            let travel = CGFloat(tabSlideDirection) * view.bounds.width
            for host in tabHosts {
                host.transform = CGAffineTransform(translationX: travel, y: 0)
            }
        }
    }

    private func slideTabs(to dx: CGFloat) {
        let travel = CGFloat(tabSlideDirection) * view.bounds.width
        tabSlide?.transform = CGAffineTransform(translationX: dx, y: 0)
        for host in tabHosts {
            host.transform = CGAffineTransform(translationX: dx + travel, y: 0)
        }
    }

    private func endTabSlide(commit: Bool, velocity: CGFloat = 0) {
        let direction = tabSlideDirection
        let travel = CGFloat(direction) * view.bounds.width
        let snapshot = tabSlide
        tabSlideDirection = 0
        tabSlide = nil
        let settle = {
            snapshot?.transform = commit ? CGAffineTransform(translationX: -travel, y: 0) : .identity
            for host in self.tabHosts {
                host.transform = commit ? .identity : CGAffineTransform(translationX: travel, y: 0)
            }
        }
        let finish = {
            snapshot?.removeFromSuperview()
            if !commit {
                self.selectTab(index: self.tabIndex(self.activeTab) - direction)
            }
            for host in self.tabHosts { host.transform = .identity }
        }
        guard !YKMotion.reduceMotion, snapshot != nil else {
            settle()
            finish()
            if YKMotion.reduceMotion {
                for host in tabHosts { host.alpha = 0 }
                UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut], animations: {
                    for host in self.tabHosts { host.alpha = 1 }
                }, completion: { _ in for host in self.tabHosts { host.alpha = 1 } })
            }
            return
        }
        let current = tabHosts.first?.transform.tx ?? 0
        let target = commit ? 0 : travel
        let width = max(1, view.bounds.width)
        let remaining = abs(target - current) / width
        var duration = min(max(remaining * YKMotion.standard, 0.12), YKMotion.standard)
        if abs(velocity) > 500 { duration = max(0.12, duration * 0.6) }
        let animator = YKMotion.spring(duration: duration)
        animator.addAnimations(settle)
        animator.addCompletion { _ in finish() }
        animator.startAnimation()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // The tab pan must not fight a horizontal carousel (the Feed cards): when the pan
        // starts on this view and the other recognizer belongs to a collection view, let
        // the carousel win instead of sliding the whole page under it.
        guard gestureRecognizer.view === view else { return true }
        return !(other.view is UICollectionView)
    }

    /// Mihon: a drag on the Browse tab row does nothing. Only the page under the row moves the tab.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer is UIPanGestureRecognizer,
              gestureRecognizer.view === view else { return true }
        let location = gestureRecognizer.location(in: view)
        return !pills.frame.contains(location)
    }

    private func updateTopBarActions() {
        switch activeTab {
        case .sources:
            topBar?.actions = [
                YKTopBar.Action(id: "browse.globalSearch", symbol: "globe",
                                label: YKText("Global search", key: "action_global_search")) { [weak self] in
                    self?.openGlobalSearch()
                },
                YKTopBar.Action(id: "browse.filterSources", symbol: "line.3.horizontal.decrease",
                                label: YKText("Filter sources")) { [weak self] in
                    self?.openSourcesFilter()
                },
            ]
        case .feed:
            // Komikku `FeedTab`: add a saved search and reorder the feed.
            let feed = feedController
            topBar?.actions = [
                YKTopBar.Action(id: "browse.feedAdd", symbol: "plus",
                                label: YKText("Add a search", key: "feed_add")) { [weak feed] in
                    feed?.presentAddSheet()
                },
                YKTopBar.Action(id: "browse.feedOrder", symbol: "arrow.up.arrow.down",
                                label: YKText("Feed order", key: "feed_order")) { [weak feed] in
                    feed?.openOrder()
                },
                YKTopBar.Action(id: "browse.feedSelect", symbol: "checklist",
                                label: YKText("Bulk selection mode", key: "action_bulk_select")) { [weak feed] in
                    feed?.beginBulkSelection()
                },
            ]
        case .migrate:
            // The Migrate page carries its own content, the same as the Extensions page.
            topBar?.actions = []
        case .extensions:
            // The Extensions tab is a hosted child. It supplies both actions for its own tab.
            guard let child = extensionsController else {
                topBar?.actions = []
                return
            }
            topBar?.actions = [
                YKTopBar.Action(id: "browse.extensionSearch", symbol: "magnifyingglass",
                                label: YKText("Search extensions", key: "action_search_extensions")) { [weak child] in
                    child?.focusExtensionSearch()
                },
                YKTopBar.Action(id: "browse.extensionMore", symbol: "ellipsis",
                                label: YKText("More options", key: "action_more_options")) { [weak self, weak child] in
                    guard let self, let child else { return }
                    child.presentExtensionOverflow(from: self.overflowAnchor)
                },
            ]
        }
    }

    private func openSource(_ source: YKSource, listing: YKSourceSearchViewController.Listing) {
        navigationController?.pushViewController(
            YKSourceSearchViewController(context: context, source: source, listing: listing),
            animated: true
        )
    }

    private func togglePin(_ source: YKSource) {
        let pinned = YKExtensionSettings.isPinned(id: source.id, preferences: context.preferences)
        let oldSections = sections
        func indexPath(of id: String, in secs: [Section]) -> IndexPath? {
            for (s, section) in secs.enumerated() {
                for (r, row) in section.rows.enumerated() {
                    if case .source(let rowSource) = row, rowSource.id == id {
                        return IndexPath(row: r, section: s)
                    }
                }
            }
            return nil
        }
        let oldPath = indexPath(of: source.id, in: oldSections)
        suppressExtensionsNotification = true
        YKExtensionSettings.setPinned(id: source.id, !pinned, preferences: context.preferences)
        suppressExtensionsNotification = false
        YKHaptics.selection()
        UIAccessibility.post(notification: .announcement,
                             argument: pinned ? "\(YKText("Unpinned")), \(source.name)" : "\(YKText("Pinned")), \(source.name)")
        updatePills()
        if loadState == .ready { sections = buildSections() }
        reloadSourceIcons()
        let newPath = indexPath(of: source.id, in: sections)
        let sameLayout = oldSections.count == sections.count
            && zip(oldSections, sections).allSatisfy { $0.title == $1.title }
        if let oldPath, let newPath, sameLayout, oldPath != newPath, !table.isHidden {
            table.performBatchUpdates({ self.table.moveRow(at: oldPath, to: newPath) }, completion: nil)
        } else if !table.isHidden, activeTab == .sources {
            table.reloadData()
        } else {
            applySourcesVisibility()
        }
        if let newPath, let cell = table.cellForRow(at: newPath) as? YKSourceRowCell {
            cell.animatePinPop()
        }
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections.indices.contains(section) ? sections[section].rows.count : 0
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard sections.indices.contains(section), let title = sections[section].title else { return nil }
        let label = UILabel()
        label.text = title.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.faint
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        let container = UIView()
        container.backgroundColor = YKTokens.background
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: YKSpace.screen),
            label.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -YKSpace.screen),
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: YKSpace.md),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -YKSpace.sm),
        ])
        return container
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard sections.indices.contains(indexPath.section),
              sections[indexPath.section].rows.indices.contains(indexPath.row) else {
            return UITableViewCell()
        }
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .source(let source):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKSourceRowCell.reuseIdentifier, for: indexPath) as? YKSourceRowCell
            let pinned = YKExtensionSettings.isPinned(id: source.id, preferences: context.preferences)
            cell?.configure(
                source: source,
                pinned: pinned,
                isLocal: YKSourceLanguage.isLocal(source),
                latestTitle: YKText("Latest", key: "latest"),
                pinTitle: YKText("Pin", key: "action_pin"),
                unpinTitle: YKText("Unpin", key: "action_unpin"),
                onLatest: { [weak self] in self?.openSource(source, listing: .latest) },
                onPin: { [weak self] in self?.togglePin(source) }
            )
            cell?.setSourceIcon(sourceIcons[source.id])
            return cell ?? UITableViewCell()
        case .failure(let failure):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKFailedSourceCell.reuseIdentifier, for: indexPath) as? YKFailedSourceCell
            cell?.configure(failure: failure)
            return cell ?? UITableViewCell()
        case .missingSource(let missing):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKSourceRowCell.reuseIdentifier, for: indexPath) as? YKSourceRowCell
            cell?.configure(
                missing: missing,
                notInstalledTitle: YKText("Not installed", key: "not_installed"),
                entriesTitle: YKText("entries in the library")
            )
            return cell ?? UITableViewCell()
        case .addExtension:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKAddExtensionCell.reuseIdentifier, for: indexPath) as? YKAddExtensionCell
            cell?.configure(
                title: YKText("Add extension"),
                subtitle: YKText("Choose an APK file that you own.")
            )
            return cell ?? UITableViewCell()
        case .note:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKNoteCell.reuseIdentifier, for: indexPath) as? YKNoteCell
            cell?.configure(YKText("Sources come from the extensions you install. No repository is preloaded."))
            return cell ?? UITableViewCell()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard sections.indices.contains(indexPath.section),
              sections[indexPath.section].rows.indices.contains(indexPath.row) else { return }
        switch sections[indexPath.section].rows[indexPath.row] {
        case .source(let source):
            openSource(source, listing: .popular)
        case .missingSource(let missing):
            showMissingSource(missing)
        case .addExtension:
            showExtensions()
        case .failure, .note:
            break
        }
    }

    /// The extension is gone, so no feed can open. The alert names the fix instead of doing nothing.
    private func showMissingSource(_ missing: YKMissingSource) {
        YKAlert.present(
            title: missing.name,
            message: YKText("This source is not installed. Install its extension again to open it."),
            actions: [
                YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel),
                YKAlertAction(YKText("Extensions", key: "label_extensions")) { [weak self] in
                    self?.showExtensions()
                },
            ],
            from: view
        )
    }
}

/// The Extensions tab runs as a hosted child, while Browse owns the top bar. The child supplies
/// the two actions that belong to that tab so the bar never shows a dead button.
@MainActor
protocol YKExtensionTabActions: AnyObject {
    /// Puts the keyboard in the extension search field.
    func focusExtensionSearch()
    /// Opens the extension filter and store actions, anchored below `source`.
    func presentExtensionOverflow(from source: UIView)
}
