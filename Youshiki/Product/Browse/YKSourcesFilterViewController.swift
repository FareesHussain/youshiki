import UIKit

/// Enable or disable source languages and single sources. A disabled language hides its sources
/// here and on Browse; a disabled source stays installed but leaves the Browse list.
@MainActor
final class YKSourcesFilterViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private enum Row {
        case language(String, count: Int, enabled: Bool)
        case source(YKSource, enabled: Bool)
        case failure(YKSourceFailure)
    }

    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let stateHost = UIView()
    private var stateView: YKEmptyStateView?
    private var rows: [Row] = []
    private var failures: [YKSourceFailure] = []
    private var loadTask: Task<Void, Never>?
    private var loadError: String?
    private var isLoading = false
    private var suppressNotification = false

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Sources", key: "label_sources")))
        configureTable()
        configureState()
        NotificationCenter.default.addObserver(self, selector: #selector(extensionsChanged),
                                               name: .ykExtensionsChanged, object: nil)
        load()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if rows.isEmpty, loadError == nil, !isLoading { load() }
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 56
        table.sectionHeaderTopPadding = 0
        table.register(YKLanguageHeaderCell.self, forCellReuseIdentifier: YKLanguageHeaderCell.reuseIdentifier)
        table.register(YKSourceFilterCell.self, forCellReuseIdentifier: YKSourceFilterCell.reuseIdentifier)
        table.register(YKFailedSourceCell.self, forCellReuseIdentifier: YKFailedSourceCell.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        primaryScrollView = table
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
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
            stateHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func load() {
        loadTask?.cancel()
        loadError = nil
        isLoading = true
        spinner.startAnimating()
        table.isHidden = true
        clearState()
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let listing = try await YKEngineAPI.sourceListing(paths: context.paths)
                isLoading = false
                spinner.stopAnimating()
                failures = listing.failures
                await buildCovers()
                buildRows(listing.sources)
                table.isHidden = rows.isEmpty
                if rows.isEmpty {
                    showState(symbol: "globe", title: YKText("No installed source found", key: "source_filter_empty_screen"))
                } else {
                    table.reloadData()
                }
            } catch {
                isLoading = false
                spinner.stopAnimating()
                loadError = error.localizedDescription
                table.isHidden = true
                showState(
                    symbol: "exclamationmark.triangle",
                    title: YKText("Couldn't read the sources"),
                    body: error.localizedDescription,
                    actionTitle: YKText("Retry", key: "action_retry")
                ) { [weak self] in
                    self?.load()
                }
            }
        }
    }

    /// Mihon shows a preview of the source in a search result. The library already holds covers, so
    /// the row reuses the newest one for that source instead of asking the network per row.
    private var coverBySourceID: [String: URL] = [:]

    /// The library already holds covers, so a row reuses the newest one for its source and costs no
    /// network call.
    private func buildCovers() async {
        guard let entries = try? await context.library.entries() else { return }
        var map: [String: URL] = [:]
        for entry in entries {
            guard map[entry.sourceID] == nil,
                  let raw = entry.thumbnailURL,
                  let url = URL(string: raw) else { continue }
            map[entry.sourceID] = url
        }
        coverBySourceID = map
    }
    /// Covers fetched from each source's latest page. `nil` marks a source that answered without a
    /// thumbnail, so the list asks only once. The engine now has a deadline and a two-worker lane,
    /// so a slow source cannot stall the list like the first attempt did.
    /// A row cover waits this long, so a slow source cannot hold the list for the 25 s call deadline.
    private static let coverDeadline: TimeInterval = 6
    private var latestCover: [String: URL?] = [:]
    private var latestTasks: [String: Task<Void, Never>] = [:]
    /// Sources waiting for a free cover lane, in the order their rows first asked.
    private var pendingCovers: [YKSource] = []

    /// Mihon shows a thumbnail on every source row. The library cover comes first; the rest ask the
    /// source's latest page, two at a time.
    private func cover(for source: YKSource) -> URL? {
        if let library = coverBySourceID[source.id] { return library }
        if let fetched = latestCover[source.id] { return fetched }
        requestLatestCover(source)
        return nil
    }

    private func requestLatestCover(_ source: YKSource) {
        guard latestTasks[source.id] == nil,
              !pendingCovers.contains(where: { $0.id == source.id }) else { return }
        guard latestTasks.count < 2 else {
            pendingCovers.append(source)
            return
        }
        startLatestCover(source)
    }

    private func startLatestCover(_ source: YKSource) {
        latestTasks[source.id] = Task { [weak self] in
            guard let self else { return }
            // A row cover is worth a short wait. A slow source is marked empty and never retried.
            let catalogue = try? await YKEngineAPI.latest(
                sourceID: source.id, page: 1, deadline: Self.coverDeadline)
            if !Task.isCancelled {
                let url = catalogue?.mangas
                    .compactMap({ $0.thumbnailURL })
                    .compactMap({ URL(string: $0) })
                    .first
                self.latestCover[source.id] = url
                self.reloadRow(sourceID: source.id)
            }
            self.latestTasks[source.id] = nil
            self.startNextPendingCover()
        }
    }

    /// Fills a freed lane from the queue, so every source eventually gets its cover request.
    private func startNextPendingCover() {
        while latestTasks.count < 2, !pendingCovers.isEmpty {
            let next = pendingCovers.removeFirst()
            guard latestTasks[next.id] == nil, latestCover[next.id] == nil else { continue }
            startLatestCover(next)
        }
    }

    private func reloadRow(sourceID: String) {
        guard let index = rows.firstIndex(where: { row in
            if case .source(let candidate, _) = row { return candidate.id == sourceID }
            return false
        }) else { return }
        let path = IndexPath(row: index, section: 0)
        guard table.indexPathsForVisibleRows?.contains(path) == true else { return }
        table.reloadRows(at: [path], with: .none)
    }

    private func buildRows(_ sources: [YKSource]) {
        let languages = YKExtensionSettings.enabledLanguages(context.preferences)
        let disabled = YKExtensionSettings.disabledSourceIDs(context.preferences)
        let byLanguage = Dictionary(grouping: sources, by: \.language)
        var next: [Row] = []
        for language in byLanguage.keys.sorted(by: { YKSourceLanguage.sortKey($0) < YKSourceLanguage.sortKey($1) }) {
            let items = (byLanguage[language] ?? [])
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            let enabled = languages.contains(language)
            next.append(.language(language, count: items.count, enabled: enabled))
            if enabled {
                for source in items {
                    next.append(.source(source, enabled: !disabled.contains(source.id)))
                }
            }
        }
        next.append(contentsOf: failures.map { Row.failure($0) })
        rows = next
        installCategoriesFooter()
    }

    /// Komikku reach: the source groups live behind this row, not inside the language list.
    private func installCategoriesFooter() {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.plain()
        configuration.title = YKText("Source categories")
        configuration.image = UIImage(systemName: "folder")
        configuration.imagePadding = YKSpace.sm
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: YKSpace.md, leading: YKSpace.screen, bottom: YKSpace.md, trailing: YKSpace.screen)
        configuration.baseForegroundColor = YKTokens.textPrimary
        button.configuration = configuration
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.navigationController?.pushViewController(
                YKSourceCategoriesViewController(context: self.context), animated: true)
        }, for: .touchUpInside)
        // Size to the fitting height so a large-text title grows the footer instead of clipping.
        let fittingHeight = max(52, button.sizeThatFits(
            CGSize(width: table.bounds.width, height: .greatestFiniteMagnitude)).height)
        button.frame = CGRect(x: 0, y: 0, width: table.bounds.width, height: fittingHeight)
        button.autoresizingMask = [.flexibleWidth]
        table.tableFooterView = button
    }

    private func rebuild() {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let listing = try await YKEngineAPI.sourceListing(paths: context.paths)
                failures = listing.failures
                buildRows(listing.sources)
                table.reloadData()
            } catch {
                loadError = error.localizedDescription
            }
        }
    }

    @objc private func extensionsChanged() {
        guard !suppressNotification else { return }
        rebuild()
    }

    private func showState(symbol: String, title: String, body: String = "",
                           actionTitle: String? = nil, action: (() -> Void)? = nil) {
        clearState()
        stateHost.isHidden = false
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
        stateHost.isHidden = true
        stateView?.removeFromSuperview()
        stateView = nil
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
        switch rows[indexPath.row] {
        case .language(let language, let count, let enabled):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKLanguageHeaderCell.reuseIdentifier, for: indexPath) as? YKLanguageHeaderCell
            cell?.configure(
                title: YKSourceLanguage.displayName(language),
                detail: count == 1 ? YKText("1 source") : YKText("\(count) sources"),
                isOn: enabled
            ) { [weak self] isOn in
                self?.setLanguage(language, enabled: isOn)
            }
            return cell ?? UITableViewCell()
        case .source(let source, let enabled):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKSourceFilterCell.reuseIdentifier, for: indexPath) as? YKSourceFilterCell
            cell?.configure(source: source, enabled: enabled, cover: cover(for: source))
            cell?.onToggle = { [weak self, weak tableView] in
                guard let self, let tableView else { return }
                self.suppressNotification = true
                YKExtensionSettings.setSource(id: source.id, enabled: !enabled,
                                              preferences: self.context.preferences)
                self.suppressNotification = false
                if self.rows.indices.contains(indexPath.row) {
                    self.rows[indexPath.row] = .source(source, enabled: !enabled)
                }
                tableView.reloadRows(at: [indexPath], with: .none)
            }
            return cell ?? UITableViewCell()
        case .failure(let failure):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKFailedSourceCell.reuseIdentifier, for: indexPath) as? YKFailedSourceCell
            cell?.configure(failure: failure)
            return cell ?? UITableViewCell()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard rows.indices.contains(indexPath.row) else { return }
        switch rows[indexPath.row] {
        case .language(let language, _, let enabled):
            setLanguage(language, enabled: !enabled)
        case .source(let source, _):
            // Mihon opens the source from a search result. The circle stays the enable control.
            navigationController?.pushViewController(
                YKSourceSearchViewController(context: context, source: source), animated: true)
        case .failure:
            break
        }
    }

    private func setLanguage(_ language: String, enabled: Bool) {
        var languages = YKExtensionSettings.enabledLanguages(context.preferences)
        if enabled {
            languages.insert(language)
        } else {
            languages.remove(language)
        }
        suppressNotification = true
        YKExtensionSettings.setLanguages(languages, preferences: context.preferences)
        suppressNotification = false
        rebuild()
    }
}

@MainActor
private final class YKLanguageHeaderCell: UITableViewCell {
    static let reuseIdentifier = "YKLanguageHeaderCell"

    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let toggle = YKToggle()
    private var onToggle: ((Bool) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(17, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary

        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary

        let texts = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(toggle)
        toggle.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -12),
            toggle.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            toggle.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
        ])
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, detail: String, isOn: Bool, onToggle: @escaping (Bool) -> Void) {
        titleLabel.text = title
        detailLabel.text = detail
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        toggle.accessibilityValue = detail
        self.onToggle = onToggle
    }

    @objc private func toggleChanged() {
        onToggle?(toggle.isOn)
    }
}

@MainActor
private final class YKSourceFilterCell: UITableViewCell {
    static let reuseIdentifier = "YKSourceFilterCell"

    private let iconView = YKExtensionIconView(size: 40)
    private let nameLabel = UILabel()
    private let checkButton = UIButton(type: .system)
    var onToggle: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        nameLabel.font = YKFont.body(16)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconView)
        contentView.addSubview(nameLabel)

        checkButton.addAction(UIAction { [weak self] _ in self?.onToggle?() }, for: .touchUpInside)
        checkButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkButton)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 40),
            iconView.heightAnchor.constraint(equalToConstant: 40),
            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            nameLabel.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 8),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            nameLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -8),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: checkButton.leadingAnchor, constant: -12),
            checkButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            checkButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            checkButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
        ])
        // The cell itself is not one element: the name opens the source, the check toggles it.
        isAccessibilityElement = false
        contentView.accessibilityElements = [nameLabel, checkButton]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(source: YKSource, enabled: Bool, cover: URL? = nil) {
        nameLabel.text = source.name
        iconView.load(cover)
        checkButton.setImage(
            UIImage(systemName: enabled ? "checkmark.circle.fill" : "circle",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)),
            for: .normal)
        checkButton.tintColor = enabled ? YKTokens.accent : YKTokens.textTertiary
        // The name carries the source and opens it; the button says what a tap on it does.
        checkButton.accessibilityLabel = "\(source.name), \(enabled ? YKText("Hide source") : YKText("Show source"))"
        checkButton.accessibilityValue = enabled ? YKText("On") : YKText("Off")
        nameLabel.accessibilityLabel = source.name
        nameLabel.accessibilityValue = enabled ? YKText("On") : YKText("Off")
        nameLabel.accessibilityHint = YKText("Opens the source")
        nameLabel.accessibilityTraits = [.button]
    }
}
