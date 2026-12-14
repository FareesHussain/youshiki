import UIKit

// MARK: - Downloads queue

/// Downloads queue (P84–P94 UI). Rows show real state, real page counts and real errors.
/// One nav pill holds Settings and More. The header block holds the background banner, the Recently
/// Downloaded row, the Resume/Pause pill and the Concurrent downloads pill. The queue lists only work
/// that is not finished; finished chapters live under Recently Downloaded.
final class YKDownloadsViewController: YKViewController {
    /// One row of the header block above the queue.
    private enum HeaderRow: Int {
        case banner
        case recentlyDownloaded
        case pills
    }

    private static let bannerDismissedKey = "download_banner_dismissed"

    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)

    private var headerRows: [HeaderRow] = []
    private var queue: [YKDownloadJob] = []
    private var lastQueue: [YKDownloadJob] = []
    private var downloadedChapters = 0
    private var refreshWork: Task<Void, Never>?
    private var showedLoadError = false

    private var speedSample: (chapterID: String, pages: Int, time: TimeInterval)?
    private var pagesPerSecond: Double?
    private weak var queueHeader: YKDownloadQueueHeader?
    private var pillBackdrop: UIView?
    private var pillButtons: [YKIconButton] = []

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()

        table.dataSource = self
        table.delegate = self
        // Mihon `DownloadHolder.setDragHandleView`: the queue order is the user's.
        table.dragDelegate = self
        table.dropDelegate = self
        table.dragInteractionEnabled = true
        table.backgroundColor = YKTokens.background
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 96
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 36
        table.showsVerticalScrollIndicator = false
        table.contentInsetAdjustmentBehavior = .always
        table.disableOverscroll()
        table.register(YKDownloadCell.self, forCellReuseIdentifier: YKDownloadCell.reuseIdentifier)
        table.register(YKDownloadBannerCell.self, forCellReuseIdentifier: YKDownloadBannerCell.reuseIdentifier)
        table.register(YKDownloadLinkCell.self, forCellReuseIdentifier: YKDownloadLinkCell.reuseIdentifier)
        table.register(YKDownloadPillsCell.self, forCellReuseIdentifier: YKDownloadPillsCell.reuseIdentifier)
        table.register(YKDownloadFaceCell.self, forCellReuseIdentifier: YKDownloadFaceCell.reuseIdentifier)
        table.tableFooterView = UIView()
        primaryScrollView = table

        installTopBar(YKTopBar(
            style: .pushed,
            title: YKText("Downloads", key: "pref_category_downloads")))
        installTopBarActions()

        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        NotificationCenter.default.addObserver(
            self, selector: #selector(downloadsChanged), name: .ykDownloadsChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(willEnterForeground), name: UIApplication.willEnterForegroundNotification,
            object: nil)

        rebuildHeaderRows()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        rebuildHeaderRows()
        // The concurrent limit and the banner state can change on the settings screen.
        if let row = headerRows.firstIndex(of: .pills) {
            table.reloadRows(at: [IndexPath(row: row, section: 0)], with: .none)
        }
        Task { @MainActor in
            await context.downloads.foreground()
            await loadJobs()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutTopBarPill()
    }

    @objc private func downloadsChanged() {
        guard isViewLoaded, view.window != nil else { return }
        refreshWork?.cancel()
        refreshWork = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            await self?.loadJobs()
        }
    }

    @objc private func willEnterForeground() {
        guard isViewLoaded, view.window != nil else { return }
        Task { @MainActor in
            await context.downloads.foreground()
            await loadJobs()
        }
    }

    // MARK: Top bar

    /// Sort, Settings and More sit in one capsule, as the reference app draws them. Mihon shows the
    /// sort action only while the queue has work.
    private func installTopBarActions() {
        guard let bar = topBar else { return }
        var actions: [YKTopBar.Action] = []
        if !queue.isEmpty {
            actions.append(
                YKTopBar.Action(
                    id: "sort", symbol: "arrow.up.arrow.down",
                    label: YKText("Sort", key: "action_sort")
                ) { [weak self] in
                    self?.presentSortMenu()
                })
        }
        actions.append(
            YKTopBar.Action(id: "settings", symbol: "gearshape", label: YKText("Settings")) { [weak self] in
                guard let self else { return }
                YKSettingsNavigation.push(.group(.downloads), from: self, context: self.context)
            })
        actions.append(
            YKTopBar.Action(id: "more", symbol: "ellipsis", label: YKText("More")) { [weak self] in
                self?.presentOverflow()
            })
        bar.actions = actions
        // A rebuilt action stack leaves the old capsule behind, so paint a fresh one.
        pillBackdrop?.removeFromSuperview()
        pillBackdrop = nil
        pillButtons = []
        styleTopBarPill()
    }

    /// ponytail: `YKTopBar` draws one 44 pt disc per action. Clear the discs and paint one capsule
    /// behind them. Move the capsule into `YKTopBar` when it gains a grouped action.
    private func styleTopBarPill() {
        guard let bar = topBar, pillBackdrop == nil else { return }
        let buttons = bar.iconButtons.filter { $0.accessibilityIdentifier != "topbar.back" }
        guard buttons.count > 1 else { return }
        for button in buttons {
            button.discView?.backgroundColor = .clear
            button.discView?.layer.borderWidth = 0
        }
        let backdrop = UIView()
        backdrop.isUserInteractionEnabled = false
        backdrop.backgroundColor = YKTokens.surface
        backdrop.layer.cornerRadius = YKTopBar.rowHeight / 2
        backdrop.layer.borderWidth = 1
        backdrop.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        backdrop.frame = bar.bounds
        bar.insertSubview(backdrop, at: 0)
        pillBackdrop = backdrop
        pillButtons = buttons
        // Size the capsule to the button union now, not on the first layout pass.
        bar.layoutIfNeeded()
        layoutTopBarPill()
    }

    private func layoutTopBarPill() {
        guard let bar = topBar, let backdrop = pillBackdrop, pillButtons.count > 1 else { return }
        backdrop.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        let frames = pillButtons.map { bar.convert($0.bounds, from: $0) }
        guard let first = frames.first else { return }
        let union = frames.dropFirst().reduce(first) { $0.union($1) }
        guard union.width > 1 else { return }
        backdrop.frame = union
    }

    /// Mihon `DownloadQueueScreen` sort menu. Each entry puts the whole queue in that order through the
    /// manager, so the list and the run order agree. `YKMenu` has no nesting, so each row names its order.
    private func presentSortMenu() {
        guard let topBar, let anchor = topBar.actionButton(id: "sort") else { return }
        let byUpload = YKText("By upload date", key: "action_order_by_upload_date")
        let byNumber = YKText("By chapter number", key: "action_order_by_chapter_number")
        let sorts: [(String, (YKDownloadJob, YKDownloadJob) -> Bool)] = [
            ("\(byUpload) · \(YKText("Newest", key: "action_newest"))",
             { ($0.chapter.uploadedAt ?? .distantPast) > ($1.chapter.uploadedAt ?? .distantPast) }),
            ("\(byUpload) · \(YKText("Oldest", key: "action_oldest"))",
             { ($0.chapter.uploadedAt ?? .distantFuture) < ($1.chapter.uploadedAt ?? .distantFuture) }),
            ("\(byNumber) · \(YKText("Ascending", key: "action_asc"))",
             { $0.chapter.number < $1.chapter.number }),
            ("\(byNumber) · \(YKText("Descending", key: "action_desc"))",
             { $0.chapter.number > $1.chapter.number }),
        ]
        let items = sorts.map { title, before in
            YKMenuItem(title, icon: UIImage(systemName: "arrow.up.arrow.down")) { [weak self] in
                self?.applyQueueSort(orderedBefore: before)
            }
        }
        _ = YKMenu.present(items, from: anchor)
    }

    /// Puts the visible queue in the given order, through the manager so the run order follows.
    private func applyQueueSort(orderedBefore: (YKDownloadJob, YKDownloadJob) -> Bool) {
        // `sorted` is not stable, so a tie keeps the queue's own order.
        let ids = queue.enumerated()
            .sorted { lhs, rhs in
                if orderedBefore(lhs.element, rhs.element) { return true }
                if orderedBefore(rhs.element, lhs.element) { return false }
                return lhs.offset < rhs.offset
            }
            .map { $0.element.id }
        guard !ids.isEmpty else { return }
        Task { @MainActor in
            do {
                try await context.downloads.reorder(chapterIDs: ids)
            } catch {
                showError(error)
            }
            await loadJobs()
        }
    }

    private func presentOverflow() {
        guard let topBar else { return }
        let items = [
            YKMenuItem(YKText("Resume all"), icon: UIImage(systemName: "play")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.resume()
                    await self?.loadJobs()
                }
            },
            YKMenuItem(YKText("Retry failed"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    let failed = (try? await self.context.downloads.jobs())?.filter { $0.status == .failed } ?? []
                    for job in failed { try? await self.context.downloads.retry(jobID: job.id) }
                    await self.loadJobs()
                }
            },
            YKMenuItem(YKText("Cancel all", key: "action_cancel_all"), icon: UIImage(systemName: "xmark"), isDestructive: true) { [weak self] in
                self?.confirmClearQueue()
            },
        ]
        _ = YKMenu.present(items, from: topBar.actionButton(id: "more") ?? topBar)
    }

    private func confirmClearQueue() {
        _ = YKAlert.present(
            title: YKText("Cancel all downloads?"),
            message: YKText("Queued and partial chapters are removed. Completed downloads stay."),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Cancel all", key: "action_cancel_all"), style: .destructive) { [weak self] in
                    Task { @MainActor in
                        guard let self else { return }
                        let ids = (try? await self.context.downloads.jobs())?
                            .filter { $0.status != .complete }.map(\.id) ?? []
                        try? await self.context.downloads.cancelQueued(chapterIDs: ids)
                        await self.loadJobs()
                    }
                },
            ],
            from: view
        )
    }

    // MARK: Header rows

    private func rebuildHeaderRows() {
        var rows: [HeaderRow] = []
        if !context.preferences.bool(Self.bannerDismissedKey) { rows.append(.banner) }
        rows.append(.recentlyDownloaded)
        rows.append(.pills)
        guard rows != headerRows, isViewLoaded else {
            headerRows = rows
            return
        }
        headerRows = rows
        table.reloadSections(IndexSet(integer: 0), with: YKMotion.reduceMotion ? .none : .automatic)
    }

    private func dismissBanner() {
        context.preferences.set(true, for: Self.bannerDismissedKey)
        rebuildHeaderRows()
    }

    private func concurrentLimit() -> Int {
        min(10, max(1, context.preferences.int(YKPref.parallelSources, default: 5)))
    }

    // MARK: Data

    private func loadJobs() async {
        do {
            let jobs = try await context.downloads.jobs()
            apply(jobs)
            if !showedLoadError, let message = context.downloads.loadError {
                showedLoadError = true
                showMessage(message)
            }
        } catch {
            queue = []
            lastQueue = []
            installTopBarActions()
            table.reloadData()
            showError(error)
        }
    }

    private func apply(_ jobs: [YKDownloadJob]) {
        let next = jobs.filter { $0.status != .complete }
        let nextDownloaded = jobs.count - next.count
        let previousIDs = lastQueue.map(\.id)
        let nextIDs = next.map(\.id)
        let wasRunning = lastQueue.contains { $0.status == .downloading }
        let downloadedChanged = nextDownloaded != downloadedChapters
        let wasEmpty = queue.isEmpty

        queue = next
        downloadedChapters = nextDownloaded
        updateSpeed()

        // The sort action belongs to a queue with work; reinstall the bar when that changes.
        if wasEmpty != queue.isEmpty { installTopBarActions() }

        // Content-only changes reload their rows; identity/order changes batch-update so a
        // finished job leaves and a reorder glides. Any mismatch (empty face, duplicate ids,
        // view off-screen) falls back to a plain section reload — a miscounted batch crashes.
        let changedRows = next.indices.filter { index in
            guard let previous = lastQueue.first(where: { $0.id == next[index].id }) else { return false }
            return previous != next[index]
        }
        if YKMotion.reduceMotion || previousIDs.isEmpty || nextIDs.isEmpty
            || Set(previousIDs).count != previousIDs.count || Set(nextIDs).count != nextIDs.count {
            if nextIDs != previousIDs {
                table.reloadSections(IndexSet(integer: 1), with: .none)
            } else if !changedRows.isEmpty {
                table.reloadRows(at: changedRows.map { IndexPath(row: $0, section: 1) }, with: .none)
            }
        } else if nextIDs == previousIDs {
            if !changedRows.isEmpty {
                table.reloadRows(at: changedRows.map { IndexPath(row: $0, section: 1) }, with: .automatic)
            }
        } else {
            let newSet = Set(nextIDs)
            let oldSet = Set(previousIDs)
            let deletes = previousIDs.indices.filter { !newSet.contains(previousIDs[$0]) }
            let inserts = nextIDs.indices.filter { !oldSet.contains(nextIDs[$0]) }
            let moves: [(from: Int, to: Int)] = previousIDs.indices.compactMap { old in
                guard let new = nextIDs.firstIndex(of: previousIDs[old]), new != old else { return nil }
                return (old, new)
            }
            // Moves mixed with inserts/deletes have index-space rules that are easy to
            // miscount; a pure reorder (or pure insert/delete) is the only safe batch.
            let mixesMoves = !moves.isEmpty && (!deletes.isEmpty || !inserts.isEmpty)
            if !mixesMoves, previousIDs.count - deletes.count + inserts.count == nextIDs.count {
                table.performBatchUpdates({
                    if !deletes.isEmpty {
                        table.deleteRows(at: deletes.map { IndexPath(row: $0, section: 1) }, with: .automatic)
                    }
                    if !inserts.isEmpty {
                        table.insertRows(at: inserts.map { IndexPath(row: $0, section: 1) }, with: .automatic)
                    }
                    for move in moves {
                        table.moveRow(at: IndexPath(row: move.from, section: 1),
                                      to: IndexPath(row: move.to, section: 1))
                    }
                }, completion: { [weak self] _ in
                    guard let self, !changedRows.isEmpty else { return }
                    let rows = changedRows.filter { $0 < self.queue.count }
                        .map { IndexPath(row: $0, section: 1) }
                    if !rows.isEmpty { self.table.reloadRows(at: rows, with: .none) }
                })
            } else {
                table.reloadSections(IndexSet(integer: 1), with: .automatic)
            }
        }
        lastQueue = next

        if wasRunning != isRunning, let row = headerRows.firstIndex(of: .pills) {
            table.reloadRows(at: [IndexPath(row: row, section: 0)], with: .none)
        }
        if downloadedChanged, let row = headerRows.firstIndex(of: .recentlyDownloaded) {
            table.reloadRows(at: [IndexPath(row: row, section: 0)], with: .none)
        }
        queueHeader?.configure(title: queueTitle, subtitle: queueSubtitle)
    }

    /// Pages per second of the running chapter. The manager reports page counts, never bytes.
    private func updateSpeed() {
        let now = Date.timeIntervalSinceReferenceDate
        guard let job = queue.first(where: { $0.status == .downloading }) else {
            speedSample = nil
            pagesPerSecond = nil
            return
        }
        guard let sample = speedSample, sample.chapterID == job.id else {
            speedSample = (job.id, job.completedPages, now)
            pagesPerSecond = nil
            return
        }
        let seconds = now - sample.time
        // A stalled chapter keeps no old speed on screen.
        if seconds >= 5 {
            speedSample = (job.id, job.completedPages, now)
            pagesPerSecond = nil
            return
        }
        guard seconds >= 0.4 else { return }
        let pages = job.completedPages - sample.pages
        guard pages > 0 else { return }
        pagesPerSecond = Double(pages) / seconds
        speedSample = (job.id, job.completedPages, now)
    }

    private var isRunning: Bool { queue.contains { $0.status == .downloading } }

    private var queueTitle: String {
        let running = queue.filter { $0.status == .downloading }.count
        guard running > 0 else { return YKText("Download queue") }
        return "\(YKText("Downloading", key: "ext_downloading")) \(running) of \(queue.count)"
    }

    private var queueSubtitle: String? {
        var parts: [String] = []
        if context.downloads.isPaused { parts.append(YKText("Paused", key: "paused")) }
        if let reason = context.downloads.blockedReason { parts.append(reason) }
        if let pagesPerSecond, isRunning {
            let value = pagesPerSecond >= 10
                ? String(format: "%.0f", pagesPerSecond)
                : String(format: "%.1f", pagesPerSecond)
            parts.append(value + " " + YKText("pages/s"))
        }
        if parts.isEmpty, !isRunning, !queue.isEmpty {
            parts.append("\(queue.count) " + YKText("waiting"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: Row actions

    private func presentActions(for job: YKDownloadJob, from source: UIView) {
        var items: [YKMenuItem] = []
        switch job.status {
        case .downloading:
            items.append(YKMenuItem(YKText("Start downloading now", key: "action_start_downloading_now"), icon: UIImage(systemName: "arrow.down")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.prioritize(jobID: job.id)
                    await self?.loadJobs()
                }
            })
            items.append(YKMenuItem(YKText("Pause", key: "action_pause"), icon: UIImage(systemName: "pause")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.pause()
                    await self?.loadJobs()
                }
            })
        case .queued:
            items.append(YKMenuItem(YKText("Start downloading now", key: "action_start_downloading_now"), icon: UIImage(systemName: "arrow.down")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.prioritize(jobID: job.id)
                    await self?.loadJobs()
                }
            })
        case .paused:
            items.append(YKMenuItem(YKText("Resume", key: "action_resume"), icon: UIImage(systemName: "play")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.retry(jobID: job.id)
                    await self?.loadJobs()
                }
            })
        case .failed:
            items.append(YKMenuItem(YKText("Retry", key: "action_retry"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                Task { @MainActor in
                    try? await self?.context.downloads.retry(jobID: job.id)
                    await self?.loadJobs()
                }
            })
        case .complete:
            break
        }
        items.append(YKMenuItem(YKText("Cancel", key: "action_cancel"), icon: UIImage(systemName: "xmark"), isDestructive: true) { [weak self] in
            Task { @MainActor in
                try? await self?.context.downloads.cancel(jobID: job.id)
                await self?.loadJobs()
            }
        })
        _ = YKMenu.present(items, from: source)
    }

    private func showError(_ error: Error) {
        showMessage(error.localizedDescription)
    }

    private func showMessage(_ message: String) {
        _ = YKAlert.present(
            title: YKText("Download error", key: "download_notifier_title_error"),
            message: message,
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
            from: view
        )
    }
}

// MARK: - Table

extension YKDownloadsViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        2
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? headerRows.count : max(queue.count, 1)
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        // The empty face gets what the header rows leave, so it centres on screen.
        guard indexPath.section == 1, queue.isEmpty else { return UITableView.automaticDimension }
        return max(240, tableView.bounds.height - CGFloat(headerRows.count) * 60)
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section == 1, !queue.isEmpty else { return nil }
        let header = YKDownloadQueueHeader()
        header.configure(title: queueTitle, subtitle: queueSubtitle)
        queueHeader = header
        return header
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        section == 1 && !queue.isEmpty ? UITableView.automaticDimension : 0
    }

    func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? {
        guard indexPath.section == 0, headerRows.indices.contains(indexPath.row),
              headerRows[indexPath.row] == .recentlyDownloaded else { return nil }
        return indexPath
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        navigationController?.pushViewController(YKDownloadedViewController(context: context), animated: true)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            switch headerRows[indexPath.row] {
            case .banner:
                let cell = tableView.dequeueReusableCell(
                    withIdentifier: YKDownloadBannerCell.reuseIdentifier, for: indexPath) as! YKDownloadBannerCell
                cell.configure(onClose: { [weak self] in self?.dismissBanner() })
                return cell
            case .recentlyDownloaded:
                let cell = tableView.dequeueReusableCell(
                    withIdentifier: YKDownloadLinkCell.reuseIdentifier, for: indexPath) as! YKDownloadLinkCell
                cell.configure(count: downloadedChapters)
                return cell
            case .pills:
                let cell = tableView.dequeueReusableCell(
                    withIdentifier: YKDownloadPillsCell.reuseIdentifier, for: indexPath) as! YKDownloadPillsCell
                cell.configure(
                    running: isRunning,
                    concurrent: concurrentLimit(),
                    onToggle: { [weak self] in self?.toggleQueue() },
                    onConcurrent: { [weak self] in
                        guard let self else { return }
                        YKSettingsNavigation.push(.group(.downloads), from: self, context: self.context)
                    })
                return cell
            }
        }

        guard !queue.isEmpty else {
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKDownloadFaceCell.reuseIdentifier, for: indexPath) as! YKDownloadFaceCell
            cell.configure(title: YKText("No Downloads"))
            return cell
        }

        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKDownloadCell.reuseIdentifier, for: indexPath) as! YKDownloadCell
        let job = queue[indexPath.row]
        cell.configure(
            job: job,
            context: context,
            pagesPerSecond: pagesPerSecond,
            onActions: { [weak self, weak cell] in
                guard let self, let cell else { return }
                self.presentActions(for: job, from: cell.actionButton)
            }
        )
        cell.accessibilityCustomActions = queueActions(for: indexPath.row)
        return cell
    }

    /// Mihon's queue order is drag-only; VoiceOver needs the same order through the rotor.
    private func queueActions(for row: Int) -> [UIAccessibilityCustomAction] {
        [
            UIAccessibilityCustomAction(name: YKText("Move up", key: "action_move_up")) { [weak self] _ in
                guard let self, row > 0 else { return false }
                self.moveQueueRow(from: row, to: row - 1)
                return true
            },
            UIAccessibilityCustomAction(name: YKText("Move down", key: "action_move_down")) { [weak self] _ in
                guard let self, row < self.queue.count - 1 else { return false }
                self.moveQueueRow(from: row, to: row + 1)
                return true
            },
        ]
    }

    private func moveQueueRow(from: Int, to: Int) {
        guard queue.indices.contains(from), queue.indices.contains(to) else { return }
        var ids = queue.map(\.id)
        ids.swapAt(from, to)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.downloads.reorder(chapterIDs: ids)
            } catch {
                self.showError(error)
            }
            await self.loadJobs()
        }
    }

    private func toggleQueue() {
        Task { @MainActor in
            do {
                if isRunning {
                    try await context.downloads.pause()
                } else {
                    try await context.downloads.resume()
                }
                await loadJobs()
            } catch {
                showError(error)
            }
        }
    }
}

// MARK: - Queue order

extension YKDownloadsViewController: UITableViewDragDelegate, UITableViewDropDelegate {
    func tableView(_ tableView: UITableView, itemsForBeginning session: UIDragSession,
                   at indexPath: IndexPath) -> [UIDragItem] {
        guard indexPath.section == 1, queue.indices.contains(indexPath.row) else { return [] }
        let job = queue[indexPath.row]
        let item = UIDragItem(itemProvider: NSItemProvider(object: job.id as NSString))
        item.localObject = job.id
        return [item]
    }

    func tableView(_ tableView: UITableView, canHandle session: UIDropSession) -> Bool {
        session.localDragSession != nil && session.items.contains { $0.localObject is String }
    }

    func tableView(_ tableView: UITableView, dropSessionDidUpdate session: UIDropSession,
                   withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
        guard session.localDragSession != nil, destinationIndexPath?.section == 1 else {
            return UITableViewDropProposal(operation: .cancel)
        }
        return UITableViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func tableView(_ tableView: UITableView, performDropWith coordinator: UITableViewDropCoordinator) {
        guard let row = coordinator.items.first,
              let movedID = row.dragItem.localObject as? String,
              let from = queue.firstIndex(where: { $0.id == movedID })
        else { return }
        var ids = queue.map(\.id)
        let destination = coordinator.destinationIndexPath?.row ?? ids.count
        ids.remove(at: from)
        ids.insert(movedID, at: min(max(destination, 0), ids.count))
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.downloads.reorder(chapterIDs: ids)
            } catch {
                self.showError(error)
            }
            await self.loadJobs()
        }
    }
}

// MARK: - Queue header

/// The queue title and its live line: the blocked reason and the download speed.
final class YKDownloadQueueHeader: UIView {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    init() {
        super.init(frame: .zero)
        backgroundColor = YKTokens.background

        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textTertiary
        subtitleLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, subtitle: String?) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = (subtitle ?? "").isEmpty
    }
}

// MARK: - Banner cell

/// The background download banner. The close button dismisses it for good.
final class YKDownloadBannerCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadBannerCell"

    private let card = UIView()
    private let bannerLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private var onClose: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        isAccessibilityElement = false

        card.backgroundColor = YKTokens.surfaceRaised
        card.layer.cornerRadius = YKRadius.control
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false

        bannerLabel.text = YKText("Downloads keep running when you leave the app. iOS can pause them.")
        bannerLabel.font = YKFont.caption(13)
        bannerLabel.adjustsFontForContentSizeCategory = true
        bannerLabel.textColor = YKTokens.textSecondary
        bannerLabel.numberOfLines = 0
        bannerLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.setImage(YKImage.named("xmark", configuration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)), for: .normal)
        closeButton.tintColor = YKTokens.textSecondary
        closeButton.accessibilityLabel = YKText("Close")
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(card)
        card.addSubview(bannerLabel)
        card.addSubview(closeButton)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.xs),

            bannerLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            bannerLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            bannerLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            bannerLabel.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -YKSpace.sm),

            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.xs),
            closeButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            closeButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onClose = nil
    }

    func configure(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    @objc private func close() {
        onClose?()
    }
}

// MARK: - Recently downloaded row

/// Pushes the downloaded list. The row shows how many chapters wait there.
final class YKDownloadLinkCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadLinkCell"

    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let chevron = UIImageView()
    private let card = UIView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityTraits = .button

        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.control
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = YKText("Recently Downloaded")
        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        countLabel.font = YKFont.caption(13)
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = YKTokens.textTertiary
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        chevron.image = YKImage.named("chevron.right", configuration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        chevron.tintColor = YKTokens.textTertiary
        chevron.contentMode = .center
        chevron.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(card)
        card.addSubview(titleLabel)
        card.addSubview(countLabel)
        card.addSubview(chevron)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.xs),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.xs),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),

            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            titleLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -YKSpace.sm),

            countLabel.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -6),

            chevron.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 20),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(count: Int) {
        countLabel.text = count > 0 ? "\(count)" : nil
        countLabel.isHidden = count == 0
        accessibilityLabel = YKText("Recently Downloaded")
        accessibilityValue = count > 0 ? "\(count) " + YKText("chapters") : nil
    }
}

// MARK: - Pills cell

/// The Resume/Pause pill and the Concurrent downloads pill.
final class YKDownloadPillsCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadPillsCell"

    private let togglePill = YKDownloadPillButton()
    private let concurrentPill = YKDownloadPillButton()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        isAccessibilityElement = false

        togglePill.addTarget(self, action: #selector(runToggle), for: .touchUpInside)
        concurrentPill.addTarget(self, action: #selector(runConcurrent), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [togglePill, concurrentPill])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.xs),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.xs),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var onToggle: (@MainActor () -> Void)?
    private var onConcurrent: (@MainActor () -> Void)?

    func configure(
        running: Bool,
        concurrent: Int,
        onToggle: @escaping @MainActor () -> Void,
        onConcurrent: @escaping @MainActor () -> Void
    ) {
        self.onToggle = onToggle
        self.onConcurrent = onConcurrent
        togglePill.setTitle(
            running ? YKText("Pause", key: "action_pause") : YKText("Resume", key: "action_resume"),
            symbol: running ? "pause.fill" : "play.fill")
        concurrentPill.setTitle("\(YKText("Concurrent downloads")): \(concurrent)", symbol: nil)
        concurrentPill.accessibilityHint = YKText("Opens the download settings")
    }

    @objc private func runToggle() {
        onToggle?()
    }

    @objc private func runConcurrent() {
        onConcurrent?()
    }
}

/// A capsule pill with one line of text and an optional leading icon. The hit target is 44 pt tall.
final class YKDownloadPillButton: UIControl {
    private static let capsuleHeight: CGFloat = 34

    private let capsule = UIView()
    private let iconView = UIImageView()
    private let label = UILabel()
    private var iconWidth: NSLayoutConstraint!
    private var iconGap: NSLayoutConstraint!

    override var isHighlighted: Bool {
        didSet {
            let scale: CGFloat = isHighlighted ? 0.94 : 1
            if YKMotion.reduceMotion {
                capsule.transform = CGAffineTransform(scaleX: scale, y: scale)
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0,
                               options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.capsule.transform = CGAffineTransform(scaleX: scale, y: scale)
                }
            }
        }
    }

    init() {
        super.init(frame: .zero)
        capsule.backgroundColor = YKTokens.surface
        capsule.layer.cornerRadius = Self.capsuleHeight / 2
        capsule.layer.borderWidth = 1
        capsule.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        capsule.isUserInteractionEnabled = false
        capsule.translatesAutoresizingMaskIntoConstraints = false

        iconView.contentMode = .center
        iconView.tintColor = YKTokens.textPrimary
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = YKFont.body(14, .medium)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textPrimary
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(capsule)
        capsule.addSubview(iconView)
        capsule.addSubview(label)
        iconWidth = iconView.widthAnchor.constraint(equalToConstant: 0)
        iconGap = label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 0)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.centerYAnchor.constraint(equalTo: centerYAnchor),
            capsule.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.capsuleHeight),
            capsule.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            capsule.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),

            iconView.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: capsule.centerYAnchor),
            iconWidth,
            iconGap,
            label.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: capsule.topAnchor, constant: 8),
            label.bottomAnchor.constraint(equalTo: capsule.bottomAnchor, constant: -8),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) {
            (pill: YKDownloadPillButton, _) in
            pill.capsule.layer.borderColor = YKTokens.separator.resolvedColor(with: pill.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = capsule.bounds.height / 2
    }

    func setTitle(_ title: String, symbol: String?) {
        label.text = title
        accessibilityLabel = title
        if let symbol {
            iconView.image = YKImage.named(
                symbol, configuration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
            iconWidth.constant = 18
            iconGap.constant = YKSpace.sm
        } else {
            iconView.image = nil
            iconWidth.constant = 0
            iconGap.constant = 0
        }
    }
}

// MARK: - Face empty state

/// The empty state of both download screens. One stable face; the delegate gives the row the
/// remaining table height so the stack centres in it.
final class YKDownloadFaceCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadFaceCell"

    private static let faces = ["(˘･_･˘)", "ಥ_ಥ", "Σ(ಠ_ಠ)", "(⋟﹏⋞)", "(￣▽￣)", "(・_・)"]

    private let faceLabel = UILabel()
    private let titleLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private var onAction: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear

        faceLabel.font = UIFontMetrics(forTextStyle: .title2)
            .scaledFont(for: .systemFont(ofSize: 26, weight: .regular))
        faceLabel.adjustsFontForContentSizeCategory = true
        faceLabel.textColor = YKTokens.textTertiary
        faceLabel.textAlignment = .center
        faceLabel.isAccessibilityElement = false
        faceLabel.accessibilityElementsHidden = true

        titleLabel.font = YKFont.body(17, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header

        actionButton.titleLabel?.font = YKFont.body(16, .semibold)
        actionButton.titleLabel?.adjustsFontForContentSizeCategory = true
        actionButton.setTitleColor(YKTokens.accent, for: .normal)
        actionButton.addTarget(self, action: #selector(runAction), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true

        let stack = UIStackView(arrangedSubviews: [faceLabel, titleLabel, actionButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = YKSpace.md
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 56),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -56),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onAction = nil
    }

    func configure(title: String, actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        // One stable face per screen; a random pick flickers on every cell reuse.
        faceLabel.text = Self.faces[0]
        titleLabel.text = title
        actionButton.setTitle(actionTitle, for: .normal)
        actionButton.isHidden = actionTitle == nil
        self.onAction = onAction
    }

    @objc private func runAction() {
        onAction?()
    }
}

// MARK: - Queue cell

private final class YKDownloadCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadCell"

    private let cover = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusLabel = UILabel()
    private let progressBar = YKDownloadProgressBar()
    private let statusIcon = UIImageView()
    private(set) var actionButton = UIButton(type: .system)
    private var coverTask: Task<Void, Never>?
    private var onActions: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        isAccessibilityElement = false

        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 8
        cover.layer.borderWidth = 1
        cover.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        cover.backgroundColor = YKTokens.surfaceRaised
        cover.isAccessibilityElement = false
        cover.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 2

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.textAlignment = .left
        statusLabel.numberOfLines = 2

        statusIcon.contentMode = .center
        statusIcon.isAccessibilityElement = false
        statusIcon.setContentHuggingPriority(.required, for: .horizontal)

        actionButton.tintColor = YKTokens.textSecondary
        actionButton.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(pointSize: 17, weight: .regular), forImageIn: .normal)
        actionButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        actionButton.accessibilityLabel = YKText("Download actions")
        actionButton.addTarget(self, action: #selector(runActions), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false

        // One VoiceOver element per row: the title carries chapter + status as its value.
        // The ellipsis stays separate; Move up/down ride along as custom actions on the cell.
        titleLabel.isAccessibilityElement = true
        subtitleLabel.isAccessibilityElement = false
        statusLabel.isAccessibilityElement = false
        contentView.accessibilityElements = [titleLabel, actionButton]

        // Status sits under the subtitle, so a long title keeps its own row.
        let statusRow = UIStackView(arrangedSubviews: [statusIcon, statusLabel])
        statusRow.axis = .horizontal
        statusRow.alignment = .center
        statusRow.spacing = 8

        let text = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel, statusRow, progressBar])
        text.axis = .vertical
        text.spacing = 4
        text.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(cover)
        contentView.addSubview(text)
        contentView.addSubview(actionButton)

        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 46),
            cover.heightAnchor.constraint(equalToConstant: 64),
            cover.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 12),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -12),

            actionButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            actionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actionButton.widthAnchor.constraint(equalToConstant: 44),
            actionButton.heightAnchor.constraint(equalToConstant: 44),

            text.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 14),
            text.trailingAnchor.constraint(equalTo: actionButton.leadingAnchor, constant: -YKSpace.sm),
            text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            progressBar.heightAnchor.constraint(equalToConstant: 4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverTask?.cancel()
        coverTask = nil
        cover.layer.removeAllAnimations()
        cover.image = Self.placeholder
        progressBar.resetForReuse()
        onActions = nil
    }

    /// `pagesPerSecond` is the queue header's sample; nil until a sample exists.
    func configure(
        job: YKDownloadJob,
        context: YKAppContext,
        pagesPerSecond: Double? = nil,
        onActions: @escaping () -> Void
    ) {
        self.onActions = onActions
        titleLabel.text = job.manga.title
        actionButton.accessibilityLabel = YKText("Download actions") + " - " + job.manga.title
        subtitleLabel.text = job.chapter.name

        let percent = job.totalPages > 0
            ? "\(Int((Double(job.completedPages) / Double(job.totalPages) * 100).rounded()))%"
            : nil
        // Mihon's queue row carries the page count, so a chapter shows how far it has got even
        // when the bar is short.
        let pages = job.totalPages > 0 ? "\(job.completedPages)/\(job.totalPages)" : nil
        let progressText = [pages, percent].compactMap { $0 }.joined(separator: " · ")
        // Per-row ETA from the queue's page-rate sample, only while downloading.
        let etaText: String? = {
            guard job.status == .downloading, job.totalPages > job.completedPages,
                  let pagesPerSecond, pagesPerSecond > 0 else { return nil }
            let estimate = (Double(job.totalPages - job.completedPages) / pagesPerSecond).rounded()
            let seconds = Int(min(max(estimate, 1), 86_400))
            return "~\(seconds) " + YKText("s left")
        }()
        switch job.status {
        case .downloading:
            statusLabel.text = job.totalPages > 0
                ? [progressText, etaText].compactMap { $0 }.joined(separator: " · ")
                : YKText("Preparing download")
            statusIcon.image = nil
            progressBar.isHidden = job.totalPages == 0
            progressBar.fraction = job.totalPages > 0
                ? CGFloat(job.completedPages) / CGFloat(job.totalPages) : 0
        case .paused:
            statusLabel.text = progressText.isEmpty ? YKText("Paused") : progressText
            statusIcon.image = UIImage(systemName: "pause.fill")
            statusIcon.tintColor = YKTokens.textSecondary
            progressBar.isHidden = job.totalPages == 0
            progressBar.fraction = job.totalPages > 0
                ? CGFloat(job.completedPages) / CGFloat(job.totalPages) : 0
        case .queued:
            statusLabel.text = YKText("Queued")
            statusIcon.image = UIImage(systemName: "clock")
            statusIcon.tintColor = YKTokens.textTertiary
            progressBar.isHidden = true
        case .failed:
            // The error gets the status line (own destructive caption); the chapter
            // name above stays neutral so the row hierarchy survives a failure.
            statusLabel.text = job.error ?? YKText("Failed")
            statusLabel.textColor = YKTokens.destructive
            statusIcon.image = UIImage(systemName: "exclamationmark.triangle.fill")
            statusIcon.tintColor = YKTokens.destructive
            progressBar.isHidden = true
        case .complete:
            statusLabel.text = percent
            statusIcon.image = UIImage(systemName: "checkmark")
            statusIcon.tintColor = YKTokens.downloaded
            progressBar.isHidden = true
        }

        statusIcon.isHidden = statusIcon.image == nil
        subtitleLabel.text = job.chapter.name
        subtitleLabel.textColor = YKTokens.textSecondary
        if job.status == .downloading {
            statusLabel.font = YKFont.caption(13, .semibold)
            statusLabel.textColor = YKTokens.download
        } else if job.status != .failed {
            statusLabel.font = YKFont.caption(13)
            statusLabel.textColor = YKTokens.textSecondary
        }
        titleLabel.accessibilityLabel = job.manga.title
        titleLabel.accessibilityValue = [
            job.chapter.name,
            statusLabel.text ?? "",
        ].filter { !$0.isEmpty }.joined(separator: ", ")

        coverTask?.cancel()
        cover.image = Self.placeholder
        guard let url = job.manga.thumbnailURL, !url.isEmpty else { return }
        coverTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let image = try? await context.images.image(sourceID: job.manga.sourceID, url: url, kind: .cover)
            guard !Task.isCancelled else { return }
            if let image { self.setCoverCrossfaded(image) }
        }
    }

    /// Cross-fades a loaded cover in; instant under Reduce Motion. Reuse removes
    /// layer animations in `prepareForReuse`, so a stale fade never lands.
    private func setCoverCrossfaded(_ image: UIImage) {
        if YKMotion.reduceMotion {
            cover.image = image
        } else {
            UIView.transition(with: cover, duration: YKMotion.quick, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                self.cover.image = image
            }
        }
    }

    @objc private func runActions() {
        onActions?()
    }

    private static let placeholder: UIImage? = {
        let configuration = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        return UIImage(systemName: "book.closed", withConfiguration: configuration)?
            .withTintColor(YKTokens.textTertiary.withAlphaComponent(0.4), renderingMode: .alwaysOriginal)
    }()
}

// MARK: - Progress

private final class YKDownloadProgressBar: UIView {
    /// The width actually laid out; animates toward `fraction` unless Reduce Motion.
    private var displayedFraction: CGFloat = 0
    private var suppressAnimation = false

    var fraction: CGFloat = 0 {
        didSet {
            let clamped = min(max(fraction, 0), 1)
            guard !suppressAnimation, !YKMotion.reduceMotion, bounds.width > 0 else {
                displayedFraction = clamped
                setNeedsLayout()
                return
            }
            UIView.animate(withDuration: YKMotion.quick, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear]) {
                self.displayedFraction = clamped
                self.layoutIfNeeded()
            }
        }
    }

    /// A reused cell starts from empty, not from the previous job's fill.
    func resetForReuse() {
        suppressAnimation = true
        fraction = 0
        suppressAnimation = false
        layer.removeAllAnimations()
        fill.layer.removeAllAnimations()
    }

    private let fill = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.raised
        layer.cornerRadius = 2
        clipsToBounds = true
        fill.backgroundColor = YKTokens.download
        fill.layer.cornerRadius = 2
        addSubview(fill)
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width * min(max(displayedFraction, 0), 1)
        fill.frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
    }
}

// MARK: - Downloaded list

/// Downloaded chapters grouped by title. The trash removes every downloaded chapter of one title.
final class YKDownloadedViewController: YKViewController {
    private struct Group {
        let manga: YKManga
        let chapterIDs: [String]
        let newest: Date
    }

    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)
    private var groups: [Group] = []
    private var signature: [String] = []
    private var refreshWork: Task<Void, Never>?

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()

        table.dataSource = self
        table.delegate = self
        table.backgroundColor = YKTokens.background
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 96
        table.showsVerticalScrollIndicator = false
        table.contentInsetAdjustmentBehavior = .always
        table.disableOverscroll()
        table.register(YKDownloadedCell.self, forCellReuseIdentifier: YKDownloadedCell.reuseIdentifier)
        table.register(YKDownloadFaceCell.self, forCellReuseIdentifier: YKDownloadFaceCell.reuseIdentifier)
        table.tableFooterView = UIView()
        primaryScrollView = table

        installTopBar(YKTopBar(style: .pushed, title: YKText("Recently Downloaded")))

        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        NotificationCenter.default.addObserver(
            self, selector: #selector(downloadsChanged), name: .ykDownloadsChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { @MainActor in await load() }
    }

    @objc private func downloadsChanged() {
        guard isViewLoaded, view.window != nil else { return }
        refreshWork?.cancel()
        refreshWork = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    private func load() async {
        let jobs = (try? await context.downloads.jobs()) ?? []
        var byManga: [String: Group] = [:]
        for job in jobs where job.status == .complete {
            let key = job.manga.id
            if let existing = byManga[key] {
                byManga[key] = Group(
                    manga: existing.manga,
                    chapterIDs: existing.chapterIDs + [job.id],
                    newest: max(existing.newest, job.createdAt))
            } else {
                byManga[key] = Group(manga: job.manga, chapterIDs: [job.id], newest: job.createdAt)
            }
        }
        let next = byManga.values.sorted { $0.newest > $1.newest }
        let nextSignature = next.flatMap(\.chapterIDs).sorted()
        guard nextSignature != signature else { return }
        signature = nextSignature
        groups = next
        table.reloadData()
    }

    private func confirmRemove(_ group: Group) {
        let count = group.chapterIDs.count
        _ = YKAlert.present(
            title: YKText("Remove download?"),
            message: YKText("This removes \(count) downloaded chapters of \(group.manga.title) from this iPhone."),
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Remove", key: "action_remove"), style: .destructive) { [weak self] in
                    Task { @MainActor in
                        guard let self else { return }
                        try? await self.context.downloads.remove(chapterIDs: group.chapterIDs)
                        // Every open chapter list must drop the check marks at once.
                        NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                        await self.load()
                    }
                },
            ],
            from: view
        )
    }
}

// MARK: - Table

extension YKDownloadedViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(groups.count, 1)
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        // The empty face takes the full table height so it centres on screen.
        guard groups.isEmpty else { return UITableView.automaticDimension }
        return max(240, tableView.bounds.height)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard !groups.isEmpty else {
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKDownloadFaceCell.reuseIdentifier, for: indexPath) as! YKDownloadFaceCell
            cell.configure(
                title: YKText("No recently downloaded."),
                actionTitle: YKText("Refresh"),
                onAction: { [weak self] in
                    Task { @MainActor in await self?.load() }
                })
            return cell
        }

        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKDownloadedCell.reuseIdentifier, for: indexPath) as! YKDownloadedCell
        let group = groups[indexPath.row]
        cell.configure(group: group.manga, chapterCount: group.chapterIDs.count, context: context) { [weak self] in
            self?.confirmRemove(group)
        }
        return cell
    }
}

// MARK: - Downloaded cell

private final class YKDownloadedCell: UITableViewCell {
    static let reuseIdentifier = "YKDownloadedCell"

    private let cover = UIImageView()
    private let titleLabel = UILabel()
    private let authorLabel = UILabel()
    private let countLabel = UILabel()
    private let trashButton = UIButton(type: .system)
    private var coverTask: Task<Void, Never>?
    private var onTrash: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        isAccessibilityElement = false

        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 8
        cover.layer.borderWidth = 1
        cover.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        cover.backgroundColor = YKTokens.surfaceRaised
        cover.isAccessibilityElement = false
        cover.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        authorLabel.font = YKFont.caption(13)
        authorLabel.adjustsFontForContentSizeCategory = true
        authorLabel.textColor = YKTokens.textSecondary
        authorLabel.numberOfLines = 1

        countLabel.font = YKFont.caption(12)
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = YKTokens.textTertiary
        countLabel.numberOfLines = 1

        trashButton.tintColor = YKTokens.textSecondary
        trashButton.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(pointSize: 17, weight: .regular), forImageIn: .normal)
        trashButton.setImage(YKImage.named("trash"), for: .normal)
        trashButton.addTarget(self, action: #selector(runTrash), for: .touchUpInside)
        trashButton.translatesAutoresizingMaskIntoConstraints = false

        let text = UIStackView(arrangedSubviews: [titleLabel, authorLabel, countLabel])
        text.axis = .vertical
        text.spacing = 3
        text.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(cover)
        contentView.addSubview(text)
        contentView.addSubview(trashButton)
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 46),
            cover.heightAnchor.constraint(equalToConstant: 64),
            cover.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 12),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -12),

            trashButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            trashButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            trashButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            trashButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),

            text.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 14),
            text.trailingAnchor.constraint(equalTo: trashButton.leadingAnchor, constant: -YKSpace.sm),
            text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
        ])

        contentView.accessibilityElements = [titleLabel, authorLabel, countLabel, trashButton]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverTask?.cancel()
        coverTask = nil
        cover.layer.removeAllAnimations()
        cover.image = Self.placeholder
        onTrash = nil
    }

    func configure(
        group: YKManga,
        chapterCount: Int,
        context: YKAppContext,
        onTrash: @escaping () -> Void
    ) {
        self.onTrash = onTrash
        titleLabel.text = group.title
        let author = (group.author ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        authorLabel.text = author.isEmpty ? YKText("Unknown Author") : author
        countLabel.text = chapterCount == 1
            ? "1 " + YKText("chapter")
            : "\(chapterCount) " + YKText("chapters")
        trashButton.accessibilityLabel = YKText("Remove download of") + " " + group.title

        coverTask?.cancel()
        cover.image = Self.placeholder
        guard let url = group.thumbnailURL, !url.isEmpty else { return }
        coverTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let image = try? await context.images.image(sourceID: group.sourceID, url: url, kind: .cover)
            guard !Task.isCancelled else { return }
            if let image {
                if YKMotion.reduceMotion {
                    self.cover.image = image
                } else {
                    UIView.transition(with: self.cover, duration: YKMotion.quick,
                                      options: [.transitionCrossDissolve, .allowUserInteraction]) {
                        self.cover.image = image
                    }
                }
            }
        }
    }

    @objc private func runTrash() {
        onTrash?()
    }

    private static let placeholder: UIImage? = {
        let configuration = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        return UIImage(systemName: "book.closed", withConfiguration: configuration)?
            .withTintColor(YKTokens.textTertiary, renderingMode: .alwaysOriginal)
    }()
}

// MARK: - Helpers

private extension UIView {
    /// Every `YKIconButton` below this view, depth first.
    var iconButtons: [YKIconButton] {
        subviews.flatMap { child -> [YKIconButton] in
            if let button = child as? YKIconButton { return [button] }
            return child.iconButtons
        }
    }
}

private extension YKIconButton {
    /// `YKIconButton` keeps its disc private. Find it by its rounded shape so two actions share one capsule.
    var discView: UIView? {
        subviews.first { $0.layer.cornerRadius > 0 }
    }
}
