import UIKit

/// Komikku `FeedTab` and `FeedScreen`. One section per saved search pinned to the feed: the source
/// header, then that search's results in a horizontal carousel. The header opens the source with the
/// saved query, a cover opens its details, and a long press on the header opens the row menu.
@MainActor
final class YKFeedViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    fileprivate enum Load {
        case loading
        case failed(String)
        case ready([YKManga])
    }

    fileprivate struct Item {
        let entry: YKFeedEntry
        let source: YKSource
        let query: String
        var load: Load
    }

    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)
    private let stateHost = UIView()
    private let bulkBar = YKBulkSelectionBar()
    private var selection: Set<String> = []
    private var isSelecting = false
    private var bulkBusy = false
    private var bulkTask: Task<Void, Never>?
    private var tableTopPlain: NSLayoutConstraint?
    private var tableTopBar: NSLayoutConstraint?
    private var stateView: YKEmptyStateView?
    private var items: [Item] = []
    private var loadTask: Task<Void, Never>?
    private var sources: [YKSource] = []

    /// Runs when the feed gains or loses an entry, so the host can update its top-bar actions.
    var onContentChange: (() -> Void)?

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var hasEntries: Bool { !items.isEmpty }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configureTable()
        configureState()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        loadTask?.cancel()
    }

    /// The Browse shell calls this on a tab switch and on a foreground return. The house rule asks for
    /// a reload on appear; a refresh keeps the old rows and replaces each one as its search returns.
    func reload(sources: [YKSource]) {
        self.sources = sources
        rebuild()
        loadAll()
    }

    // MARK: Chrome

    private func configureTable() {
        table.backgroundColor = YKTokens.background
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 220
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 56
        table.sectionHeaderTopPadding = 0
        table.contentInset = UIEdgeInsets(top: 4, left: 0, bottom: YKSpace.xl, right: 0)
        table.register(YKGlobalCarouselCell.self, forCellReuseIdentifier: YKGlobalCarouselCell.reuseIdentifier)
        table.register(YKGlobalLoadingCell.self, forCellReuseIdentifier: YKGlobalLoadingCell.reuseIdentifier)
        table.register(YKGlobalErrorCell.self, forCellReuseIdentifier: YKGlobalErrorCell.reuseIdentifier)
        table.register(YKGlobalEmptyCell.self, forCellReuseIdentifier: YKGlobalEmptyCell.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        primaryScrollView = table

        bulkBar.isHidden = true
        bulkBar.translatesAutoresizingMaskIntoConstraints = false
        bulkBar.onSelectAll = { [weak self] in self?.selectAllResults() }
        bulkBar.onSelectInverse = { [weak self] in self?.invertSelection() }
        bulkBar.onAdd = { [weak self] in self?.presentAddCategories() }
        bulkBar.onClose = { [weak self] in self?.endBulkSelection() }
        view.addSubview(bulkBar)

        tableTopPlain = table.topAnchor.constraint(equalTo: view.topAnchor)
        tableTopBar = table.topAnchor.constraint(equalTo: bulkBar.bottomAnchor)
        NSLayoutConstraint.activate([
            bulkBar.topAnchor.constraint(equalTo: view.topAnchor),
            bulkBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bulkBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        tableTopPlain?.isActive = true

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        table.addGestureRecognizer(longPress)
    }

    private func configureState() {
        stateHost.translatesAutoresizingMaskIntoConstraints = false
        stateHost.isHidden = true
        view.addSubview(stateHost)
        NSLayoutConstraint.activate([
            stateHost.topAnchor.constraint(equalTo: view.topAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func showState() {
        stateView?.removeFromSuperview()
        let state = YKEmptyStateView(
            symbol: "dot.radiowaves.left.and.right",
            title: YKText("No feed searches", key: "feed_empty"),
            body: YKText("Pick one of a source's saved searches. Its newest results stay one swipe away.",
                         key: "feed_empty_body"),
            actionTitle: YKText("Add a search", key: "feed_add"),
            action: { [weak self] in self?.presentAddSheet() }
        )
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

    // MARK: Data

    private func rebuild() {
        // Komikku's Feed lists sources: each row is the source's latest catalogue, not a saved search.
        // A reload keeps each existing source's loaded results; only a new source starts loading,
        // so a tab switch or foreground return never blanks the sections it already showed.
        let previous = Dictionary(items.map { ($0.entry.sourceID, $0.load) }, uniquingKeysWith: { first, _ in first })
        let ids = YKFeedStore.sourceIDs(preferences: context.preferences)
        items = ids.compactMap { id in
            guard let source = sources.first(where: { $0.id == id }) else { return nil }
            return Item(entry: YKFeedEntry(sourceID: id, name: source.name), source: source,
                        query: "", load: previous[id] ?? .loading)
        }
        table.isHidden = items.isEmpty
        stateHost.isHidden = !items.isEmpty
        if items.isEmpty { showState() }
        table.reloadData()
        onContentChange?()
    }

    private func loadAll() {
        loadTask?.cancel()
        let pending = items.filter {
            if case .loading = $0.load { return true }
            return false
        }
        guard !pending.isEmpty else { return }
        loadTask = Task { [weak self] in
            guard let self else { return }
            await withTaskGroup(of: (String, Load).self) { group in
                var next = 0
                let limit = min(FeedPolicy.parallelism, pending.count)
                while next < limit {
                    let item = pending[next]
                    next += 1
                    Self.schedule(item, into: &group)
                }
                while let (id, load) = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        return
                    }
                    self.apply(load, id: id)
                    if next < pending.count {
                        let item = pending[next]
                        next += 1
                        Self.schedule(item, into: &group)
                    }
                }
            }
        }
    }

    private nonisolated static func schedule(_ item: Item, into group: inout TaskGroup<(String, Load)>) {
        let sourceID = item.entry.sourceID
        let id = item.entry.id
        let query = item.query
        group.addTask {
            do {
                let catalogue = query.isEmpty
                    ? try await YKEngineAPI.latest(sourceID: sourceID, page: 1)
                    : try await YKEngineAPI.search(sourceID: sourceID, query: query, page: 1)
                return (id, .ready(catalogue.mangas))
            } catch is CancellationError {
                return (id, .loading)
            } catch {
                return (id, .failed(error.localizedDescription))
            }
        }
    }

    private func apply(_ load: Load, id: String) {
        guard let index = items.firstIndex(where: { $0.entry.id == id }) else { return }
        if case .loading = load { return }
        items[index].load = load
        let indexPath = IndexPath(row: 0, section: index)
        guard table.numberOfSections > index else { return }
        UIView.performWithoutAnimation { table.reloadRows(at: [indexPath], with: .none) }
    }

    // MARK: Actions

    func presentAddSheet() {
        guard !sources.isEmpty else {
            showAlert(title: YKText("No sources", key: "feed_no_sources"),
                      message: YKText("Install an extension first, then add its source here.",
                                      key: "feed_no_sources_body"))
            return
        }
        let current = YKFeedStore.sourceIDs(preferences: context.preferences)
        let sheet = YKFeedAddSheet(sources: sources, selected: Set(current))
        sheet.onResult = { [weak self] picked in
            guard let self, let picked else { return }
            // The kept sources keep the order the page shows; a new source joins at the end.
            let kept = current.filter { picked.contains($0) }
            let added = picked.filter { !current.contains($0) }
            YKFeedStore.setSources(kept + added, preferences: self.context.preferences)
            self.reload(sources: self.sources)
        }
        YKSheetController.present(sheet, from: self)
    }

    func openOrder() {
        guard !items.isEmpty else {
            showAlert(title: YKText("The feed is empty", key: "feed_empty_title"),
                      message: YKText("Add a source first, then set its order.",
                                      key: "feed_empty_order_body"))
            return
        }
        navigationController?.pushViewController(
            YKFeedOrderViewController(context: context, sources: sources), animated: true)
    }

    private func showAlert(title: String, message: String) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
                        from: view)
    }

    private func openSource(_ item: Item) {
        navigationController?.pushViewController(
            YKSourceSearchViewController(context: context, source: item.source, initialQuery: item.query),
            animated: true
        )
    }

    private func openDetail(_ manga: YKManga) {
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                        seed: manga),
            animated: true
        )
    }

    /// The section under `point`: a row, or the header band above it. Komikku opens the feed menu on
    /// the whole block, so a press on the source name counts as the row.
    private func section(at point: CGPoint) -> Int? {
        if let row = table.indexPathForRow(at: point), items.indices.contains(row.section) {
            return row.section
        }
        for section in items.indices where table.rectForHeader(inSection: section).contains(point) {
            return section
        }
        return nil
    }

    @objc private func handleLongPress(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began else { return }
        let point = press.location(in: table)
        guard let index = section(at: point) else { return }
        let item = items[index]
        let headerView = table.headerView(forSection: index)
        let header = (headerView as? YKFeedHeaderView)?.openButtonAnchor ?? headerView ?? table
        let up = YKMenuItem(YKText("Move up", key: "action_move_up"),
                            icon: UIImage(systemName: "arrow.up"),
                            isEnabled: index > 0) { [weak self] in
            guard let self else { return }
            YKFeedStore.moveSource(item.source.id, to: index - 1, preferences: self.context.preferences)
            self.reload(sources: self.sources)
        }
        let down = YKMenuItem(YKText("Move down", key: "action_move_down"),
                              icon: UIImage(systemName: "arrow.down"),
                              isEnabled: index < items.count - 1) { [weak self] in
            guard let self else { return }
            YKFeedStore.moveSource(item.source.id, to: index + 1, preferences: self.context.preferences)
            self.reload(sources: self.sources)
        }
        let remove = YKMenuItem(YKText("Remove from feed", key: "feed_remove"),
                                icon: UIImage(systemName: "trash"), isDestructive: true) { [weak self] in
            guard let self else { return }
            YKFeedStore.removeSource(item.source.id, preferences: self.context.preferences)
            self.reload(sources: self.sources)
        }
        YKMenu.present([up, down, remove], from: header)
    }

    // MARK: Bulk selection (Komikku)

    /// Every loaded result, in section order, is the set that Select all and Add to library use.
    private var visibleMangas: [YKManga] {
        items.flatMap { item in
            if case .ready(let mangas) = item.load { return mangas }
            return []
        }
    }

    /// Reloads only the section rows whose selection rendering changed (one row per source).
    private func reloadSections(for manga: YKManga) {
        guard let index = items.firstIndex(where: { item in
            if case .ready(let mangas) = item.load { return mangas.contains { $0.id == manga.id } }
            return false
        }), table.numberOfSections > index else { return }
        UIView.performWithoutAnimation { table.reloadRows(at: [IndexPath(row: 0, section: index)], with: .none) }
    }

    private func reloadAllSections() {
        let paths = items.indices.filter { table.numberOfSections > $0 }
            .map { IndexPath(row: 0, section: $0) }
        guard !paths.isEmpty else { return }
        UIView.performWithoutAnimation { table.reloadRows(at: paths, with: .none) }
    }

    /// The top-bar checklist action: selection mode with nothing chosen yet, as the Android bar does.
    func beginBulkSelection() {
        guard !isSelecting else { return }
        isSelecting = true
        selection = []
        bulkBar.isHidden = false
        tableTopPlain?.isActive = false
        tableTopBar?.isActive = true
        updateBulkBar()
        reloadAllSections()
        UIAccessibility.post(notification: .announcement,
                             argument: YKText("Bulk selection mode", key: "action_bulk_select"))
    }

    private func beginBulkSelection(with manga: YKManga) {
        guard !isSelecting else { return }
        isSelecting = true
        selection = [manga.id]
        bulkBar.isHidden = false
        tableTopPlain?.isActive = false
        tableTopBar?.isActive = true
        updateBulkBar()
        reloadSections(for: manga)
        YKHaptics.selection()
        UIAccessibility.post(notification: .announcement,
                             argument: YKText("Bulk selection mode", key: "action_bulk_select"))
    }

    /// Komikku leaves selection mode when the last entry goes or the close button runs.
    private func endBulkSelection() {
        guard isSelecting else { return }
        isSelecting = false
        selection.removeAll()
        bulkBusy = false
        bulkBar.isHidden = true
        tableTopBar?.isActive = false
        tableTopPlain?.isActive = true
        reloadAllSections()
    }

    private func toggleBulk(_ manga: YKManga) {
        if selection.contains(manga.id) {
            selection.remove(manga.id)
        } else {
            selection.insert(manga.id)
        }
        YKHaptics.selection()
        if selection.isEmpty {
            endBulkSelection()
            return
        }
        updateBulkBar()
        reloadSections(for: manga)
    }

    private func selectAllResults() {
        selection = Set(visibleMangas.map(\.id))
        updateBulkBar()
        reloadAllSections()
    }

    private func invertSelection() {
        let all = Set(visibleMangas.map(\.id))
        selection = all.subtracting(selection)
        if selection.isEmpty {
            endBulkSelection()
            return
        }
        updateBulkBar()
        reloadAllSections()
    }

    private func updateBulkBar() {
        bulkBar.setCount(selection.count, busy: bulkBusy)
    }

    /// Komikku asks which categories the new entries join. The chooser is the library sheet, so the
    /// app keeps one category control.
    private func presentAddCategories() {
        guard !selection.isEmpty, !bulkBusy else { return }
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
        guard !selection.isEmpty, !bulkBusy else { return }
        let chosen = visibleMangas.filter { selection.contains($0.id) }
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

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { items.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard items.indices.contains(section) else { return nil }
        let item = items[section]
        let header = YKFeedHeaderView()
        // Komikku `createCatalogueSearchItem`: a saved search names the row and the source sits under
        // it. A row without a saved search shows the source name and its language instead.
        header.configure(
            title: item.source.name,
            subtitle: feedLanguageName(item.source.language),
            openLabel: YKText("Open \(item.source.name)")
        ) { [weak self] in
            self?.openSource(item)
        }
        return header
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard items.indices.contains(indexPath.section) else { return UITableViewCell() }
        let item = items[indexPath.section]
        switch item.load {
        case .loading:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalLoadingCell.reuseIdentifier, for: indexPath)
            (cell as? YKGlobalLoadingCell)?.start()
            return cell
        case .failed(let message):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalErrorCell.reuseIdentifier, for: indexPath) as? YKGlobalErrorCell
            cell?.configure(message: message, sourceName: item.source.name) { [weak self] in
                guard let self else { return }
                self.items[indexPath.section].load = .loading
                self.table.reloadRows(at: [indexPath], with: .none)
                self.loadAll()
            }
            return cell ?? UITableViewCell()
        case .ready(let mangas):
            guard !mangas.isEmpty else {
                let cell = tableView.dequeueReusableCell(
                    withIdentifier: YKGlobalEmptyCell.reuseIdentifier, for: indexPath)
                (cell as? YKGlobalEmptyCell)?.configure(
                    text: YKText("No results found", key: "no_results_found"))
                return cell
            }
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalCarouselCell.reuseIdentifier, for: indexPath) as? YKGlobalCarouselCell
            cell?.configure(
                mangas: mangas, imageLoader: context.images,
                onSelect: { [weak self] manga in
                    guard let self else { return }
                    if self.isSelecting {
                        self.toggleBulk(manga)
                    } else {
                        self.openDetail(manga)
                    }
                },
                selected: selection,
                onLongPress: { [weak self] manga in
                    guard let self else { return }
                    if self.isSelecting {
                        self.toggleBulk(manga)
                    } else {
                        self.beginBulkSelection(with: manga)
                    }
                }
            )
            return cell ?? UITableViewCell()
        }
    }
}

// MARK: - Feed policy

private enum FeedPolicy {
    /// Komikku runs one feed request at a time per worker on a pool of 5. The Java facade serializes
    /// its own calls, so this limit controls how many searches are in flight, not CPU work.
    static let parallelism = 5
}

/// The engine stores a source language as a code; the Feed shows its name, as Komikku does.
private func feedLanguageName(_ code: String) -> String {
    guard !code.isEmpty else { return "" }
    if code.count <= 3, let name = Locale.current.localizedString(forLanguageCode: code) {
        return name.capitalized
    }
    return code.capitalized
}

// MARK: - Header

/// Komikku's `GlobalSearchResultItem` header on the Feed page: the source name, its language under
/// it, and a chevron that opens the source with the saved query.
private final class YKFeedHeaderView: UITableViewHeaderFooterView {
    static let reuseIdentifier = "YKFeedHeaderView"

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private var onOpen: (() -> Void)?

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        backgroundView = UIView()
        backgroundView?.backgroundColor = YKTokens.background

        titleLabel.font = YKFont.body(17, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0

        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 1
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)

        openButton.setImage(UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        ), for: .normal)
        openButton.tintColor = YKTokens.faint
        openButton.addTarget(self, action: #selector(runOpen), for: .touchUpInside)
        openButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(openButton)

        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: openButton.leadingAnchor, constant: -8),
            openButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor,
                                                constant: -YKSpace.screen + 14),
            openButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            openButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            openButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The trailing button a long-press menu should anchor to, not the full-width header.
    var openButtonAnchor: UIView { openButton }

    func configure(title: String, subtitle: String, openLabel: String, onOpen: @escaping () -> Void) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        openButton.accessibilityLabel = openLabel
        self.onOpen = onOpen
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onOpen = nil
    }

    @objc private func runOpen() {
        onOpen?()
    }
}

// MARK: - Add sheet

/// Komikku's Feed dialog: every installed source as a circle row with a search field. The circles are
/// a multi-select, so one OK adds or drops more than one source.
final class YKFeedAddSheet: YKResultSheetController<[String]>, UITextFieldDelegate {
    private let sources: [YKSource]
    private let field = UITextField()
    private let list = UIStackView()
    private var selected: Set<String>
    private var visible: [YKSource] = []

    init(sources: [YKSource], selected: Set<String>) {
        self.sources = sources.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        self.visible = self.sources
        self.selected = selected
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full

        let heading = UILabel()
        heading.text = YKText("Feed", key: "label_feed")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(heading)

        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = 22
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = YKTokens.separator.cgColor
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.font = YKFont.body(15)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: YKText("Search sources…", key: "feed_search_sources"),
            attributes: [.foregroundColor: YKTokens.textTertiary])
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        field.delegate = self
        field.accessibilityIdentifier = "feed.sourceSearch"
        field.accessibilityLabel = YKText("Search sources…", key: "feed_search_sources")
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        stack.addArrangedSubview(field)

        list.axis = .vertical
        list.spacing = YKSpace.sm
        stack.addArrangedSubview(list)

        let add = YKSettingsButton(title: YKText("OK", key: "action_ok"), emphasis: .filled)
        add.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside)
        let cancel = YKSettingsButton(title: YKText("Cancel", key: "action_cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([add, cancel])
        buildRows()
    }

    private func buildRows() {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for source in visible {
            let row = YKChoiceRow(
                kind: .check,
                title: source.name,
                description: source.language.isEmpty ? nil : feedLanguageName(source.language)
            )
            row.isSelected = selected.contains(source.id)
            row.addAction(UIAction { [weak self, weak row] _ in
                guard let self else { return }
                if self.selected.contains(source.id) {
                    self.selected.remove(source.id)
                } else {
                    self.selected.insert(source.id)
                }
                row?.isSelected = self.selected.contains(source.id)
            }, for: .touchUpInside)
            list.addArrangedSubview(row)
        }
    }

    private func filter(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        visible = query.isEmpty
            ? sources
            : sources.filter { $0.name.localizedCaseInsensitiveContains(query) }
        buildRows()
        contentDidChange()
    }

    private func submit() {
        finish(sources.map(\.id).filter { selected.contains($0) })
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        let current = (textField.text ?? "") as NSString
        filter(current.replacingCharacters(in: range, with: string))
        return true
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            textField.layer.borderColor = YKTokens.accent.withAlphaComponent(0.5).cgColor
        })
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            textField.layer.borderColor = YKTokens.separator.cgColor
        })
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

/// Komikku `FeedOrderScreen`: the feed order, one drag handle per row and a delete button. The order
/// is the same list the Feed page shows.
final class YKFeedOrderViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let sources: [YKSource]
    private let table = UITableView(frame: .zero, style: .plain)
    private var items: [YKFeedEntry] = []

    init(context: YKAppContext, sources: [YKSource]) {
        self.context = context
        self.sources = sources
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Feed order", key: "feed_order")))
        table.backgroundColor = YKTokens.background
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 56
        table.register(YKFeedOrderCell.self, forCellReuseIdentifier: YKFeedOrderCell.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        primaryScrollView = table
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        refreshItems()
        table.setEditing(true, animated: false)
    }

    /// One row per feed source, in the page's order.
    private func refreshItems() {
        items = YKFeedStore.sourceIDs(preferences: context.preferences).map { id in
            YKFeedEntry(sourceID: id, name: sources.first { $0.id == id }?.name ?? "")
        }
        table.reloadData()
    }

    private func sourceName(for entry: YKFeedEntry) -> String {
        sources.first { $0.id == entry.sourceID }?.name ?? YKText("Missing source", key: "missing_source")
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKFeedOrderCell.reuseIdentifier, for: indexPath) as? YKFeedOrderCell
        guard items.indices.contains(indexPath.row) else { return cell ?? UITableViewCell() }
        let entry = items[indexPath.row]
        cell?.configure(
            sourceName: sourceName(for: entry), searchName: entry.name,
            deleteLabel: YKText("Remove \(entry.name.isEmpty ? sourceName(for: entry) : entry.name)")
        ) { [weak self] in
            guard let self else { return }
            YKFeedStore.removeSource(entry.sourceID, preferences: self.context.preferences)
            self.refreshItems()
        }
        return cell ?? UITableViewCell()
    }

    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        .none
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath,
                   to destinationIndexPath: IndexPath) {
        guard items.indices.contains(sourceIndexPath.row) else { return }
        let entry = items.remove(at: sourceIndexPath.row)
        items.insert(entry, at: destinationIndexPath.row)
        YKFeedStore.moveSource(entry.sourceID, to: destinationIndexPath.row,
                               preferences: context.preferences)
        refreshItems()
    }

    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool {
        false
    }
}

/// One order row: the source name, the saved search name and a delete button. The table's editing
/// mode adds the reorder grabber on the trailing edge.
private final class YKFeedOrderCell: UITableViewCell {
    static let reuseIdentifier = "YKFeedOrderCell"

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let deleteButton = UIButton(type: .system)
    private var onDelete: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0

        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 1
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)

        deleteButton.setImage(UIImage(systemName: "trash"), for: .normal)
        deleteButton.tintColor = YKTokens.destructive
        deleteButton.addTarget(self, action: #selector(runDelete), for: .touchUpInside)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 8),
            texts.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            texts.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -8),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: deleteButton.leadingAnchor, constant: -8),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor,
                                                   constant: -YKSpace.screen + 14),
            deleteButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            deleteButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(sourceName: String, searchName: String, deleteLabel: String,
                   onDelete: @escaping () -> Void) {
        titleLabel.text = sourceName
        subtitleLabel.text = searchName
        // The search name repeats the source name on the feed-order list; show it only when distinct.
        subtitleLabel.isHidden = searchName.isEmpty || searchName == sourceName
        deleteButton.accessibilityLabel = deleteLabel
        self.onDelete = onDelete
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onDelete = nil
    }

    @objc private func runDelete() {
        onDelete?()
    }
}
