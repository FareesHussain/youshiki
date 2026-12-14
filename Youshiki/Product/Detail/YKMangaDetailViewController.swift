import UIKit

// MARK: - Display model

/// The metadata shown on screen. User edits in `metadata.override` win over the source copy;
/// the source copy stays untouched for a reset.
@MainActor
struct YKMangaDisplay: Equatable, Sendable {
    static let overrideKey = "metadata.override"

    var title: String
    var author: String?
    var artist: String?
    var status: Int
    var genres: [String]
    var description: String
    var sourceName: String?

    init(manga: YKManga, options: [String: YKValue] = [:]) {
        title = manga.title
        author = manga.author
        artist = manga.artist
        status = manga.status
        genres = manga.genres
        description = manga.description ?? ""
        sourceName = manga.sourceName
        guard case .object(let overrides)? = options[Self.overrideKey] else { return }
        if case .string(let value)? = overrides["title"], !value.isEmpty { title = value }
        if case .string(let value)? = overrides["author"] { author = value }
        if case .string(let value)? = overrides["artist"] { artist = value }
        if case .int(let value)? = overrides["status"] { status = value }
        if case .array(let list)? = overrides["genres"] {
            genres = list.compactMap {
                if case .string(let name) = $0 { return name }
                return nil
            }
        }
        if case .string(let value)? = overrides["description"] { description = value }
    }

    var creditsLine: String {
        let names = [author, artist]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var unique: [String] = []
        for name in names where !unique.contains(name) { unique.append(name) }
        return unique.joined(separator: " · ")
    }

    /// Mihon shows a clock, then the status and the source. The glyph lives in the row, not the text.
    var metaLine: String {
        let source = sourceName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = [Self.statusText(status), source]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    /// `SManga` status constants, as YKManga documents them.
    static func statusText(_ status: Int) -> String {
        switch status {
        case 1: YKText("Ongoing")
        case 2: YKText("Completed")
        case 3: YKText("Licensed")
        case 4: YKText("Publishing finished")
        case 5: YKText("Cancelled")
        case 6: YKText("On hiatus")
        default: YKText("Unknown")
        }
    }

    static let statusValues = [0, 1, 2, 3, 4, 5, 6]

    static var statusOptions: [(value: Int, title: String)] {
        statusValues.map { ($0, statusText($0)) }
    }
}

// MARK: - Detail screen

/// Manga detail with the chapter list and every chapter action.
/// Reads only through `context.reading` / `context.library` and the shared services.
@MainActor
final class YKMangaDetailViewController: YKViewController {
    private let context: YKAppContext
    private let sourceID: String
    private let mangaURL: String

    private var manga: YKManga
    private var suggestionsTask: Task<Void, Never>?
    private var suggestionsStarted = false
    /// The listing cover for a title that the store has no cover for. It is only a display and
    /// merge fallback; it never reaches the cover cache key or the cover stamp.
    private let seededThumbnailURL: String?
    private var options: [String: YKValue] = [:]
    private var flags = YKChapterFlags()
    private var chapterQuery = ""
    private var defaults = YKChapterDefaults()
    private var allItems: [YKChapterItem] = []
    private var processed: [YKChapterItem] = []
    private var rows: [YKChapterListRow] = []
    private var selection = YKChapterSelection()
    private var jobs: [String: YKDownloadJob] = [:]
    private var downloadedChapterIDs: Set<String> = []
    private var notes = ""
    private var fetchedAt: Date?
    private var libraryEntry: LibraryEntry?
    private var categoryIDs: [String] = []
    private var categories: [YKCategory] = []
    private var cover: UIImage?
    private var hasCustomCover = false
    private var trackingCount = 0
    private var baseURL: URL?
    private var hideMissing = false
    private var isFetching = false
    private var descriptionImageKey = ""
    private var loadToken = 0

    /// Mihon's floating start pill. It sits above the last chapter row, at the trailing edge.
    private let resumePill = UIButton(type: .system)
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let header = YKDetailHeaderView()
    private let selectionBar = YKDetailSelectionBar()
    private let bannerButton = UIButton(type: .system)
    private var stateView: YKEmptyStateView?

    private var mangaID: String { manga.id }
    private var display: YKMangaDisplay { YKMangaDisplay(manga: manga, options: options) }
    private var isLocal: Bool { sourceID == YKLocalSource.sourceID }

    /// The whole reading time of this title, from the real page seconds of its chapters.
    private var readingTimeText: String? {
        YKReadingTime.compact(allItems.reduce(0) { $0 + $1.progress.secondsRead })
    }

    /// The row under the status line. A local title has no public page.
    init(context: YKAppContext, sourceID: String, mangaURL: String, seed: YKManga? = nil) {
        self.context = context
        self.sourceID = sourceID
        self.mangaURL = mangaURL
        // A listing row already holds the title and cover. A seed for another title must not
        // retarget the screen, because `manga.id` keys the store and the cover cache.
        if let seed, seed.sourceID == sourceID, seed.url == mangaURL {
            manga = seed
            seededThumbnailURL = seed.thumbnailURL.flatMap { $0.isEmpty ? nil : $0 }
        } else {
            manga = YKManga(sourceID: sourceID, url: mangaURL, title: "")
            seededThumbnailURL = nil
        }
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        readDefaults()
        buildTable()
        buildFooter()
        installTopBar(makeTopBar())
        NotificationCenter.default.addObserver(
            self, selector: #selector(downloadsChanged), name: .ykDownloadsChanged, object: nil)
        refreshLocal()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadSuggestions()
        readDefaults()
        hideMissing = context.preferences.bool("pref_hide_missing_chapter_indicators", default: false)
        refreshLocal()
        refreshDescriptionImages()
        // The start action reads the saved page of the next unread chapter; a new one shows on return.
        updateFooter()
    }

    @objc private func downloadsChanged() {
        refreshJobs()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The pill grows with Dynamic Type; the list inset follows its laid-out height.
        let inset: CGFloat
        if resumePill.isHidden {
            inset = 0
        } else if resumePill.bounds.height > 0 {
            inset = resumePill.bounds.height + YKSpace.lg + YKSpace.sm
        } else {
            return
        }
        if tableView.contentInset.bottom != inset {
            tableView.contentInset.bottom = inset
            tableView.verticalScrollIndicatorInsets.bottom = inset
        }
        if !resumePill.isHidden, resumePill.bounds.width > 0 {
            resumePill.layer.shadowPath = UIBezierPath(
                roundedRect: resumePill.bounds, cornerRadius: resumePill.bounds.height / 2).cgPath
        }
    }

    /// Slides a footer chrome view in from below; Reduce Motion is a plain fade.
    /// Animates transform/alpha only, so the inset math in `viewDidLayoutSubviews`
    /// (keyed off `isHidden`) never fights the motion.
    private func animateFooterEntrance(_ view: UIView) {
        view.alpha = 0
        if YKMotion.reduceMotion {
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                view.alpha = 1
            }
            return
        }
        view.transform = CGAffineTransform(translationX: 0, y: 12)
        let animator = YKMotion.spring()
        animator.addAnimations {
            view.transform = .identity
            view.alpha = 1
        }
        animator.startAnimation()
    }

    // MARK: Build

    /// Mihon's floating pill: filled accent, play glyph, compact width, bottom-right.
    private func buildResumePill() {
        var config = UIButton.Configuration.filled()
        config.titleLineBreakMode = .byTruncatingTail
        config.image = UIImage(systemName: "play.fill")
        config.imagePadding = 8
        config.cornerStyle = .capsule
        config.baseBackgroundColor = YKTokens.accent
        config.baseForegroundColor = YKTokens.onAccent
        // Mihon's Resume pill is tall and wide: 56 dp high with a 17 pt label.
        config.contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 28, bottom: 16, trailing: 28)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var updated = incoming
            updated.font = YKFont.body(17, .semibold)
            return updated
        }
        resumePill.configuration = config
        // `m-shadow` depth for the floating pill; the path is sized in layout.
        resumePill.layer.shadowColor = UIColor.black.cgColor
        resumePill.layer.shadowOpacity = 0.35
        resumePill.layer.shadowRadius = 12
        resumePill.layer.shadowOffset = CGSize(width: 0, height: 4)
        resumePill.titleLabel?.adjustsFontForContentSizeCategory = true
        resumePill.isHidden = true
        resumePill.addAction(UIAction { [weak self] _ in self?.startOrResume() }, for: .touchUpInside)
        resumePill.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(resumePill)
        NSLayoutConstraint.activate([
            resumePill.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                                                 constant: -YKSpace.screen),
            resumePill.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                                               constant: -YKSpace.lg),
            resumePill.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
    }

    private func makeTopBar() -> YKTopBar {
        let download = YKTopBar.Action(
            id: "download", symbol: "arrow.down.circle", label: YKText("Download")) { [weak self] in
            guard let self, let bar = self.topBar else { return }
            self.showDownloadMenu(from: bar.actionButton(id: "download") ?? bar)
        }
        let filter = YKTopBar.Action(
            id: "filter", symbol: "line.3.horizontal.decrease", label: YKText("Chapter settings", key: "chapter_settings")) { [weak self] in
            guard let self, let bar = self.topBar else { return }
            self.showChapterSettings(from: bar.actionButton(id: "filter") ?? bar)
        }
        let overflow = YKTopBar.Action(
            id: "overflow", symbol: "ellipsis", label: YKText("More options", key: "action_menu_overflow_description")) { [weak self] in
            guard let self, let bar = self.topBar else { return }
            self.showOverflow(from: bar.actionButton(id: "overflow") ?? bar)
        }
        // Local chapters are already on disk: no download queue, no migration.
        return YKTopBar(style: .pushed, title: display.title,
                        actions: isLocal ? [filter, overflow] : [download, filter, overflow])
    }

    private func buildTable() {
        tableView.backgroundColor = .clear
        tableView.separatorColor = YKTokens.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: YKSpace.screen, bottom: 0, right: 0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.register(YKChapterCell.self, forCellReuseIdentifier: YKChapterCell.reuseIdentifier)
        tableView.register(YKChapterGapCell.self, forCellReuseIdentifier: YKChapterGapCell.reuseIdentifier)
        tableView.disableOverscroll()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        primaryScrollView = tableView
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        buildResumePill()

        bannerButton.titleLabel?.font = YKFont.caption(12)
        bannerButton.titleLabel?.numberOfLines = 0
        bannerButton.titleLabel?.textAlignment = .left
        bannerButton.contentHorizontalAlignment = .leading
        bannerButton.setTitleColor(YKTokens.destructive, for: .normal)
        var bannerConfiguration = UIButton.Configuration.plain()
        bannerConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        bannerConfiguration.baseForegroundColor = YKTokens.destructive
        bannerConfiguration.background.backgroundColor = YKTokens.surface
        bannerConfiguration.background.cornerRadius = YKRadius.control
        bannerButton.configuration = bannerConfiguration
        bannerButton.isHidden = true
        bannerButton.titleLabel?.adjustsFontForContentSizeCategory = true
        bannerButton.addAction(UIAction { [weak self] _ in
            self?.bannerButton.isHidden = true
            self?.fetchRemote()
        }, for: .touchUpInside)
        bannerButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bannerButton)
        NSLayoutConstraint.activate([
            bannerButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            bannerButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            bannerButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.xs),
            bannerButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])

        header.onCover = { [weak self] in self?.showCover() }
        header.onTitleMenu = { [weak self] view in self?.showTitleMenu(from: view) }
        header.onAuthorMenu = { [weak self] view in self?.showAuthorMenu(from: view) }
        header.onLibrary = { [weak self] _ in self?.toggleLibrary() }
        header.onInterval = { [weak self] _ in self?.showInterval() }
        header.onTracking = { [weak self] _ in self?.showTracking() }
        header.onWeb = { [weak self] _ in self?.openWebPage() }
        header.onNotes = { [weak self] in self?.showNotes() }
        header.onGenreMenu = { [weak self] genre, view in self?.showGenreMenu(genre, from: view) }
        header.onSearchChapters = { [weak self] in
            self?.header.setChapterSearching(true)
        }
        header.onChapterQuery = { [weak self] query in
            guard let self else { return }
            self.chapterQuery = query
            self.rebuildRowsOnly()
        }
        header.onToggleDescription = { [weak self] in self?.resizeHeader() }
        header.onNeedsLayout = { [weak self] in self?.resizeHeader() }
        header.onOpenURL = { [weak self] url in self?.openExternally(url) }
        tableView.tableHeaderView = header
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.35
        tableView.addGestureRecognizer(longPress)
    }

    private func buildFooter() {
        selectionBar.isHidden = true
        selectionBar.onClose = { [weak self] in
            guard let self else { return }
            self.selection.clear()
            self.tableView.reloadData()
            self.updateFooter()
        }
        selectionBar.onSelectAll = { [weak self] in
            guard let self else { return }
            self.selection.selectAll(self.allItems.map(\.id))
            self.tableView.reloadData()
            self.updateFooter()
        }
        selectionBar.onInvert = { [weak self] in
            guard let self else { return }
            self.selection.invert(self.allItems.map(\.id))
            self.tableView.reloadData()
            self.updateFooter()
        }
        selectionBar.onRead = { [weak self] in
            guard let self else { return }
            self.setRead(self.selectedItems(), isRead: true)
        }
        selectionBar.onPrevious = { [weak self] in self?.markPreviousRead() }
        selectionBar.onBookmark = { [weak self] in self?.toggleBookmarkSelected() }
        selectionBar.onDownload = { [weak self] in self?.downloadSelected() }
        selectionBar.onDelete = { [weak self] in self?.deleteSelected() }

        selectionBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(selectionBar)
        NSLayoutConstraint.activate([
            selectionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            selectionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            selectionBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.md),
        ])
    }

    // MARK: Load

    private func readDefaults() {
        defaults = YKChapterDefaults(
            unread: YKChapterUnreadFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_read", default: 0)) ?? .all,
            downloaded: YKChapterDownloadFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_downloaded", default: 0)) ?? .all,
            bookmarked: YKChapterBookmarkFilter(rawValue: context.preferences.int(
                "default_chapter_filter_by_bookmarked", default: 0)) ?? .all,
            sort: YKChapterSort(rawValue: context.preferences.int(
                "default_chapter_sort_by_source_or_number", default: 1)) ?? .number,
            ascending: context.preferences.bool("default_chapter_sort_by_ascending_or_descending", default: false),
            display: YKChapterDisplay(rawValue: context.preferences.int(
                "default_chapter_display_by_name_or_number", default: 0)) ?? .name)
        hideMissing = context.preferences.bool("pref_hide_missing_chapter_indicators", default: false)
    }

    private func refreshLocal() {
        Task {
            if let entry = try? await context.library.entry(id: mangaID) {
                libraryEntry = entry
            }
            do {
                let snapshot = try await context.reading.snapshot()
                apply(snapshot)
                rebuild()
            } catch {
                showBanner(YKText("Cannot read the saved data.") + " " + error.localizedDescription)
                rebuild()
            }
            refreshJobs()
            refreshCover()
            refreshTracking()
            refreshSource()
            refreshDescriptionImages()
            if allItems.isEmpty, !isFetching {
                fetchRemote()
            }
        }
    }

    private func apply(_ state: YKReadingState) {
        if var stored = state.mangas[mangaID] {
            // A record saved by an earlier visit can have no cover. The listing fills the copy
            // on screen only; the stored value and the cover stamp stay as they are.
            if stored.thumbnailURL?.isEmpty != false, let seeded = seededThumbnailURL {
                stored.thumbnailURL = seeded
            }
            manga = stored
        } else if let entry = libraryEntry, manga.title.isEmpty {
            manga = YKManga(entry: entry)
        }
        options = state.mangaOptions[mangaID] ?? [:]
        categories = state.categories
        categoryIDs = state.categoryIDs[mangaID] ?? []
        notes = state.notes[mangaID] ?? ""
        fetchedAt = state.fetchedAt[mangaID]
        flags = YKChapterFlags(options: options, defaults: defaults)
        let chapters = state.chapters[mangaID] ?? []
        allItems = chapters.enumerated().map { index, chapter in
            var item = YKChapterItem(chapter: chapter, sourceIndex: index,
                                     progress: state.progress[chapter.id] ?? YKChapterProgress())
            applyJob(&item)
            return item
        }
    }

    private func fetchRemote() {
        guard !isFetching else { return }
        isFetching = true
        loadToken += 1
        let token = loadToken
        let id = mangaID
        Task {
            defer { isFetching = false }
            do {
                let (loadedManga, chapters) = try await fetchSource()
                guard token == loadToken else { return }
                let fetched = Date()
                // The listing cover fills a record that the store has never seen.
                let seededCover = seededThumbnailURL
                let seededName = manga.sourceName
                try await context.reading.update { state in
                    // Mihon `UpdateMangaFromRemote`: a response without a cover keeps the stored
                    // URL and the stored source name. The cover cache key and stamp stay.
                    var merged = loadedManga
                    if let saved = state.mangas[id] {
                        if merged.thumbnailURL?.isEmpty != false { merged.thumbnailURL = saved.thumbnailURL }
                        if merged.sourceName == nil { merged.sourceName = saved.sourceName }
                    }
                    // A record with no cover takes the listing URL last.
                    if merged.thumbnailURL?.isEmpty != false { merged.thumbnailURL = seededCover }
                    if merged.sourceName == nil { merged.sourceName = seededName }
                    state.mangas[id] = merged
                    state.chapters[id] = chapters
                    state.fetchedAt[id] = fetched
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                bannerButton.isHidden = true
                await reloadFromStore()
                // A URL that the fetch adds paints now, without a screen reload.
                refreshCover()
            } catch {
                // A Cloudflare check is not a dead end: the alert shows how to solve it, and the
                // solved cookie goes into the engine jar before this fetch runs again.
                if YKCloudflare.offer(for: error, from: view, retry: { self.fetchRemote() }) {
                    rebuild()
                    return
                }
                showBanner(YKText("The source did not load. Showing saved data."))
                rebuild()
            }
        }
    }

    /// Local titles read the app's own folder; no engine call and no network.
    private func fetchSource() async throws -> (YKManga, [YKChapter]) {
        if isLocal {
            let service = YKLocalSourceService(context: context)
            let mangas = try await service.mangas()
            guard let local = mangas.first(where: { $0.url == mangaURL }) else {
                throw YKLocalSourceError.missing(mangaURL)
            }
            let chapters = try await service.chapters(mangaURL: mangaURL)
            return (local, chapters)
        }
        let fallbackName = manga.sourceName
        async let remoteDetails = YKEngineAPI.details(sourceID: sourceID, mangaURL: mangaURL)
        async let remoteChapters = YKEngineAPI.chapters(sourceID: sourceID, mangaURL: mangaURL)
        var remoteValue = try await remoteDetails
        let chapters = try await remoteChapters
        if remoteValue.sourceName == nil { remoteValue.sourceName = fallbackName }
        return (remoteValue, chapters)
    }

    private func reloadFromStore() async {
        do {
            let snapshot = try await context.reading.snapshot()
            apply(snapshot)
            rebuild()
            loadSuggestions()
            refreshJobs()
        } catch {
            showBanner(YKText("Cannot read the saved data.") + " " + error.localizedDescription)
        }
    }

    private func refreshJobs() {
        guard !isLocal else {
            for index in allItems.indices { applyJob(&allItems[index]) }
            rebuildRowsOnly()
            return
        }
        Task {
            do {
                let allJobs = try await context.downloads.jobs()
                let downloaded = try await context.downloads.downloadedChapterIDs()
                let mine = allJobs.filter { $0.manga.id == mangaID }
                jobs = Dictionary(mine.map { ($0.chapter.id, $0) }, uniquingKeysWith: { first, _ in first })
                downloadedChapterIDs = downloaded
                for index in allItems.indices { applyJob(&allItems[index]) }
                rebuildRowsOnly()
            } catch {
                // A queue read failure keeps the rows as they were; it is not "not downloaded".
            }
        }
    }

    private func applyJob(_ item: inout YKChapterItem) {
        if isLocal {
            item.download = .downloaded
            item.downloadedPages = 0
            item.totalPages = 0
            return
        }
        if downloadedChapterIDs.contains(item.id) {
            item.download = .downloaded
            item.downloadedPages = jobs[item.id]?.totalPages ?? 0
            item.totalPages = item.downloadedPages
            return
        }
        guard let job = jobs[item.id] else {
            item.download = .notDownloaded
            item.downloadedPages = 0
            item.totalPages = 0
            return
        }
        item.download = YKChapterDownloadState(jobState: job.state)
        item.downloadedPages = job.completedPages
        item.totalPages = job.totalPages
    }

    /// The accent taken from the cover for the automatic theme wash.
    private var coverTint: UIColor?

    private func refreshCover() {
        if let custom = context.images.customCoverURL(mangaID: mangaID) {
            hasCustomCover = true
            Task {
                let data = await Task.detached { try? Data(contentsOf: custom) }.value
                if let data, let image = UIImage(data: data) {
                    cover = image
                    coverTint = YKCoverPalette.accentColor(of: image)
                    updateHeaderOnly()
                }
            }
            return
        }
        hasCustomCover = false
        // A saved library row can hold a cover that the detail record lost; the listing seed
        // is the last fallback.
        let candidates = [manga.thumbnailURL, libraryEntry?.thumbnailURL, seededThumbnailURL]
        guard let url = candidates.compactMap({ $0 }).first(where: { !$0.isEmpty }) else {
            cover = nil
            coverTint = nil
            updateHeaderOnly()
            return
        }
        Task {
            if let image = try? await context.images.image(sourceID: manga.sourceID, url: url, kind: .cover) {
                cover = image
                coverTint = YKCoverPalette.accentColor(of: image)
            } else {
                cover = nil
                coverTint = nil
            }
            updateHeaderOnly()
        }
    }

    private func refreshTracking() {
        Task {
            if let count = try? await context.tracking.trackCount(mangaID: mangaID) {
                trackingCount = count
                updateHeaderOnly()
            }
        }
    }

    private func refreshSource() {
        guard !isLocal else {
            baseURL = nil
            return
        }
        // The saved source listing holds the base URL, so the WebView action is ready on the first
        // frame instead of appearing when the engine answers.
        if baseURL == nil,
           let saved = YKSourcesCache.load(paths: context.paths)?.sources.first(where: { $0.id == sourceID }) {
            baseURL = URL(string: saved.baseURL)
            if manga.sourceName == nil { manga.sourceName = saved.name }
            updateHeaderOnly()
        }
        Task {
            // The source list this session already prepared: no second engine enumeration here.
            guard let sources = try? await YKEngineAPI.cachedSourceListing(paths: context.paths) else { return }
            guard let source = sources.sources.first(where: { $0.id == sourceID }) else { return }
            baseURL = URL(string: source.baseURL)
            if manga.sourceName == nil {
                manga.sourceName = source.name
            }
            updateHeaderOnly()
        }
    }

    // MARK: Layout

    private func rebuild() {
        processed = YKChapterQuery.processed(allItems, flags: flags, search: chapterQuery)
        rows = YKChapterGaps.rows(processed, ascending: flags.ascending, hideMissing: hideMissing)
        tableView.reloadData()
        updateHeaderOnly()
        updateFooter()
        updateEmptyState()
        topBar?.title = display.title
        // Every store apply ends here, and the first one carries the real title.
        loadSuggestions()
    }

    private func rebuildRowsOnly() {
        processed = YKChapterQuery.processed(allItems, flags: flags, search: chapterQuery)
        rows = YKChapterGaps.rows(processed, ascending: flags.ascending, hideMissing: hideMissing)
        tableView.reloadData()
        updateFooter()
    }

    private func updateHeaderOnly() {
        let missing = hideMissing ? 0 : YKChapterGaps.missing(processed.map(\.number))
        let next = YKReleaseTiming.nextUpdate(chapters: allItems.map(\.chapter), options: options)
        header.update(
            manga: manga,
            display: display,
            isFavorite: libraryEntry != nil,
            nextUpdate: nextUpdateLabel(next),
            customInterval: YKReleaseTiming.customInterval(options: options) != nil,
            trackingCount: trackingCount,
            chapters: allItems.count,
            missing: missing,
            filterActive: flags.isFilterActive,
            notes: notes,
            cover: cover,
            hasCustomCover: hasCustomCover,
            canOpenWeb: resolvedMangaURL() != nil,
            isLocal: isLocal,
            readingTime: readingTimeText)
        resizeHeader()
        topBar?.title = display.title
        let autoTint = context.preferences.bool("auto_theme_color", default: true)
        header.applyCoverTint(autoTint ? coverTint : nil)
    }

    /// Description images follow the Settings toggle. A failed image is skipped, not shown broken.
    private func refreshDescriptionImages() {
        let enabled = context.preferences.bool("pref_render_images_description", default: true)
        let urls = enabled
            ? Array(YKDescriptionMarkdown.imageURLs(in: display.description).prefix(3))
            : []
        let key = urls.joined(separator: "\u{1F}")
        guard key != descriptionImageKey else { return }
        descriptionImageKey = key
        header.setDescriptionImages([])
        resizeHeader()
        guard !urls.isEmpty else { return }
        let source = manga.sourceID
        Task {
            var loaded: [(index: Int, image: UIImage)] = []
            for (index, url) in urls.enumerated() {
                if let image = try? await context.images.image(
                    sourceID: source, url: url, kind: .cover, maximumPixel: 1_000) {
                    loaded.append((index, image))
                }
            }
            guard key == descriptionImageKey else { return }
            header.setDescriptionImages(loaded.sorted { $0.index < $1.index }.map(\.image))
            resizeHeader()
        }
    }

    private func nextUpdateLabel(_ next: Date?) -> String {
        if isLocal { return YKText("N/A", key: "not_applicable") }
        guard let days = YKReleaseTiming.dayCount(next: next) else {
            return YKText("N/A", key: "not_applicable")
        }
        if days <= 0 { return YKText("Soon", key: "manga_interval_expected_update_soon") }
        return YKPlural("day", count: days)
    }

    /// Komikku Suggestions: the source is searched with this title and its words, and the results
    /// show as a strip in the header. One run per screen; a tap opens the title it names.
    private func loadSuggestions() {
        // A fresh screen holds the seed only after the store load, so an empty title waits.
        guard !isLocal, !suggestionsStarted, !manga.title.isEmpty else { return }
        suggestionsStarted = true
        let sourceID = self.sourceID
        let title = manga.title
        let url = mangaURL
        suggestionsTask = Task { [weak self] in
            let items = await YKSuggestions.load(
                sourceID: sourceID, title: title, originalTitle: nil, currentURL: url)
            guard !Task.isCancelled, let self else { return }
            guard !items.isEmpty else { return }
            self.header.setSuggestions(items, images: self.context.images) { [weak self] chosen in
                guard let self else { return }
                let detail = YKMangaDetailViewController(
                    context: self.context, sourceID: chosen.sourceID, mangaURL: chosen.url, seed: chosen)
                self.navigationController?.pushViewController(detail, animated: true)
            }
            self.resizeHeader()
        }
    }

    private func resizeHeader() {
        let width = max(view.bounds.width, 1)
        header.frame = CGRect(x: 0, y: 0, width: width, height: header.frame.height)
        header.layoutIfNeeded()
        let size = header.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel)
        header.frame = CGRect(x: 0, y: 0, width: width, height: ceil(size.height))
        tableView.tableHeaderView = header
    }

    private func updateFooter() {
        let selected = selectedItems()
        let barWasHidden = selectionBar.isHidden
        selectionBar.isHidden = selection.isEmpty
        if barWasHidden, !selectionBar.isHidden {
            animateFooterEntrance(selectionBar)
        }
        selectionBar.update(
            count: selected.count,
            canMarkPrevious: selected.count == 1,
            canMarkRead: selected.contains { !$0.isRead },
            canDownload: !isLocal && selected.contains { $0.download.canStart },
            canDelete: !isLocal && selected.contains(where: \.isDownloaded))
        updateStartAction()
    }

    /// Mihon floats a compact pill at the bottom-right: Resume for a started chapter, Start reading
    /// for an unread one. No next chapter, or an open selection, means no pill.
    private func updateStartAction() {
        guard selection.isEmpty,
              let next = YKChapterBulk.nextUnread(processed, ascending: flags.ascending) else {
            setResume(nil)
            return
        }
        setResume(next.progress.page > 0
            ? YKText("Resume", key: "action_resume_reading")
            : YKText("Start reading", key: "action_start_reading"),
            chapterName: next.chapter.name)
    }

    private func setResume(_ title: String?, chapterName: String? = nil) {
        let pillWasHidden = resumePill.isHidden
        resumePill.isHidden = title == nil
        resumePill.configuration?.title = title
        resumePill.accessibilityLabel = title
        resumePill.accessibilityHint = chapterName.map { YKText("Opens") + " \($0)" }
        if pillWasHidden, !resumePill.isHidden {
            animateFooterEntrance(resumePill)
        }
        // viewDidLayoutSubviews derives the bottom inset from the pill's laid-out height.
    }

    private func updateEmptyState() {
        stateView?.removeFromSuperview()
        stateView = nil
        guard allItems.isEmpty else { return }
        let state = YKEmptyStateView(
            symbol: "books.vertical",
            title: YKText("No chapters found", key: "no_chapters_error"),
            body: YKText("The source returned no chapters for this title."),
            actionTitle: YKText("Refresh"),
            action: { [weak self] in self?.fetchRemote() })
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        // Anchor below the header (the table's top is the view's top, so the header's height is
        // its bottom edge). The bottom bound and the lowered top priority keep a tall state
        // above the bottom safe area instead of off screen.
        let top = state.topAnchor.constraint(
            equalTo: tableView.topAnchor, constant: header.frame.height + YKSpace.md)
        top.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            top,
            state.bottomAnchor.constraint(
                lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.md),
        ])
        stateView = state
    }

    private func showBanner(_ message: String) {
        bannerButton.setTitle(message + " Tap to retry.", for: .normal)
        bannerButton.isHidden = false
    }

    // MARK: Library (P51)

    private func toggleLibrary() {
        if libraryEntry != nil {
            confirmRemoveFromLibrary()
        } else {
            addToLibrary()
        }
    }

    private func addToLibrary(ignoreDuplicates: Bool = false) {
        Task {
            do {
                let entries = try await context.library.entries()
                let normalized = Self.normalizedTitle(display.title)
                let duplicates = entries.filter {
                    $0.id != mangaID && !normalized.isEmpty && Self.normalizedTitle($0.title) == normalized
                }
                if !duplicates.isEmpty, !ignoreDuplicates {
                    presentDuplicates(duplicates)
                    return
                }
                let existing = entries.first { $0.id == mangaID }
                let state = try await context.reading.snapshot()
                categories = state.categories.sorted { $0.order < $1.order }
                if let categoryID = defaultCategoryID() {
                    try await commitAddToLibrary(existing: existing, categories: [categoryID])
                } else if categories.isEmpty {
                    try await commitAddToLibrary(existing: existing, categories: [])
                } else {
                    presentCategorySheet(mode: .add, existing: existing)
                }
            } catch {
                presentError(YKText("Cannot add to the library."), error)
            }
        }
    }

    /// Writes the category set first, then the library row. A failed category write leaves no half-added title.
    private func commitAddToLibrary(existing: LibraryEntry?, categories selected: [String]) async throws {
        let entry = LibraryEntry(
            sourceID: manga.sourceID,
            mangaURL: manga.url,
            title: display.title,
            author: display.author,
            thumbnailURL: manga.thumbnailURL,
            status: existing?.status ?? .reading,
            lastReadChapterURL: existing?.lastReadChapterURL,
            lastReadAt: existing?.lastReadAt,
            unreadCount: allItems.filter { !$0.isRead }.count,
            addedAt: existing?.addedAt ?? Date())
        let valid = try await writeCategories(selected)
        try await context.library.upsert(entry)
        libraryEntry = entry
        categoryIDs = valid
        try? await context.tracking.bindEnhancedIfPossible(manga: manga)
        NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
        UIAccessibility.post(notification: .announcement, argument: YKText("Added to library"))
        updateHeaderOnly()
    }

    /// One store transaction. Unknown ids are dropped, so a category deleted in the manager cannot fail the write.
    private func writeCategories(_ selected: [String]) async throws -> [String] {
        let id = mangaID
        try await context.reading.update { state in
            let valid = selected.filter { candidate in
                state.categories.contains { $0.id == candidate }
            }
            state.categoryIDs[id] = valid.isEmpty ? nil : valid
        }
        let state = try await context.reading.snapshot()
        return state.categoryIDs[id] ?? []
    }

    private func presentDuplicates(_ duplicates: [LibraryEntry]) {
        YKAlert.present(
            title: YKText("Add to library?", key: nil),
            message: YKText("You have entries in your library with a similar name. "
                + "Select an entry to migrate or add anyway."),
            actions: [
                YKAlertAction(YKText("Add anyway")) { [weak self] in
                    self?.addToLibrary(ignoreDuplicates: true)
                },
                YKAlertAction(YKText("Migrate")) { [weak self] in
                    guard let self else { return }
                    let migration = YKMigrationViewController(
                        context: self.context, mangas: [self.manga])
                    self.navigationController?.pushViewController(migration, animated: true)
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    private func confirmRemoveFromLibrary() {
        YKAlert.present(
            title: YKText("Remove from library"),
            message: YKText("You are about to remove") + " “\(display.title)” "
                + YKText("from your library") + ".",
            actions: [
                YKAlertAction(YKText("Remove"), style: .destructive) { [weak self] in
                    self?.removeFromLibrary()
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    private func removeFromLibrary() {
        Task {
            do {
                try await context.library.remove(id: mangaID)
                libraryEntry = nil
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                UIAccessibility.post(notification: .announcement, argument: YKText("Removed from library"))
                updateHeaderOnly()
                offerDeleteDownloads()
            } catch {
                presentError(YKText("Cannot remove from the library."), error)
            }
        }
    }

    private func offerDeleteDownloads() {
        let downloaded = allItems.filter(\.isDownloaded)
        guard !downloaded.isEmpty else { return }
        YKAlert.present(
            title: YKText("Delete downloaded chapters?", key: "delete_downloads_for_manga"),
            message: YKPlural("manga_num_chapters", count: downloaded.count) + " "
                + YKText("still on this device."),
            actions: [
                YKAlertAction(YKText("Delete", key: "action_delete"), style: .destructive) { [weak self] in
                    self?.removeDownloads(downloaded)
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    /// "-1" is the value for "Always ask" and the default. A concrete, existing category adds at once.
    private func defaultCategoryID() -> String? {
        let raw = context.preferences.string("default_category", default: "-1")
        guard raw != "-1", categories.contains(where: { $0.id == raw }) else { return nil }
        return raw
    }

    private func editCategories() {
        guard libraryEntry != nil else {
            addToLibrary()
            return
        }
        Task {
            if let state = try? await context.reading.snapshot() {
                categories = state.categories.sorted { $0.order < $1.order }
                categoryIDs = state.categoryIDs[mangaID] ?? []
            }
            presentCategorySheet(mode: .edit, existing: nil)
        }
    }

    /// One sheet for both paths: the ticked set commits as the library write (`.add`) or the set write (`.edit`).
    private func presentCategorySheet(mode: YKCategoriesSheet.Mode, existing: LibraryEntry?) {
        let sheet = YKCategoriesSheet(
            mode: mode,
            categories: categories,
            selected: mode == .edit ? categoryIDs : [],
            loadCategories: { [weak self] in
                guard let self else { return [] }
                guard let state = try? await self.context.reading.snapshot() else { return self.categories }
                self.categories = state.categories.sorted { $0.order < $1.order }
                return self.categories
            },
            makeManager: { [weak self] in self?.makeCategoryManager() },
            onCommit: { [weak self] selected in
                guard let self else { return }
                switch mode {
                case .add:
                    Task {
                        do {
                            try await self.commitAddToLibrary(existing: existing, categories: selected)
                        } catch {
                            self.presentError(YKText("Cannot add to the library."), error)
                        }
                    }
                case .edit:
                    Task {
                        do {
                            self.categoryIDs = try await self.writeCategories(selected)
                            NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                            self.updateHeaderOnly()
                        } catch {
                            self.presentError(YKText("Cannot save the categories."), error)
                        }
                    }
                }
            })
        YKSheetController.present(sheet, from: self)
    }

    /// The manager presents over the sheet, so the sheet reloads its list when the manager closes.
    private func makeCategoryManager() -> UIViewController? {
        let manager = YKCategoriesViewController(context: context)
        let navigation = YKNavigationController(rootViewController: manager)
        manager.onClose = { [weak navigation] in navigation?.dismiss(animated: true) }
        navigation.modalPresentationStyle = .fullScreen
        return navigation
    }

    private static func normalizedTitle(_ title: String) -> String {
        title
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Release interval (P52)

    private func showInterval() {
        guard !isLocal else { return }
        let restriction = context.preferences.strings(
            "library_update_manga_restriction",
            default: YKLibraryKey.defaultMangaRestrictions)
        let enabled = restriction.contains("manga_outside_release_period")
        let sheet = YKIntervalSheet(
            interval: YKReleaseTiming.customInterval(options: options),
            restrictionEnabled: enabled) { [weak self] days in
            guard let self else { return }
            if let days {
                self.writeOptions([YKReleaseTiming.intervalKey: .int(days)], failure: YKText("Cannot save the interval."))
            } else {
                self.writeOptions([YKReleaseTiming.intervalKey: .null], failure: YKText("Cannot clear the interval."))
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    // MARK: Cover (P53)

    private func showCover() {
        let sheet = YKCoverSheet(
            context: context, manga: manga, image: cover, hasCustomCover: hasCustomCover) { [weak self] in
            self?.refreshCover()
        }
        YKSheetController.present(sheet, from: self)
    }

    // MARK: Notes (P54)

    private func showNotes() {
        let notesScreen = YKNotesViewController(context: context, manga: manga)
        navigationController?.pushViewController(notesScreen, animated: true)
    }

    // MARK: Metadata menus (P63)

    private func showTitleMenu(from view: UIView) {
        let title = display.title
        YKMenu.present([
            YKMenuItem(YKText("Search title"), icon: UIImage(systemName: "magnifyingglass")) { [weak self] in
                self?.search(title)
            },
            YKMenuItem(YKText("Copy title"), icon: UIImage(systemName: "doc.on.doc")) {
                UIPasteboard.general.string = title
            },
            YKMenuItem(YKText("Edit manga"), icon: UIImage(systemName: "square.and.pencil")) { [weak self] in
                self?.showMetadataEditor()
            },
        ], from: view)
    }

    private func showAuthorMenu(from view: UIView) {
        let author = display.author?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !author.isEmpty else { return }
        YKMenu.present([
            YKMenuItem(YKText("Search author"), icon: UIImage(systemName: "magnifyingglass")) { [weak self] in
                self?.search(author)
            },
            YKMenuItem(YKText("Copy author"), icon: UIImage(systemName: "doc.on.doc")) {
                UIPasteboard.general.string = author
            },
        ], from: view)
    }

    private func showGenreMenu(_ genre: String, from view: UIView) {
        YKMenu.present([
            YKMenuItem(YKText("Search genre"), icon: UIImage(systemName: "magnifyingglass")) { [weak self] in
                self?.search(genre)
            },
            YKMenuItem(YKText("Copy genre"), icon: UIImage(systemName: "doc.on.doc")) {
                UIPasteboard.general.string = genre
            },
        ], from: view)
    }

    private func search(_ query: String) {
        let target = YKGlobalSearchViewController(context: context, query: query)
        navigationController?.pushViewController(target, animated: true)
    }

    private func showMetadataEditor() {
        let editor = YKMetadataEditorViewController(context: context, manga: manga)
        navigationController?.pushViewController(editor, animated: true)
    }

    // MARK: Overflow and menus

    private func showOverflow(from view: UIView) {
        // The Mihon order: Select, Share, Edit Category, Notes, Refresh, Reset reading progress, Web View.
        let select = YKMenuItem(YKText("Select", key: "action_select"),
                                icon: UIImage(systemName: "checklist")) { [weak self] in
            self?.enterSelection(selecting: nil)
        }
        let overflowAnchor = view
        let share = YKMenuItem(YKText("Share"),
                               icon: UIImage(systemName: "square.and.arrow.up")) { [weak self] in
            guard let self else { return }
            self.shareLink(self.resolvedMangaURL(), from: overflowAnchor)
        }
        let editCategories = YKMenuItem(YKText("Edit Category"),
                                        icon: UIImage(systemName: "folder")) { [weak self] in
            self?.editCategories()
        }
        let notesItem = YKMenuItem(YKText("Notes", key: "action_notes"),
                                   icon: UIImage(systemName: "note.text")) { [weak self] in
            self?.showNotes()
        }
        // Komikku sort tags: one list per entry, shared names across the library.
        let tagsItem = YKMenuItem(YKText("Edit tags"), icon: UIImage(systemName: "tag")) { [weak self] in
            guard let self else { return }
            YKSheetController.present(
                YKTagsSheet(context: self.context, manga: self.manga), from: self)
        }
        let refresh = YKMenuItem(YKText("Refresh"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
            self?.fetchRemote()
        }
        let resetProgress = YKMenuItem(YKText("Reset reading progress"),
                                       icon: UIImage(systemName: "arrow.counterclockwise")) { [weak self] in
            self?.confirmResetReadingProgress()
        }
        let webView = YKMenuItem(YKText("Open in Web View", key: "action_open_in_web_view"),
                                 icon: UIImage(systemName: "globe")) { [weak self] in
            self?.openWebPage()
        }
        let editManga = YKMenuItem(YKText("Edit manga"),
                                   icon: UIImage(systemName: "square.and.pencil")) { [weak self] in
            self?.showMetadataEditor()
        }
        let migrate = YKMenuItem(YKText("Migrate"),
                                 icon: UIImage(systemName: "arrow.left.arrow.right")) { [weak self] in
            guard let self else { return }
            let migration = YKMigrationViewController(context: self.context, mangas: [self.manga])
            self.navigationController?.pushViewController(migration, animated: true)
        }
        let copyLink = YKMenuItem(YKText("Copy link"), icon: UIImage(systemName: "link")) { [weak self] in
            guard let self else { return }
            guard let url = self.resolvedMangaURL() else {
                UIAccessibility.post(notification: .announcement,
                                     argument: YKText("This source has no public link for that page"))
                return
            }
            UIPasteboard.general.string = url.absoluteString
        }

        var items: [YKMenuItem] = [select]
        // Komikku page previews: the first pages of the top chapter, on demand.
        if let first = processed.first, !isLocal {
            items.append(YKMenuItem(
                YKText("Page previews"),
                icon: UIImage(systemName: "rectangle.on.rectangle")) { [weak self] in
                guard let self else { return }
                YKSheetController.present(
                    YKPagePreviewsSheet(context: self.context, manga: self.manga, chapter: first.chapter),
                    from: self)
            })
        }
        // A local title has no public page: Share, Web View and Copy link stay out.
        if !isLocal {
            items.append(share)
            items.append(copyLink)
        }
        items.append(editCategories)
        items.append(notesItem)
        items.append(tagsItem)
        items.append(refresh)
        items.append(resetProgress)
        if !isLocal {
            items.append(webView)
        }
        items.append(editManga)
        // Mihon migrates favorites only. Local titles have no target source.
        if libraryEntry != nil, !isLocal { items.append(migrate) }
        if libraryEntry == nil {
            items.insert(YKMenuItem(YKText("Add to library", key: "add_to_library"),
                                    icon: UIImage(systemName: "heart")) { [weak self] in
                self?.addToLibrary()
            }, at: 0)
        }
        YKMenu.present(items, from: view)
    }

    private func showDownloadMenu(from view: UIView) {
        guard !isLocal else { return }
        var items = YKBulkDownload.allCases.map { action in
            YKMenuItem(bulkTitle(action), icon: UIImage(systemName: "arrow.down.circle")) { [weak self] in
                self?.bulkDownload(action)
            }
        }
        // Mihon has no start-chapter picker; the run is the only way to queue a long tail.
        items.append(YKMenuItem(
            YKText("Download from chapter…", key: "action_download_from"),
            icon: UIImage(systemName: "text.line.first.and.arrowtriangle.forward")) { [weak self] in
            self?.presentDownloadFromChapter()
        })
        if jobs.values.contains(where: { $0.state == "queued" || $0.state == "downloading" }) {
            items.append(YKMenuItem(YKText("Pause downloads"), icon: UIImage(systemName: "pause")) { [weak self] in
                guard let self else { return }
                Task { try? await self.context.downloads.pause() }
            })
        }
        if jobs.values.contains(where: { $0.state == "paused" }) {
            items.append(YKMenuItem(YKText("Resume downloads"), icon: UIImage(systemName: "play")) { [weak self] in
                guard let self else { return }
                Task { try? await self.context.downloads.resume() }
            })
        }
        YKMenu.present(items, from: view)
    }

    /// Picks the first chapter of a download run, then queues it and every later chapter.
    private func presentDownloadFromChapter() {
        // By chapter number, so "after chapter N" means the numbers above N.
        let ordered = allItems.sorted { $0.number < $1.number }
        guard !ordered.isEmpty else { return }
        let sheet = YKChapterStartSheet(items: ordered)
        sheet.onPick = { [weak self] id in
            guard let self, let position = ordered.firstIndex(where: { $0.id == id }) else { return }
            let targets = ordered[position...].filter { $0.download == .notDownloaded }
            self.enqueue(Array(targets))
        }
        YKSheetController.present(sheet, from: self)
    }

    private func bulkTitle(_ action: YKBulkDownload) -> String {
        switch action {
        case .next1: return YKPlural("download_amount", count: 1)
        case .next5: return YKPlural("download_amount", count: 5)
        case .next10: return YKPlural("download_amount", count: 10)
        case .next25: return YKPlural("download_amount", count: 25)
        case .unread: return YKText("Unread chapters", key: "download_unread")
        case .bookmarked: return YKText("Bookmarked chapters", key: "download_bookmarked")
        case .all: return YKText("All chapters", key: "download_all")
        }
    }

    private func showChapterSettings(from view: UIView) {
        let scanlators = Set(allItems.compactMap(\.scanlator)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let sheet = YKChapterSettingsSheet(
            flags: flags,
            defaults: defaults,
            availableScanlators: scanlators,
            onApply: { [weak self] flags in
                self?.applyFlags(flags)
            },
            onSetDefault: { [weak self] flags, applyToLibrary in
                self?.setDefaults(flags, applyToLibrary: applyToLibrary)
            })
        YKSheetController.present(sheet, from: self)
    }

    private func applyFlags(_ newFlags: YKChapterFlags) {
        writeOptions(newFlags.options(), failure: YKText("Cannot save the chapter settings."))
        flags = newFlags
        rebuild()
    }

    private func setDefaults(_ newFlags: YKChapterFlags, applyToLibrary: Bool) {
        var updated = defaults
        updated.unread = newFlags.unread
        updated.downloaded = newFlags.downloaded
        updated.bookmarked = newFlags.bookmarked
        updated.sort = newFlags.sort
        updated.ascending = newFlags.ascending
        updated.display = newFlags.display
        defaults = updated
        context.preferences.set(newFlags.unread.rawValue, for: "default_chapter_filter_by_read")
        context.preferences.set(newFlags.downloaded.rawValue, for: "default_chapter_filter_by_downloaded")
        context.preferences.set(newFlags.bookmarked.rawValue, for: "default_chapter_filter_by_bookmarked")
        context.preferences.set(newFlags.sort.rawValue, for: "default_chapter_sort_by_source_or_number")
        context.preferences.set(newFlags.ascending, for: "default_chapter_sort_by_ascending_or_descending")
        context.preferences.set(newFlags.display.rawValue, for: "default_chapter_display_by_name_or_number")
        NotificationCenter.default.post(name: .ykPreferencesChanged, object: nil)
        writeOptions(newFlags.options(), failure: YKText("Cannot save the chapter settings."))
        guard applyToLibrary else { return }
        Task {
            guard let entries = try? await context.library.entries() else { return }
            let libraryOptions = newFlags.options()
            do {
                try await context.reading.update { state in
                    for entry in entries {
                        var current = state.mangaOptions[entry.id] ?? [:]
                        for (key, value) in libraryOptions { current[key] = value }
                        state.mangaOptions[entry.id] = current
                    }
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                UIAccessibility.post(notification: .announcement,
                                     argument: YKText("Chapter settings saved for the library"))
            } catch {
                presentError(YKText("Cannot apply the settings to the library."), error)
            }
        }
    }

    private func writeOptions(_ values: [String: YKValue], failure: String) {
        let id = mangaID
        Task {
            do {
                try await context.reading.update { state in
                    var current = state.mangaOptions[id] ?? [:]
                    for (key, value) in values {
                        if case .null = value {
                            current.removeValue(forKey: key)
                        } else {
                            current[key] = value
                        }
                    }
                    state.mangaOptions[id] = current
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                await reloadFromStore()
            } catch {
                presentError(failure, error)
            }
        }
    }

    // MARK: Chapter actions (P55, P60, P61, P62)

    private func selectedItems() -> [YKChapterItem] {
        selection.items(in: processed)
    }

    private func enterSelection(selecting item: YKChapterItem?) {
        selection.clear()
        if let item, let index = processed.firstIndex(where: { $0.id == item.id }) {
            selection.toggle(item.id, at: index, ordered: processed.map(\.id), fromLongPress: false)
        }
        tableView.reloadData()
        updateFooter()
    }

    private func toggleSelection(item: YKChapterItem, at indexPath: IndexPath, fromLongPress: Bool) {
        guard let index = processed.firstIndex(where: { $0.id == item.id }) else { return }
        selection.toggle(item.id, at: index, ordered: processed.map(\.id), fromLongPress: fromLongPress)
        tableView.reloadRows(at: [indexPath], with: .none)
        updateFooter()
    }

    private func openReader(_ item: YKChapterItem) {
        YKScreenTiming.mark("reader-tap")
        let reader = YKReaderViewController(context: context, manga: manga, chapter: item.chapter)
        navigationController?.pushViewController(reader, animated: true)
    }

    private func startOrResume() {
        guard let next = YKChapterBulk.nextUnread(processed, ascending: flags.ascending) else {
            UIAccessibility.post(notification: .announcement, argument: YKText("Next chapter not found", key: "no_next_chapter"))
            return
        }
        openReader(next)
    }

    private func setRead(_ items: [YKChapterItem], isRead: Bool) {
        guard !items.isEmpty else { return }
        let chapters = items.map(\.chapter)
        selection.clear()
        tableView.reloadData()
        updateFooter()
        Task {
            do {
                try await context.reading.markRead(chapters: chapters, isRead: isRead)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                await reloadFromStore()
            } catch {
                presentError(YKText("Cannot save the read state."), error)
                await reloadFromStore()
            }
        }
    }

    private func toggleBookmark(_ item: YKChapterItem) {
        setBookmarked([item], bookmarked: !item.isBookmarked)
    }

    private func toggleBookmarkSelected() {
        let items = selectedItems()
        guard !items.isEmpty else { return }
        setBookmarked(items, bookmarked: !items.allSatisfy(\.isBookmarked))
    }

    private func setBookmarked(_ items: [YKChapterItem], bookmarked: Bool) {
        guard !items.isEmpty else { return }
        let chapters = items.map(\.chapter)
        selection.clear()
        tableView.reloadData()
        updateFooter()
        Task {
            do {
                try await context.reading.setBookmarked(chapters: chapters, isBookmarked: bookmarked)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                await reloadFromStore()
            } catch {
                presentError(YKText("Cannot save the bookmark."), error)
                await reloadFromStore()
            }
        }
    }

    private func markPreviousRead() {
        let items = selectedItems()
        guard items.count == 1, let pointer = items.first else { return }
        let targets = YKChapterBulk.previousReadTargets(
            pointerID: pointer.id, processed: processed, ascending: flags.ascending)
        guard !targets.isEmpty else {
            UIAccessibility.post(notification: .announcement, argument: YKText("No earlier chapter"))
            return
        }
        setRead(targets, isRead: true)
    }

    private func downloadSelected() {
        let items = selectedItems().filter { $0.download.canStart || $0.download == .notDownloaded }
        enqueue(items)
    }

    private func bulkDownload(_ action: YKBulkDownload) {
        let skipFiltered = context.preferences.bool("skip_filtered", default: true)
        let candidates = YKChapterBulk.downloadCandidates(
            action, all: allItems, filtered: processed, flags: flags, skipFiltered: skipFiltered)
        enqueue(candidates)
    }

    private func enqueue(_ items: [YKChapterItem]) {
        guard !items.isEmpty else {
            UIAccessibility.post(notification: .announcement, argument: YKText("Nothing to download"))
            return
        }
        let chapters = items.map(\.chapter)
        let names = categories.filter { categoryIDs.contains($0.id) }.map(\.name)
        selection.clear()
        tableView.reloadData()
        updateFooter()
        Task {
            do {
                try await context.downloads.enqueue(manga: manga, chapters: chapters, categories: names)
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                refreshJobs()
                UIAccessibility.post(notification: .announcement,
                                     argument: chapters.count == 1 ? "1 chapter queued" : "\(chapters.count) chapters queued")
            } catch {
                presentError(YKText("Cannot queue the download."), error)
            }
        }
    }

    private func deleteSelected() {
        let downloaded = selectedItems().filter(\.isDownloaded)
        guard !downloaded.isEmpty else { return }
        confirmDelete(downloaded)
    }

    private func confirmDelete(_ items: [YKChapterItem]) {
        guard !isLocal else { return }
        let policy = YKDownloadDeletionPolicy(
            removeBookmarked: context.preferences.bool("pref_remove_bookmarked", default: false),
            excludedCategoryIDs: Set(context.preferences.strings("remove_exclude_categories", default: [])))
        let deletable = policy.deletable(items, mangaCategoryIDs: categoryIDs)
        guard !deletable.isEmpty else {
            YKAlert.present(
                title: YKText("Nothing deleted"),
                message: YKText("Bookmarked chapters and excluded categories keep their downloads."),
                actions: [YKAlertAction(YKText("OK", key: "action_ok"))],
                from: view)
            return
        }
        YKAlert.present(
            title: YKText("Delete downloaded chapters?", key: "delete_downloads_for_manga"),
            message: YKPlural("manga_num_chapters", count: deletable.count) + " "
                + YKText("removed from this device."),
            actions: [
                YKAlertAction(YKText("Delete", key: "action_delete"), style: .destructive) { [weak self] in
                    self?.removeDownloads(deletable)
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    private func removeDownloads(_ items: [YKChapterItem]) {
        selection.clear()
        tableView.reloadData()
        updateFooter()
        let ids = items.map(\.id)
        Task {
            do {
                try await context.downloads.remove(chapterIDs: ids)
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                refreshJobs()
            } catch {
                presentError(YKText("Cannot delete the downloads."), error)
            }
        }
    }

    private func downloadMenu(_ item: YKChapterItem, from view: UIView) {
        guard !isLocal, selection.isEmpty else { return }
        var items: [YKMenuItem] = []
        switch item.download {
        case .notDownloaded:
            items.append(YKMenuItem(YKText("Download", key: "action_download"), icon: UIImage(systemName: "arrow.down.circle")) { [weak self] in
                self?.enqueue([item])
            })
        case .queued, .downloading, .paused:
            items.append(YKMenuItem(YKText("Cancel download"), icon: UIImage(systemName: "xmark.circle")) { [weak self] in
                self?.removeDownloads([item])
            })
        case .failed:
            items.append(YKMenuItem(YKText("Retry"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                self?.enqueue([item])
            })
        case .downloaded:
            items.append(YKMenuItem(YKText("Delete download"), icon: UIImage(systemName: "trash"),
                                    isDestructive: true) { [weak self] in
                self?.confirmDelete([item])
            })
        }
        guard !items.isEmpty else { return }
        YKMenu.present(items, from: view)
    }

    private func performSwipe(_ action: YKChapterSwipeAction, on item: YKChapterItem) {
        switch action {
        case .toggleRead:
            setRead([item], isRead: !item.isRead)
        case .toggleBookmark:
            toggleBookmark(item)
        case .download:
            switch item.download {
            case .downloaded:
                confirmDelete([item])
            case .queued, .downloading, .paused:
                removeDownloads([item])
            case .notDownloaded, .failed:
                enqueue([item])
            }
        case .disabled:
            break
        }
    }

    // MARK: Links and tracking

    private func resolvedMangaURL() -> URL? {
        resolve(mangaURL)
    }

    private func resolve(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), url.scheme != nil { return url }
        guard let baseURL else { return nil }
        return URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
    }

    private func openExternally(_ url: URL) {
        UIApplication.shared.open(url)
    }

    private func shareLink(_ url: URL?, from view: UIView) {
        guard let url else {
            UIAccessibility.post(notification: .announcement,
                                 argument: YKText("This source has no public link for that page"))
            return
        }
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = view
        controller.popoverPresentationController?.sourceRect = view.bounds
        present(controller, animated: true)
    }

    private func openWebPage() {
        guard !isLocal, let url = resolvedMangaURL() else { return }
        let sheet = YKWebSheet(title: display.title, url: url)
        YKSheetController.present(sheet, from: self)
    }

    /// With no tracker account the tap goes to Settings → Tracking, exactly like Mihon.
    /// With an account it opens the per-title tracking sheet.
    private func showTracking() {
        Task {
            let accounts = await context.tracking.loggedInTrackerSummaries()
            guard !accounts.isEmpty else {
                navigationController?.pushViewController(
                    YKTrackingSettingsViewController(context: context), animated: true)
                return
            }
            YKSheetController.present(
                YKTrackingViewController(context: context, manga: manga), from: self)
        }
    }

    // MARK: Reading progress

    private func confirmResetReadingProgress() {
        guard allItems.contains(where: { $0.isRead || $0.progress.page > 0 }) else {
            UIAccessibility.post(notification: .announcement,
                                 argument: YKText("No reading progress"))
            return
        }
        YKAlert.present(
            title: YKText("Reset reading progress"),
            message: YKText("Every chapter of this title becomes unread and starts again at page 1."),
            actions: [
                YKAlertAction(YKText("Reset", key: "action_reset"), style: .destructive) { [weak self] in
                    self?.resetReadingProgress()
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }

    /// Clears the page pointer and the read flag. Bookmarks and the recorded reading time stay.
    private func resetReadingProgress() {
        let chapters = allItems.map(\.chapter)
        guard !chapters.isEmpty else { return }
        selection.clear()
        tableView.reloadData()
        updateFooter()
        Task {
            do {
                try await context.reading.update { state in
                    for chapter in chapters {
                        guard var progress = state.progress[chapter.id] else { continue }
                        progress.page = 0
                        progress.isRead = false
                        state.progress[chapter.id] = progress
                    }
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                await reloadFromStore()
                UIAccessibility.post(notification: .announcement,
                                     argument: YKText("Reading progress reset"))
            } catch {
                presentError(YKText("Cannot reset the reading progress."), error)
            }
        }
    }

    private func presentError(_ title: String, _ error: Error) {
        YKAlert.present(title: title, message: error.localizedDescription,
                        actions: [YKAlertAction("OK")], from: view)
    }
}

// MARK: - Table

extension YKMangaDetailViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch rows[indexPath.row] {
        case .chapter(let item):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKChapterCell.reuseIdentifier, for: indexPath) as? YKChapterCell
            guard let cell else { return UITableViewCell() }
            cell.configure(item: item, display: flags.display, job: jobs[item.id],
                           isChosen: selection.ids.contains(item.id), isLocal: isLocal)
            cell.onDownload = { [weak self, weak cell] in
                guard let self, let cell else { return }
                self.downloadMenu(item, from: cell.downloadAnchorView)
            }
            cell.accessibilityHint = selection.isEmpty ? YKText("Opens the reader") : YKText("Selects this chapter")
            return cell
        case .gap(let gap):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKChapterGapCell.reuseIdentifier, for: indexPath) as? YKChapterGapCell
            cell?.configure(count: gap.count)
            return cell ?? UITableViewCell()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard case .chapter(let item) = rows[indexPath.row] else { return }
        if selection.isEmpty {
            openReader(item)
        } else {
            toggleSelection(item: item, at: indexPath, fromLongPress: false)
        }
    }

    func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
    -> UISwipeActionsConfiguration? {
        // Mihon `chapterSwipeStartAction = swipeToEndAction`: the END preference drives the START side.
        guard selection.isEmpty, case .chapter(let item) = rows[indexPath.row] else { return nil }
        let action = YKChapterSwipeAction(
            preference: context.preferences.string("pref_chapter_swipe_end_action", default: "ToggleBookmark"))
        return swipeConfiguration(action, item: item)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
    -> UISwipeActionsConfiguration? {
        // Mihon `chapterSwipeEndAction = swipeToStartAction`: the START preference drives the END side.
        guard selection.isEmpty, case .chapter(let item) = rows[indexPath.row] else { return nil }
        let action = YKChapterSwipeAction(
            preference: context.preferences.string("pref_chapter_swipe_start_action", default: "ToggleRead"))
        return swipeConfiguration(action, item: item)
    }

    private func swipeConfiguration(_ action: YKChapterSwipeAction,
                                    item: YKChapterItem) -> UISwipeActionsConfiguration? {
        guard action != .disabled else { return nil }
        let symbol: String
        switch action {
        case .toggleRead: symbol = item.isRead ? "book.closed" : "book"
        case .toggleBookmark: symbol = item.isBookmarked ? "bookmark.slash" : "bookmark"
        case .download:
            switch item.download {
            case .downloaded: symbol = "trash"
            case .queued, .downloading, .paused: symbol = "xmark.circle"
            case .notDownloaded, .failed: symbol = "arrow.down.circle"
            }
        case .disabled: return nil
        }
        let contextual = UIContextualAction(style: .normal, title: nil) { [weak self] _, _, completion in
            self?.performSwipe(action, on: item)
            completion(true)
        }
        contextual.image = UIImage(systemName: symbol)
        contextual.backgroundColor = YKTokens.accentSoft
        return UISwipeActionsConfiguration(actions: [contextual])
    }
}

// MARK: - Long press selection (design frame 22)

extension YKMangaDetailViewController {
    @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let point = gesture.location(in: tableView)
        guard let indexPath = tableView.indexPathForRow(at: point),
              case .chapter(let item) = rows[indexPath.row] else { return }
        YKHaptics.impact()
        if selection.isEmpty {
            // Mihon: a long press starts selection with that row selected.
            enterSelection(selecting: item)
        } else {
            // Mihon `toggleRangeSelection`: the long press extends from the anchor.
            toggleSelection(item: item, at: indexPath, fromLongPress: true)
        }
    }
}

// MARK: - Download from chapter sheet

/// Picks the first chapter of a "Download from chapter" run. Every later chapter joins the queue.
/// A table, not one button per chapter: a 1,000-chapter title must not build 1,000 rows up front.
@MainActor
final class YKChapterStartSheet: YKSheetController, UITableViewDataSource, UITableViewDelegate {
    var onPick: ((String) -> Void)?
    private let items: [YKChapterItem]
    private let tableView = UITableView(frame: .zero, style: .plain)

    init(items: [YKChapterItem]) {
        self.items = items
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = UILabel()
        heading.text = YKText("Download from chapter", key: "action_download_from")
        heading.font = YKFont.body(17, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0
        stack.addArrangedSubview(heading)

        let note = UILabel()
        note.text = YKText("The picked chapter and every later chapter join the queue.")
        note.font = YKFont.caption()
        note.adjustsFontForContentSizeCategory = true
        note.textColor = YKTokens.textSecondary
        note.numberOfLines = 0
        stack.addArrangedSubview(note)

        tableView.backgroundColor = .clear
        tableView.separatorColor = YKTokens.separator
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 56
        tableView.disableOverscroll()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "YKChapterStartCell")
        // Cap the list height so the sheet stays on screen; the table scrolls the rest.
        let tableHeight = min(max(CGFloat(items.count) * 56, YKSpace.hitTarget), 520)
        tableView.heightAnchor.constraint(equalToConstant: tableHeight).isActive = true
        tableView.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(tableView)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: "YKChapterStartCell", for: indexPath)
        let item = items[indexPath.row]
        var configuration = cell.defaultContentConfiguration()
        configuration.text = item.chapter.name
        configuration.textProperties.font = YKFont.body(16)
        configuration.textProperties.color = YKTokens.textPrimary
        configuration.textProperties.numberOfLines = 2
        cell.contentConfiguration = configuration
        cell.backgroundColor = .clear
        cell.accessibilityLabel = item.chapter.name
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onPick?(items[indexPath.row].id)
        dismissSheet()
    }
}
