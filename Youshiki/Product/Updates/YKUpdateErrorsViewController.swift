import UIKit

/// Komikku's Library update error screen: every title the last library update could not refresh,
/// with the reason. A tap retries that title alone; a swipe opens the entry.
final class YKUpdateErrorsViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var failures: [YKUpdateFailure] = []
    private var busyIDs: Set<String> = []
    private var emptyState: YKEmptyStateView?

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Update errors", key: "library_update_error_screen_title")))
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(YKUpdateErrorCell.self, forCellReuseIdentifier: YKUpdateErrorCell.reuseIdentifier)
        tableView.disableOverscroll()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        load()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        load()
    }

    private func load() {
        failures = (context.updater.lastReport?.failures ?? [])
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        #if DEBUG
        // Demo rows only when the owner asks for them with a launch argument (UI rule 10).
        if failures.isEmpty, ProcessInfo.processInfo.arguments.contains("-YKUpdateErrorsDemo") {
            failures = [
                YKUpdateFailure(mangaID: "demo-1", title: "Demo title one",
                                sourceID: "demo", message: "The request timed out."),
                YKUpdateFailure(mangaID: "demo-2", title: "Demo title two",
                                sourceID: "demo", message: "HTTP 500 from the source."),
            ]
        }
        #endif
        tableView.reloadData()
        showEmptyIfNeeded()
    }

    private func showEmptyIfNeeded() {
        emptyState?.removeFromSuperview()
        emptyState = nil
        guard failures.isEmpty else { return }
        let state = YKEmptyStateView(
            symbol: "checkmark.circle", title: YKText("No update errors"),
            body: YKText("A failed library update lists its titles here."), actionTitle: nil, action: nil)
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            state.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
        ])
        emptyState = state
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        failures.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKUpdateErrorCell.reuseIdentifier, for: indexPath)
        guard let cell = cell as? YKUpdateErrorCell, failures.indices.contains(indexPath.row) else { return cell }
        cell.configure(failure: failures[indexPath.row], busy: busyIDs.contains(failures[indexPath.row].mangaID))
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard failures.indices.contains(indexPath.row) else { return }
        retry(failures[indexPath.row])
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard failures.indices.contains(indexPath.row) else { return nil }
        let failure = failures[indexPath.row]
        let open = UIContextualAction(style: .normal, title: YKText("Open")) { [weak self] _, _, done in
            guard let self else { return done(false) }
            let detail = YKMangaDetailViewController(
                context: self.context, sourceID: failure.sourceID, mangaURL: failure.mangaID
                    .components(separatedBy: "\u{1F}").last ?? failure.mangaID)
            self.navigationController?.pushViewController(detail, animated: true)
            done(true)
        }
        open.backgroundColor = YKTokens.accent
        return UISwipeActionsConfiguration(actions: [open])
    }

    /// One title, one engine read: the same update path the library run uses.
    private func retry(_ failure: YKUpdateFailure) {
        guard !busyIDs.contains(failure.mangaID) else { return }
        busyIDs.insert(failure.mangaID)
        tableView.reloadData()
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.busyIDs.remove(failure.mangaID)
                self.load()
            }
            do {
                try await self.context.updater.update(mangaIDs: [failure.mangaID], manual: true)
                UIAccessibility.post(notification: .announcement,
                                     argument: failure.title + " · " + YKText("Updated"))
            } catch {
                UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
            }
        }
    }
}

// MARK: - Cell

final class YKUpdateErrorCell: UITableViewCell {
    static let reuseIdentifier = "YKUpdateErrorCell"

    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        messageLabel.font = YKFont.caption(13)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = YKTokens.textSecondary
        messageLabel.numberOfLines = 0

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true

        let texts = UIStackView(arrangedSubviews: [titleLabel, messageLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(spinner)
        NSLayoutConstraint.activate([
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            texts.trailingAnchor.constraint(equalTo: spinner.leadingAnchor, constant: -YKSpace.sm),
            spinner.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            spinner.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(failure: YKUpdateFailure, busy: Bool) {
        titleLabel.text = failure.title
        messageLabel.text = failure.message
        busy ? spinner.startAnimating() : spinner.stopAnimating()
        isAccessibilityElement = true
        accessibilityLabel = failure.title
        accessibilityValue = failure.message
        accessibilityHint = YKText("Retries this title")
    }
}
