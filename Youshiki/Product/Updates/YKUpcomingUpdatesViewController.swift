import UIKit

/// Upcoming releases. Every date comes from the updater's stored `nextUpdate`,
/// which is computed from real chapter upload/fetch dates or the user's custom interval.
final class YKUpcomingUpdatesViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private struct Item {
        var manga: YKManga
        var date: Date
    }

    private struct Section {
        var title: String
        var items: [Item]
    }

    private let context: YKAppContext
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var emptyState: YKEmptyStateView?
    private var sections: [Section] = []
    private var items: [Item] = []
    private var categories: [YKCategory] = []
    private var loadToken = 0

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Upcoming", key: "label_upcoming")))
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
        tableView.estimatedRowHeight = 64
        tableView.register(YKUpcomingCell.self, forCellReuseIdentifier: YKUpcomingCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        primaryScrollView = tableView

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykReadingChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: .ykLibraryChanged, object: nil)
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

    private func load() {
        loadToken += 1
        let token = loadToken
        spinner.startAnimating()
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let state = try await self.context.reading.snapshot()
                let upcoming = try await self.context.updater.upcoming()
                guard token == self.loadToken else { return }
                self.categories = state.categories
                self.spinner.stopAnimating()
                self.items = upcoming.map { Item(manga: $0.manga, date: $0.expectedNextUpdate) }
                self.render()
            } catch {
                guard token == self.loadToken else { return }
                self.spinner.stopAnimating()
                self.showEmpty(symbol: "exclamationmark.triangle", title: YKText("Cannot read the release schedule"),
                               body: error.localizedDescription,
                               actionTitle: YKText("Try again", key: "action_retry")) { [weak self] in
                    self?.load()
                }
            }
        }
    }

    private func render() {
        let calendar = Calendar.current
        var built: [Section] = []
        for item in items.sorted(by: {
            $0.date == $1.date
                ? $0.manga.title.localizedCaseInsensitiveCompare($1.manga.title) == .orderedAscending
                : $0.date < $1.date
        }) {
            let day = calendar.startOfDay(for: item.date)
            if let last = built.last, let first = last.items.first,
               calendar.isDate(calendar.startOfDay(for: first.date), inSameDayAs: day) {
                built[built.count - 1].items.append(item)
            } else {
                built.append(Section(title: upcomingTitle(day), items: [item]))
            }
        }
        sections = built
        tableView.reloadData()
        configureTopBar()
        if items.isEmpty {
            showEmpty(
                symbol: "calendar",
                title: YKText("No upcoming releases"),
                body: YKText("A library update stores the next expected check from real chapter upload dates or your release interval."),
                actionTitle: YKText("Update library", key: "action_update_library")) { [weak self] in self?.runUpdate() }
        } else {
            emptyState?.removeFromSuperview()
            emptyState = nil
        }
    }

    private func upcomingTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()),
                                           to: day).day ?? 0
        if days >= -1, days <= 7 {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = .current
            formatter.unitsStyle = .full
            return formatter.localizedString(for: day, relativeTo: Date())
        }
        return YKHistoryFormat.dateText(day, preferences: context.preferences)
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
            state.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            // Keep a tall state inside the content area. It scrolls inside these bounds.
            state.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor),
            state.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        emptyState = state
    }

    private var filterActive: Bool {
        !context.preferences.strings("pref_filter_upcoming_included_categories", default: []).isEmpty
            || !context.preferences.strings("pref_filter_upcoming_excluded_categories", default: []).isEmpty
    }

    private func configureTopBar() {
        topBar?.actions = [
            YKTopBar.Action(
                id: "filter",
                symbol: filterActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                label: YKText("Filter", key: "action_filter")) { [weak self] in self?.showFilter() },
            YKTopBar.Action(
                id: "update",
                symbol: context.updater.isRunning ? "xmark.circle" : "arrow.clockwise",
                label: context.updater.isRunning
                    ? YKText("Cancel update")
                    : YKText("Update library", key: "action_update_library")) { [weak self] in
                self?.runUpdate()
            },
        ]
    }

    private func showFilter() {
        let selection = YKCategorySelection(
            included: Set(context.preferences.strings("pref_filter_upcoming_included_categories", default: [])),
            excluded: Set(context.preferences.strings("pref_filter_upcoming_excluded_categories", default: [])))
        let sheet = YKCategoryFilterSheetController(categories: categories, selection: selection)
        sheet.onResult = { [weak self] result in
            guard let self, let result else { return }
            self.context.preferences.set(
                result.included.sorted(), for: "pref_filter_upcoming_included_categories")
            self.context.preferences.set(
                result.excluded.sorted(), for: "pref_filter_upcoming_excluded_categories")
            self.load()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func runUpdate() {
        guard !context.updater.isRunning else {
            context.updater.cancel()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.updater.update(mangaIDs: nil, manual: true)
            } catch is CancellationError {
                // A cancelled run still saves its partial report; show the real remaining schedule.
            } catch {
                YKAlert.present(title: YKText("Cannot update library"), message: error.localizedDescription,
                                actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)], from: self.view)
            }
            self.load()
        }
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].items.count
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let label = UILabel()
        label.text = sections[section].title.uppercased()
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
        let cell = tableView.dequeueReusableCell(withIdentifier: YKUpcomingCell.reuseIdentifier, for: indexPath)
        guard let upcomingCell = cell as? YKUpcomingCell else { return cell }
        let item = sections[indexPath.section].items[indexPath.row]
        upcomingCell.configure(manga: item.manga, context: context)
        return upcomingCell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        let manga = sections[indexPath.section].items[indexPath.row].manga
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                        seed: manga),
            animated: true)
    }
}

private final class YKUpcomingCell: UITableViewCell {
    static let reuseIdentifier = "upcoming"

    private let cover = YKCoverThumbnail()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var imageTask: Task<Void, Never>?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 1
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 1
        cover.isAccessibilityElement = false

        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 3
        for subview in [cover, labels] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            cover.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 44),
            cover.heightAnchor.constraint(equalToConstant: 60),
            cover.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.sm),
            cover.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            labels.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: YKSpace.md),
            labels.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            labels.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            labels.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel()
        imageTask = nil
        cover.setImage(nil)
    }

    func configure(manga: YKManga, context: YKAppContext) {
        titleLabel.text = manga.title
        subtitleLabel.text = manga.sourceName ?? manga.sourceID
        imageTask?.cancel()
        cover.setImage(nil)
        guard let url = manga.thumbnailURL, !url.isEmpty else { return }
        let sourceID = manga.sourceID
        imageTask = Task { @MainActor [weak self] in
            do {
                let image = try await context.images.image(
                    sourceID: sourceID, url: url, kind: .cover, maximumPixel: 300)
                guard !Task.isCancelled else { return }
                self?.cover.setImage(image)
            } catch {
                // The placeholder is the honest state for a cover that did not load.
            }
        }
    }
}
