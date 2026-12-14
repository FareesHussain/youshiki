import UIKit

/// Statistics, reached from More. Tachimanga calls it Reading Insights.
///
/// One honest number: the reading time the app recorded, in whole minutes. One period: the day of
/// the first and the last recorded read. Then one row per title that was read, with a cover clipped
/// inside its box. No row is merged and no title is shortened on purpose: the label wraps.
final class YKStatisticsViewController: YKViewController {
    private struct TitleRead: Sendable {
        var manga: YKManga
        var seconds: Double
        var chaptersRead: Int
    }

    private struct Snapshot: Sendable {
        var totalSeconds: Double = 0
        var firstReadAt: Date?
        var lastReadAt: Date?
        var titles: [TitleRead] = []
    }

    private let context: YKAppContext
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var emptyState: YKEmptyStateView?
    private var loadToken = 0

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Statistics")))

        scrollView.disableOverscroll()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        primaryScrollView = scrollView
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: YKSpace.sm),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -YKSpace.xxl),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -2 * YKSpace.screen),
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
            self, selector: #selector(changed), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        load()
    }

    @objc private func changed() {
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
                let t0 = CFAbsoluteTimeGetCurrent()
                let state = try await self.context.reading.snapshot()
                let t1 = CFAbsoluteTimeGetCurrent()
                guard token == self.loadToken else { return }
                let library = (try? await self.context.library.entries()) ?? []
                let paths = self.context.paths
                let included = Set(self.context.preferences.strings(
                    "library_update_categories", default: []))
                let excluded = Set(self.context.preferences.strings(
                    "library_update_categories_exclude", default: []))
                // The scan, the per-chapter sums and the tracker rule leave the main thread: over
                // 33k chapters they take seconds, and the spinner must keep turning.
                let computed = await Task.detached(priority: .userInitiated) {
                    let downloaded = (try? YKDownloadStorage.downloadedChapterIDs(paths: paths).count) ?? 0
                    let allChapters = state.chapters.values.reduce(0) { $0 + $1.count }
                    let readChapters = state.chapters.values.reduce(0) { sum, list in
                        sum + list.reduce(0) { $0 + ((state.progress[$1.id]?.isRead ?? false) ? 1 : 0) }
                    }
                    let tracking = YKStatisticsSummary.make(
                        tracks: Array(state.tracks.values),
                        library: library,
                        categoryIDs: state.categoryIDs,
                        included: included,
                        excluded: excluded)
                    let snapshot = Self.makeSnapshot(state: state)
                    return (snapshot, downloaded, (all: allChapters, read: readChapters), tracking)
                }.value
                let t2 = CFAbsoluteTimeGetCurrent()
                guard token == self.loadToken else { return }
                self.spinner.stopAnimating()
                self.render(computed.0, library: library, downloaded: computed.1,
                            chapters: computed.2, tracking: computed.3)
                #if DEBUG
                print(String(format: "YKS stats fetch=%.3f compute=%.3f render=%.3f",
                             t1 - t0, t2 - t1, CFAbsoluteTimeGetCurrent() - t2))
                #endif
            } catch {
                guard token == self.loadToken else { return }
                self.spinner.stopAnimating()
                self.stack.isHidden = true
                self.showEmpty(title: YKText("Cannot read statistics"), body: error.localizedDescription)
            }
        }
    }

    private nonisolated static func makeSnapshot(state: YKReadingState) -> Snapshot {
        var snapshot = Snapshot()
        let minimum = YoushikiPolicy.statsMinimumReadSeconds
        var reads: [String: TitleRead] = [:]

        for (mangaID, chapters) in state.chapters {
            guard let manga = state.mangas[mangaID] else { continue }
            var seconds: Double = 0
            var chaptersRead = 0
            var lastRead: Date?
            for chapter in chapters {
                guard let progress = state.progress[chapter.id] else { continue }
                if progress.secondsRead >= minimum { seconds += progress.secondsRead }
                if progress.isRead { chaptersRead += 1 }
                if progress.secondsRead >= minimum || progress.isRead {
                    if let date = progress.lastReadAt, date > (lastRead ?? .distantPast) { lastRead = date }
                }
            }
            guard seconds >= minimum || chaptersRead > 0 else { continue }
            reads[mangaID] = TitleRead(
                manga: manga, seconds: seconds, chaptersRead: chaptersRead)
            snapshot.totalSeconds += seconds
            if let lastRead {
                if lastRead < (snapshot.firstReadAt ?? .distantFuture) { snapshot.firstReadAt = lastRead }
                if lastRead > (snapshot.lastReadAt ?? .distantPast) { snapshot.lastReadAt = lastRead }
            }
        }

        snapshot.titles = reads.values.sorted {
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.manga.title.localizedStandardCompare($1.manga.title) == .orderedAscending
        }
        return snapshot
    }

    // MARK: Render

    private func render(_ snapshot: Snapshot, library: [LibraryEntry], downloaded: Int,
                        chapters: (all: Int, read: Int), tracking: YKStatisticsSummary) {
        emptyState?.removeFromSuperview()
        emptyState = nil
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stack.isHidden = false

        stack.addArrangedSubview(hero(snapshot))
        stack.addArrangedSubview(sectionLabel(YKText("Library")))
        stack.addArrangedSubview(statCard([
            (YKText("In library", key: "in_library"), "\(library.count)"),
            (YKText("Completed entries", key: "label_completed_titles"),
             "\(library.filter { $0.status == .completed }.count)"),
            (YKText("Started", key: "label_started"),
             "\(library.filter { $0.lastReadChapterURL != nil }.count)"),
            (YKText("Local", key: "label_local"),
             "\(library.filter { $0.sourceID == YKLocalSource.sourceID }.count)"),
        ]))
        stack.addArrangedSubview(sectionLabel(YKText("Tracking", key: "label_tracker_section")))
        stack.addArrangedSubview(statCard([
            (YKText("Tracked titles", key: "label_tracked_titles"), "\(tracking.trackedTitles)"),
            (YKText("Mean score", key: "label_mean_score"),
             tracking.meanScore.map { String(format: "%.1f", $0) } ?? "—"),
            (YKText("Titles in global update", key: "label_titles_in_global_update"),
             "\(tracking.titlesInGlobalUpdate)"),
        ]))
        stack.addArrangedSubview(sectionLabel(YKText("Chapters", key: "chapters")))
        stack.addArrangedSubview(statCard([
            (YKText("Total", key: "label_total_chapters"), "\(chapters.all)"),
            (YKText("Read", key: "label_read_chapters"), "\(chapters.read)"),
            (YKText("Downloaded", key: "label_downloaded"), "\(downloaded)"),
        ]))
        stack.addArrangedSubview(sectionLabel(YKText("Titles", key: "label_titles_section")))
        guard !snapshot.titles.isEmpty else {
            stack.addArrangedSubview(note(
                YKText("No reading time yet"),
                YKText("Read a chapter and the time this app records shows here. Nothing is estimated.")))
            return
        }
        for read in snapshot.titles {
            stack.addArrangedSubview(titleRow(read))
        }
    }

    /// One caption and its count per row, as a Mihon `StatsItem`.
    private func statCard(_ items: [(caption: String, value: String)]) -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous

        let column = UIStackView()
        column.axis = .vertical
        column.spacing = YKSpace.sm
        column.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.md),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.md),
        ])

        for item in items {
            let caption = UILabel()
            caption.text = item.caption
            caption.font = YKFont.body(15)
            caption.adjustsFontForContentSizeCategory = true
            caption.textColor = YKTokens.textSecondary
            caption.numberOfLines = 0

            let value = UILabel()
            value.text = item.value
            value.font = YKFont.body(16, .semibold)
            value.adjustsFontForContentSizeCategory = true
            value.textColor = YKTokens.textPrimary
            value.textAlignment = .right
            value.setContentHuggingPriority(.required, for: .horizontal)
            value.setContentCompressionResistancePriority(.required, for: .horizontal)

            let row = UIStackView(arrangedSubviews: [caption, value])
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = YKSpace.md
            row.isAccessibilityElement = true
            row.accessibilityLabel = item.caption
            row.accessibilityValue = item.value
            column.addArrangedSubview(row)
        }
        return card
    }

    private func note(_ title: String, _ body: String) -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous

        let heading = UILabel()
        heading.text = title
        heading.font = YKFont.body(16, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0

        let detail = UILabel()
        detail.text = body
        detail.font = YKFont.caption(13)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = YKTokens.textSecondary
        detail.numberOfLines = 0

        let column = UIStackView(arrangedSubviews: [heading, detail])
        column.axis = .vertical
        column.spacing = 2
        column.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.md),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.md),
        ])
        return card
    }

    private func hero(_ snapshot: Snapshot) -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous

        let value = UILabel()
        value.text = readDuration(snapshot.totalSeconds)
        value.font = YKFont.title(40, .semibold, maximumPointSize: 56)
        value.adjustsFontForContentSizeCategory = true
        value.textColor = YKTokens.textPrimary
        value.numberOfLines = 1
        value.minimumScaleFactor = 0.6
        value.adjustsFontSizeToFitWidth = true

        let caption = UILabel()
        caption.text = YKText("Reading time")
        caption.font = YKFont.body(15, .medium)
        caption.adjustsFontForContentSizeCategory = true
        caption.textColor = YKTokens.textSecondary
        caption.numberOfLines = 0

        let period = UILabel()
        period.text = periodText(snapshot)
        period.font = YKFont.caption(13)
        period.adjustsFontForContentSizeCategory = true
        period.textColor = YKTokens.textTertiary
        period.numberOfLines = 0

        let column = UIStackView(arrangedSubviews: [value, caption, period])
        column.axis = .vertical
        column.spacing = YKSpace.xs
        column.isAccessibilityElement = true
        column.accessibilityLabel = YKText("Reading time")
        column.accessibilityValue = "\(caption.text ?? ""), \(value.text ?? ""). \(period.text ?? "")"
        column.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.lg),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.lg),
        ])
        return card
    }

    /// The real first and last day a page time was recorded. One day reads as "Since".
    private func periodText(_ snapshot: Snapshot) -> String {
        guard let first = snapshot.firstReadAt, let last = snapshot.lastReadAt else {
            return YKText("No read date is stored for these titles.")
        }
        let start = first.formatted(date: .abbreviated, time: .omitted)
        let end = last.formatted(date: .abbreviated, time: .omitted)
        if Calendar.current.isDate(first, inSameDayAs: last) {
            return YKText("Recorded on \(start)")
        }
        return YKText("Recorded \(start) to \(end)")
    }

    private func titleRow(_ read: TitleRead) -> UIView {
        let row = UIView()
        row.backgroundColor = YKTokens.surface
        row.layer.cornerRadius = YKRadius.control
        row.layer.cornerCurve = .continuous

        let cover = YKCoverThumbnail()
        cover.isUserInteractionEnabled = false
        cover.isAccessibilityElement = false
        cover.accessibilityTraits = []
        cover.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(cover)
        loadCover(cover, manga: read.manga)

        let title = UILabel()
        title.text = read.manga.title
        title.font = YKFont.body(16, .medium)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 0

        let detail = UILabel()
        var parts: [String] = []
        if read.seconds > 0 { parts.append(readDuration(read.seconds)) }
        parts.append("\(read.chaptersRead) " + YKText("chapters", key: "chapters"))
        detail.text = parts.joined(separator: " · ")
        detail.font = YKFont.caption(13)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = YKTokens.textSecondary
        detail.numberOfLines = 0

        let texts = UIStackView(arrangedSubviews: [title, detail])
        texts.axis = .vertical
        texts.spacing = 2
        texts.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(texts)

        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: YKSpace.md),
            cover.topAnchor.constraint(equalTo: row.topAnchor, constant: YKSpace.md),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -YKSpace.md),
            cover.widthAnchor.constraint(equalToConstant: 48),
            cover.heightAnchor.constraint(equalToConstant: 66),

            texts.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: YKSpace.md),
            texts.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -YKSpace.md),
            texts.topAnchor.constraint(equalTo: row.topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -YKSpace.md),
            texts.heightAnchor.constraint(greaterThanOrEqualTo: cover.heightAnchor),
        ])

        row.isAccessibilityElement = true
        row.accessibilityLabel = "\(title.text ?? ""). \(detail.text ?? "")"
        return row
    }

    private func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textTertiary
        label.accessibilityTraits = .header
        return label
    }

    // MARK: Formatting

    private func readDuration(_ seconds: Double) -> String {
        guard seconds > 0 else { return YKText("None", key: "none") }
        if seconds < 60 { return YKText("Less than a minute") }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3_600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter.string(from: seconds) ?? YKText("None", key: "none")
    }

    private func showEmpty(title: String, body: String) {
        emptyState?.removeFromSuperview()
        let state = YKEmptyStateView(symbol: "chart.bar", title: title, body: body)
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.lg),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.lg),
            state.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            state.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor),
            state.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        emptyState = state
    }

    /// The shared cover view fills its own box and clips the image inside it. The task holds the
    /// view weakly, so a reload that drops the row also drops the pending image.
    private func loadCover(_ cover: YKCoverThumbnail, manga: YKManga) {
        guard let url = manga.thumbnailURL, url.isEmpty == false else { return }
        let sourceID = manga.sourceID
        Task { @MainActor [weak self, weak cover] in
            guard let self else { return }
            let image = try? await self.context.images.image(
                sourceID: sourceID, url: url, kind: .cover, maximumPixel: 200)
            guard let cover, Task.isCancelled == false else { return }
            cover.setImage(image)
        }
    }
}
