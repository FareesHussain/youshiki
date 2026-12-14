import UIKit

/// Updates root. It lists real stored update entries for library titles, applies the
/// Mihon filters and selection actions, and shows the actual last-run report.
final class YKUpdatesViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    fileprivate struct UpdateItem {
        var update: YKUpdateEntry
        var manga: YKManga
        var chapter: YKChapter
        var progress: YKChapterProgress
        var downloaded: Bool
        var jobState: YKDownloadJob.State?
        var categories: Set<String>
        var excludedScanlators: Set<String>

        var filterContext: YKUpdateFilterContext {
            YKUpdateFilterContext(
                isRead: progress.isRead, page: progress.page, isBookmarked: progress.isBookmarked,
                isDownloaded: downloaded, categories: categories,
                excludedScanlators: excludedScanlators, scanlator: chapter.scanlator)
        }
    }

    private struct Section {
        var title: String
        var items: [UpdateItem]
    }

    private let context: YKAppContext
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let statusHeader = YKUpdateStatusHeader()
    private let selectionBar = YKUpdateSelectionBar()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let emptyRegion = UILayoutGuide()
    private var emptyRegionTop: NSLayoutConstraint?
    private var emptyState: YKEmptyStateView?
    private var allItems: [UpdateItem] = []
    private var sections: [Section] = []
    private var categories: [YKCategory] = []
    private var filter = YKUpdatesFilter()
    private var selectedIDs: Set<String> = []
    private var selectionAnchor: String?
    private var selectionMode = false
    private var latestReport: YKLibraryUpdateReport?
    private var reportError: String?
    private var loadToken = 0

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureTopBar()
        filter = YKUpdatesFilter(preferences: context.preferences)
        rootRetapAction = { [weak self] in
            guard let self else { return false }
            self.navigationController?.pushViewController(
                YKDownloadsViewController(context: self.context), animated: true)
            return true
        }

        tableView.backgroundColor = YKTokens.background
        tableView.separatorColor = YKTokens.separator
        tableView.disableOverscroll()
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.sectionHeaderHeight = UITableView.automaticDimension
        tableView.estimatedSectionHeaderHeight = 40
        tableView.sectionFooterHeight = 0
        tableView.estimatedRowHeight = 72
        tableView.register(YKUpdatesCell.self, forCellReuseIdentifier: YKUpdatesCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        primaryScrollView = tableView

        // Komikku's library update error screen: a failed run opens its own list of titles.
        statusHeader.onTap = { [weak self] in
            guard let self else { return }
            if self.hasUpdateErrors {
                self.navigationController?.pushViewController(
                    YKUpdateErrorsViewController(context: self.context), animated: true)
            } else {
                self.showReport()
            }
        }
        statusHeader.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 72)
        tableView.tableHeaderView = statusHeader

        // The empty state lives between the status header and the bottom bar. Its height follows
        // the header, so an empty title or body never overlaps the header at a large text size.
        view.addLayoutGuide(emptyRegion)
        let regionTop = emptyRegion.topAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.topAnchor,
            constant: statusHeader.frame.height + YKSpace.md)
        emptyRegionTop = regionTop
        NSLayoutConstraint.activate([
            regionTop,
            emptyRegion.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            emptyRegion.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyRegion.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])

        selectionBar.translatesAutoresizingMaskIntoConstraints = false
        selectionBar.bookmarkButton.addTarget(self, action: #selector(bookmarkSelected), for: .touchUpInside)
        selectionBar.readButton.addTarget(self, action: #selector(toggleReadSelected), for: .touchUpInside)
        selectionBar.downloadButton.addTarget(self, action: #selector(downloadSelected), for: .touchUpInside)
        // Mihon keeps three actions on the Updates selection bar. A downloaded row still deletes
        // from its own download control, so the bar keeps no fourth button.
        selectionBar.deleteButton.isHidden = true
        view.addSubview(selectionBar)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPress(_:)))
        longPress.minimumPressDuration = 0.35
        tableView.addGestureRecognizer(longPress)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            selectionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            selectionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            selectionBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.sm),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykReadingChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(downloadsChanged), name: .ykDownloadsChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        context.updater.progressHandler = { [weak self] progress in self?.progressChanged(progress) }
        resetUnseen()
        load()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        resetUnseen()
        context.updater.progressHandler = nil
        if isSelecting { exitSelection() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeStatusHeader()
    }

    @objc private func changed() {
        guard viewIfLoaded?.window != nil else { return }
        load()
    }

    @objc private func downloadsChanged() {
        guard viewIfLoaded?.window != nil else { return }
        load()
    }

    // MARK: Load

    private func load() {
        loadToken += 1
        let token = loadToken
        spinner.startAnimating()
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let state = try await self.context.reading.snapshot()
                let entries = try await self.context.library.entries()
                let jobs = try await self.context.downloads.jobs()
                var report: YKLibraryUpdateReport?
                var reportFailure: String?
                do {
                    report = try self.context.updater.loadLastReport()
                } catch {
                    reportFailure = error.localizedDescription
                }
                guard token == self.loadToken else { return }
                await self.apply(
                    state: state, entries: entries, jobs: jobs,
                    report: report, reportFailure: reportFailure)
            } catch {
                guard token == self.loadToken else { return }
                self.spinner.stopAnimating()
                self.showEmpty(symbol: "exclamationmark.triangle", title: YKText("Cannot load updates"),
                               body: error.localizedDescription,
                               actionTitle: YKText("Try again", key: "action_retry")) { [weak self] in
                    self?.load()
                }
            }
        }
    }

    private func apply(
        state: YKReadingState, entries: [LibraryEntry], jobs: [YKDownloadJob],
        report: YKLibraryUpdateReport?, reportFailure: String?
    ) async {
        spinner.stopAnimating()
        latestReport = report
        reportError = reportFailure
        categories = state.categories
        let libraryIDs = Set(entries.map(\.id))
        let cutoff = Calendar.current.date(
            byAdding: .month, value: -YoushikiPolicy.libraryUpdateStaleWindowMonths, to: Date()) ?? Date()
        let jobsByID = Dictionary(jobs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var items: [UpdateItem] = []
        for update in state.updates.sorted(by: { $0.fetchedAt > $1.fetchedAt }) {
            guard items.count < YoushikiPolicy.updatesMaxItems else { break }
            guard libraryIDs.contains(update.manga.id), update.fetchedAt >= cutoff else { continue }
            guard seen.insert(update.chapter.id).inserted else { continue }
            guard let chapter = (state.chapters[update.manga.id] ?? []).first(where: { $0.id == update.chapter.id })
            else { continue }
            let manga = state.mangas[update.manga.id] ?? update.manga
            let job = jobsByID[chapter.id]
            var downloaded = job?.status == .complete
            if !downloaded {
                downloaded = (try? await context.downloads.isDownloaded(chapterID: chapter.id)) ?? false
            }
            let excluded = Set(Self.strings(state.mangaOptions[update.manga.id]?["excludedScanlators"]))
            items.append(UpdateItem(
                update: update, manga: manga, chapter: chapter,
                progress: state.progress[chapter.id] ?? YKChapterProgress(),
                downloaded: downloaded, jobState: job?.status,
                categories: Set(state.categoryIDs[update.manga.id] ?? []),
                excludedScanlators: excluded))
        }
        allItems = items
        render()
        resetUnseen()
    }

    private func render() {
        let visible = allItems.filter { filter.matches($0.filterContext) }
        let calendar = Calendar.current
        var built: [Section] = []
        for item in visible {
            let day = calendar.startOfDay(for: item.update.fetchedAt)
            if let last = built.last,
               let first = last.items.first,
               calendar.isDate(calendar.startOfDay(for: first.update.fetchedAt), inSameDayAs: day) {
                built[built.count - 1].items.append(item)
            } else {
                built.append(Section(
                    title: YKHistoryFormat.sectionTitle(day, preferences: context.preferences),
                    items: [item]))
            }
        }
        sections = built
        tableView.reloadData()
        updateStatusHeader()
        sizeStatusHeader()
        configureTopBar()
        updateSelectionUI()

        if allItems.isEmpty {
            let progress = context.updater.progress
            // Busy state: the body shows the live count and the action stops the run it started.
            let body = progress.map {
                "\(YKText("Updating library", key: "updating_library")): \($0.completed) / \($0.total)"
            } ?? YKText("New chapters appear here after a library chapter update.")
            showEmpty(
                symbol: "face.smiling", title: YKText("No recent chapters", key: "information_no_recent"),
                body: body,
                actionTitle: progress == nil ? YKText("Refresh") : YKText("Cancel update")
            ) { [weak self] in self?.toggleUpdate() }
        } else if visible.isEmpty {
            showEmpty(symbol: "line.3.horizontal.decrease.circle",
                      title: YKText("No match found", key: "error_no_match"),
                      body: YKText("No update matches the active filter."),
                      actionTitle: YKText("Clear filters")) { [weak self] in self?.clearFilters() }
        } else {
            emptyState?.removeFromSuperview()
            emptyState = nil
        }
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
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.lg),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.lg),
            state.topAnchor.constraint(greaterThanOrEqualTo: emptyRegion.topAnchor),
            state.bottomAnchor.constraint(lessThanOrEqualTo: emptyRegion.bottomAnchor),
            state.centerYAnchor.constraint(equalTo: emptyRegion.centerYAnchor),
        ])
        emptyState = state
    }

    private func sizeStatusHeader() {
        let width = view.bounds.width
        guard width > 0 else { return }
        statusHeader.frame.size.width = width
        statusHeader.setNeedsLayout()
        statusHeader.layoutIfNeeded()
        let fitted = statusHeader.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel).height
        let height = max(72, fitted)
        if let emptyRegionTop, abs(emptyRegionTop.constant - height - YKSpace.md) > 0.5 {
            emptyRegionTop.constant = height + YKSpace.md
        }
        guard abs(statusHeader.frame.height - height) > 0.5 else { return }
        statusHeader.frame.size.height = height
        tableView.tableHeaderView = statusHeader
    }

    private func updateStatusHeader() {
        if let progress = context.updater.progress {
            let subtitle = "\(YKText("Progress")): \(progress.completed) / \(progress.total) · \(progress.newChapters) \(YKText("new"))"
            statusHeader.setText(
                title: progress.cancelling
                    ? YKText("Stopping update")
                    : YKText("Updating library", key: "updating_library"),
                subtitle: subtitle,
                showsDisclosure: false)
            topBar?.subtitle = subtitle
            return
        }
        statusHeader.isTitleItalic = latestReport != nil
        if let report = latestReport {
            var parts: [String] = []
            if report.cancelled { parts.append(YKText("Stopped")) }
            if !report.skipped.isEmpty {
                // Mihon shows only the last-update line, so the skipped count stays out of the header.
                _ = report.skipped.count
            }
            if !report.failures.isEmpty {
                parts.append(YKText("Failed: %@").replacingOccurrences(of: "%@", with: String(report.failures.count)))
            }
            let template = YKText("Library last updated: %s", key: "updates_last_update_info")
                .replacingOccurrences(of: "%1$s", with: "%@")
                .replacingOccurrences(of: "%s", with: "%@")
            statusHeader.setText(
                title: String(format: template,
                              YKHistoryFormat.relative(report.finishedAt, preferences: context.preferences) as NSString),
                subtitle: parts.joined(separator: " · "),
                showsDisclosure: false)
        } else if let reportError {
            statusHeader.setText(title: YKText("Last update report is unreadable"), subtitle: reportError,
                                 showsDisclosure: true)
        } else {
            statusHeader.setText(title: YKText("Not updated yet"),
                                 subtitle: YKText("Run an update to check the library."),
                                 showsDisclosure: false)
        }
        topBar?.subtitle = nil
    }

    private func progressChanged(_ progress: YKLibraryUpdateProgress) {
        guard viewIfLoaded?.window != nil else { return }
        topBar?.subtitle = "\(YKText("Progress")): \(progress.completed) / \(progress.total)"
        updateStatusHeader()
        sizeStatusHeader()
        configureTopBar()
        // The empty state carries the live count. With rows on screen the table stays untouched.
        if allItems.isEmpty { render() }
    }

    private func resetUnseen() {
        if context.preferences.int("library_unseen_updates_count", default: 0) != 0 {
            context.preferences.set(Int(0), for: "library_unseen_updates_count")
        }
        shell?.setBadge(0, at: 1)
    }

    private var shell: YKTabShell? {
        var current: UIViewController? = parent
        while let controller = current {
            if let shell = controller as? YKTabShell { return shell }
            current = controller.parent
        }
        return nil
    }

    // MARK: Top bar

    /// Mihon's Updates toolbar: Filter, Upcoming and Update library, then the overflow for the
    /// app extras. Selection mode swaps the same bar to Close, Select all and Invert.
    private func configureTopBar() {
        let bar: YKTopBar
        if let existing = topBar {
            bar = existing
        } else {
            bar = YKTopBar(style: .root, title: YKText("Updates", key: "label_recent_updates"))
            installTopBar(bar)
        }
        if isSelecting {
            bar.title = "\(selectedIDs.count) \(YKText("Selected"))"
            bar.actions = [
                .init(id: "close", symbol: "xmark", label: YKText("Close", key: "action_close"),
                      handler: { [weak self] in self?.exitSelection() }),
                .init(id: "all", symbol: "checkmark.circle",
                      label: YKText("Select all", key: "action_select_all"),
                      handler: { [weak self] in self?.selectAllVisible() }),
                .init(id: "invert", symbol: "arrow.left.arrow.right",
                      label: YKText("Invert selection"),
                      handler: { [weak self] in self?.invertVisible() }),
            ]
        } else {
            let running = context.updater.isRunning
            bar.title = YKText("Updates", key: "label_recent_updates")
            bar.actions = [
                .init(id: "filter",
                      symbol: filter.isActive
                          ? "line.3.horizontal.decrease.circle.fill"
                          : "line.3.horizontal.decrease.circle",
                      label: YKText("Filter", key: "action_filter"),
                      handler: { [weak self] in self?.showFilter() }),
                .init(id: "upcoming", symbol: "calendar",
                      label: YKText("Upcoming", key: "label_upcoming"),
                      handler: { [weak self] in self?.showUpcoming() }),
                .init(id: "update",
                      symbol: running ? "xmark.circle" : "arrow.clockwise",
                      label: running ? YKText("Cancel update")
                          : YKText("Update library", key: "action_update_library"),
                      handler: { [weak self] in self?.toggleUpdate() }),
            ]
        }
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].items.count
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
            label.topAnchor.constraint(equalTo: host.topAnchor, constant: YKSpace.md),
            label.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -YKSpace.sm),
        ])
        return host
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: YKUpdatesCell.reuseIdentifier, for: indexPath)
        guard let updateCell = cell as? YKUpdatesCell else { return cell }
        let item = sections[indexPath.section].items[indexPath.row]
        updateCell.onSelect = { [weak self] in self?.toggleSelection(item.chapter.id) }
        updateCell.configure(
            item: item, selected: selectedIDs.contains(item.chapter.id), context: context,
            selectionActive: isSelecting)
        updateCell.onCover = { [weak self] in
            guard let self, !self.isSelecting else { return }
            self.openDetail(item.manga)
        }
        updateCell.onDownload = { [weak self] in
            guard let self, !self.isSelecting else { return }
            self.toggleDownload(item)
        }
        return updateCell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        let item = sections[indexPath.section].items[indexPath.row]
        if isSelecting {
            toggleSelection(item.chapter.id)
        } else {
            openReader(item)
        }
    }

    // MARK: Navigation

    private func openReader(_ item: UpdateItem) {
        navigationController?.pushViewController(
            YKReaderViewController(context: context, manga: item.manga, chapter: item.chapter),
            animated: true)
    }

    private func openDetail(_ manga: YKManga) {
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                        seed: manga),
            animated: true)
    }

    private func showUpcoming() {
        navigationController?.pushViewController(
            YKUpcomingUpdatesViewController(context: context), animated: true)
    }

    private var hasUpdateErrors: Bool {
        if context.updater.lastReport?.failures.isEmpty == false { return true }
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-YKUpdateErrorsDemo")
        #else
        return false
        #endif
    }

    private func showReport() {
        let sheet = YKUpdateReportSheetController(report: latestReport, errorText: reportError)
        YKSheetController.present(sheet, from: self)
    }

    // MARK: Update

    private func toggleUpdate() {
        guard !context.updater.isRunning else {
            context.updater.cancel()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.updater.update(mangaIDs: nil, manual: true)
            } catch is CancellationError {
                // The finished partial report is saved by the updater.
            } catch {
                if self.context.updater.lastReport != nil {
                    YKAlert.present(title: YKText("Update finished with errors"),
                                    message: self.context.updater.lastReportSaveError ?? error.localizedDescription,
                                    actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
                                    from: self.view)
                } else {
                    YKAlert.present(title: YKText("Cannot update library"),
                                    message: error.localizedDescription,
                                    actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
                                    from: self.view)
                }
            }
            self.load()
        }
    }

    // MARK: Filter

    private func showFilter() {
        let sheet = YKUpdatesFilterSheetController(
            categories: categories, filter: filter) { [weak self] newFilter in
                guard let self else { return }
                self.filter = newFilter
                newFilter.save(to: self.context.preferences)
                self.render()
            }
        YKSheetController.present(sheet, from: self)
    }

    private func clearFilters() {
        filter = YKUpdatesFilter()
        filter.save(to: context.preferences)
        render()
    }

    // MARK: Selection

    private var selectedItems: [UpdateItem] {
        allItems.filter { selectedIDs.contains($0.chapter.id) }
    }

    @objc private func longPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let point = gesture.location(in: tableView)
        guard let indexPath = tableView.indexPathForRow(at: point) else { return }
        let item = sections[indexPath.section].items[indexPath.row]
        let before = selectedIDs
        if !isSelecting {
            selectionMode = true
            selectedIDs.insert(item.chapter.id)
            selectionAnchor = item.chapter.id
        } else if selectionAnchor != nil {
            selectRange(to: item.chapter.id)
        } else {
            toggleSelection(item.chapter.id)
            YKHaptics.selection()
            return
        }
        updateSelectionUI()
        reloadSelectionRows(changedIDs: before.symmetricDifference(selectedIDs))
        YKHaptics.selection()
    }

    private func toggleSelection(_ chapterID: String) {
        if selectedIDs.contains(chapterID) {
            selectedIDs.remove(chapterID)
        } else {
            selectedIDs.insert(chapterID)
        }
        selectionAnchor = selectedIDs.isEmpty ? nil : chapterID
        updateSelectionUI()
        reloadSelectionRows(changedIDs: [chapterID])
    }

    /// Reloads only the rows whose selection state changed, then refreshes the
    /// download-button enabled state on the visible rows in place (no full reload).
    private func reloadSelectionRows(changedIDs: Set<String>) {
        var indexPaths: [IndexPath] = []
        for (section, items) in sections.enumerated() {
            for (row, item) in items.items.enumerated() where changedIDs.contains(item.chapter.id) {
                indexPaths.append(IndexPath(row: row, section: section))
            }
        }
        if !indexPaths.isEmpty {
            tableView.reloadRows(at: indexPaths, with: .none)
        }
        for cell in tableView.visibleCells.compactMap({ $0 as? YKUpdatesCell }) {
            cell.setDownloadEnabled(!isSelecting)
        }
    }

    private func selectRange(to chapterID: String) {
        let visible = sections.flatMap(\.items)
        guard let anchor = selectionAnchor,
              let start = visible.firstIndex(where: { $0.chapter.id == anchor }),
              let end = visible.firstIndex(where: { $0.chapter.id == chapterID })
        else {
            selectedIDs.insert(chapterID)
            selectionAnchor = chapterID
            return
        }
        let range = start <= end ? start...end : end...start
        selectedIDs.formUnion(visible[range].map(\.chapter.id))
        selectionAnchor = chapterID
    }

    private func selectAllVisible() {
        let before = selectedIDs
        selectedIDs.formUnion(sections.flatMap { $0.items.map(\.chapter.id) })
        selectionAnchor = nil
        updateSelectionUI()
        reloadSelectionRows(changedIDs: before.symmetricDifference(selectedIDs))
    }

    private func invertVisible() {
        let before = selectedIDs
        let visible = Set(sections.flatMap { $0.items.map(\.chapter.id) })
        selectedIDs = selectedIDs.symmetricDifference(visible)
        selectionAnchor = nil
        updateSelectionUI()
        reloadSelectionRows(changedIDs: before.symmetricDifference(selectedIDs))
    }

    private func exitSelection() {
        let before = selectedIDs
        selectedIDs.removeAll()
        selectionAnchor = nil
        selectionMode = false
        updateSelectionUI()
        reloadSelectionRows(changedIDs: before)
    }

    private var isSelecting: Bool { selectionMode || !selectedIDs.isEmpty }

    /// The overflow Select row enters selection with nothing picked. The chrome shows "0 Selected"
    /// and every bar button waits for a pick.
    private func updateSelectionUI() {
        let items = selectedItems
        let selecting = isSelecting
        selectionBar.setVisible(selecting, animated: true)
        if selecting {
            UIAccessibility.post(notification: .announcement,
                                 argument: "\(selectedIDs.count) \(YKText("Selected"))")
        }
        shell?.setBarVisible(!selecting, animated: true)
        tableView.contentInset.bottom = selecting ? 72 : 0
        configureTopBar()
        guard selecting else { return }
        let anyUnbookmarked = items.contains { !$0.progress.isBookmarked }
        selectionBar.bookmarkButton.setImage(
            UIImage(systemName: anyUnbookmarked ? "bookmark" : "bookmark.fill"), for: .normal)
        selectionBar.bookmarkButton.accessibilityLabel = anyUnbookmarked
            ? YKText("Bookmark chapter", key: "action_bookmark")
            : YKText("Unbookmark chapter", key: "action_remove_bookmark")
        let anyUnread = items.contains { !$0.progress.isRead }
        selectionBar.readButton.setImage(
            UIImage(systemName: anyUnread ? "checkmark.circle" : "arrow.counterclockwise.circle"), for: .normal)
        selectionBar.readButton.accessibilityLabel = anyUnread
            ? YKText("Mark as read", key: "action_mark_as_read")
            : YKText("Mark as unread", key: "action_mark_as_unread")
        selectionBar.downloadButton.isHidden = !items.contains { !$0.downloaded }
    }

    @objc private func bookmarkSelected() {
        let items = selectedItems
        let bookmark = items.contains { !$0.progress.isBookmarked }
        let chapters = items.map(\.chapter)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.setBookmarked(chapters: chapters, isBookmarked: bookmark)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.exitSelection()
                self.load()
            } catch {
                self.failure(YKText("Cannot change bookmark"), error)
            }
        }
    }

    @objc private func toggleReadSelected() {
        let items = selectedItems
        let read = items.contains { !$0.progress.isRead }
        let chapters = items.map(\.chapter)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.markRead(chapters: chapters, isRead: read)
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.exitSelection()
                self.load()
            } catch {
                self.failure(YKText("Cannot change read state"), error)
            }
        }
    }

    @objc private func downloadSelected() {
        let items = selectedItems.filter { !$0.downloaded }
        let grouped = Dictionary(grouping: items, by: { $0.manga.id })
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                for group in grouped.values {
                    guard let first = group.first else { continue }
                    try await self.context.downloads.enqueue(
                        manga: first.manga, chapters: group.map(\.chapter))
                }
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                self.exitSelection()
                self.load()
            } catch {
                self.failure(YKText("Cannot queue downloads"), error)
            }
        }
    }

    private func removeDownloads(_ ids: [String]) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.downloads.remove(chapterIDs: ids)
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                self.exitSelection()
                self.load()
            } catch {
                self.failure(YKText("Cannot delete downloads"), error)
            }
        }
    }

    private func toggleDownload(_ item: UpdateItem) {
        if item.downloaded {
            YKAlert.present(
                title: YKText("Delete download?"),
                message: YKText("The chapter file is removed from this device."),
                actions: [
                    YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                    YKAlertAction(YKText("Delete", key: "action_delete"), style: .destructive) { [weak self] in
                        self?.removeDownloads([item.chapter.id])
                    },
                ],
                from: view)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                switch item.jobState {
                case .some(.queued), .some(.downloading), .some(.paused):
                    try await self.context.downloads.cancel(jobID: item.chapter.id)
                case .some(.failed):
                    try await self.context.downloads.retry(jobID: item.chapter.id)
                default:
                    try await self.context.downloads.enqueue(manga: item.manga, chapters: [item.chapter])
                }
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                self.load()
            } catch {
                self.failure(YKText("Cannot change download"), error)
            }
        }
    }

    private func failure(_ title: String, _ error: Error) {
        YKAlert.present(title: title, message: error.localizedDescription,
                        actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)], from: view)
    }

    private static func strings(_ value: YKValue?) -> [String] {
        guard case .array(let values)? = value else { return [] }
        return values.compactMap {
            if case .string(let text) = $0 { return text }
            return nil
        }
    }
}

// MARK: - Cell

private final class YKUpdatesCell: UITableViewCell {
    static let reuseIdentifier = "update"

    var onCover: (() -> Void)?
    var onDownload: (() -> Void)?
    /// Set by the list so VoiceOver can enter selection mode from this row.
    var onSelect: (() -> Void)?
    private var isReflowed = false
    private var isRowSelected = false

    // Press feedback: the cover dims and shrinks a touch, and the row flashes
    // the soft accent tint. Reduce Motion keeps the dim/flash, with no scale.
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            contentView.backgroundColor = isHighlighted || isRowSelected
                ? YKTokens.accentSoft : .clear
            applyCoverPress(down: isHighlighted)
        }
    }

    private func applyCoverPress(down: Bool) {
        if YKMotion.reduceMotion {
            cover.transform = .identity
            UIView.animate(withDuration: YKMotion.quick, animations: {
                self.cover.alpha = down ? 0.85 : 1
            })
        } else {
            let animator = YKMotion.spring()
            animator.addAnimations {
                self.cover.alpha = down ? 0.85 : 1
                self.cover.transform = down
                    ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            }
            animator.startAnimation()
        }
    }

    @objc private func coverPressDown() { applyCoverPress(down: true) }
    @objc private func coverPressUp() { applyCoverPress(down: false) }

    private let cover = YKCoverThumbnail()
    private let unreadDot = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let downloadButton = UIButton(type: .system)
    private var imageTask: Task<Void, Never>?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.layer.cornerRadius = YKRadius.control
        contentView.layer.cornerCurve = .continuous

        cover.addTarget(self, action: #selector(coverPressDown), for: .touchDown)
        cover.addTarget(self, action: #selector(coverPressUp), for: .touchUpInside)
        cover.addTarget(self, action: #selector(coverPressUp), for: .touchCancel)
        cover.addTarget(self, action: #selector(coverPressUp), for: .touchUpOutside)
        cover.addTarget(self, action: #selector(tapCover), for: .touchUpInside)
        unreadDot.backgroundColor = YKTokens.unread
        unreadDot.layer.cornerRadius = 4
        unreadDot.isAccessibilityElement = false

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 1

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 2

        downloadButton.tintColor = YKTokens.textSecondary
        downloadButton.setImage(UIImage(systemName: "arrow.down.circle"), for: .normal)
        downloadButton.addTarget(self, action: #selector(tapDownload), for: .touchUpInside)
        downloadButton.translatesAutoresizingMaskIntoConstraints = false
        downloadButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        downloadButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true

        let titleRow = UIStackView(arrangedSubviews: [unreadDot, titleLabel])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 6
        unreadDot.translatesAutoresizingMaskIntoConstraints = false
        unreadDot.widthAnchor.constraint(equalToConstant: 8).isActive = true
        unreadDot.heightAnchor.constraint(equalToConstant: 8).isActive = true

        let labels = UIStackView(arrangedSubviews: [titleRow, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 3

        for subview in [cover, labels, downloadButton] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.md),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 48),
            cover.heightAnchor.constraint(equalToConstant: 64),
            cover.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.sm),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.sm),

            labels.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: YKSpace.md),
            labels.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            labels.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            labels.trailingAnchor.constraint(lessThanOrEqualTo: downloadButton.leadingAnchor, constant: -YKSpace.sm),

            downloadButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            downloadButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKUpdatesCell, traits) in
            cell.applyReflow(for: traits)
        }
        applyReflow(for: traitCollection)
    }

    /// At accessibility sizes the title wraps instead of truncating to one line, as in History.
    private func applyReflow(for traits: UITraitCollection) {
        let reflow = traits.preferredContentSizeCategory.isAccessibilityCategory
        guard reflow != isReflowed else { return }
        isReflowed = reflow
        titleLabel.numberOfLines = reflow ? 0 : 1
        setNeedsLayout()
    }

    func setDownloadEnabled(_ enabled: Bool) {
        downloadButton.isEnabled = enabled
    }

    @objc private func selectFromAccessibility() -> Bool {
        onSelect?()
        return true
    }

    @objc private func openDetailsFromAccessibility() -> Bool {
        onCover?()
        return true
    }

    @objc private func downloadFromAccessibility() -> Bool {
        onDownload?()
        return true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onSelect = nil
        contentView.accessibilityCustomActions = nil
        imageTask?.cancel()
        imageTask = nil
        cover.setImage(nil)
        cover.alpha = 1
        cover.transform = .identity
        isRowSelected = false
        contentView.backgroundColor = .clear
    }

    func configure(
        item: YKUpdatesViewController.UpdateItem, selected: Bool,
        context: YKAppContext, selectionActive: Bool
    ) {
        isRowSelected = selected
        contentView.backgroundColor = selected ? YKTokens.accentSoft : .clear
        titleLabel.text = item.manga.title
        unreadDot.isHidden = item.progress.isRead
        var subtitle = YKHistoryFormat.chapterName(number: item.chapter.number, name: item.chapter.name)
        // Mihon marks a new chapter with an asterisk and shows no scanlator in this list.
        if !item.progress.isRead { subtitle = "* \(subtitle)" }
        subtitleLabel.text = subtitle

        let icon: String
        let tint: UIColor
        if item.downloaded {
            // Mihon marks a downloaded chapter with a bare check, not a filled circle.
            icon = "checkmark"
            tint = YKTokens.textPrimary
        } else {
            switch item.jobState {
            case .some(.queued), .some(.downloading), .some(.paused):
                icon = "xmark.circle"
                tint = YKTokens.download
            case .some(.failed):
                icon = "exclamationmark.circle"
                tint = YKTokens.destructive
            default:
                icon = "arrow.down.circle"
                tint = YKTokens.textSecondary
            }
        }
        downloadButton.setImage(UIImage(systemName: icon), for: .normal)
        downloadButton.tintColor = tint
        downloadButton.isEnabled = !selectionActive
        if item.downloaded {
            downloadButton.accessibilityLabel = YKText("Delete", key: "action_delete")
        } else {
            switch item.jobState {
            case .some(.queued), .some(.downloading), .some(.paused):
                downloadButton.accessibilityLabel = YKText("Cancel download")
            case .some(.failed):
                downloadButton.accessibilityLabel = YKText("Retry download", key: "action_retry")
            default:
                downloadButton.accessibilityLabel = YKText("Download", key: "action_download")
            }
        }
        // One VoiceOver stop per row, as on the library tile: the cover and the
        // download button fold into custom actions instead of separate stops.
        cover.isAccessibilityElement = false
        downloadButton.isAccessibilityElement = false
        contentView.isAccessibilityElement = true
        contentView.accessibilityLabel = item.manga.title
        contentView.accessibilityValue = subtitle
        var rowActions: [UIAccessibilityCustomAction] = [
            UIAccessibilityCustomAction(
                name: YKText("Open manga details"),
                target: self, selector: #selector(openDetailsFromAccessibility)),
        ]
        if let downloadLabel = downloadButton.accessibilityLabel {
            rowActions.append(UIAccessibilityCustomAction(
                name: downloadLabel,
                target: self, selector: #selector(downloadFromAccessibility)))
        }
        if onSelect != nil {
            rowActions.append(UIAccessibilityCustomAction(
                name: YKText("Select", key: "action_select"),
                target: self, selector: #selector(selectFromAccessibility)))
        }
        contentView.accessibilityCustomActions = rowActions

        imageTask?.cancel()
        cover.setImage(nil)
        guard let url = item.manga.thumbnailURL, !url.isEmpty else { return }
        let sourceID = item.manga.sourceID
        imageTask = Task { @MainActor [weak self] in
            do {
                let image = try await context.images.image(
                    sourceID: sourceID, url: url, kind: .cover, maximumPixel: 300)
                guard !Task.isCancelled else { return }
                self?.cover.setImage(image)
            } catch {
                // Keep the placeholder. A broken cover does not hide the update row.
            }
        }
    }

    @objc private func tapCover() { onCover?() }
    @objc private func tapDownload() { onDownload?() }
}

// MARK: - Updates settings card

/// The gear card of the Updates root: three rows and one Close button. Each row opens its own dialog,
/// and each dialog writes its own preference. The card has no Save button and never reloads the list.
final class YKUpdatesSettingsSheetController: YKSheetController {
    /// The three title state rules this card manages. The release period rule stays untouched.
    static let skipIDs = ["manga_fully_read", "manga_started", "manga_ongoing"]

    private let categories: [YKCategory]
    private let preferences: YKPreferences
    private let skipRow: YKSettingRow
    private let categoriesRow: YKSettingRow

    init(categories: [YKCategory], preferences: YKPreferences) {
        self.categories = categories
        self.preferences = preferences
        skipRow = YKSettingRow(
            symbol: "line.3.horizontal.decrease.circle", title: YKText("Skip updating titles"),
            subtitle: nil, accessory: .value, identifier: "updates.skipTitles")
        categoriesRow = YKSettingRow(
            symbol: "tag", title: YKText("Excluded categories"),
            subtitle: nil, accessory: .value, identifier: "updates.excludedCategories")
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = UILabel()
        header.text = YKText("Updates settings")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        skipRow.onActivate = { [weak self] in self?.showSkipTitles() }
        categoriesRow.onActivate = { [weak self] in self?.showExcludedCategories() }
        stack.addArrangedSubview(skipRow)
        stack.addArrangedSubview(categoriesRow)

        let background = YKSettingRow(
            symbol: "arrow.clockwise.icloud", title: YKText("Updates continue in background"),
            subtitle: Self.backgroundValue(preferences: preferences), accessory: .none,
            identifier: "updates.background")
        // A value row: it states what iOS does and offers no action of its own.
        background.setUnavailable(true)
        stack.addArrangedSubview(background)

        setFooter([YKSheetFooterButton.make(title: YKText("Close", key: "action_close"), style: .plain) {
            [weak self] in self?.dismissSheet()
        }])
        refreshRows()
    }

    private func refreshRows() {
        let skip = Set(preferences.strings(YKPref.updateMangaRestrictions, default: []))
            .intersection(Self.skipIDs)
        skipRow.setDetail(skip.isEmpty ? YKText("Off") : Self.countText(skip.count, one: "1 rule", many: "%d rules"))
        let excluded = preferences.strings(YKPref.updateCategoriesExclude, default: [])
        categoriesRow.setDetail(
            excluded.isEmpty ? YKText("None") : Self.countText(excluded.count, one: "1 category", many: "%d categories"))
    }

    private func showSkipTitles() {
        let sheet = YKUpdateSkipTitlesSheetController(
            selected: Set(preferences.strings(YKPref.updateMangaRestrictions, default: [])))
        sheet.onResult = { [weak self] result in
            guard let self, let result else { return }
            let others = self.preferences.strings(YKPref.updateMangaRestrictions, default: [])
                .filter { !Self.skipIDs.contains($0) }
            self.preferences.set(others + result.sorted(), for: YKPref.updateMangaRestrictions)
            self.refreshRows()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func showExcludedCategories() {
        let sheet = YKUpdateExcludedCategoriesSheetController(
            categories: categories,
            selected: Set(preferences.strings(YKPref.updateCategoriesExclude, default: [])))
        sheet.onResult = { [weak self] result in
            guard let self, let result else { return }
            self.preferences.set(result.sorted(), for: YKPref.updateCategoriesExclude)
            self.refreshRows()
        }
        YKSheetController.present(sheet, from: self)
    }

    /// The real background state: the app asks iOS for a refresh only when an interval is set.
    private static func backgroundValue(preferences: YKPreferences) -> String {
        let hours = preferences.int(YKPref.updateInterval, default: 0)
        guard hours > 0 else { return YKText("Off") }
        let title = YKSettingOptions.updateIntervals
            .first { $0.id == String(hours) }?
            .title
        return title.map { YKText($0) } ?? YKText("On")
    }

    private static func countText(_ count: Int, one: String, many: String) -> String {
        guard count != 1 else { return YKText(one) }
        let template = YKText(many).replacingOccurrences(of: "%d", with: "%@")
        return String(format: template, "\(count)" as NSString)
    }
}

/// Three title state switches, Cancel and OK. It returns the rules the user turned on.
final class YKUpdateSkipTitlesSheetController: YKResultSheetController<Set<String>> {
    private let options: [YKSettingOption]
    private var toggles: [String: YKToggle] = [:]

    init(selected: Set<String>) {
        options = YKSettingOptions.smartUpdateRestrictions.filter {
            YKUpdatesSettingsSheetController.skipIDs.contains($0.id)
        }
        super.init(nibName: nil, bundle: nil)
        for option in options {
            let toggle = YKToggle()
            toggle.isOn = selected.contains(option.id)
            toggle.accessibilityLabel = YKText(option.title)
            toggles[option.id] = toggle
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = UILabel()
        header.text = YKText("Skip updating titles")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        let body = UILabel()
        body.text = YKText("A global update skips a title that matches a rule you turn on.")
        body.font = YKFont.body(14)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        stack.addArrangedSubview(body)

        for option in options {
            guard let toggle = toggles[option.id] else { continue }
            stack.addArrangedSubview(YKToggleRow(title: YKText(option.title), toggle: toggle))
        }

        setFooter([
            YKSheetFooterButton.make(title: YKText("Cancel", key: "action_cancel"), style: .plain) {
                [weak self] in self?.dismissSheet()
            },
            YKSheetFooterButton.make(title: YKText("OK", key: "action_ok"), style: .primary) { [weak self] in
                guard let self else { return }
                self.finish(Set(self.toggles.filter { $0.value.isOn }.keys))
            },
        ])
    }
}

/// One check row per category, Cancel and OK. It returns the excluded category IDs.
final class YKUpdateExcludedCategoriesSheetController: YKResultSheetController<Set<String>> {
    private let categories: [YKCategory]
    private var rows: [String: YKChoiceRow] = [:]

    init(categories: [YKCategory], selected: Set<String>) {
        self.categories = categories
        super.init(nibName: nil, bundle: nil)
        let all = [YKCategory(id: YKUpdateRules.systemCategoryID, name: YKText("Default"), order: -1, sort: nil, ascending: nil)]
            + categories.sorted { $0.order == $1.order ? $0.name < $1.name : $0.order < $1.order }
        for category in all {
            let row = YKChoiceRow(kind: .check, title: category.name)
            row.isSelected = selected.contains(category.id)
            row.accessibilityIdentifier = "updates.category.\(category.id)"
            rows[category.id] = row
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        let header = UILabel()
        header.text = YKText("Excluded categories")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        let body = UILabel()
        body.text = YKText("A global update does not visit a title in an excluded category.")
        body.font = YKFont.body(14)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        stack.addArrangedSubview(body)

        let order = [YKUpdateRules.systemCategoryID] + categories
            .sorted { $0.order == $1.order ? $0.name < $1.name : $0.order < $1.order }
            .map(\.id)
        for id in order {
            guard let row = rows[id] else { continue }
            stack.addArrangedSubview(row)
        }

        setFooter([
            YKSheetFooterButton.make(title: YKText("Cancel", key: "action_cancel"), style: .plain) {
                [weak self] in self?.dismissSheet()
            },
            YKSheetFooterButton.make(title: YKText("OK", key: "action_ok"), style: .primary) { [weak self] in
                guard let self else { return }
                self.finish(Set(self.rows.filter { $0.value.isSelected }.keys))
            },
        ])
    }
}

/// A label and a toggle on one row: the title takes the free width, the toggle keeps 51 × 31 pt.
final class YKToggleRow: UIView {
    init(title: String, toggle: YKToggle) {
        super.init(frame: .zero)
        let label = UILabel()
        label.text = title
        label.font = YKFont.body(15)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textPrimary
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        toggle.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        addSubview(toggle)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            label.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -YKSpace.md),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

// MARK: - Sheet footer button

/// A footer button of a house sheet. `YKSheetController.setFooter` takes plain views.
@MainActor
enum YKSheetFooterButton {
    enum Style: Sendable { case plain, primary, destructive }

    static func make(
        title: String, style: Style, handler: @escaping @MainActor () -> Void
    ) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = YKRadius.control
        configuration.titleAlignment = .center
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: YKSpace.md, leading: YKSpace.sm, bottom: YKSpace.md, trailing: YKSpace.sm)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = YKFont.body(16, .semibold)
            return attributes
        }
        switch style {
        case .primary:
            configuration.baseBackgroundColor = YKTokens.accent
            configuration.baseForegroundColor = YKTokens.onAccent
        case .destructive:
            configuration.baseBackgroundColor = YKTokens.destructive.withAlphaComponent(0.12)
            configuration.baseForegroundColor = YKTokens.destructive
        case .plain:
            configuration.baseBackgroundColor = YKTokens.surface
            configuration.baseForegroundColor = YKTokens.textPrimary
        }
        let button = UIButton(configuration: configuration)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
        return button
    }
}

// MARK: - Nav pill

/// A grouped trailing control for a root top bar: one 44 pt capsule that holds 1 to 3 icon buttons.
/// `YKTopBar` gives every action its own circle, so the Updates and History roots group theirs here.
/// An active item takes an `accentSoft` disc behind the icon and an `accent` tint; a one-item pill
/// tints the whole capsule. Every button keeps a 44 × 44 pt target, a label and an optional value.
@MainActor
final class YKNavPill: UIView {
    struct Item {
        let symbol: String
        let label: String
        let identifier: String
        var isActive = false
        var value: String?
        let handler: @MainActor () -> Void
    }

    private let capsule = UIView()
    private let stack = UIStackView()
    private(set) var buttons: [UIControl] = []
    private var signature: [String] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        capsule.isUserInteractionEnabled = false
        capsule.layer.borderWidth = 1
        capsule.layer.cornerCurve = .continuous
        capsule.translatesAutoresizingMaskIntoConstraints = false
        addSubview(capsule)

        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            capsule.topAnchor.constraint(equalTo: topAnchor),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) {
            (pill: YKNavPill, _) in pill.applyColors()
        }
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = capsule.bounds.height / 2
    }

    /// Replaces the buttons. A rebuild drops the old controls, so an unchanged set keeps its controls,
    /// its VoiceOver focus and the menu anchors that point at them.
    func setItems(_ items: [Item]) {
        let next = items.map { "\($0.identifier)|\($0.symbol)|\($0.isActive)|\($0.value ?? "")" }
        guard next != signature else { return }
        signature = next
        for button in buttons { button.removeFromSuperview() }
        buttons = items.map { item in
            let button = YKNavPillButton(item: item)
            stack.addArrangedSubview(button)
            return button
        }
        applyColors()
    }

    private var singleActiveItem: Bool {
        buttons.count == 1 && (stack.arrangedSubviews.first as? YKNavPillButton)?.isActive == true
    }

    private func applyColors() {
        capsule.backgroundColor = singleActiveItem ? YKTokens.accentSoft : YKTokens.surface
        let ring = singleActiveItem ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
        capsule.layer.borderColor = ring.resolvedColor(with: traitCollection).cgColor
    }
}

/// One 44 × 44 pt icon inside a `YKNavPill`.
private final class YKNavPillButton: UIControl {
    let isActive: Bool
    private let disc = UIView()
    private let icon = UIImageView()

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }

    init(item: YKNavPill.Item) {
        isActive = item.isActive
        super.init(frame: .zero)
        disc.isUserInteractionEnabled = false
        disc.layer.cornerRadius = 12
        disc.layer.cornerCurve = .continuous
        disc.translatesAutoresizingMaskIntoConstraints = false
        addSubview(disc)

        icon.image = YKImage.named(
            item.symbol, configuration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            disc.widthAnchor.constraint(equalToConstant: 36),
            disc.heightAnchor.constraint(equalToConstant: 36),
            disc.centerXAnchor.constraint(equalTo: centerXAnchor),
            disc.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        disc.isHidden = !item.isActive
        icon.tintColor = item.isActive ? YKTokens.accent : YKTokens.textPrimary
        disc.backgroundColor = YKTokens.accentSoft

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = item.label
        accessibilityValue = item.value
        accessibilityIdentifier = "topbar.\(item.identifier)"
        addAction(UIAction { _ in item.handler() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
