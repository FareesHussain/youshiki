import UIKit

/// Library root. Real entries only: local grid/list, query search, tri-state
/// filters, categories, selection and bulk actions.
@MainActor
final class YKLibraryViewController: YKViewController {
    /// The shell can move to Browse for the honest empty state. When nil, the
    /// empty state says where to add a source instead of dead-ending.
    var onBrowseSources: (() -> Void)?

    private let context: YKAppContext
    private let collectionView: UICollectionView
    private var dataSource: UICollectionViewDiffableDataSource<String, String>!
    private let searchField = YKLibrarySearchField()
    private let searchWrap = UIView()
    private let pills = YKPills(titles: [], style: .tab)
    private let summaryLabel = UILabel()
    private let headerStack = UIStackView()
    private let emptyHost = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let selectionHint = UILabel()

    private var entries: [LibraryEntry] = []
    private var reading = YKReadingState()
    private var sourcesByID: [String: YKSource] = [:]
    private var jobs: [YKDownloadJob] = []
    private var itemsByID: [String: YKLibraryItem] = [:]
    private var mangasByID: [String: YKManga] = [:]
    private var items: [YKLibraryItem] = []
    private var tabs: [YKLibraryTab] = []
    private var displayedIDs: [String] = []
    /// The grid's sections. One empty-titled section when the library is ungrouped.
    private var displayedSections: [(title: String, ids: [String])] = []
    private var groupMode: YKLibraryGroupMode = .categories
    private var activeTabIndex = 0
    private var selection: Set<String> = []
    /// Selection mode outlives an empty set, so the bar stays until Close.
    private var isSelecting = false
    /// The Options → Select between mode: two taps set the range.
    private var selectBetween = false
    private var rangeAnchor: (tabID: String, itemID: String)?
    private var searchQuery = ""
    private var isSearching = false
    private var loadWork: Task<Void, Never>?
    private var enrichmentWork: Task<Void, Never>?
    private var coverBackfill: Task<Void, Never>?
    /// IDs whose cover fetch failed in this session, so a dead URL is not retried on every reload.
    private var coverFailures: Set<String> = []
    private var resumeWork: Task<Void, Never>?
    private var needsReload = true
    private var loadFailed = false
    private var loadMessage: String?
    private var lastIsLandscape = false

    private var displayMode: YKLibraryDisplayMode = .comfortable
    private var portraitColumns = 4
    private var landscapeColumns = 0
    private var globalSort = YKLibrarySort(.lastUpdate, ascending: true)
    private var randomSeed = 0
    private var filterState = YKLibraryFilterState()
    private var continueReadingButton = true
    private var categoryTabs = true
    private var showItemCount = true
    private var categorizedDisplay = false
    private var unreadBadge = true
    private var downloadBadge = true
    private var localBadge = true
    private var languageBadge = false
    private var trackerSummaries: [YKTrackerSummary] = []
    private var trackerStates: [Int: YKLibraryTriState] = [:]
    private var trackerIDsByManga: [String: Set<Int>] = [:]
    private var trackerScoresByManga: [String: Double] = [:]
    private var completedChapterIDs: Set<String> = []
    private var queuedChapterIDs: Set<String> = []
    private var defaultChapterFlags = YKChapterDefaults()
    private let selectionBar = YKLibrarySelectionBar()
    private let globalSearchRow = YKLibrarySettingRow(
        symbol: "globe", title: "", subtitle: nil, value: nil)
    private let globalSearchWrap = UIView()
    private var isVisible: Bool {
        viewIfLoaded?.window != nil
            && navigationController?.topViewController === self
            && presentedViewController == nil
    }
    private var hasAnyActiveFilter: Bool {
        filterState.hasActiveFilters || filterState.downloadedOnly
            || trackerStates.values.contains { $0 != .disabled }
    }

    private static let gridSpacing: CGFloat = 10
    private static let gridLineSpacing: CGFloat = 12

    init(context: YKAppContext) {
        self.context = context
        let layout = YKGridFlowLayout()
        layout.minimumLineSpacing = Self.gridLineSpacing
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Life cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        buildViews()
        buildDataSource()
        registerNotifications()
        installTopBar(selecting: false)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if needsReload { reload() }
        if isSelecting || isSearching { ykTabShell?.setBarVisible(false, animated: false) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        ykTabShell?.setBarVisible(true, animated: false)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateLayoutIfNeeded()
    }

    // MARK: Build

    private func buildViews() {
        headerStack.axis = .vertical
        headerStack.spacing = YKSpace.sm
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        searchField.onChange = { [weak self] text in self?.applySearch(text) }
        searchField.onSubmit = { [weak self] in self?.view.endEditing(true) }
        searchField.isHidden = true
        // Inset like every other header row; the field itself stays full-width inside its wrap.
        searchWrap.addSubview(searchField)
        searchField.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: searchWrap.topAnchor),
            searchField.bottomAnchor.constraint(equalTo: searchWrap.bottomAnchor),
            searchField.leadingAnchor.constraint(equalTo: searchWrap.leadingAnchor, constant: YKSpace.screen),
            searchField.trailingAnchor.constraint(equalTo: searchWrap.trailingAnchor, constant: -YKSpace.screen),
        ])
        searchWrap.isHidden = true
        headerStack.addArrangedSubview(searchWrap)

        pills.onSelect = { [weak self] index in
            self?.changeCategory(to: index)
        }
        headerStack.addArrangedSubview(pills)

        summaryLabel.font = YKFont.caption(13)
        summaryLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.textColor = YKTokens.textSecondary
        summaryLabel.numberOfLines = 0
        summaryLabel.isAccessibilityElement = true
        summaryLabel.accessibilityTraits = .staticText
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        let summaryWrap = UIView()
        summaryWrap.addSubview(summaryLabel)
        NSLayoutConstraint.activate([
            summaryLabel.topAnchor.constraint(equalTo: summaryWrap.topAnchor),
            summaryLabel.bottomAnchor.constraint(equalTo: summaryWrap.bottomAnchor),
            summaryLabel.leadingAnchor.constraint(equalTo: summaryWrap.leadingAnchor, constant: YKSpace.screen),
            summaryLabel.trailingAnchor.constraint(equalTo: summaryWrap.trailingAnchor, constant: -YKSpace.screen),
        ])
        headerStack.addArrangedSubview(summaryWrap)

        selectionHint.font = YKFont.caption(13)
        selectionHint.textColor = YKTokens.textSecondary
        selectionHint.numberOfLines = 0
        selectionHint.text = YKText("Select titles to mark read, download or move to a category.")
        selectionHint.isHidden = true
        selectionHint.translatesAutoresizingMaskIntoConstraints = false
        let hintWrap = UIView()
        hintWrap.addSubview(selectionHint)
        NSLayoutConstraint.activate([
            selectionHint.topAnchor.constraint(equalTo: hintWrap.topAnchor),
            selectionHint.bottomAnchor.constraint(equalTo: hintWrap.bottomAnchor),
            selectionHint.leadingAnchor.constraint(equalTo: hintWrap.leadingAnchor, constant: YKSpace.screen),
            selectionHint.trailingAnchor.constraint(equalTo: hintWrap.trailingAnchor, constant: -YKSpace.screen),
        ])
        headerStack.addArrangedSubview(hintWrap)
        hintWrap.isHidden = true
        hintWrap.tag = 1001

        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.delegate = self
        collectionView.register(YKCoverCell.self, forCellWithReuseIdentifier: YKCoverCell.reuseIdentifier)
        collectionView.register(YKLibraryListCell.self, forCellWithReuseIdentifier: YKLibraryListCell.reuseIdentifier)
        collectionView.disableOverscroll()
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        // Assigned after `primaryScrollView` (whose setter forces `.always`): the section
        // insets already carry the safe area per edge, so the scroll view must not add it again.
        primaryScrollView = collectionView
        collectionView.contentInsetAdjustmentBehavior = .never

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.35
        collectionView.addGestureRecognizer(longPress)
        installCategorySwipes()

        emptyHost.translatesAutoresizingMaskIntoConstraints = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true

        globalSearchRow.onTap = { [weak self] in self?.openGlobalSearch() }
        globalSearchRow.translatesAutoresizingMaskIntoConstraints = false
        globalSearchWrap.addSubview(globalSearchRow)
        NSLayoutConstraint.activate([
            globalSearchRow.topAnchor.constraint(equalTo: globalSearchWrap.topAnchor),
            globalSearchRow.bottomAnchor.constraint(equalTo: globalSearchWrap.bottomAnchor),
            globalSearchRow.leadingAnchor.constraint(equalTo: globalSearchWrap.leadingAnchor,
                                                     constant: YKSpace.screen),
            globalSearchRow.trailingAnchor.constraint(equalTo: globalSearchWrap.trailingAnchor,
                                                      constant: -YKSpace.screen),
            // A plain container has no height of its own, so the stack stretched it to the free
            // space left by the hidden collection. Tie it to the row and the card keeps its size.
            globalSearchWrap.heightAnchor.constraint(equalTo: globalSearchRow.heightAnchor),
        ])
        globalSearchWrap.isHidden = true
        headerStack.insertArrangedSubview(globalSearchWrap, at: 1)

        selectionBar.categoriesButton.addAction(UIAction { [weak self] _ in
            self?.presentChangeCategory()
        }, for: .touchUpInside)
        selectionBar.readButton.addAction(UIAction { [weak self] _ in
            self?.markSelection(read: true)
        }, for: .touchUpInside)
        selectionBar.unreadButton.addAction(UIAction { [weak self] _ in
            self?.markSelection(read: false)
        }, for: .touchUpInside)
        selectionBar.moreButton.addAction(UIAction { [weak self] _ in
            self?.presentSelectionMenu()
        }, for: .touchUpInside)
        selectionBar.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(headerStack)
        view.addSubview(collectionView)
        view.addSubview(emptyHost)
        view.addSubview(spinner)
        view.addSubview(selectionBar)

        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerStack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerStack.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            collectionView.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: YKSpace.sm),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyHost.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: YKSpace.sm),
            emptyHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            emptyHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyHost.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            selectionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            selectionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            selectionBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                                                 constant: -YKSpace.sm),
        ])
        let searchHeight = searchField.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget)
        searchHeight.priority = .init(999)
        searchHeight.isActive = true
        // The header carries only its rows. A soft zero height keeps the solver from handing it the
        // free space, which used to stretch the global-search card over the screen.
        let headerHug = headerStack.heightAnchor.constraint(equalToConstant: 0)
        headerHug.priority = .defaultLow
        headerHug.isActive = true
        pills.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true

        rootRetapAction = { [weak self] in
            guard let self, !self.isSelecting, !self.isSearching else { return false }
            self.presentSettings(tab: .display)
            return true
        }
    }

    private func buildDataSource() {
        dataSource = UICollectionViewDiffableDataSource<String, String>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, id in
            guard let self, let item = self.itemsByID[id] else { return nil }
            if self.displayMode.isList {
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: YKLibraryListCell.reuseIdentifier, for: indexPath) as! YKLibraryListCell
                cell.onSelect = { [weak self] in self?.toggleSelection(id) }
                cell.configure(
                    item: item, manga: self.mangasByID[id], imageLoader: self.context.images,
                    isSelected: self.selection.contains(id),
                    badges: self.badges(for: item),
                    descriptive: self.displayMode == .descriptiveList)
                return cell
            }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: YKCoverCell.reuseIdentifier, for: indexPath) as! YKCoverCell
            guard let manga = self.mangasByID[id] else { return cell }
            let style: YKCoverStyle = self.displayMode == .comfortable ? .comfortable
                : (self.displayMode == .coverOnly ? .coverOnly : .compact)
            cell.onSelect = { [weak self] in self?.toggleSelection(id) }
            cell.configure(manga: manga, imageLoader: self.context.images, style: style,
                           badges: self.badges(for: item), isInLibrary: true,
                           isSelected: self.selection.contains(id))
            // Mihon shows the play button on entries with downloaded chapters.
            cell.setContinueReading(self.continueReadingButton && item.downloadCount > 0
                ? { [weak self] in self?.resume(itemID: id) } : nil)
            return cell
        }
        dataSource.supplementaryViewProvider = { [weak self] collectionView, kind, indexPath in
            guard kind == UICollectionView.elementKindSectionHeader,
                  let self, self.displayedSections.indices.contains(indexPath.section) else { return nil }
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind, withReuseIdentifier: YKLibraryGroupHeaderView.reuseIdentifier,
                for: indexPath) as? YKLibraryGroupHeaderView
            header?.configure(title: self.displayedSections[indexPath.section].title)
            return header
        }
        collectionView.register(YKLibraryGroupHeaderView.self,
                                forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                withReuseIdentifier: YKLibraryGroupHeaderView.reuseIdentifier)
        collectionView.dataSource = dataSource
    }

    // MARK: Load

    private func reload() {
        needsReload = false
        loadWork?.cancel()
        loadWork = Task { [weak self] in
            guard let self else { return }
            await self.load()
        }
    }

    private func load() async {
        readPreferences()
        installTopBar(selecting: isSelecting)
        spinner.startAnimating()
        do {
            async let entryList = context.library.entries()
            async let snapshot = context.reading.snapshot()
            async let jobList = context.downloads.jobs()
            async let downloadedList = context.downloads.downloadedChapterIDs()
            let loadedEntries = try await entryList
            // Titles and covers paint from the entry list alone. The reading document is 9 MB and
            // the download manifests are 584 files, so their checks continue behind this first frame.
            guard !Task.isCancelled else { return }
            entries = loadedEntries
            await rebuild(animated: false)
            spinner.stopAnimating()
            let state = try await snapshot
            let loadedJobs = (try? await jobList) ?? []
            let downloaded = try await downloadedList
            guard !Task.isCancelled else { return }
            entries = loadedEntries
            reading = state
            jobs = loadedJobs
            completedChapterIDs = downloaded
            queuedChapterIDs = Set(loadedJobs.filter { $0.status == .queued || $0.status == .downloading
                || $0.status == .paused }.map(\.chapter.id))
            loadFailed = false
            loadMessage = nil
            await rebuild(animated: false)
            spinner.stopAnimating()
            #if DEBUG
            print("YK library-ready")
            #endif
            startEnrichment()
            Task { [weak self] in
                guard let self else { return }
                await self.loadSources()
                await self.loadTrackingIfNeeded()
                guard !Task.isCancelled, self.isVisible else {
                    self.needsReload = true
                    return
                }
                await self.rebuild(animated: false)
            }
        } catch {
            loadFailed = true
            loadMessage = error.localizedDescription
            spinner.stopAnimating()
            render()
        }
    }

    private func loadSources() async {
        do {
            try await YKEngineAPI.prepare(paths: context.paths)
            let sources = try await YKEngineAPI.sources(paths: context.paths)
            guard !Task.isCancelled else { return }
            sourcesByID = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
        } catch {
            // Keep the last source metadata; saved entries still render.
        }
    }

    private func readPreferences() {
        // ponytail: a stored comfortable or cover-only grid renders as Grid, the Tachimanga grid with the
        // title on the cover. Drop this line when no device holds an older value.
        displayMode = (YKLibraryDisplayMode(rawValue: context.preferences.string(
            YKLibraryKey.displayMode, default: YKLibraryKey.defaultDisplayMode)) ?? .comfortable).offeredMode
        portraitColumns = context.preferences.int(YKLibraryKey.portraitColumns, default: 4)
        landscapeColumns = context.preferences.int(YKLibraryKey.landscapeColumns, default: 0)
        globalSort = YKLibrarySort(serialized: context.preferences.string(
            YKLibraryKey.sortingMode, default: YKLibraryKey.defaultSort))
        randomSeed = context.preferences.int(YKLibraryKey.randomSeed, default: 0)
        continueReadingButton = context.preferences.bool(YKLibraryKey.continueReading, default: true)
        categoryTabs = context.preferences.bool(YKLibraryKey.categoryTabs, default: true)
        showItemCount = context.preferences.bool(YKLibraryKey.numberOfItems, default: false)
        categorizedDisplay = context.preferences.bool("categorized_display", default: false)
        groupMode = YKLibraryGroupMode(rawValue: context.preferences.int(
            YKLibraryKey.grouping, default: 0)) ?? .categories
        unreadBadge = context.preferences.bool(YKLibraryKey.unreadBadge, default: true)
        downloadBadge = context.preferences.bool(YKLibraryKey.downloadBadge, default: true)
        localBadge = context.preferences.bool(YKLibraryKey.localBadge, default: true)
        languageBadge = context.preferences.bool(YKLibraryKey.languageBadge, default: false)
        filterState = YKLibraryFilterState(
            downloaded: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterDownloaded, default: 0)) ?? .disabled,
            unread: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterUnread, default: 0)) ?? .disabled,
            started: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterStarted, default: 0)) ?? .disabled,
            bookmarked: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterBookmarked, default: 0)) ?? .disabled,
            completed: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterCompleted, default: 0)) ?? .disabled,
            lewd: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterLewd, default: 0)) ?? .disabled,
            intervalCustom: YKLibraryTriState(rawValue: context.preferences.int(
                YKLibraryKey.filterIntervalCustom, default: 0)) ?? .disabled,
            sourceIDs: Set(context.preferences.strings(YKLibraryKey.filterSources, default: [])),
            tags: Set(context.preferences.strings("filter_tags", default: [])),
            categoryIDs: Set(context.preferences.strings(YKLibraryKey.filterCategories, default: [])),
            downloadedOnly: context.preferences.bool("pref_downloaded_only", default: false),
            skipOutsideReleasePeriod: context.preferences.strings(
                "library_update_manga_restriction",
                default: YKLibraryKey.defaultMangaRestrictions).contains("manga_outside_release_period"))
        defaultChapterFlags = YKChapterDefaults(
            unread: YKChapterUnreadFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_read", default: 0)) ?? .all,
            downloaded: YKChapterDownloadFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_downloaded", default: 0)) ?? .all,
            bookmarked: YKChapterBookmarkFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_bookmarked", default: 0)) ?? .all,
            sort: YKChapterSort(rawValue: context.preferences.int(
                "default_chapter_sort_by_source_or_number", default: 1)) ?? .number,
            ascending: context.preferences.bool(
                "default_chapter_sort_by_ascending_or_descending", default: false),
            display: YKChapterDisplay(rawValue: context.preferences.int(
                "default_chapter_display_by_name_or_number", default: 0)) ?? .name)
        trackerStates = Dictionary(uniqueKeysWithValues: trackerSummaries.map { summary in
            (summary.id, YKLibraryTriState(rawValue: context.preferences.int(
                "pref_filter_library_tracked_\(summary.id)_v2", default: 0)) ?? .disabled)
        })
    }

    private func loadTrackingIfNeeded() async {
        trackerSummaries = await context.tracking.loggedInTrackerSummaries()
        trackerStates = Dictionary(uniqueKeysWithValues: trackerSummaries.map { summary in
            (summary.id, YKLibraryTriState(rawValue: context.preferences.int(
                "pref_filter_library_tracked_\(summary.id)_v2", default: 0)) ?? .disabled)
        })
        guard !trackerSummaries.isEmpty else {
            trackerIDsByManga = [:]
            trackerScoresByManga = [:]
            return
        }
        let anyTrackerFilter = trackerStates.values.contains { $0 != .disabled }
        let needsScores = effectiveSortUsesTracker() || anyTrackerFilter
        guard needsScores else {
            trackerIDsByManga = [:]
            trackerScoresByManga = [:]
            return
        }
        var ids: [String: Set<Int>] = [:]
        var scores: [String: Double] = [:]
        for entry in entries {
            let mangaID = entry.id
            if let bound = try? await context.tracking.trackerIDs(mangaID: mangaID) {
                ids[mangaID] = bound
            }
            if let map = try? await context.tracking.trackerScores10(mangaID: mangaID) {
                let values = map.values.filter { $0 > 0 }
                if !values.isEmpty {
                    scores[mangaID] = values.reduce(0, +) / Double(values.count)
                }
            }
        }
        trackerIDsByManga = ids
        trackerScoresByManga = scores
    }

    private func effectiveSortUsesTracker() -> Bool {
        if globalSort.type == .trackerMean { return true }
        guard categorizedDisplay else { return false }
        return reading.categories.contains { category in
            category.sort.flatMap(YKLibrarySortType.init(rawValue:)) == .trackerMean
        }
    }

    private func rebuild(animated: Bool) async {
        let entryList = entries
        let state = reading
        let sourceMap = sourcesByID
        let downloaded = completedChapterIDs
        let scores = trackerScoresByManga
        let built = await Task.detached(priority: .userInitiated) {
            Self.makeItems(entries: entryList, state: state, sources: sourceMap,
                           downloaded: downloaded, trackerScores: scores)
        }.value
        guard !Task.isCancelled else { return }
        items = built
        itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        mangasByID = Dictionary(uniqueKeysWithValues: items.map { item in
            (item.id, state.mangas[item.id] ?? Self.manga(for: item))
        })
        selection = selection.filter { itemsByID[$0] != nil }
        rebuildTabs()
        render()
        applyItems(animated: animated)
    }

    nonisolated private static func manga(for item: YKLibraryItem) -> YKManga {
        YKManga(sourceID: item.sourceID, url: item.mangaURL, title: item.title,
                author: item.author, artist: item.artist, thumbnailURL: item.thumbnailURL,
                description: item.descriptionText, genres: item.genres, status: item.status,
                sourceName: item.sourceName, stableSourceID: item.stableSourceID)
    }

    nonisolated private static func makeItems(
        entries: [LibraryEntry], state: YKReadingState, sources: [String: YKSource],
        downloaded: Set<String>, trackerScores: [String: Double]
    ) -> [YKLibraryItem] {
        let isoFormatter = ISO8601DateFormatter()
        var updatesByManga: [String: Date] = [:]
        for update in state.updates {
            if let current = updatesByManga[update.manga.id] {
                updatesByManga[update.manga.id] = max(current, update.fetchedAt)
            } else {
                updatesByManga[update.manga.id] = update.fetchedAt
            }
        }
        return entries.map { entry in
            let manga = state.mangas[entry.id] ?? YKManga(entry: entry)
            let source = sources[entry.sourceID]
            let isLocal = entry.sourceID == "local" || manga.stableSourceID == "0"
                || manga.sourceName == "Local source"
            let chapters = state.chapters[entry.id] ?? []
            var readCount = 0
            var bookmarkCount = 0
            var downloadCount = 0
            var lastRead: Date?
            var latestUpload: Date?
            for chapter in chapters {
                let progress = state.progress[chapter.id]
                if progress?.isRead == true { readCount += 1 }
                if progress?.isBookmarked == true { bookmarkCount += 1 }
                if downloaded.contains(chapter.id) { downloadCount += 1 }
                if let date = progress?.lastReadAt {
                    lastRead = max(lastRead ?? date, date)
                }
                if let uploaded = chapter.uploadedAt {
                    latestUpload = max(latestUpload ?? uploaded, uploaded)
                }
            }
            if lastRead == nil { lastRead = entry.lastReadAt }
            let options = state.mangaOptions[entry.id] ?? [:]
            let fetchInterval = intValue(options["fetchInterval"]) ?? 0
            let nextUpdate = dateValue(options["nextUpdate"], formatter: isoFormatter)
                ?? YKReleaseTiming.nextUpdate(chapters: chapters, options: options)
            let storedLastUpdate = doubleValue(options["source.lastUpdate"]).map(Date.init(timeIntervalSince1970:))
            let lastUpdate = storedLastUpdate ?? latestUpload ?? updatesByManga[entry.id] ?? state.fetchedAt[entry.id]
            let total = chapters.isEmpty ? max(0, entry.unreadCount) : chapters.count
            return YKLibraryItem(
                id: entry.id, sourceID: entry.sourceID, mangaURL: entry.mangaURL,
                title: manga.title, author: manga.author, artist: manga.artist,
                descriptionText: manga.description, genres: manga.genres,
                notes: state.notes[entry.id] ?? "",
                tags: state.tags[entry.id] ?? [],
                sourceName: manga.sourceName ?? source?.name ?? (isLocal ? "Local source" : ""),
                sourceLanguage: source?.language ?? (isLocal ? "other" : ""),
                stableSourceID: manga.stableSourceID ?? source?.stableID ?? (isLocal ? "0" : ""),
                isLocal: isLocal, thumbnailURL: manga.thumbnailURL ?? entry.thumbnailURL,
                status: manga.status,
                addedAt: entry.addedAt, lastReadAt: lastRead, lastUpdateAt: lastUpdate,
                latestUploadAt: latestUpload, chapterFetchedAt: state.fetchedAt[entry.id],
                nextUpdateAt: nextUpdate, fetchInterval: fetchInterval,
                trackerScore: trackerScores[entry.id],
                totalChapters: total, readCount: readCount, bookmarkCount: bookmarkCount,
                downloadCount: downloadCount,
                categoryIDs: state.categoryIDs[entry.id] ?? [])
        }
    }

    nonisolated private static func intValue(_ value: YKValue?) -> Int? {
        switch value {
        case .int(let number): number
        case .double(let number): Int(number)
        case .string(let text): Int(text)
        default: nil
        }
    }

    nonisolated private static func doubleValue(_ value: YKValue?) -> Double? {
        switch value {
        case .double(let number): number
        case .int(let number): Double(number)
        case .string(let text): Double(text)
        default: nil
        }
    }

    nonisolated private static func dateValue(_ value: YKValue?,
                                              formatter: ISO8601DateFormatter) -> Date? {
        guard case .string(let text)? = value, !text.isEmpty else { return nil }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withFullDate]
        return formatter.date(from: text)
    }

    private func rebuildTabs() {
        var filtered = filterState.apply(
            to: items, trackerStates: trackerStates, trackerIDs: trackerIDsByManga)
        if !searchQuery.isEmpty {
            let node = YKLibraryQuery.node(for: searchQuery)
            filtered = filtered.filter { node.matches($0) }
        }
        // Mihon shows one tab for every category. A category cannot hide from the row.
        let categories = categoryInfos
        let previousID = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].id : nil
        let storedDefaultSort = context.preferences.string(
            YKLibraryKey.defaultCategorySort, default: "")
        let defaultSort = !categorizedDisplay || storedDefaultSort.isEmpty
            ? globalSort
            : YKLibrarySort(serialized: storedDefaultSort)
        tabs = YKLibraryGrouping.tabs(
            items: filtered, categories: categories, globalSort: globalSort,
            defaultCategorySort: defaultSort,
            categorizedDisplay: categorizedDisplay, randomSeed: randomSeed)
        if let previousID, let index = tabs.firstIndex(where: { $0.id == previousID }) {
            activeTabIndex = index
        } else if let first = tabs.firstIndex(where: { $0.id.isEmpty }) {
            // The open category was hidden or deleted. Default holds every entry, so it is the
            // only tab that is always a safe home.
            activeTabIndex = first
            context.preferences.set(first, for: YKLibraryKey.lastUsedCategory)
        } else {
            let saved = context.preferences.int(YKLibraryKey.lastUsedCategory, default: 0)
            activeTabIndex = tabs.isEmpty ? 0 : min(max(0, saved), tabs.count - 1)
        }
        // The title and the tab row read preferences that `reload()` reads after `viewDidLoad`,
        // so the bar is installed again here.
        if !isSelecting && !isSearching { installTopBar(selecting: false) }
        updateDisplayedItems(animated: false)
    }

    private func updateDisplayedItems(animated: Bool) {
        displayedIDs = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].itemIDs : []
        displayedSections = YKLibraryGroupSections.build(
            displayedIDs.compactMap { itemsByID[$0] }, mode: groupMode
        ).map { (title: $0.title, ids: $0.items.map(\.id)) }
        (collectionView.collectionViewLayout as? UICollectionViewFlowLayout)?.headerReferenceSize =
            CGSize(width: collectionView.bounds.width,
                   height: groupMode == .categories ? 0 : 34)
        if isSelecting || isSearching {
            installTopBar(selecting: isSelecting)
            ykTabShell?.setBarVisible(!isSelecting && !isSearching, animated: true)
        }
        render()
        applyItems(animated: animated)
    }

    private func applyItems(animated: Bool) {
        var snapshot = NSDiffableDataSourceSnapshot<String, String>()
        // The identifier carries the group mode and the title, so a new header is built when either
        // changes. A plain index would keep the old supplementary view.
        let sectionIDs = displayedSections.enumerated().map { index, section in
            "g\(groupMode.rawValue)-\(index)-\(section.title)"
        }
        snapshot.appendSections(sectionIDs)
        for (index, section) in displayedSections.enumerated() {
            snapshot.appendItems(section.ids, toSection: sectionIDs[index])
        }
        dataSource.apply(snapshot, animatingDifferences: animated) { [weak self] in
            self?.startCoverBackfill()
        }
    }

    /// The entry at an index path, through the current sections.
    private func entryID(at indexPath: IndexPath) -> String? {
        guard displayedSections.indices.contains(indexPath.section),
              displayedSections[indexPath.section].ids.indices.contains(indexPath.item) else { return nil }
        return displayedSections[indexPath.section].ids[indexPath.item]
    }

    // MARK: Render

    /// One category selection path for the pill tap and the side swipe. Mihon keeps one scroll
    /// position per page, so a category keeps the place the owner left it in.
    private func selectCategory(_ index: Int, remember: Bool = true) {
        guard tabs.indices.contains(index) else { return }
        let previous = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex] : nil
        if let previous, index != activeTabIndex {
            categoryScrollOffsets[previous.id] = collectionView.contentOffset
        }
        let changed = index != activeTabIndex
        activeTabIndex = index
        if remember {
            context.preferences.set(index, for: YKLibraryKey.lastUsedCategory)
        }
        updateDisplayedItems(animated: false)
        installTopBar(selecting: isSelecting)
        if changed { restoreCategoryScroll() }
    }

    /// Each tab remembers its own offset, so coming back to a category lands where it was left.
    private var categoryScrollOffsets: [String: CGPoint] = [:]

    private func restoreCategoryScroll() {
        guard tabs.indices.contains(activeTabIndex) else { return }
        let id = tabs[activeTabIndex].id
        let saved = categoryScrollOffsets[id] ?? .zero
        collectionView.layoutIfNeeded()
        let inset = collectionView.adjustedContentInset
        let maximum = max(-inset.top, collectionView.contentSize.height - collectionView.bounds.height + inset.bottom)
        let y = min(max(saved.y, -inset.top), maximum)
        collectionView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
    }

    /// Mihon animates a pager move when a tab is tapped, so the tab tap and the swipe feel the same.
    private func changeCategory(to index: Int) {
        guard tabs.indices.contains(index) else { return }
        let direction = index - activeTabIndex
        guard direction != 0 else { return }
        guard abs(direction) == 1, !YKMotion.reduceMotion, view.window != nil else {
            selectCategory(index)
            return
        }
        categorySlideDirection = direction
        beginCategorySlide(index: index)
        slideCategories(to: 0)
        endCategorySlide(commit: true)
    }

    /// Mihon's library is a `HorizontalPager`: a horizontal drag on the grid moves to the next
    /// category, and the tab row follows the page. A drag on the row scrolls the row instead.
    private func installCategorySwipes() {
        let pan = YKHorizontalPanGestureRecognizer(target: self, action: #selector(handleCategoryPan(_:)))
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
    }

    private var categorySlide: UIView?
    private var categorySlideDirection = 0

    /// The two views that make one category page. The header and the tab row stay in place.
    private var categoryHosts: [UIView] { [collectionView, emptyHost] }

    private var pageRect: CGRect {
        let top = max(pills.isHidden ? 0 : pills.frame.maxY, headerStack.isHidden ? 0 : headerStack.frame.maxY)
        return CGRect(x: 0, y: top, width: view.bounds.width,
                      height: max(0, view.bounds.maxY - top))
    }

    /// The category next to the active one in the swipe direction, or nil at an end tab.
    private func neighbourCategoryIndex(for dx: CGFloat) -> Int? {
        let next = activeTabIndex + (dx < 0 ? 1 : -1)
        return tabs.indices.contains(next) ? next : nil
    }

    @objc private func handleCategoryPan(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: view)
        let velocity = pan.velocity(in: view)
        let horizontal = abs(translation.x) > abs(translation.y)
        switch pan.state {
        case .began, .changed:
            // Mihon keeps the pager live while a selection runs.
            guard horizontal else { return }
            if categorySlideDirection == 0 {
                guard abs(translation.x) > 8, let next = neighbourCategoryIndex(for: translation.x) else { return }
                categorySlideDirection = next - activeTabIndex
                beginCategorySlide(index: next)
            }
            slideCategories(to: translation.x)
        case .ended, .cancelled:
            guard categorySlideDirection != 0 else {
                // A fast fling can arrive with no changed step. It still turns the page.
                let far = abs(translation.x) > 60 || abs(velocity.x) > 500
                if pan.state == .ended, horizontal, far,
                   let next = neighbourCategoryIndex(for: translation.x) {
                    changeCategory(to: next)
                }
                return
            }
            let width = view.bounds.width
            let fast = abs(velocity.x) > 500 && (velocity.x < 0) == (translation.x < 0)
            endCategorySlide(commit: pan.state == .ended && (abs(translation.x) > width * 0.3 || fast))
        default:
            break
        }
    }

    /// Shows the next category under a snapshot of this one, then parks both off their resting places.
    private func beginCategorySlide(index: Int) {
        let rect = pageRect
        if !YKMotion.reduceMotion,
           let snapshot = view.resizableSnapshotView(from: rect, afterScreenUpdates: false,
                                                     withCapInsets: .zero) {
            snapshot.frame = rect
            snapshot.clipsToBounds = true
            view.addSubview(snapshot)
            categorySlide = snapshot
        }
        selectCategory(index)
        let travel = CGFloat(categorySlideDirection) * view.bounds.width
        for host in categoryHosts { host.transform = CGAffineTransform(translationX: travel, y: 0) }
    }

    private func slideCategories(to dx: CGFloat) {
        let travel = CGFloat(categorySlideDirection) * view.bounds.width
        categorySlide?.transform = CGAffineTransform(translationX: dx, y: 0)
        for host in categoryHosts { host.transform = CGAffineTransform(translationX: dx + travel, y: 0) }
    }

    private func endCategorySlide(commit: Bool) {
        let direction = categorySlideDirection
        let travel = CGFloat(direction) * view.bounds.width
        let snapshot = categorySlide
        categorySlideDirection = 0
        categorySlide = nil
        let settle = {
            snapshot?.transform = commit ? CGAffineTransform(translationX: -travel, y: 0) : .identity
            for host in self.categoryHosts {
                host.transform = commit ? .identity : CGAffineTransform(translationX: travel, y: 0)
            }
        }
        let finish = {
            snapshot?.removeFromSuperview()
            if !commit {
                self.selectCategory(self.activeTabIndex - direction)
            }
            for host in self.categoryHosts { host.transform = .identity }
        }
        guard !YKMotion.reduceMotion, snapshot != nil else {
            settle()
            finish()
            return
        }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut],
                       animations: settle) { _ in finish() }
    }

    private func render() {
        let hasItems = !items.isEmpty
        let searchHidden = loadFailed || !hasItems || isSelecting || !isSearching
        searchField.isHidden = searchHidden
        searchWrap.isHidden = searchHidden
        // Mihon `LibraryContent`: the row hides only when its setting is off, or when the first
        // category is the system one and no other exists. Selection and an empty grid keep it.
        pills.isHidden = !categoryTabs || tabs.count <= 1
        summaryLabel.superview?.isHidden = true
        headerStack.arrangedSubviews.first { $0.tag == 1001 }?.isHidden = !isSelecting
        selectionBar.setVisible(isSelecting, animated: view.window != nil)
        let showsGlobalRow = isSearching && !isSelecting && !searchQuery.isEmpty
        globalSearchWrap.isHidden = !showsGlobalRow
        if showsGlobalRow {
            // Every localized value of this key uses `%1$@`; the row must never show it raw.
            let template = YKText(#"Search for "%1$@" globally"#, key: "action_global_search_query")
            globalSearchRow.setTitle(template.replacingOccurrences(of: "%1$@", with: searchQuery))
        }
        updateSummary()
        updatePills()
        if loadFailed {
            collectionView.isHidden = true
            emptyHost.isHidden = false
            showEmpty(symbol: "exclamationmark.triangle", title: YKText("Library cannot be read"),
                      body: loadMessage ?? YKText("The library file cannot be read. The app keeps it for recovery."),
                      actionTitle: YKText("Retry", key: "action_retry")) { [weak self] in self?.reload() }
            return
        }
        if !hasItems {
            collectionView.isHidden = true
            emptyHost.isHidden = false
            showEmpty(symbol: "books.vertical", title: YKText("Your library is empty",
                                                              key: "information_empty_library"),
                      body: YKText("Add a source in Browse, then save a title to your library."),
                      actionTitle: YKText("Browse sources")) { [weak self] in self?.openBrowse() }
            return
        }
        if displayedIDs.isEmpty {
            collectionView.isHidden = true
            emptyHost.isHidden = false
            showCategoryEmpty()
            return
        }
        emptyHost.isHidden = true
        collectionView.isHidden = false
        clearEmpty()
    }

    private func showEmpty(symbol: String, title: String, body: String,
                           actionTitle: String?, action: (() -> Void)?) {
        clearEmpty()
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                     actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        emptyHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: emptyHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: emptyHost.trailingAnchor),
            state.topAnchor.constraint(equalTo: emptyHost.topAnchor),
            state.bottomAnchor.constraint(equalTo: emptyHost.bottomAnchor),
        ])
    }

    private func clearEmpty() {
        emptyHost.subviews.forEach { $0.removeFromSuperview() }
    }

    private func showCategoryEmpty() {
        if !searchQuery.isEmpty {
            let globalTitle = YKText("Search all sources")
            showEmpty(symbol: "magnifyingglass", title: YKText("No results found", key: "no_results_found"),
                      body: YKText("No title in this category matches your search."),
                      actionTitle: globalTitle) { [weak self] in self?.openGlobalSearch() }
            return
        }
        if hasAnyActiveFilter {
            showEmpty(symbol: "line.3.horizontal.decrease", title: YKText("No match found", key: "error_no_match"),
                      body: YKText("No title matches the active filters."),
                      actionTitle: YKText("Remove filter", key: "action_filter_empty")) { [weak self] in
                self?.clearFilters()
            }
            return
        }
        let name = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].name : ""
        showEmpty(symbol: "folder", title: "\(name) · 0",
                  body: YKText("Category is empty", key: "information_no_manga_category"),
                  actionTitle: YKText("Show all titles")) { [weak self] in self?.showAllTitles() }
    }

    /// Mihon puts the current category count in a chip beside the title and shows no second line.
    private func updateSummary() {
        summaryLabel.text = nil
        summaryLabel.superview?.isHidden = true
        guard let tab = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex] : nil else {
            topBar?.badge = nil
            return
        }
        topBar?.badge = showItemCount ? "\(tab.count)" : nil
        topBar?.subtitle = nil
        topBar?.accessibilityLabel = "\(topBarTitle), \(tab.count) \(YKText("Library entries", key: "manga"))"
    }

    private func updatePills() {
        if pills.isHidden { return }
        let titles = tabs.map { $0.isDefault ? YKText("Default", key: "label_default") : $0.name }
        let badges = showItemCount ? tabs.map { "\($0.count)" } : []
        if pillsTitles != titles || pillsBadges != badges {
            pillsTitles = titles
            pillsBadges = badges
            pills.setTitles(titles, badges: badges)
            // The bubble shows the bare count; VoiceOver gets the unit, like the top-bar chip.
            if showItemCount {
                for (index, tab) in tabs.enumerated() {
                    pills.pillView(at: index)?.accessibilityValue =
                        "\(tab.count) \(YKText("Library entries", key: "manga"))"
                }
            }
        }
        if pills.selectedIndex != activeTabIndex {
            pills.selectedIndex = activeTabIndex
        }
    }

    /// The root title in the top bar, for the VoiceOver label that carries the count.
    private var rootTitleShown = ""

    private var topBarTitle: String { rootTitleShown }

    private var pillsTitles: [String] = []
    private var pillsBadges: [String] = []

    private func badges(for item: YKLibraryItem) -> YKCoverBadges {
        YKCoverBadges(
            unreadCount: unreadBadge ? item.unreadCount : 0,
            downloadCount: downloadBadge ? item.downloadCount : 0,
            isLocal: localBadge && item.isLocal,
            sourceLanguage: languageBadge && !item.isLocal ? item.sourceLanguage : "")
    }

    // MARK: Top bar

    private func installTopBar(selecting: Bool) {
        if selecting {
            let bar = YKTopBar(
                style: .pushed,
                title: "\(selection.count) \(YKText("Selected", key: "selected"))",
                subtitle: nil,
                actions: [.init(id: "options", symbol: "checklist",
                                label: YKText("Options"),
                                handler: { [weak self] in self?.presentSelectionOptions() })])
            bar.onBack = { [weak self] in self?.clearSelection() }
            installTopBar(bar)
        } else if isSearching {
            let bar = YKTopBar(
                style: .pushed,
                title: YKText("Search", key: "action_search"),
                subtitle: nil,
                actions: [.init(id: "filter", symbol: filterSymbol,
                                label: YKText("Filter", key: "action_filter"),
                                handler: { [weak self] in self?.presentSettings(tab: .filter) })])
            bar.onBack = { [weak self] in self?.closeSearch() }
            installTopBar(bar)
        } else {
            // Mihon's LibraryViewModel.getToolbarTitle: with the tabs hidden the title names the
            // active category, and the Default category uses its own label.
            let tab = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex] : nil
            let rootTitle: String
            if categoryTabs || tab == nil {
                rootTitle = YKText("Library", key: "label_library")
            } else if tab?.isDefault == true {
                rootTitle = YKText("Default", key: "label_default")
            } else {
                rootTitle = tab?.name ?? YKText("Library", key: "label_library")
            }
            rootTitleShown = rootTitle
            let bar = YKTopBar(
                style: .root,
                title: rootTitle,
                subtitle: nil,
                actions: [
                    .init(id: "search", symbol: "magnifyingglass",
                          label: YKText("Search", key: "action_search"),
                          handler: { [weak self] in self?.openSearch() }),
                    .init(id: "filter", symbol: filterSymbol,
                          label: YKText("Filter", key: "action_filter"),
                          handler: { [weak self] in self?.presentSettings(tab: .filter) }),
                    .init(id: "more", symbol: "ellipsis",
                          label: YKText("More"),
                          handler: { [weak self] in self?.presentMoreMenu() }),
                ])
            installTopBar(bar)
        }
    }

    /// Filled while any filter is on: sources, tri-states or trackers.
    private var filterSymbol: String {
        hasAnyActiveFilter
            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
    }

    private var selectedItems: [YKLibraryItem] {
        selection.compactMap { itemsByID[$0] }
    }

    /// Mihon order first: Update library, Update category, Open random entry.
    /// VoiceOver enters selection mode from each cell's Select custom action, not from this menu.
    private func presentMoreMenu() {
        guard let source = topBar?.actionButton(id: "more") ?? topBar else { return }
        let items: [YKMenuItem] = [
            YKMenuItem(YKText("Update library", key: "action_update_library"),
                       icon: UIImage(systemName: "arrow.triangle.2.circlepath"),
                       action: { [weak self] in self?.updateLibrary(categoryOnly: false) }),
            YKMenuItem(YKText("Update category", key: "action_update_category"),
                       icon: UIImage(systemName: "arrow.clockwise"),
                       action: { [weak self] in self?.updateLibrary(categoryOnly: true) }),
            YKMenuItem(YKText("Open random entry", key: "action_open_random_manga"),
                       icon: UIImage(systemName: "dice"),
                       action: { [weak self] in self?.openRandom() }),
            // The tab long press is the quick path. This row is the fallback, so a dead press on a
            // scrolled pill never blocks the eye that shows a hidden category again.
            YKMenuItem(YKText("Edit categories", key: "action_edit_categories"),
                       icon: UIImage(systemName: "tag"),
                       action: { [weak self] in self?.openCategories() }),
        ]
        // Mihon 0.21.3 holds three items here. Selection starts on a long press, and the updates
        // summary opens from the Updates status header.
        YKMenu.present(items, from: source)
    }

    /// Options in the selection bar: the two range actions and Select all.
    private func presentSelectionOptions() {
        guard let source = topBar?.actionButton(id: "options") ?? topBar else { return }
        let items: [YKMenuItem] = [
            YKMenuItem(YKText("Select all", key: "action_select_all"),
                       icon: UIImage(systemName: "checkmark.circle"),
                       action: { [weak self] in self?.selectAll() }),
            YKMenuItem(YKText("Invert selection", key: "action_select_inverse"),
                       icon: UIImage(systemName: "arrow.left.arrow.right"),
                       action: { [weak self] in self?.invertSelection() }),
            YKMenuItem(YKText("Select between", key: "action_select_between"),
                       icon: UIImage(systemName: "arrow.left.and.right"),
                       action: { [weak self] in self?.armSelectBetween() }),
        ]
        YKMenu.present(items, from: source)
    }

    private func presentSelectionMenu() {
        guard !selectionBar.isHidden else { return }
        var items: [YKMenuItem] = [
            YKMenuItem(YKText("Bookmark chapter", key: "action_bookmark"),
                       icon: UIImage(systemName: "bookmark"),
                       action: { [weak self] in self?.markBookmarkSelection(true) }),
            YKMenuItem(YKText("Unbookmark chapter", key: "action_remove_bookmark"),
                       icon: UIImage(systemName: "bookmark.slash"),
                       action: { [weak self] in self?.markBookmarkSelection(false) }),
        ]
        if !selectedItems.allSatisfy(\.isLocal) {
            items.append(YKMenuItem(YKText("Download", key: "action_download"),
                                    icon: UIImage(systemName: "arrow.down.circle"),
                                    action: { [weak self] in self?.presentDownloadMenu() }))
        }
        items.append(YKMenuItem(YKText("Migrate", key: "action_migrate"),
                                icon: UIImage(systemName: "arrow.right.arrow.left"),
                                action: { [weak self] in self?.migrateSelection() }))
        items.append(YKMenuItem(YKText("Remove", key: "action_remove"),
                                icon: UIImage(systemName: "trash"), isDestructive: true,
                                action: { [weak self] in self?.presentRemove() }))
        YKMenu.present(items, from: selectionBar.moreButton)
    }

    private func presentDownloadMenu() {
        guard !selectionBar.isHidden else { return }
        let local = selectedItems.allSatisfy(\.isLocal)
        guard !local else {
            showAlert(YKText("Download", key: "action_download"),
                      message: YKText("Local titles are already on this device."))
            return
        }
        let choices: [(String, YKLibraryDownloadChoice)] = [
            (YKPlural("next_chapters", count: 1, arguments: ["1"]), .next(1)),
            (YKPlural("next_chapters", count: 5, arguments: ["5"]), .next(5)),
            (YKPlural("next_chapters", count: 10, arguments: ["10"]), .next(10)),
            (YKPlural("next_chapters", count: 25, arguments: ["25"]), .next(25)),
            (YKText("Unread", key: "download_unread"), .unread),
            (YKText("Bookmarked", key: "download_bookmarked"), .bookmarked),
        ]
        YKMenu.present(choices.map { pair in
            YKMenuItem(pair.0, icon: UIImage(systemName: "arrow.down")) { [weak self] in
                self?.downloadSelection(pair.1)
            }
        }, from: selectionBar.moreButton)
    }

    // MARK: Actions

    private func openDetail(_ item: YKLibraryItem) {
        YKScreenTiming.mark("detail-tap")
        view.endEditing(true)
        let detail = YKMangaDetailViewController(context: context, sourceID: item.sourceID,
                                                 mangaURL: item.mangaURL)
        navigationController?.pushViewController(detail, animated: true)
    }

    private func resume(itemID: String) {
        guard resumeWork == nil else { return }
        guard let item = itemsByID[itemID] else { return }
        view.endEditing(true)
        resumeWork = Task { [weak self] in
            guard let self else { return }
            defer { self.resumeWork = nil }
            guard let (manga, chapter) = await self.nextUnread(for: item) else { return }
            let reader = YKReaderViewController(context: self.context, manga: manga, chapter: chapter)
            self.navigationController?.pushViewController(reader, animated: true)
        }
    }

    private func nextUnread(for item: YKLibraryItem) async -> (YKManga, YKChapter)? {
        var state = (try? await context.reading.snapshot()) ?? reading
        var manga = state.mangas[item.id] ?? mangasByID[item.id] ?? Self.manga(for: item)
        var chapters = state.chapters[item.id] ?? []
        if chapters.isEmpty {
            do {
                try await YKEngineAPI.prepare(paths: context.paths)
                chapters = try await YKEngineAPI.chapters(sourceID: item.sourceID, mangaURL: item.mangaURL)
                try await context.reading.save(manga: manga, chapters: chapters)
                state = (try? await context.reading.snapshot()) ?? state
                self.reading = state
                self.chaptersChanged()
                chapters = state.chapters[item.id] ?? chapters
                manga = state.mangas[item.id] ?? manga
            } catch {
                showAlert(YKText("Chapters cannot be loaded"),
                          message: error.localizedDescription,
                          actions: [YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                                    YKAlertAction(YKText("Retry", key: "action_retry")) { [weak self] in
                                        self?.resume(itemID: item.id)
                                    }])
                return nil
            }
        }
        let flags = YKChapterFlags(options: state.mangaOptions[item.id] ?? [:], defaults: defaultChapterFlags)
        let downloaded = completedChapterIDs
        let filtered = chapters.filter { chapter in
            let progress = state.progress[chapter.id]
            switch flags.unread {
            case .all: break
            case .readOnly: if progress?.isRead != true { return false }
            case .unreadOnly: if progress?.isRead == true { return false }
            }
            switch flags.bookmarked {
            case .all: break
            case .bookmarkedOnly: if progress?.isBookmarked != true { return false }
            case .notBookmarkedOnly: if progress?.isBookmarked == true { return false }
            }
            switch flags.downloaded {
            case .all: break
            case .downloadedOnly: if !item.isLocal && !downloaded.contains(chapter.id) { return false }
            case .notDownloadedOnly: if item.isLocal || downloaded.contains(chapter.id) { return false }
            }
            if let scanlator = chapter.scanlator, flags.excludedScanlators.contains(scanlator) { return false }
            return true
        }
        let ordered = Self.order(filtered, sort: flags.sort, ascending: flags.ascending)
        let chapter = flags.ascending ? ordered.first { state.progress[$0.id]?.isRead != true }
            : ordered.last { state.progress[$0.id]?.isRead != true }
        guard let chapter else {
            showAlert(YKText("Next chapter not found", key: "no_next_chapter"))
            return nil
        }
        return (manga, chapter)
    }

    nonisolated private static func order(_ chapters: [YKChapter], sort: YKChapterSort, ascending: Bool) -> [YKChapter] {
        var result: [YKChapter]
        switch sort {
        case .source:
            return ascending ? Array(chapters.reversed()) : chapters
        case .number:
            result = chapters.filter { $0.number >= 0 }.sorted { $0.number < $1.number }
                + chapters.filter { $0.number < 0 }
        case .uploadDate:
            result = chapters.filter { $0.uploadedAt != nil }.sorted { ($0.uploadedAt ?? .distantPast) < ($1.uploadedAt ?? .distantPast) }
                + chapters.filter { $0.uploadedAt == nil }
        case .alphabet:
            result = chapters.sorted { YKLibrarySorter.titleOrder($0.name, $1.name) < 0 }
        }
        if !ascending { result.reverse() }
        return result
    }

    private func selectAll() {
        guard !displayedIDs.isEmpty else { return }
        isSelecting = true
        selectBetween = false
        selection = Set(displayedIDs)
        rangeAnchor = nil
        selectionChanged(all: true)
    }

    private func invertSelection() {
        guard !displayedIDs.isEmpty else { return }
        isSelecting = true
        selectBetween = false
        let visible = Set(displayedIDs)
        selection.formSymmetricDifference(visible)
        rangeAnchor = nil
        selectionChanged(all: true)
    }

    /// Overflow → Select: the bar appears with nothing selected.
    /// Options → Select between: the next two taps select the range between them.
    private func armSelectBetween() {
        isSelecting = true
        selectBetween = true
        rangeAnchor = nil
        selectionChanged(all: true)
    }

    private func toggleSelection(_ id: String) {
        isSelecting = true
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        rangeAnchor = (tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].id : "", id)
        selectionChanged(all: false, changed: [id])
    }

    /// Selects from the anchor to `id`. Returns true when it formed a range, which
    /// ends the Select between mode.
    @discardableResult
    private func rangeSelect(_ id: String) -> Bool {
        guard let index = displayedIDs.firstIndex(of: id) else { return false }
        isSelecting = true
        let tabID = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].id : ""
        if let anchor = rangeAnchor, anchor.tabID == tabID,
           let anchorIndex = displayedIDs.firstIndex(of: anchor.itemID),
           selection.contains(anchor.itemID) {
            let range = anchorIndex < index ? anchorIndex...index : index...anchorIndex
            let add = Set(range.map { displayedIDs[$0] })
            let changed = add.subtracting(selection)
            selection.formUnion(add)
            rangeAnchor = (tabID, id)
            if changed.isEmpty { selectionChanged(all: false) }
            else { selectionChanged(all: false, changed: Array(changed)) }
            return true
        }
        selection.insert(id)
        rangeAnchor = (tabID, id)
        selectionChanged(all: false, changed: [id])
        return false
    }

    private func clearSelection() {
        guard isSelecting else { return }
        isSelecting = false
        selectBetween = false
        selection = []
        rangeAnchor = nil
        selectionChanged(all: true)
    }

    private func selectionChanged(all: Bool, changed: [String] = []) {
        let selecting = isSelecting
        if selecting {
            UIAccessibility.post(notification: .announcement,
                                 argument: "\(selection.count) \(YKText("Selected"))")
        }
        installTopBar(selecting: selecting)
        ykTabShell?.setBarVisible(!selecting && !isSearching, animated: true)
        render()
        view.setNeedsLayout()
        if all {
            var snapshot = dataSource.snapshot()
            let ids = snapshot.itemIdentifiers
            if !ids.isEmpty {
                snapshot.reconfigureItems(ids)
                dataSource.apply(snapshot, animatingDifferences: false)
            }
        } else {
            var snapshot = dataSource.snapshot()
            let ids = changed.filter { snapshot.itemIdentifiers.contains($0) }
            if !ids.isEmpty {
                snapshot.reconfigureItems(ids)
                dataSource.apply(snapshot, animatingDifferences: false)
            }
        }
    }

    /// Every category as the tabs, the settings sheet and the pickers read it.
    private var categoryInfos: [YKLibraryCategoryInfo] {
        reading.categories.map { category in
            let sort: YKLibrarySort?
            if let raw = category.sort, let type = YKLibrarySortType(rawValue: raw) {
                sort = YKLibrarySort(type, ascending: category.ascending ?? true)
            } else {
                sort = nil
            }
            return YKLibraryCategoryInfo(id: category.id, name: category.name,
                                         order: category.order, sort: sort)
        }
    }

    /// Every tag on a library entry, in the order the owner added them.
    private var libraryTags: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for item in items {
            for tag in item.tags where seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result
    }

    private func presentSettings(tab: YKLibrarySettingsSheet.Tab) {
        guard presentedViewController == nil else { return }
        let sheet = YKLibrarySettingsSheet(
            mode: displayMode, portraitColumns: portraitColumns, landscapeColumns: landscapeColumns,
            isLandscape: isLandscape, sort: activeSort, defaultSort: defaultLibrarySort,
            unreadBadge: unreadBadge, downloadBadge: downloadBadge,
            localBadge: localBadge, languageBadge: languageBadge,
            continueReading: continueReadingButton, categoryTabs: categoryTabs,
            numberOfItems: showItemCount, filters: filterState,
            trackers: trackerSummaries.map { (id: $0.id, name: $0.name) },
            trackerStates: trackerStates,
            sources: sourceFilterList,
            tags: libraryTags,
            categories: categoryInfos, grouping: groupMode,
            skipOutsideReleasePeriod: filterState.skipOutsideReleasePeriod,
            initialTab: tab)
        sheet.onChange = { [weak self] result in
            self?.applySettings(result)
        }
        sheet.onSetDefaultSort = { [weak self] sort in
            self?.context.preferences.set(sort.serialized, for: YKLibraryKey.defaultCategorySort)
        }
        sheet.onEditCategories = { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(
                YKCategoriesViewController(context: self.context), animated: true)
        }
        sheet.onDismiss = { [weak self] in
            guard let self, self.needsReload else { return }
            self.needsReload = false
            self.reload()
        }
        YKSheetController.present(sheet, from: self)
    }

    /// The sources the library holds, for the Sources filter dialog.
    private var sourceFilterList: [(id: String, name: String)] {
        var names: [String: String] = [:]
        for item in items where names[item.sourceID] == nil {
            names[item.sourceID] = item.sourceName.isEmpty ? item.sourceID : item.sourceName
        }
        return names.map { (id: $0.key, name: $0.value) }
            .sorted { YKLibrarySorter.titleOrder($0.name, $1.name) < 0 }
    }

    /// The sort that "Set as default" stores and "Reset to default" restores.
    private var defaultLibrarySort: YKLibrarySort {
        let stored = context.preferences.string(YKLibraryKey.defaultCategorySort, default: "")
        return stored.isEmpty ? YKLibrarySort(serialized: YKLibraryKey.defaultSort)
            : YKLibrarySort(serialized: stored)
    }

    /// The layout asks for the measured bounds, never for a device orientation. A wide window is landscape.
    private var isLandscape: Bool {
        view.bounds.width > view.bounds.height
    }

    private var activeSort: YKLibrarySort {
        guard tabs.indices.contains(activeTabIndex) else { return globalSort }
        return tabs[activeTabIndex].sort
    }

    /// The sheet commits every control at once. Only the part that changed is redrawn,
    /// and the grid behind the sheet keeps its scroll position.
    private func applySettings(_ result: YKLibrarySettingsResult) {
        let preferences = context.preferences
        let dataChanged = result.filters != filterState || result.sort != activeSort
            || result.reseedRandom || result.grouping != groupMode
        let badgesChanged = result.unreadBadge != unreadBadge || result.downloadBadge != downloadBadge
            || result.localBadge != localBadge || result.languageBadge != languageBadge
            || result.continueReading != continueReadingButton || result.numberOfItems != showItemCount
        let modeChanged = result.mode != displayMode || result.portraitColumns != portraitColumns
            || result.landscapeColumns != landscapeColumns
        preferences.set(result.mode.rawValue, for: YKLibraryKey.displayMode)
        preferences.set(result.portraitColumns, for: YKLibraryKey.portraitColumns)
        preferences.set(result.landscapeColumns, for: YKLibraryKey.landscapeColumns)
        if result.reseedRandom { preferences.set(Int.random(in: 0...Int.max), for: YKLibraryKey.randomSeed) }
        preferences.set(result.unreadBadge, for: YKLibraryKey.unreadBadge)
        preferences.set(result.downloadBadge, for: YKLibraryKey.downloadBadge)
        preferences.set(result.localBadge, for: YKLibraryKey.localBadge)
        preferences.set(result.languageBadge, for: YKLibraryKey.languageBadge)
        preferences.set(result.continueReading, for: YKLibraryKey.continueReading)
        preferences.set(result.categoryTabs, for: YKLibraryKey.categoryTabs)
        preferences.set(result.numberOfItems, for: YKLibraryKey.numberOfItems)
        preferences.set(result.grouping.rawValue, for: YKLibraryKey.grouping)
        if !result.filters.downloadedOnly {
            preferences.set(result.filters.downloaded.rawValue, for: YKLibraryKey.filterDownloaded)
        }
        preferences.set(result.filters.unread.rawValue, for: YKLibraryKey.filterUnread)
        preferences.set(result.filters.started.rawValue, for: YKLibraryKey.filterStarted)
        preferences.set(result.filters.bookmarked.rawValue, for: YKLibraryKey.filterBookmarked)
        preferences.set(result.filters.completed.rawValue, for: YKLibraryKey.filterCompleted)
        preferences.set(result.filters.lewd.rawValue, for: YKLibraryKey.filterLewd)
        preferences.set(Array(result.filters.categoryIDs), for: YKLibraryKey.filterCategories)
        preferences.set(result.filters.intervalCustom.rawValue, for: YKLibraryKey.filterIntervalCustom)
        preferences.set(Array(result.filters.sourceIDs).sorted(), for: YKLibraryKey.filterSources)
        preferences.set(result.filters.tags.sorted(), for: "filter_tags")
        for (id, state) in result.trackerStates {
            preferences.set(state.rawValue, for: "pref_filter_library_tracked_\(id)_v2")
        }
        if result.sort != activeSort { applySortToCategory(result.sort) }
        readPreferences()
        installTopBar(selecting: isSelecting)
        if dataChanged {
            rebuildTabs()
        } else {
            render()
        }
        if badgesChanged || modeChanged { refreshCells() }
        if modeChanged { view.setNeedsLayout() }
    }

    /// Rebuilds the visible cells in place. A new display mode needs a new cell class.
    private func refreshCells() {
        var snapshot = dataSource.snapshot()
        let ids = snapshot.itemIdentifiers
        guard !ids.isEmpty else { return }
        snapshot.reloadItems(ids)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    /// Mihon `SetSortModeForCategory`: with per-category settings on, only the
    /// active user category is written; otherwise the global key and every
    /// category flag change.
    private func applySortToCategory(_ sort: YKLibrarySort) {
        let activeID = tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex].id : ""
        let categorized = context.preferences.bool("categorized_display", default: false)
        if categorized, !activeID.isEmpty {
            // Per-category settings: only this category changes.
            if let index = reading.categories.firstIndex(where: { $0.id == activeID }) {
                reading.categories[index].sort = sort.type.rawValue
                reading.categories[index].ascending = sort.ascending
            }
            Task {
                try? await context.reading.update { state in
                    guard let index = state.categories.firstIndex(where: { $0.id == activeID }) else { return }
                    state.categories[index].sort = sort.type.rawValue
                    state.categories[index].ascending = sort.ascending
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
            }
        } else if categorized {
            // The implicit Default category has no stored row; its own key keeps
            // the other categories untouched.
            context.preferences.set(sort.serialized, for: YKLibraryKey.defaultCategorySort)
        } else {
            context.preferences.set(sort.serialized, for: YKLibraryKey.sortingMode)
            for index in reading.categories.indices {
                reading.categories[index].sort = sort.type.rawValue
                reading.categories[index].ascending = sort.ascending
            }
            Task {
                try? await context.reading.update { state in
                    for index in state.categories.indices {
                        state.categories[index].sort = sort.type.rawValue
                        state.categories[index].ascending = sort.ascending
                    }
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
            }
        }
    }

    private func clearFilters() {
        let prefs = context.preferences
        prefs.set(0, for: YKLibraryKey.filterDownloaded)
        prefs.set(0, for: YKLibraryKey.filterUnread)
        prefs.set(0, for: YKLibraryKey.filterStarted)
        prefs.set(0, for: YKLibraryKey.filterBookmarked)
        prefs.set(0, for: YKLibraryKey.filterCompleted)
        prefs.set(0, for: YKLibraryKey.filterIntervalCustom)
        prefs.set([String](), for: YKLibraryKey.filterSources)
        prefs.set([String](), for: "filter_tags")
        for summary in trackerSummaries {
            prefs.set(0, for: "pref_filter_library_tracked_\(summary.id)_v2")
        }
        readPreferences()
        rebuildTabs()
        render()
        applyItems(animated: false)
        installTopBar(selecting: false)
    }

    private func showAllTitles() {
        if let index = tabs.firstIndex(where: { $0.isDefault }) {
            activeTabIndex = index
        } else if let index = tabs.firstIndex(where: { !$0.itemIDs.isEmpty }) {
            activeTabIndex = index
        }
        context.preferences.set(activeTabIndex, for: YKLibraryKey.lastUsedCategory)
        updateDisplayedItems(animated: false)
        installTopBar(selecting: false)
    }

    // MARK: Search

    /// Full-screen search: the bar swaps for Close and Filter, the tab bar slides out.
    private func openSearch() {
        guard !isSearching else { return }
        isSearching = true
        installTopBar(selecting: false)
        render()
        ykTabShell?.setBarVisible(false, animated: true)
        searchField.focus()
    }

    private func closeSearch() {
        guard isSearching else { return }
        isSearching = false
        view.endEditing(true)
        searchField.clear()
        searchQuery = ""
        rebuildTabs()
        installTopBar(selecting: isSelecting)
        ykTabShell?.setBarVisible(!isSelecting, animated: true)
        // The tab row can be hidden by a render during the search; a closed search must show it again.
        render()
    }

    private func openGlobalSearch() {
        let search = YKGlobalSearchViewController(context: context, query: searchQuery)
        navigationController?.pushViewController(search, animated: true)
    }

    private func openBrowse() {
        if let onBrowseSources {
            onBrowseSources()
        } else {
            showAlert(YKText("Browse sources"),
                      message: YKText("Add an extension in Browse, then save a title to your library."))
        }
    }

    private func openRandom() {
        guard !displayedIDs.isEmpty, let id = displayedIDs.randomElement(), let item = itemsByID[id] else {
            showAlert(YKText("No entries found"))
            return
        }
        openDetail(item)
    }

    private func updateLibrary(categoryOnly: Bool) {
        guard !context.updater.isRunning else {
            showAlert(YKText("Update already running"))
            return
        }
        let ids = categoryOnly ? displayedIDs : nil
        if categoryOnly && (ids?.isEmpty ?? true) {
            showAlert(YKText("No entries found"))
            return
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.updater.update(mangaIDs: ids, manual: true)
            } catch {
                self.showAlert(YKText("Update failed"), message: error.localizedDescription)
            }
            self.reload()
        }
    }

    // MARK: Bulk actions

    private func presentChangeCategory() {
        guard !selection.isEmpty else { return }
        let categories = reading.categories.map {
            YKLibraryCategoryInfo(id: $0.id, name: $0.name, order: $0.order)
        }
        guard !categories.isEmpty else {
            showAlert(YKText("You have no categories yet.", key: "information_empty_category_dialog"),
                      message: nil,
                      actions: [YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                                YKAlertAction(YKText("Edit categories", key: "action_edit_categories")) { [weak self] in
                                    self?.clearSelection()
                                    self?.openCategories()
                                }])
            return
        }
        let selected = selectedItems
        let current = selected.map { Set(itemsByID[$0.id]?.categoryIDs ?? []) }
        let common = current.dropFirst().reduce(current.first ?? []) { $0.intersection($1) }
        let mixed = current.dropFirst().reduce(current.first ?? []) { $0.union($1) }.subtracting(common)
        let states = categories.map { category -> YKLibraryTriState in
            if common.contains(category.id) { return .included }
            if mixed.contains(category.id) { return .excluded }
            return .disabled
        }
        let sheet = YKLibraryCategorySheet(categories: categories, states: states)
        sheet.onConfirm = { [weak self] include, exclude in
            self?.applyCategories(include: include, exclude: exclude)
        }
        sheet.onEditCategories = { [weak self] in
            sheet.dismissSheet()
            self?.clearSelection()
            self?.openCategories()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func applyCategories(include: [String], exclude: [String]) {
        let selected = selectedItems
        let ids = selected.map(\.id)
        let valid = Set(reading.categories.map(\.id))
        guard include.allSatisfy({ valid.contains($0) }), exclude.allSatisfy({ valid.contains($0) }) else {
            showAlert(YKText("The category no longer exists."))
            return
        }
        let contains = include
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    for id in ids {
                        let current = Set(state.categoryIDs[id] ?? [])
                        let next = current.subtracting(exclude).union(contains)
                        state.categoryIDs[id] = state.categories.map(\.id).filter { next.contains($0) }
                    }
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.clearSelection()
                self.reload()
            } catch {
                self.showAlert(YKText("Categories cannot be saved"), message: error.localizedDescription)
            }
        }
    }

    private func markSelection(read: Bool) {
        let selected = selectedItems
        guard !selected.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            var failures = 0
            for item in selected {
                let state = (try? await self.context.reading.snapshot()) ?? self.reading
                var chapters = state.chapters[item.id] ?? []
                if chapters.isEmpty {
                    if let fetched = try? await YKEngineAPI.chapters(sourceID: item.sourceID,
                                                                     mangaURL: item.mangaURL) {
                        let manga = state.mangas[item.id] ?? self.mangasByID[item.id] ?? Self.manga(for: item)
                        if (try? await self.context.reading.save(manga: manga, chapters: fetched)) != nil {
                            chapters = fetched
                        }
                    }
                }
                guard !chapters.isEmpty else {
                    failures += 1
                    continue
                }
                do {
                    try await self.context.reading.markRead(chapters: chapters, isRead: read)
                } catch {
                    failures += 1
                }
            }
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            self.clearSelection()
            self.reload()
            if failures > 0 {
                self.showAlert(read ? YKText("Some titles were not marked as read")
                    : YKText("Some titles were not marked as unread"),
                               message: "\(failures)/\(selected.count)")
            }
        }
    }

    private func markBookmarkSelection(_ isBookmarked: Bool) {
        let selected = selectedItems
        guard !selected.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            var failures = 0
            for item in selected {
                let state = (try? await self.context.reading.snapshot()) ?? self.reading
                var chapters = state.chapters[item.id] ?? []
                if chapters.isEmpty {
                    if let fetched = try? await YKEngineAPI.chapters(sourceID: item.sourceID,
                                                                     mangaURL: item.mangaURL) {
                        let manga = state.mangas[item.id] ?? self.mangasByID[item.id] ?? Self.manga(for: item)
                        if (try? await self.context.reading.save(manga: manga, chapters: fetched)) != nil {
                            chapters = fetched
                        }
                    }
                }
                guard !chapters.isEmpty else {
                    failures += 1
                    continue
                }
                do {
                    try await self.context.reading.setBookmarked(chapters: chapters, isBookmarked: isBookmarked)
                } catch {
                    failures += 1
                }
            }
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            self.clearSelection()
            self.reload()
            if failures > 0 {
                self.showAlert(YKText("Some chapters were not updated"), message: "\(failures)")
            }
        }
    }

    private func downloadSelection(_ choice: YKLibraryDownloadChoice) {
        let selected = selectedItems.filter { !$0.isLocal }
        guard !selected.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            var queued = 0
            var failures = 0
            for item in selected {
                var state = (try? await self.context.reading.snapshot()) ?? self.reading
                var chapters = state.chapters[item.id] ?? []
                if chapters.isEmpty {
                    if let fetched = try? await YKEngineAPI.chapters(sourceID: item.sourceID,
                                                                     mangaURL: item.mangaURL) {
                        let manga = state.mangas[item.id] ?? self.mangasByID[item.id] ?? Self.manga(for: item)
                        if (try? await self.context.reading.save(manga: manga, chapters: fetched)) != nil {
                            chapters = fetched
                            state = (try? await self.context.reading.snapshot()) ?? state
                        }
                    }
                }
                guard !chapters.isEmpty else {
                    failures += 1
                    continue
                }
                let flags = YKChapterFlags(options: state.mangaOptions[item.id] ?? [:],
                                           defaults: self.defaultChapterFlags)
                let ordered = Self.order(chapters, sort: flags.sort, ascending: true)
                let picked: [YKChapter]
                switch choice {
                case .next(let count):
                    picked = Array(ordered.filter { state.progress[$0.id]?.isRead != true }.prefix(count))
                case .unread:
                    picked = ordered.filter { state.progress[$0.id]?.isRead != true }
                case .bookmarked:
                    picked = ordered.filter { state.progress[$0.id]?.isBookmarked == true }
                }
                let available = picked.filter {
                    !self.completedChapterIDs.contains($0.id) && !self.queuedChapterIDs.contains($0.id)
                }
                guard !available.isEmpty else { continue }
                do {
                    try await self.context.downloads.enqueue(manga: self.mangasByID[item.id] ?? Self.manga(for: item),
                                                             chapters: available)
                    queued += available.count
                } catch {
                    failures += 1
                }
            }
            if queued > 0 {
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
            }
            self.clearSelection()
            if queued == 0 {
                self.showAlert(YKText("Nothing to download"),
                               message: failures > 0 ? YKText("The download queue could not accept the chapters.") : nil)
            } else if failures > 0 {
                self.showAlert(YKText("Some chapters were not queued"), message: "\(failures)")
            }
            self.reload()
        }
    }

    private func migrateSelection() {
        let mangas = selectedItems.compactMap { mangasByID[$0.id] }
        guard !mangas.isEmpty else { return }
        clearSelection()
        let migration = YKMigrationViewController(context: context, mangas: mangas)
        navigationController?.pushViewController(migration, animated: true)
    }

    private func presentRemove() {
        let selected = selectedItems
        guard !selected.isEmpty else { return }
        let containsLocal = selected.contains { $0.isLocal }
        let sheet = YKLibraryRemoveSheet(containsLocal: containsLocal)
        sheet.onConfirm = { [weak self] removeFromLibrary, removeDownloads in
            self?.removeSelection(removeFromLibrary: removeFromLibrary,
                                  removeDownloads: removeDownloads)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func removeSelection(removeFromLibrary: Bool, removeDownloads: Bool) {
        let selected = selectedItems
        Task { [weak self] in
            guard let self else { return }
            var failures = 0
            if removeFromLibrary {
                for item in selected {
                    do { try await self.context.library.remove(id: item.id) } catch { failures += 1 }
                }
            }
            if removeDownloads {
                for item in selected where !item.isLocal {
                    let chapters = self.reading.chapters[item.id] ?? []
                    var ids = chapters.map(\.id)
                    if ids.isEmpty {
                        ids = self.jobs.filter { $0.manga.id == item.id }
                            .filter { $0.status != .failed }.map(\.chapter.id)
                    }
                    if ids.isEmpty { continue }
                    do { try await self.context.downloads.remove(chapterIDs: ids) } catch { failures += 1 }
                }
            }
            if removeFromLibrary {
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
            }
            if removeDownloads {
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
            }
            self.clearSelection()
            self.reload()
            if failures > 0 {
                self.showAlert(YKText("Some items were not removed"), message: "\(failures)")
            }
        }
    }

    private func openCategories() {
        navigationController?.pushViewController(
            YKCategoriesViewController(context: context), animated: true)
    }

    // MARK: Enrichment

    private func startEnrichment() {
        enrichmentWork?.cancel()
        let candidates = entries.filter { entry in
            let manga = reading.mangas[entry.id]
            if entry.sourceID == "local" || manga?.stableSourceID == "0" { return false }
            let enriched = reading.mangaOptions[entry.id]?["metadata.enriched"]
            if case .bool(true)? = enriched { return false }
            return manga == nil || manga?.thumbnailURL == nil || manga?.sourceName == nil
        }
        guard !candidates.isEmpty else { return }
        enrichmentWork = Task { [weak self] in
            guard let self else { return }
            do { try await YKEngineAPI.prepare(paths: self.context.paths) } catch { return }
            for entry in candidates {
                if Task.isCancelled { return }
                guard let manga = try? await YKEngineAPI.details(sourceID: entry.sourceID,
                                                                 mangaURL: entry.mangaURL) else { continue }
                do {
                    try await self.context.reading.update { state in
                        state.mangas[entry.id] = manga
                        var options = state.mangaOptions[entry.id] ?? [:]
                        options["metadata.enriched"] = .bool(true)
                        state.mangaOptions[entry.id] = options
                    }
                    self.reading = (try? await self.context.reading.snapshot()) ?? self.reading
                    self.mergeMetadata(manga, for: entry.id)
                } catch {
                    return
                }
            }
        }
    }

    /// Fetches the covers of the current tab that have no file on disk. An imported library
    /// carries thumbnail URLs but no covers, so those tiles stay empty until the file arrives.
    private func startCoverBackfill() {
        coverBackfill?.cancel()
        let loader = context.images
        let ids = displayedIDs
        coverBackfill = Task { [weak self] in
            for id in ids {
                if Task.isCancelled { return }
                guard let self, let manga = self.mangasByID[id],
                      let url = manga.thumbnailURL, !url.isEmpty,
                      !self.coverFailures.contains(id) else { continue }
                if loader.customCoverURL(mangaID: id) != nil { continue }
                if await loader.hasCachedFile(sourceID: manga.sourceID, url: url) { continue }
                do {
                    _ = try await loader.image(sourceID: manga.sourceID, url: url, kind: .cover)
                } catch {
                    self.coverFailures.insert(id)
                    continue
                }
                guard !Task.isCancelled else { return }
                self.reconfigureCell(id)
            }
        }
    }

    /// Redraws one tile without touching the rest of the screen.
    private func reconfigureCell(_ id: String) {
        guard displayedIDs.contains(id) else { return }
        var snapshot = dataSource.snapshot()
        guard snapshot.itemIdentifiers.contains(id) else { return }
        snapshot.reconfigureItems([id])
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func mergeMetadata(_ manga: YKManga, for id: String) {
        guard let old = itemsByID[id] else { return }
        mangasByID[id] = manga
        let updated = YKLibraryItem(
            id: old.id, sourceID: old.sourceID, mangaURL: old.mangaURL, title: manga.title,
            author: manga.author, artist: manga.artist, descriptionText: manga.description,
            genres: manga.genres, notes: old.notes, tags: old.tags,
            sourceName: manga.sourceName ?? old.sourceName, sourceLanguage: old.sourceLanguage,
            stableSourceID: manga.stableSourceID ?? old.stableSourceID, isLocal: old.isLocal,
            thumbnailURL: manga.thumbnailURL ?? old.thumbnailURL, status: manga.status,
            addedAt: old.addedAt, lastReadAt: old.lastReadAt, lastUpdateAt: old.lastUpdateAt,
            latestUploadAt: old.latestUploadAt, chapterFetchedAt: old.chapterFetchedAt,
            nextUpdateAt: old.nextUpdateAt, fetchInterval: old.fetchInterval,
            trackerScore: old.trackerScore, totalChapters: old.totalChapters,
            readCount: old.readCount, bookmarkCount: old.bookmarkCount,
            downloadCount: old.downloadCount, categoryIDs: old.categoryIDs)
        itemsByID[id] = updated
        if let index = items.firstIndex(where: { $0.id == id }) { items[index] = updated }
        var snapshot = dataSource.snapshot()
        if snapshot.itemIdentifiers.contains(id) {
            snapshot.reconfigureItems([id])
            dataSource.apply(snapshot, animatingDifferences: false)
        }
    }

    private func chaptersChanged() {
        // Only the resume cache changed; keep the current grid and counts.
    }

    // MARK: Search

    /// Every keystroke filters at once. The count line and the grid read the same
    /// tabs, so a delayed apply would leave one of them a query behind.
    private func applySearch(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != searchQuery else { return }
        searchQuery = query
        rebuildTabs()
    }

    // MARK: Menu

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let point = gesture.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point),
              let id = entryID(at: indexPath) else { return }
        YKHaptics.impact(.medium)
        selectBetween = false
        rangeSelect(id)
    }

    // MARK: Notifications

    private func registerNotifications() {
        let names: [Notification.Name] = [
            .ykLibraryChanged, .ykReadingChanged, .ykDownloadsChanged, .ykPreferencesChanged,
        ]
        for name in names {
            NotificationCenter.default.addObserver(self, selector: #selector(dataChanged),
                                                   name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(foreground),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func dataChanged(_ notification: Notification) {
        if presentedViewController != nil {
            needsReload = true
            return
        }
        guard isVisible else {
            needsReload = true
            return
        }
        reload()
    }

    @objc private func foreground(_ notification: Notification) {
        guard isVisible else {
            needsReload = true
            return
        }
        reload()
    }

    // MARK: Layout

    private func updateLayoutIfNeeded() {
        guard view.bounds.width > 0 else { return }
        let landscape = isLandscape
        if landscape != lastIsLandscape {
            lastIsLandscape = landscape
            readPreferences()
            updateDisplayedItems(animated: false)
        }
        guard let layout = collectionView.collectionViewLayout as? YKGridFlowLayout else { return }
        let bottom = YKSpace.xxl + (isSelecting ? 64 : 0)
        let geometry = YKGridGeometry.measure(
            in: collectionView,
            configuration: displayMode.isGrid ? (landscape ? landscapeColumns : portraitColumns) : 1,
            spacing: Self.gridSpacing,
            maximum: traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 2 : 10,
            top: YKSpace.sm, bottom: bottom)
        let width = geometry.metrics.itemWidth
        let height: CGFloat
        if displayMode == .descriptiveList {
            height = width > 500 ? 104 : 96
        } else if displayMode.isList {
            height = width > 500 ? 88 : 72
        } else {
            let cover = width * YoushikiPolicy.coverAspectRatio
            let title = displayMode == .comfortable ? (YKFont.caption(11).lineHeight * 2 + 6) : 0
            height = cover + title
        }
        layout.minimumLineSpacing = Self.gridLineSpacing
        layout.apply(geometry, height: height)
    }

    // MARK: Alerts

    private func showAlert(_ title: String, message: String? = nil,
                           actions: [YKAlertAction]? = nil) {
        YKAlert.present(title: title, message: message,
                        actions: actions ?? [YKAlertAction(YKText("OK", key: "action_ok"))],
                        from: view)
    }
}

// MARK: - Collection delegate

extension YKLibraryViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    /// Mihon: a drag on the category row scrolls the row. Only the page under the row moves the tab.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer is UIPanGestureRecognizer,
              gestureRecognizer.view === view else { return true }
        return !pills.frame.contains(gestureRecognizer.location(in: view))
    }
}

extension YKLibraryViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let id = entryID(at: indexPath) else { return }
        if isSelecting {
            if selectBetween, rangeSelect(id) { selectBetween = false }
            else if !selectBetween { toggleSelection(id) }
        } else if let item = itemsByID[id] {
            openDetail(item)
        }
    }
}

// MARK: - Grid geometry

/// One grid measured in one layout pass: columns, cell width and the division band that stays empty.
/// The library and the catalogue both use it. No value here outlives the pass that made it.
struct YKGridGeometry: Equatable {
    var metrics: YKGridMetrics
    /// Section insets: the safe area per edge plus the 20 pt margin.
    var insets: UIEdgeInsets
    /// Width between the safe edges, without the margins.
    var contentWidth: CGFloat
    /// Gap between two cells in one row.
    var spacing: CGFloat
    /// The division band that splits the content left from right, in the grid coordinate space. `nil` keeps the
    /// plain grid. The second half of each row starts after it.
    var band: CGRect?
    /// Right-to-left puts the first half of a row on the right side.
    var isRightToLeft: Bool

    /// Measures the grid inside `view`, which is the collection view itself.
    @MainActor
    static func measure(in view: UIView, configuration: Int, spacing: CGFloat,
                        maximum: Int, top: CGFloat, bottom: CGFloat) -> YKGridGeometry {
        let safe = view.safeAreaInsets
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let leading = (rightToLeft ? safe.right : safe.left) + YKSpace.screen
        let trailing = (rightToLeft ? safe.left : safe.right) + YKSpace.screen
        let bounds = view.bounds
        let contentWidth = max(0, bounds.width - leading - trailing)
        // Only a band that splits the screen down the middle changes the grid: it is a fold, not a divider.
        // A vertical flow cannot keep a horizontal band empty.
        // ponytail: add a row-level shift when a top/bottom band ever appears.
        let band = view.ykDivisionBands().first { candidate in
            candidate.height >= candidate.width && candidate.width > 0
                && abs(candidate.midX - bounds.midX) <= max(candidate.width, spacing)
                && candidate.minX > bounds.minX + leading && candidate.maxX < bounds.maxX - trailing
        }
        var metrics = YKLibraryGrid.metrics(
            configuration: configuration, contentWidth: contentWidth,
            bandWidth: band?.width ?? 0, spacing: spacing, maximum: maximum)
        var placement = band
        if let band, metrics.columns > 1 {
            // Each half must fit in its own region, or the cells under the wider side would cross the band.
            let half = metrics.columns / 2
            let room = min(band.minX - bounds.minX - leading, bounds.maxX - trailing - band.maxX)
            let regionWidth = ((room - CGFloat(half - 1) * spacing) / CGFloat(half)).rounded(.down)
            metrics.itemWidth = min(metrics.itemWidth, max(0, regionWidth))
        } else if band != nil {
            // One cell cannot keep clear of a band, so it takes the whole content width.
            metrics = YKLibraryGrid.metrics(
                configuration: configuration, contentWidth: contentWidth, spacing: spacing, maximum: maximum)
            placement = nil
        }
        return YKGridGeometry(
            metrics: metrics,
            insets: UIEdgeInsets(top: top, left: leading, bottom: bottom + safe.bottom, right: trailing),
            contentWidth: contentWidth,
            spacing: spacing,
            band: placement,
            isRightToLeft: view.effectiveUserInterfaceLayoutDirection == .rightToLeft)
    }
}

// MARK: - Grid layout

/// Vertical grid layout for a single section. An active division band stays empty, because the second half of
/// each row starts after it. Every cell stays whole and inside one region.
final class YKGridFlowLayout: UICollectionViewFlowLayout {
    private var geometry: YKGridGeometry?

    /// Applies one measured geometry and the cell height that goes with its width.
    /// Call it from a layout pass, so the sizes never come from an older pass.
    func apply(_ geometry: YKGridGeometry, height: CGFloat) {
        let size = CGSize(width: geometry.metrics.itemWidth, height: height)
        let changed = self.geometry != geometry || itemSize != size
        self.geometry = geometry
        sectionInset = geometry.insets
        minimumInteritemSpacing = geometry.spacing
        itemSize = size
        if changed { invalidateLayout() }
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard geometry?.band != nil else {
            return super.layoutAttributesForElements(in: rect)
        }
        // Ask for one cell more on each side, because the far half moves to the band.
        let query = rect.insetBy(dx: -itemSize.width, dy: 0)
        return super.layoutAttributesForElements(in: query)?.map(placed)
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        super.layoutAttributesForItem(at: indexPath).map(placed)
    }

    /// Moves the cells of the second half of a row so that they start after the band. Cells of the first half
    /// keep the flow position, so a cell is never cut by an active band.
    private func placed(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        guard let geometry, let band = geometry.band,
              attributes.representedElementCategory == .cell else { return attributes }
        let columns = max(1, geometry.metrics.columns)
        let half = columns / 2
        let column = attributes.indexPath.item % columns
        guard half > 0, column >= half else { return attributes }
        let step = itemSize.width + geometry.spacing
        let offset = CGFloat(column - half) * step
        let copy = attributes.copy() as? UICollectionViewLayoutAttributes ?? attributes
        copy.frame.origin.x = geometry.isRightToLeft
            ? band.minX - itemSize.width - offset
            : band.maxX + offset
        return copy
    }
}

/// A group header: the group's name, in the small caps Mihon uses for a section title.
final class YKLibraryGroupHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "YKLibraryGroupHeaderView"

    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        // Section insets already carry the 20 pt margin; the header stays flush with the cells.
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .header
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String) {
        label.text = title.uppercased()
        accessibilityLabel = title
    }
}

// MARK: - Keys

enum YKLibraryKey {
    static let displayMode = "pref_display_mode_library"
    static let portraitColumns = "pref_library_columns_portrait_key"
    static let landscapeColumns = "pref_library_columns_landscape_key"
    static let sortingMode = "library_sorting_mode"
    static let randomSeed = "library_random_sort_seed"
    static let defaultCategorySort = "library_sorting_mode_default"
    static let lastUsedCategory = "last_used_category"
    static let unreadBadge = "display_unread_badge"
    static let downloadBadge = "display_download_badge"
    static let localBadge = "display_local_badge"
    static let languageBadge = "display_language_badge"
    static let continueReading = "display_continue_reading_button"
    static let categoryTabs = "display_category_tabs"
    static let numberOfItems = "display_number_of_items"
    static let filterDownloaded = "pref_filter_library_downloaded_v2"
    static let filterUnread = "pref_filter_library_unread_v2"
    static let filterStarted = "pref_filter_library_started_v2"
    static let filterBookmarked = "pref_filter_library_bookmarked_v2"
    static let filterCompleted = "pref_filter_library_completed_v2"
    static let filterIntervalCustom = "pref_filter_library_interval_custom"
    static let filterSources = "pref_filter_library_sources"
    static let filterLewd = "pref_filter_library_lewd_v2"
    static let filterCategories = "pref_filter_library_categories"
    static let grouping = "pref_library_grouping"

    // The owner's registered Mihon values, used only when a key is absent.
    static let defaultDisplayMode = "COMFORTABLE_GRID"
    static let defaultSort = "LAST_MANGA_UPDATE,ASCENDING"
    static let defaultMangaRestrictions = [
        "manga_fully_read", "manga_ongoing", "manga_started", "manga_outside_release_period",
    ]
}

enum YKLibraryDownloadChoice {
    case next(Int)
    case unread
    case bookmarked
}

// MARK: - Search field

@MainActor
final class YKLibrarySearchField: UIView {
    var onChange: ((String) -> Void)?
    var onSubmit: (() -> Void)?

    private let field = UITextField()
    private let clearButton = UIButton(type: .system)
    private let icon = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        icon.image = UIImage(systemName: "magnifyingglass")
        icon.tintColor = YKTokens.textTertiary
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false

        field.font = YKFont.body(15)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.attributedPlaceholder = NSAttributedString(
            string: YKText("Search…", key: "action_search_hint"),
            attributes: [.foregroundColor: YKTokens.textTertiary])
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.clearButtonMode = .never
        field.delegate = self
        field.addTarget(self, action: #selector(changed), for: .editingChanged)
        field.translatesAutoresizingMaskIntoConstraints = false

        clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        clearButton.tintColor = YKTokens.textTertiary
        clearButton.accessibilityLabel = YKText("Clear")
        clearButton.isHidden = true
        clearButton.addAction(UIAction { [weak self] _ in
            self?.clear()
            self?.field.becomeFirstResponder()
        }, for: .touchUpInside)
        clearButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(icon)
        addSubview(field)
        addSubview(clearButton)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: YKSpace.sm),
            field.topAnchor.constraint(equalTo: topAnchor),
            field.bottomAnchor.constraint(equalTo: bottomAnchor),
            clearButton.leadingAnchor.constraint(equalTo: field.trailingAnchor, constant: YKSpace.xs),
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.xs),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            clearButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: YKLibrarySearchField, _) in
            view.layer.borderColor = YKTokens.separator.resolvedColor(with: view.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func focus() { field.becomeFirstResponder() }

    func clear() {
        field.text = ""
        changed()
    }

    @objc private func changed() {
        clearButton.isHidden = field.text?.isEmpty ?? true
        onChange?(field.text ?? "")
    }
}

extension YKLibrarySearchField: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onSubmit?()
        return true
    }
}

// MARK: - List row

@MainActor
final class YKLibraryListCell: UICollectionViewCell {
    static let reuseIdentifier = "YKLibraryListCell"

    /// Set by the library so VoiceOver can enter selection mode from this cell.
    var onSelect: (() -> Void)?

    private let cover = UIImageView()
    private let placeholder = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusLabel = UILabel()
    private let badgePill = UILabel()
    private let downloadIcon = UIImageView()
    private let localIcon = UIImageView()
    private var task: Task<Void, Never>?
    private var configuredID: String?
    private var isRowSelected = false

    // Press feedback: the cover dims and shrinks a touch, and the row flashes
    // the soft accent tint. Reduce Motion keeps the dim/flash, with no scale.
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            contentView.backgroundColor = isHighlighted || isRowSelected
                ? YKTokens.accentSoft : .clear
            if YKMotion.reduceMotion {
                cover.transform = .identity
                UIView.animate(withDuration: YKMotion.quick, animations: {
                    self.cover.alpha = self.isHighlighted ? 0.85 : 1
                })
            } else {
                let animator = YKMotion.spring()
                animator.addAnimations {
                    self.cover.alpha = self.isHighlighted ? 0.85 : 1
                    self.cover.transform = self.isHighlighted
                        ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
                }
                animator.startAnimation()
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .clear
        cover.backgroundColor = YKTokens.surface
        cover.layer.cornerRadius = 6
        cover.clipsToBounds = true
        cover.contentMode = .scaleAspectFill
        cover.translatesAutoresizingMaskIntoConstraints = false
        placeholder.image = UIImage(systemName: "book.closed")
        placeholder.tintColor = YKTokens.textTertiary
        placeholder.contentMode = .center
        placeholder.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = YKFont.caption(12)
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 1
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        badgePill.font = YKFont.caption(11, .semibold, maximumPointSize: 14)
        badgePill.textColor = YKTokens.unreadInk
        badgePill.backgroundColor = YKTokens.unread
        badgePill.textAlignment = .center
        badgePill.clipsToBounds = true
        badgePill.layer.cornerRadius = 10
        badgePill.isHidden = true
        badgePill.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = YKFont.caption(12)
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 1
        statusLabel.isHidden = true
        // In List the row is 72 pt tall; the status line has no room and gives way.
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        downloadIcon.image = UIImage(systemName: "arrow.down.circle.fill")
        downloadIcon.tintColor = YKTokens.downloaded
        downloadIcon.isHidden = true
        downloadIcon.translatesAutoresizingMaskIntoConstraints = false
        localIcon.image = UIImage(systemName: "folder.fill")
        localIcon.tintColor = YKTokens.downloaded
        localIcon.isHidden = true
        localIcon.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(cover)
        cover.addSubview(placeholder)
        contentView.addSubview(titleLabel)
        contentView.addSubview(subtitleLabel)
        contentView.addSubview(statusLabel)
        contentView.addSubview(badgePill)
        contentView.addSubview(downloadIcon)
        contentView.addSubview(localIcon)

        let pillHeight = badgePill.heightAnchor.constraint(equalToConstant: 20)
        NSLayoutConstraint.activate([
            // Section insets already carry the 20 pt margin; keep the row flush with the grid edge.
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 50),
            cover.heightAnchor.constraint(equalToConstant: 50),
            placeholder.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: YKSpace.md),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            titleLabel.trailingAnchor.constraint(equalTo: badgePill.leadingAnchor, constant: -YKSpace.sm),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.trailingAnchor.constraint(equalTo: badgePill.leadingAnchor, constant: -YKSpace.sm),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 2),
            statusLabel.trailingAnchor.constraint(equalTo: badgePill.leadingAnchor, constant: -YKSpace.sm),
            statusLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            badgePill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            badgePill.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            badgePill.widthAnchor.constraint(greaterThanOrEqualToConstant: 28),
            pillHeight,
            downloadIcon.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            downloadIcon.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            downloadIcon.widthAnchor.constraint(equalToConstant: 20),
            downloadIcon.heightAnchor.constraint(equalToConstant: 20),
            localIcon.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            localIcon.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            localIcon.widthAnchor.constraint(equalToConstant: 18),
            localIcon.heightAnchor.constraint(equalToConstant: 18),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (cell: YKLibraryListCell, _) in
            cell.localIcon.tintColor = YKTokens.downloaded
            cell.downloadIcon.tintColor = YKTokens.downloaded
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(item: YKLibraryItem, manga: YKManga?, imageLoader: YKImageLoader,
                   isSelected: Bool, badges: YKCoverBadges, descriptive: Bool = false) {
        titleLabel.text = item.title
        subtitleLabel.text = [item.author, item.sourceName].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
        statusLabel.text = YKMangaDisplay.statusText(item.status)
        statusLabel.isHidden = !descriptive
        badgePill.text = badges.unreadCount > 0 ? "  \(badges.unreadCount)  " : nil
        badgePill.isHidden = badges.unreadCount <= 0
        localIcon.isHidden = !badges.isLocal
        downloadIcon.isHidden = badges.downloadCount <= 0 || badges.isLocal
        isRowSelected = isSelected
        contentView.backgroundColor = isSelected ? YKTokens.accentSoft : .clear
        contentView.layer.cornerRadius = YKRadius.control
        accessibilityLabel = item.title
        var value: [String] = []
        if badges.unreadCount > 0 {
            value.append("\(badges.unreadCount) \(YKText("Unread", key: "action_filter_unread"))")
        }
        if descriptive { value.append(YKMangaDisplay.statusText(item.status)) }
        if badges.downloadCount > 0 { value.append(YKText("Downloaded", key: "label_downloaded")) }
        if badges.isLocal { value.append(YKText("Local source", key: "action_display_local_badge")) }
        accessibilityValue = value.isEmpty ? nil : value.joined(separator: ", ")
        accessibilityTraits = isSelected ? [.button, .selected] : .button
        accessibilityCustomActions = onSelect == nil ? nil : [
            UIAccessibilityCustomAction(
                name: YKText("Select", key: "action_select"),
                target: self, selector: #selector(selectFromAccessibility)),
        ]

        guard let manga else { return }
        let identity = manga.id
        if configuredID != identity || cover.image == nil {
            configuredID = identity
            task?.cancel()
            cover.image = nil
            placeholder.isHidden = false
            if let custom = imageLoader.customCoverURL(mangaID: identity) {
                task = Task { [weak self] in
                    let data = await Task.detached(priority: .utility) {
                        try? Data(contentsOf: custom, options: .mappedIfSafe)
                    }.value
                    guard !Task.isCancelled, let self, self.configuredID == identity,
                          let data, let image = UIImage(data: data) else { return }
                    self.show(image)
                }
            } else if let thumbnail = manga.thumbnailURL, !thumbnail.isEmpty {
                task = Task { [weak self] in
                    guard let image = try? await imageLoader.image(
                        sourceID: manga.sourceID, url: thumbnail, kind: .cover) else { return }
                    guard !Task.isCancelled, let self, self.configuredID == identity else { return }
                    self.show(image)
                }
            }
        }
    }

    private func show(_ image: UIImage) {
        // Covers cross-dissolve in; Reduce Motion swaps instantly.
        if !YKMotion.reduceMotion, window != nil, cover.image == nil {
            UIView.transition(with: cover, duration: 0.18,
                              options: [.transitionCrossDissolve, .beginFromCurrentState, .allowUserInteraction]) {
                self.cover.image = image
                self.placeholder.isHidden = true
            }
        } else {
            cover.image = image
            placeholder.isHidden = true
        }
    }

    @objc private func selectFromAccessibility() -> Bool {
        onSelect?()
        return true
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onSelect = nil
        accessibilityCustomActions = nil
        task?.cancel()
        task = nil
        configuredID = nil
        cover.image = nil
        placeholder.isHidden = false
        titleLabel.text = nil
        subtitleLabel.text = nil
        statusLabel.text = nil
        statusLabel.isHidden = true
        badgePill.text = nil
        badgePill.isHidden = true
        downloadIcon.isHidden = true
        localIcon.isHidden = true
        cover.alpha = 1
        cover.transform = .identity
        isRowSelected = false
        contentView.backgroundColor = .clear
        accessibilityLabel = nil
        accessibilityValue = nil
    }
}
