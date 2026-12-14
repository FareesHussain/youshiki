import UIKit

/// History root. It reads the shared reading store, groups by the real read date and
/// resumes the exact stored chapter. Removal never changes reader progress.
final class YKHistoryViewController: YKViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {
    private struct Section {
        var title: String
        var entries: [YKHistoryEntry]
    }

    private let context: YKAppContext
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let searchField = UITextField()
    private let removeSelectedButton = UIButton(type: .system)
    private var searchHeader: UIView?
    private var emptyState: YKEmptyStateView?
    private var emptyTopConstraint: NSLayoutConstraint?
    private var sections: [Section] = []
    private var latestEntries: [YKHistoryEntry] = []
    private var libraryEntries: [LibraryEntry] = []
    private var libraryIDs: Set<String> = []
    /// Komikku `HistoryFilterDialog`: unfinished manga, unfinished chapter, non-library entries.
    private var filterUnfinishedManga: YKLibraryTriState = .disabled
    private var filterUnfinishedChapter: YKLibraryTriState = .disabled
    private var filterNonLibrary: YKLibraryTriState = .disabled
    /// Seconds spent per chapter, from the shared reading store. Zero never shows.
    private var readSeconds: [String: Double] = [:]
    private var selectedIDs: Set<String> = []
    private var selectionAnchor: String?
    private var rangeSelectionPending = false
    private var selectionMode = false
    /// Set before a notification that this screen posts itself, so an in-place row update stays in place.
    private var skipNextReload = false
    private var searchText = ""
    private var isSearchVisible = false
    private var loadToken = 0

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .root, title: YKText("History", key: "history")))
        configureTopBar()

        tableView.backgroundColor = YKTokens.background
        tableView.separatorColor = YKTokens.separator
        tableView.disableOverscroll()
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.sectionHeaderHeight = UITableView.automaticDimension
        tableView.estimatedSectionHeaderHeight = 40
        tableView.sectionFooterHeight = 0
        tableView.estimatedRowHeight = 96
        tableView.register(YKHistoryCell.self, forCellReuseIdentifier: YKHistoryCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        primaryScrollView = tableView

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        var floating = UIButton.Configuration.filled()
        floating.title = YKText("Remove", key: "action_remove")
        floating.cornerStyle = .capsule
        floating.baseBackgroundColor = YKTokens.accent
        floating.baseForegroundColor = YKTokens.onAccent
        floating.contentInsets = NSDirectionalEdgeInsets(
            top: YKSpace.md, leading: YKSpace.xl, bottom: YKSpace.md, trailing: YKSpace.xl)
        floating.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = YKFont.body(16, .semibold)
            return attributes
        }
        removeSelectedButton.configuration = floating
        removeSelectedButton.isHidden = true
        removeSelectedButton.accessibilityLabel = YKText("Remove selected history entries")
        removeSelectedButton.addTarget(self, action: #selector(removeSelectedTapped), for: .touchUpInside)
        removeSelectedButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(removeSelectedButton)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            removeSelectedButton.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
            removeSelectedButton.bottomAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.md),
            removeSelectedButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPress(_:)))
        longPress.minimumPressDuration = 0.35
        tableView.addGestureRecognizer(longPress)

        // A live text size change resizes the rows; recompute the self-sized heights.
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (controller: YKHistoryViewController, _) in controller.tableView.reloadData()
        }

        rootRetapAction = { [weak self] in
            guard let self, let entry = self.latestEntries.max(by: { $0.lastReadAt < $1.lastReadAt }) else {
                return false
            }
            self.openReader(entry)
            return true
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykReadingChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: UIApplication.willEnterForegroundNotification, object: nil)
        configureTopBar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isSelecting { exitSelection() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        resizeHeader()
        // The floating Remove button grows with Dynamic Type; the inset follows its height.
        if isSelecting, removeSelectedButton.bounds.height > 0 {
            let inset = removeSelectedButton.bounds.height + YKSpace.md + YKSpace.sm
            if tableView.contentInset.bottom != inset {
                tableView.contentInset.bottom = inset
                tableView.verticalScrollIndicatorInsets.bottom = inset
            }
        }
    }

    @objc private func changed() {
        guard viewIfLoaded?.window != nil else { return }
        // A removal this screen made already updated the rows in place.
        if skipNextReload {
            skipNextReload = false
            return
        }
        reload()
    }

    // MARK: Data

    private func reload() {
        loadToken += 1
        let token = loadToken
        spinner.startAnimating()
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let state = try await self.context.reading.snapshot()
                let entries = try await self.context.library.entries()
                guard token == self.loadToken else { return }
                self.apply(state: state, entries: entries)
            } catch {
                guard token == self.loadToken else { return }
                self.spinner.stopAnimating()
                self.showEmpty(
                    symbol: "exclamationmark.triangle",
                    title: YKText("Cannot read history"),
                    body: error.localizedDescription,
                    actionTitle: YKText("Try again", key: "action_retry")) { [weak self] in self?.reload() }
            }
        }
    }

    private func apply(state: YKReadingState, entries: [LibraryEntry]) {
        spinner.stopAnimating()
        loadFilters()
        libraryEntries = entries
        libraryIDs = Set(entries.map(\.id))
        readSeconds = state.progress.mapValues(\.secondsRead)
        var latest: [String: YKHistoryEntry] = [:]
        for sourceEntry in state.history {
            var entry = sourceEntry
            if let manga = state.mangas[entry.manga.id] { entry.manga = manga }
            if let currentChapter = (state.chapters[entry.manga.id] ?? []).first(where: { $0.id == entry.chapter.id }) {
                entry.chapter = currentChapter
            }
            if let current = latest[entry.manga.id], current.lastReadAt >= entry.lastReadAt { continue }
            latest[entry.manga.id] = entry
        }
        latestEntries = latest.values.sorted { $0.lastReadAt > $1.lastReadAt }
        selectedIDs.formIntersection(latestEntries.map(\.chapter.id))
        render()
    }

    private func render() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var filtered = query.isEmpty
            ? latestEntries
            : latestEntries.filter { $0.manga.title.localizedCaseInsensitiveContains(query) }
        let state = YKHistoryFilter.State(unfinishedManga: filterUnfinishedManga,
                                          unfinishedChapter: filterUnfinishedChapter,
                                          nonLibrary: filterNonLibrary)
        filtered = filtered.filter {
            YKHistoryFilter.matches($0, isInLibrary: libraryIDs.contains($0.manga.id), state: state)
        }

        let calendar = Calendar.current
        var built: [Section] = []
        for entry in filtered {
            let day = calendar.startOfDay(for: entry.lastReadAt)
            if !built.isEmpty, calendar.isDate(lastDay(of: built), inSameDayAs: day) {
                built[built.count - 1].entries.append(entry)
            } else {
                built.append(Section(title: YKHistoryFormat.sectionTitle(day, preferences: context.preferences),
                                     entries: [entry]))
            }
        }
        sections = built
        tableView.reloadData()
        updateEmptyState()
        configureTopBar()
    }

    private func loadFilters() {
        let preferences = context.preferences
        filterUnfinishedManga = YKLibraryTriState(rawValue: preferences.int(
            "pref_filter_history_unfinished_manga", default: 0)) ?? .disabled
        filterUnfinishedChapter = YKLibraryTriState(rawValue: preferences.int(
            "pref_filter_history_unfinished_chapter", default: 0)) ?? .disabled
        filterNonLibrary = YKLibraryTriState(rawValue: preferences.int(
            "pref_filter_history_non_library", default: 0)) ?? .disabled
    }

    private func presentFilter() {
        let sheet = YKHistoryFilterSheet(
            unfinishedManga: filterUnfinishedManga,
            unfinishedChapter: filterUnfinishedChapter,
            nonLibrary: filterNonLibrary)
        sheet.onChange = { [weak self] manga, chapter, nonLibrary in
            guard let self else { return }
            self.filterUnfinishedManga = manga
            self.filterUnfinishedChapter = chapter
            self.filterNonLibrary = nonLibrary
            let preferences = self.context.preferences
            preferences.set(manga.rawValue, for: "pref_filter_history_unfinished_manga")
            preferences.set(chapter.rawValue, for: "pref_filter_history_unfinished_chapter")
            preferences.set(nonLibrary.rawValue, for: "pref_filter_history_non_library")
            self.render()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func updateEmptyState() {
        guard sections.isEmpty else {
            emptyState?.removeFromSuperview()
            emptyState = nil
            emptyTopConstraint = nil
            return
        }
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            showEmpty(symbol: "clock", title: YKText("No recent manga", key: "information_no_recent_manga"),
                      body: YKText("Chapters you read appear here with their real read time."))
        } else {
            showEmpty(symbol: "magnifyingglass", title: YKText("No results", key: "no_results_found"),
                      body: YKText("No history title matches this search."))
        }
    }

    private func lastDay(of sections: [Section]) -> Date {
        // All entries in the last section share one day; the first is enough.
        guard let first = sections.last?.entries.first else { return .distantPast }
        return Calendar.current.startOfDay(for: first.lastReadAt)
    }

    private func showEmpty(
        symbol: String, title: String, body: String,
        actionTitle: String? = nil, action: (() -> Void)? = nil
    ) {
        emptyState?.removeFromSuperview()
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                     actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        // The search field is a table header. Keep the state below it while the search is open,
        // and let a tall state scroll above the keyboard without forcing its center below it.
        let topInset = isSearchVisible ? searchHeaderHeight + YKSpace.sm : 0
        let top = state.topAnchor.constraint(
            greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: topInset)
        emptyTopConstraint = top
        let center = state.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        center.priority = .fittingSizeLevel
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.lg),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.lg),
            center,
            top,
            state.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
        ])
        emptyState = state
    }

    // MARK: Search

    private func toggleSearch() {
        isSearchVisible.toggle()
        if isSearchVisible {
            showSearchHeader()
        } else {
            searchText = ""
            searchField.text = nil
            searchField.resignFirstResponder()
            hideSearchHeader()
            render()
        }
    }

    private func showSearchHeader() {
        guard searchHeader == nil else {
            searchField.becomeFirstResponder()
            return
        }
        searchField.backgroundColor = YKTokens.surface
        searchField.textColor = YKTokens.textPrimary
        searchField.tintColor = YKTokens.accent
        searchField.font = YKFont.body()
        searchField.adjustsFontForContentSizeCategory = true
        searchField.attributedPlaceholder = NSAttributedString(
            string: YKText("Search history"),
            attributes: [.foregroundColor: YKTokens.textTertiary])
        searchField.clearButtonMode = .whileEditing
        searchField.returnKeyType = .search
        searchField.autocorrectionType = .no
        searchField.autocapitalizationType = .none
        searchField.delegate = self
        searchField.addTarget(self, action: #selector(searchChanged), for: .editingChanged)
        searchField.accessibilityLabel = YKText("Search history")

        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = YKTokens.textTertiary
        icon.contentMode = .center
        icon.frame = CGRect(x: 0, y: 0, width: 36, height: 40)
        icon.isAccessibilityElement = false
        searchField.leftView = icon
        searchField.leftViewMode = .always

        let host = UIView()
        host.backgroundColor = YKTokens.background
        searchField.layer.cornerRadius = YKRadius.control
        searchField.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(searchField)
        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: YKSpace.screen),
            searchField.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -YKSpace.screen),
            searchField.topAnchor.constraint(equalTo: host.topAnchor, constant: 6),
            searchField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            searchField.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -6),
        ])
        host.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: searchHeaderHeight)
        searchHeader = host
        tableView.tableHeaderView = host
        tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: false)
        searchField.becomeFirstResponder()
    }

    private func hideSearchHeader() {
        searchHeader = nil
        tableView.tableHeaderView = nil
    }

    private var searchHeaderHeight: CGFloat {
        max(56, searchField.intrinsicContentSize.height + 12)
    }

    private func resizeHeader() {
        guard let searchHeader else { return }
        let height = searchHeaderHeight
        if let emptyTopConstraint,
           abs(emptyTopConstraint.constant - height - YKSpace.sm) > 0.5 {
            emptyTopConstraint.constant = height + YKSpace.sm
        }
        guard searchHeader.frame.width != view.bounds.width
                || abs(searchHeader.frame.height - height) > 0.5 else { return }
        searchHeader.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: height)
        tableView.tableHeaderView = searchHeader
    }

    @objc private func searchChanged() {
        searchText = searchField.text ?? ""
        render()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].entries.count
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let label = UILabel()
        label.text = sections[section].title
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textTertiary
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        let host = UIView()
        host.backgroundColor = YKTokens.background
        label.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: YKSpace.screen),
            label.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor, constant: -YKSpace.screen),
            label.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -YKSpace.sm),
            label.topAnchor.constraint(equalTo: host.topAnchor, constant: YKSpace.md),
        ])
        return host
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: YKHistoryCell.reuseIdentifier, for: indexPath)
        guard let historyCell = cell as? YKHistoryCell else { return cell }
        let entry = sections[indexPath.section].entries[indexPath.row]
        historyCell.configure(
            entry: entry, readSeconds: readSeconds[entry.chapter.id] ?? 0,
            isInLibrary: libraryIDs.contains(entry.manga.id), context: context,
            selecting: isSelecting, selected: selectedIDs.contains(entry.chapter.id))
        historyCell.onCover = { [weak self] in
            guard let self, !self.isSelecting else { return }
            self.openDetail(entry.manga)
        }
        historyCell.onFavorite = { [weak self] in
            guard let self, !self.isSelecting else { return }
            self.confirmAdd(entry)
        }
        historyCell.onDelete = { [weak self] in
            guard let self, !self.isSelecting else { return }
            self.confirmClearEntry(entry)
        }
        return historyCell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        let entry = sections[indexPath.section].entries[indexPath.row]
        if isSelecting {
            toggleSelection(entry)
        } else {
            openReader(entry)
        }
    }

    // MARK: Nav

    private var isSelecting: Bool { selectionMode || !selectedIDs.isEmpty }

    private func configureTopBar() {
        guard let topBar else { return }
        let selecting = isSelecting
        topBar.title = selecting
            ? "\(selectedIDs.count) \(YKText("Selected"))"
            : YKText("History", key: "history")
        // Mihon's History bar: a search button and a remove button, no incognito eye. Incognito
        // is the More screen toggle.
        if selecting {
            topBar.actions = [
                .init(id: "close", symbol: "xmark", label: YKText("Close", key: "action_close"),
                      handler: { [weak self] in self?.exitSelection() }),
                .init(id: "options", symbol: "ellipsis", label: YKText("Options"),
                      handler: { [weak self] in self?.showSelectionOptions() }),
            ]
        } else {
            topBar.actions = [
                .init(id: "search", symbol: "magnifyingglass",
                      label: YKText("Search history"),
                      handler: { [weak self] in self?.toggleSearch() }),
                .init(id: "filter", symbol: "line.3.horizontal.decrease",
                      label: YKText("Filter", key: "action_filter"),
                      handler: { [weak self] in self?.presentFilter() }),
                .init(id: "remove", symbol: "checklist",
                      label: YKText("Remove history"),
                      handler: { [weak self] in self?.showRemoveMenu() }),
            ]
        }
        removeSelectedButton.isHidden = !selecting
        removeSelectedButton.isEnabled = !selectedIDs.isEmpty
        shell?.setBarVisible(!selecting, animated: true)
        if !selecting {
            tableView.contentInset.bottom = 0
            tableView.verticalScrollIndicatorInsets.bottom = 0
        }
        // Selecting: viewDidLayoutSubviews derives the inset from the button's laid-out height.
    }

    private func showRemoveMenu() {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) ?? startOfToday
        let anchor: UIView = topBar?.actionButton(id: "remove") ?? topBar ?? view
        YKMenu.present(
            [
                YKMenuItem(
                    YKText("Select"), icon: UIImage(systemName: "checkmark.circle"),
                    action: { [weak self] in self?.beginSelection() }),
                YKMenuItem(
                    YKText("The last hour"), icon: UIImage(systemName: "clock"),
                    action: { [weak self] in
                        self?.confirmClear(since: Date().addingTimeInterval(-3_600), label: YKText("The last hour"))
                    }),
                YKMenuItem(
                    YKText("Today"), icon: UIImage(systemName: "calendar"),
                    action: { [weak self] in
                        self?.confirmClear(since: startOfToday, label: YKText("Today"))
                    }),
                YKMenuItem(
                    YKText("Today and yesterday"), icon: UIImage(systemName: "calendar.badge.minus"),
                    action: { [weak self] in
                        self?.confirmClear(since: startOfYesterday, label: YKText("Today and yesterday"))
                    }),
                YKMenuItem(
                    YKText("All time"), icon: UIImage(systemName: "trash"), isDestructive: true,
                    action: { [weak self] in self?.confirmClear(since: nil, label: YKText("All time")) }),
            ],
            from: anchor)
    }

    // MARK: Selection

    private func beginSelection() {
        guard !isSelecting else { return }
        selectionMode = true
        rangeSelectionPending = false
        configureTopBar()
        reloadVisibleSelection()
        YKHaptics.selection()
        UIAccessibility.post(notification: .announcement, argument: YKText("Selection mode"))
    }

    private func exitSelection() {
        selectionMode = false
        selectedIDs.removeAll()
        selectionAnchor = nil
        rangeSelectionPending = false
        configureTopBar()
        reloadVisibleSelection()
    }

    private func showSelectionOptions() {
        let anchor: UIView = topBar?.actionButton(id: "options") ?? topBar ?? view
        YKMenu.present(
            [
                YKMenuItem(YKText("Select all", key: "action_select_all"), action: { [weak self] in
                    self?.selectAllVisible()
                }),
                YKMenuItem(YKText("Invert"), action: { [weak self] in self?.invertVisible() }),
                YKMenuItem(YKText("Select between"), action: { [weak self] in self?.armRangeSelection() }),
            ],
            from: anchor)
    }

    @objc private func longPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        guard let indexPath = tableView.indexPathForRow(at: gesture.location(in: tableView)) else { return }
        let entry = sections[indexPath.section].entries[indexPath.row]
        if !isSelecting {
            selectionMode = true
            selectedIDs.insert(entry.chapter.id)
            selectionAnchor = entry.chapter.id
            rangeSelectionPending = false
            configureTopBar()
            reloadVisibleSelection()
            YKHaptics.selection()
        } else {
            toggleSelection(entry)
        }
    }

    private func toggleSelection(_ entry: YKHistoryEntry) {
        let id = entry.chapter.id
        if rangeSelectionPending {
            rangeSelectionPending = false
            selectRange(to: id)
            configureTopBar()
            reloadVisibleSelection()
            return
        }
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
            selectionAnchor = id
        }
        configureTopBar()
        // A single toggle redraws one row. It never reloads the list.
        reloadSelection(for: id)
    }

    private func reloadSelection(for id: String) {
        for (sectionIndex, section) in sections.enumerated() {
            guard let row = section.entries.firstIndex(where: { $0.chapter.id == id }) else { continue }
            tableView.reloadRows(at: [IndexPath(row: row, section: sectionIndex)], with: .none)
            return
        }
    }

    private func selectRange(to id: String) {
        let all = sections.flatMap(\.entries)
        guard let anchor = selectionAnchor,
              let start = all.firstIndex(where: { $0.chapter.id == anchor }),
              let end = all.firstIndex(where: { $0.chapter.id == id })
        else {
            selectedIDs.insert(id)
            selectionAnchor = id
            return
        }
        let range = start <= end ? start...end : end...start
        selectedIDs.formUnion(all[range].map(\.chapter.id))
        selectionAnchor = id
    }

    private func armRangeSelection() {
        rangeSelectionPending = true
        UIAccessibility.post(notification: .announcement, argument: YKText("Tap a row to select the range"))
    }

    private func selectAllVisible() {
        selectedIDs.formUnion(sections.flatMap { $0.entries.map(\.chapter.id) })
        selectionAnchor = nil
        configureTopBar()
        reloadVisibleSelection()
    }

    private func invertVisible() {
        let visible = Set(sections.flatMap { $0.entries.map(\.chapter.id) })
        selectedIDs = selectedIDs.symmetricDifference(visible)
        selectionAnchor = nil
        configureTopBar()
        reloadVisibleSelection()
    }

    private func reloadVisibleSelection() {
        let paths = (tableView.indexPathsForVisibleRows ?? []).filter {
            $0.section < sections.count && $0.row < sections[$0.section].entries.count
        }
        guard !paths.isEmpty else { return }
        tableView.reloadRows(at: paths, with: .none)
    }

    @objc private func removeSelectedTapped() {
        let ids = selectedIDs
        guard !ids.isEmpty else { return }
        YKAlert.present(
            title: YKText("Remove history?"),
            message: Self.lossSentence(count: ids.count),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Remove", key: "action_remove"), style: .destructive) { [weak self] in
                    self?.removeSelected(ids)
                },
            ],
            from: view)
    }

    private static func lossSentence(count: Int) -> String {
        let template = YKText("This removes %@ history rows. Reading progress, bookmarks and downloads stay.")
            .replacingOccurrences(of: "%@", with: "%d")
        return String(format: template, count)
    }

    // MARK: Navigation

    private func openReader(_ entry: YKHistoryEntry) {
        navigationController?.pushViewController(
            YKReaderViewController(context: context, manga: entry.manga, chapter: entry.chapter),
            animated: true)
    }

    private func openDetail(_ manga: YKManga) {
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                        seed: manga),
            animated: true)
    }

    // MARK: Add to library

    private func confirmAdd(_ entry: YKHistoryEntry) {
        let duplicates = libraryEntries.filter {
            $0.id != entry.manga.id && $0.title.localizedCaseInsensitiveCompare(entry.manga.title) == .orderedSame
        }
        guard let duplicate = duplicates.first else {
            addToLibrary(entry)
            return
        }
        YKAlert.present(
            title: YKText("Already in library?"),
            message: YKText("This title is already saved from another source."),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Add anyway")) { [weak self] in self?.addToLibrary(entry) },
                YKAlertAction(YKText("Open existing")) { [weak self] in
                    self?.openDetail(YKManga(entry: duplicate))
                },
            ],
            from: view)
    }

    private func addToLibrary(_ entry: YKHistoryEntry) {
        let manga = entry.manga
        let defaultCategory = context.preferences.string("default_category", default: "-1")
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let existing = try await self.context.library.entry(id: manga.id)
                let row = Self.libraryRow(for: manga, existing: existing)
                _ = try await self.context.library.upsert(row)
                if defaultCategory != "-1" {
                    try await self.context.reading.update { state in
                        guard state.categories.contains(where: { $0.id == defaultCategory }) else { return }
                        var ids = state.categoryIDs[manga.id] ?? []
                        if !ids.contains(defaultCategory) { ids.append(defaultCategory) }
                        state.categoryIDs[manga.id] = ids
                    }
                }
                self.libraryIDs.insert(manga.id)
                self.libraryEntries.append(row)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.tableView.reloadData()
                UIAccessibility.post(notification: .announcement,
                                     argument: YKText("Added to library"))
            } catch {
                YKAlert.present(
                    title: YKText("Cannot add this manga"), message: error.localizedDescription,
                    actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)], from: self.view)
            }
        }
    }

    private static func libraryRow(for manga: YKManga, existing: LibraryEntry?) -> LibraryEntry {
        guard let existing else { return manga.libraryEntry }
        return LibraryEntry(
            sourceID: manga.sourceID, mangaURL: manga.url, title: manga.title,
            author: manga.author, thumbnailURL: manga.thumbnailURL, status: existing.status,
            lastReadChapterURL: existing.lastReadChapterURL, lastReadAt: existing.lastReadAt,
            unreadCount: existing.unreadCount, addedAt: existing.addedAt)
    }

    // MARK: Removal

    /// The row trash opens "Clear This Entry?" and updates the row in place, never the whole screen.
    private func confirmClearEntry(_ entry: YKHistoryEntry) {
        let sheet = YKHistoryClearSheetController()
        sheet.onResult = { [weak self] allForManga in
            guard let self, let allForManga else { return }
            self.removeEntry(entry, allForManga: allForManga)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func removeEntry(_ entry: YKHistoryEntry, allForManga: Bool) {
        let chapterID = entry.chapter.id
        let mangaID = entry.manga.id
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    if allForManga {
                        state.history.removeAll { $0.manga.id == mangaID }
                    } else {
                        state.history.removeAll { $0.manga.id == mangaID && $0.chapter.id == chapterID }
                    }
                }
                self.skipNextReload = true
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.applyRemoval { candidate in
                    allForManga ? candidate.manga.id == mangaID : candidate.chapter.id == chapterID
                }
                UIAccessibility.post(
                    notification: .announcement,
                    argument: allForManga
                        ? YKText("All history for this manga removed")
                        : YKText("History entry removed"))
            } catch {
                self.showFailure(error)
            }
        }
    }

    private func confirmClear(since cutoff: Date?, label: String) {
        let count = latestEntries.filter { matches($0, cutoff: cutoff) }.count
        guard count > 0 else {
            UIAccessibility.post(notification: .announcement, argument: YKText("No history entries in that period"))
            return
        }
        YKAlert.present(
            title: YKText("Remove history?"),
            message: Self.lossSentence(count: count),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Remove", key: "action_remove"), style: .destructive) { [weak self] in
                    self?.clearHistory(since: cutoff, label: label)
                },
            ],
            from: view)
    }

    private func matches(_ entry: YKHistoryEntry, cutoff: Date?) -> Bool {
        guard let cutoff else { return true }
        return entry.lastReadAt >= cutoff
    }

    private func clearHistory(since cutoff: Date?, label: String) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    if let cutoff {
                        state.history.removeAll { $0.lastReadAt >= cutoff }
                    } else {
                        state.history.removeAll()
                    }
                }
                self.skipNextReload = true
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.exitSelection()
                self.applyRemoval { self.matches($0, cutoff: cutoff) }
                UIAccessibility.post(
                    notification: .announcement,
                    argument: "\(YKText("History deleted", key: "clear_history_completed")): \(label)")
            } catch {
                self.showFailure(error)
            }
        }
    }

    private func removeSelected(_ ids: Set<String>) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    state.history.removeAll { ids.contains($0.chapter.id) }
                }
                self.skipNextReload = true
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.exitSelection()
                self.applyRemoval { ids.contains($0.chapter.id) }
                UIAccessibility.post(notification: .announcement, argument: YKText("History entry removed"))
            } catch {
                self.showFailure(error)
            }
        }
    }

    /// Deletes the matching rows and sections from the table without reloading the screen.
    private func applyRemoval(_ shouldRemove: (YKHistoryEntry) -> Bool) {
        var rowPaths: [IndexPath] = []
        var sectionIndexes = IndexSet()
        var kept: [Section] = []
        for (sectionIndex, section) in sections.enumerated() {
            var remaining: [YKHistoryEntry] = []
            var removedRows: [IndexPath] = []
            for (rowIndex, entry) in section.entries.enumerated() {
                if shouldRemove(entry) {
                    removedRows.append(IndexPath(row: rowIndex, section: sectionIndex))
                } else {
                    remaining.append(entry)
                }
            }
            if remaining.isEmpty {
                sectionIndexes.insert(sectionIndex)
            } else {
                rowPaths.append(contentsOf: removedRows)
                kept.append(Section(title: section.title, entries: remaining))
            }
        }
        let removedEntries = latestEntries.filter(shouldRemove)
        guard !removedEntries.isEmpty else { return }
        sections = kept
        latestEntries.removeAll(where: shouldRemove)
        selectedIDs.subtract(removedEntries.map(\.chapter.id))
        tableView.performBatchUpdates {
            if !rowPaths.isEmpty { tableView.deleteRows(at: rowPaths, with: .automatic) }
            if !sectionIndexes.isEmpty { tableView.deleteSections(sectionIndexes, with: .automatic) }
        } completion: { [weak self] _ in
            self?.updateEmptyState()
        }
        configureTopBar()
    }

    private var shell: YKTabShell? {
        var current: UIViewController? = parent
        while let controller = current {
            if let shell = controller as? YKTabShell { return shell }
            current = controller.parent
        }
        return nil
    }

    private func showFailure(_ error: Error) {
        YKAlert.present(
            title: YKText("Cannot update history"), message: error.localizedDescription,
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)], from: view)
    }
}

// MARK: - Cell

private final class YKHistoryCell: UITableViewCell {
    static let reuseIdentifier = "history"

    var onCover: (() -> Void)?
    var onFavorite: (() -> Void)?
    var onDelete: (() -> Void)?

    private let cover = YKCoverThumbnail()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let favoriteButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let actions = UIStackView()
    private let texts = UIStackView()
    private var isReflowed = false
    private var regularConstraints: [NSLayoutConstraint] = []
    private var reflowedConstraints: [NSLayoutConstraint] = []
    private var imageTask: Task<Void, Never>?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = .clear
        contentView.layer.cornerRadius = YKRadius.control
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true

        cover.addTarget(self, action: #selector(tapCover), for: .touchUpInside)
        cover.accessibilityTraits = .button

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 2

        favoriteButton.setImage(UIImage(systemName: "heart"), for: .normal)
        favoriteButton.tintColor = YKTokens.textPrimary
        favoriteButton.accessibilityLabel = YKText("Add to library", key: "add_to_library")
        favoriteButton.addTarget(self, action: #selector(tapFavorite), for: .touchUpInside)

        deleteButton.setImage(UIImage(systemName: "trash"), for: .normal)
        deleteButton.tintColor = YKTokens.textPrimary
        deleteButton.accessibilityLabel = YKText("Remove from history")
        deleteButton.addTarget(self, action: #selector(tapDelete), for: .touchUpInside)

        for button in [favoriteButton, deleteButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
                button.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            ])
        }

        contentView.accessibilityElements = [cover, titleLabel, subtitleLabel, favoriteButton, deleteButton]

        actions.axis = .horizontal
        actions.spacing = 0
        actions.addArrangedSubview(favoriteButton)
        actions.addArrangedSubview(deleteButton)

        texts.axis = .vertical
        texts.alignment = .leading
        texts.spacing = 4
        texts.addArrangedSubview(titleLabel)
        texts.addArrangedSubview(subtitleLabel)

        for subview in [cover, texts, actions] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            cover.widthAnchor.constraint(equalToConstant: 64),
            cover.heightAnchor.constraint(equalToConstant: 88),
            cover.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.sm),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.sm),

            texts.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: YKSpace.md),

            actions.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            actions.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.sm),
        ])

        regularConstraints = [
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actions.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actions.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: actions.leadingAnchor, constant: -YKSpace.sm),
        ]
        // Accessibility sizes give the text the full width and put the actions in one row below it.
        reflowedConstraints = [
            cover.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            texts.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            actions.topAnchor.constraint(greaterThanOrEqualTo: cover.bottomAnchor, constant: YKSpace.sm),
            actions.topAnchor.constraint(greaterThanOrEqualTo: texts.bottomAnchor, constant: YKSpace.sm),
            actions.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
        ]
        NSLayoutConstraint.activate(regularConstraints)

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKHistoryCell, traits) in
            cell.applyLayout(for: traits)
        }
        applyLayout(for: traitCollection)
    }

    private func applyLayout(for traits: UITraitCollection) {
        let reflow = traits.preferredContentSizeCategory.isAccessibilityCategory
        guard reflow != isReflowed else { return }
        isReflowed = reflow

        NSLayoutConstraint.deactivate(reflow ? regularConstraints : reflowedConstraints)
        NSLayoutConstraint.activate(reflow ? reflowedConstraints : regularConstraints)

        titleLabel.numberOfLines = reflow ? 0 : 2
        subtitleLabel.numberOfLines = reflow ? 0 : 2
        setNeedsLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel()
        imageTask = nil
        cover.setImage(nil)
        favoriteButton.isHidden = false
        actions.isHidden = false
        contentView.backgroundColor = .clear
    }

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter
    }()

    func configure(
        entry: YKHistoryEntry, readSeconds: Double, isInLibrary: Bool,
        context: YKAppContext, selecting: Bool, selected: Bool
    ) {
        contentView.backgroundColor = selected ? YKTokens.accentSoft : .clear
        titleLabel.text = entry.manga.title
        let chapterText = YKHistoryFormat.subtitle(for: entry)
        let clock = Self.clockFormatter.string(from: entry.lastReadAt)
        // Mihon writes the page after the clock when the chapter has progress.
        let page = entry.page > 0
            ? String(format: YKText("Page: %d", key: "page_number"), entry.page)
            : ""
        subtitleLabel.text = [chapterText.isEmpty ? nil : chapterText, clock, page.isEmpty ? nil : page]
            .compactMap { $0 }
            .joined(separator: " - ")
        let read = YKHistoryFormat.readTime(readSeconds)
        // Selection owns the row: the trailing actions would race the row tap.
        actions.isHidden = selecting
        favoriteButton.isHidden = isInLibrary

        let mangaTitle = entry.manga.title
        cover.accessibilityLabel = YKText("Open manga details") + ", " + mangaTitle
        favoriteButton.accessibilityLabel = YKText("Add to library", key: "add_to_library") + ", " + mangaTitle
        deleteButton.accessibilityLabel = YKText("Remove from history") + ", " + mangaTitle
        titleLabel.accessibilityLabel = mangaTitle
        titleLabel.accessibilityValue = [subtitleLabel.text, read]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        imageTask?.cancel()
        cover.setImage(nil)
        guard let url = entry.manga.thumbnailURL, !url.isEmpty else { return }
        let sourceID = entry.manga.sourceID
        imageTask = Task { @MainActor [weak self] in
            do {
                let image = try await context.images.image(
                    sourceID: sourceID, url: url, kind: .cover, maximumPixel: 300)
                guard !Task.isCancelled else { return }
                self?.cover.setImage(image)
            } catch {
                // The placeholder stays. A cover failure is not a history failure.
            }
        }
    }

    @objc private func tapCover() { onCover?() }
    @objc private func tapFavorite() { onFavorite?() }
    @objc private func tapDelete() { onDelete?() }
}

// MARK: - Cover

final class YKCoverThumbnail: UIControl {
    private let imageView = UIImageView()
    private let placeholder = UIImageView(image: UIImage(systemName: "book.closed"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .button

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = false
        placeholder.tintColor = YKTokens.textTertiary
        placeholder.contentMode = .center
        placeholder.isUserInteractionEnabled = false
        for view in [imageView, placeholder] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: topAnchor),
                view.leadingAnchor.constraint(equalTo: leadingAnchor),
                view.trailingAnchor.constraint(equalTo: trailingAnchor),
                view.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setImage(_ image: UIImage?) {
        imageView.image = image
        placeholder.isHidden = image != nil
    }
}

// MARK: - Formatting

@MainActor
enum YKHistoryFormat {
    /// Mihon's history row reads `Ch. 2 - 23:56`: the chapter number, no name and no page.
    static func subtitle(for entry: YKHistoryEntry) -> String {
        chapterName(number: entry.chapter.number, name: entry.chapter.name)
    }

    static func chapterName(number: Double, name: String) -> String {
        if number >= 0 {
            let value = number.rounded() == number ? String(Int(number)) : String(format: "%.1f", number)
            return String(format: YKText("Ch. %@"), value as NSString)
        }
        return name.isEmpty ? YKText("Ch.") : name
    }

    static func sectionTitle(_ date: Date, preferences: YKPreferences) -> String {
        let calendar = Calendar.current
        if preferences.bool("relative_time_v2", default: true) {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                               to: calendar.startOfDay(for: Date())).day ?? 0
            if (-7..<7).contains(days) {
                if days == 0 { return YKText("Today", key: "relative_time_today") }
                let formatter = RelativeDateTimeFormatter()
                formatter.locale = .current
                formatter.unitsStyle = .full
                return formatter.localizedString(from: DateComponents(day: -days))
            }
        }
        return dateText(date, preferences: preferences)
    }

    /// The reading time of one chapter. A zero stays empty, so the row shows nothing invented.
    static func readTime(_ seconds: Double) -> String {
        guard seconds >= 1 else { return "" }
        let formatter = seconds < 60 ? secondsFormatter : minutesFormatter
        return formatter.string(from: seconds) ?? ""
    }

    private static let secondsFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.second]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 1
        return formatter
    }()

    private static let minutesFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter
    }()

    static func relative(_ date: Date, preferences: YKPreferences) -> String {
        if preferences.bool("relative_time_v2", default: true) {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = .current
            formatter.unitsStyle = .full
            formatter.dateTimeStyle = .named
            return formatter.localizedString(for: date, relativeTo: Date())
        }
        return dateText(date, preferences: preferences)
    }

    static func dateText(_ date: Date, preferences: YKPreferences) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        let format = preferences.string("app_date_format", default: "")
        formatter.dateFormat = format.isEmpty ? "MM/dd/yy" : format
        return formatter.string(from: date)
    }
}

// MARK: - Clear entry sheet

/// "Clear This Entry?": the loss sentence, one switch for every chapter of the title, Cancel and Remove.
/// It returns true when the switch is on, and nil after a cancel or a scrim tap.
final class YKHistoryClearSheetController: YKResultSheetController<Bool> {
    private let resetToggle = YKToggle()

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = UILabel()
        header.text = YKText("Clear This Entry?")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        let body = UILabel()
        body.text = YKText("This removes the history row only. Reading progress, bookmarks and downloads stay.")
        body.font = YKFont.body(14)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        stack.addArrangedSubview(body)

        resetToggle.accessibilityLabel = YKText("Reset all chapters for this entry")
        stack.addArrangedSubview(
            YKToggleRow(title: YKText("Reset all chapters for this entry"), toggle: resetToggle))

        setFooter([
            YKSheetFooterButton.make(title: YKText("Cancel", key: "action_cancel"), style: .plain) {
                [weak self] in self?.dismissSheet()
            },
            YKSheetFooterButton.make(title: YKText("Remove", key: "action_remove"), style: .destructive) {
                [weak self] in
                guard let self else { return }
                self.finish(self.resetToggle.isOn)
            },
        ])
    }
}

// MARK: - Filter rule

/// Komikku `HistoryFilterDialog` rules, kept pure so the self-check can read them.
enum YKHistoryFilter {
    struct State: Equatable, Sendable {
        var unfinishedManga: YKLibraryTriState = .disabled
        var unfinishedChapter: YKLibraryTriState = .disabled
        var nonLibrary: YKLibraryTriState = .disabled
    }

    static func matches(_ entry: YKHistoryEntry, isInLibrary: Bool, state: State) -> Bool {
        passes(state.unfinishedManga, entry.manga.status != 2)
            && passes(state.unfinishedChapter, entry.page < entry.pageCount)
            && passes(state.nonLibrary, !isInLibrary)
    }

    private static func passes(_ state: YKLibraryTriState, _ value: Bool) -> Bool {
        switch state {
        case .disabled: return true
        case .included: return value
        case .excluded: return !value
        }
    }
}

#if DEBUG
/// Runnable self-check for the history filter rules.
enum YKHistoryFilterCheck {
    static func run() -> [String] {
        var failures: [String] = []
        let manga = YKManga(sourceID: "pkg#0", url: "/a", title: "A", status: 1)
        let completed = YKManga(sourceID: "pkg#0", url: "/b", title: "B", status: 2)
        let chapter = YKChapter(sourceID: "pkg#0", mangaURL: "/a", url: "/c1", name: "Chapter 1",
                                number: 1)
        let open = YKHistoryEntry(manga: manga, chapter: chapter, lastReadAt: Date(timeIntervalSince1970: 0),
                                  page: 3, pageCount: 20)
        let finished = YKHistoryEntry(manga: completed, chapter: chapter,
                                      lastReadAt: Date(timeIntervalSince1970: 0),
                                      page: 20, pageCount: 20)
        var state = YKHistoryFilter.State()
        state.unfinishedManga = .included
        if !YKHistoryFilter.matches(open, isInLibrary: true, state: state)
            || YKHistoryFilter.matches(finished, isInLibrary: true, state: state) {
            failures.append("history filter: unfinished manga")
        }
        state = YKHistoryFilter.State()
        state.unfinishedChapter = .included
        if !YKHistoryFilter.matches(open, isInLibrary: true, state: state)
            || YKHistoryFilter.matches(finished, isInLibrary: true, state: state) {
            failures.append("history filter: unfinished chapter")
        }
        state = YKHistoryFilter.State()
        state.nonLibrary = .included
        if !YKHistoryFilter.matches(open, isInLibrary: false, state: state)
            || YKHistoryFilter.matches(open, isInLibrary: true, state: state) {
            failures.append("history filter: non-library entries")
        }
        return failures
    }
}
#endif

// MARK: - Filter sheet

/// Komikku `HistoryFilterDialog`: three tri-state rows and a reset. Each change applies at once.
final class YKHistoryFilterSheet: YKSheetController {
    var onChange: ((YKLibraryTriState, YKLibraryTriState, YKLibraryTriState) -> Void)?

    private var unfinishedManga: YKLibraryTriState
    private var unfinishedChapter: YKLibraryTriState
    private var nonLibrary: YKLibraryTriState

    init(unfinishedManga: YKLibraryTriState, unfinishedChapter: YKLibraryTriState,
         nonLibrary: YKLibraryTriState) {
        self.unfinishedManga = unfinishedManga
        self.unfinishedChapter = unfinishedChapter
        self.nonLibrary = nonLibrary
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = UILabel()
        heading.text = YKText("Filter", key: "action_filter")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(heading)

        stack.addArrangedSubview(row(YKText("Unfinished manga", key: "action_filter_unfinished_manga"),
                                     state: unfinishedManga) { [weak self] state in
            self?.unfinishedManga = state
            self?.emit()
        })
        stack.addArrangedSubview(row(YKText("Unfinished chapter", key: "action_filter_unfinished_chapter"),
                                     state: unfinishedChapter) { [weak self] state in
            self?.unfinishedChapter = state
            self?.emit()
        })
        stack.addArrangedSubview(row(YKText("Non-library entries", key: "action_filter_non_library_entries"),
                                     state: nonLibrary) { [weak self] state in
            self?.nonLibrary = state
            self?.emit()
        })

        let reset = YKLibraryActionButton(title: YKText("Reset", key: "action_reset"), filled: false)
        reset.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.unfinishedManga = .disabled
            self.unfinishedChapter = .disabled
            self.nonLibrary = .disabled
            self.emit()
            self.rebuild()
        }, for: .touchUpInside)
        setFooter([reset])
    }

    private func row(_ title: String, state: YKLibraryTriState,
                     onChange: @escaping (YKLibraryTriState) -> Void) -> YKLibraryTriStateRow {
        let row = YKLibraryTriStateRow(title: title, state: state)
        row.onChange = { next in
            row.triState = next
            onChange(next)
        }
        return row
    }

    private var rows: [YKLibraryTriStateRow] { stack.arrangedSubviews.compactMap { $0 as? YKLibraryTriStateRow } }

    private func rebuild() {
        let values = [unfinishedManga, unfinishedChapter, nonLibrary]
        for (index, row) in rows.enumerated() where values.indices.contains(index) {
            row.triState = values[index]
        }
    }

    private func emit() {
        onChange?(unfinishedManga, unfinishedChapter, nonLibrary)
        contentDidChange()
    }
}
