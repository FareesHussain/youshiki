import UIKit

/// Extension store management: add by URL, inspect the pinned signer, refresh, copy or open
/// contacts, and remove one store. Removing a store never uninstalls an extension.
final class YKExtensionStoresViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private var pendingStoreURL: URL?
    private let registry: ExtensionStoreRegistry
    private let table = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)

    private var stores: [ExtensionStoreRecord] = []
    private var counts: [String: Int] = [:]
    private var fatalMessage: String?
    private var refreshing = false

    init(context: YKAppContext, pendingStoreURL: URL? = nil) {
        self.context = context
        self.pendingStoreURL = pendingStoreURL
        registry = ExtensionStoreRegistry(root: context.paths.root)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKExtensionStrings.extensionStores, actions: [
            YKTopBar.Action(id: "add", symbol: "plus", label: YKExtensionStrings.addStore) { [weak self] in
                self?.showAddStore()
            },
            YKTopBar.Action(id: "refresh", symbol: "arrow.clockwise", label: YKExtensionStrings.refreshStores) { [weak self] in
                self?.refreshAll()
            },
        ]))
        configureTable()
        loadLocal()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if fatalMessage != nil || stores.isEmpty { loadLocal() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let pendingStoreURL else { return }
        self.pendingStoreURL = nil
        showAddStore(preferredURL: pendingStoreURL.absoluteString)
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.disableOverscroll()
        table.separatorColor = YKTokens.separator
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 140
        table.contentInset.bottom = YKSpace.xxl
        table.register(YKExtensionStoreCell.self, forCellReuseIdentifier: "store")
        table.register(YKExtensionMessageCell.self, forCellReuseIdentifier: "message")
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        spinner.color = YKTokens.textSecondary
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.sm),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        ])
        primaryScrollView = table
    }

    private func loadLocal() {
        do {
            stores = try registry.loadOrSeed()
            fatalMessage = nil
            if counts.isEmpty {
                counts = [:]
            }
        } catch {
            fatalMessage = YKExtensionStrings.storeListCannotBeRead + " \(error.localizedDescription)"
        }
        table.reloadData()
    }

    // MARK: Refresh

    private func refreshAll() {
        guard !refreshing, !stores.isEmpty else { return }
        refreshing = true
        spinner.startAnimating()
        let current = stores
        Task { [weak self] in
            guard let self else { return }
            let outcomes = await withTaskGroup(of: StoreRefresh.self) { group -> [StoreRefresh] in
                for store in current {
                    group.addTask {
                        guard let url = store.resolvedURL ?? store.url else {
                            return StoreRefresh(indexURL: store.indexURL, fetched: nil,
                                                count: nil, error: ExtensionStoreError.badURL(store.indexURL).localizedDescription)
                        }
                        do {
                            let fetched = try await ExtensionStore.fetchStore(url)
                            return StoreRefresh(indexURL: store.indexURL, fetched: fetched,
                                                count: fetched.extensions.count, error: nil)
                        } catch {
                            return StoreRefresh(indexURL: store.indexURL, fetched: nil, count: nil,
                                                error: error.localizedDescription)
                        }
                    }
                }
                var results: [StoreRefresh] = []
                for await result in group { results.append(result) }
                return results
            }
            var byURL: [String: StoreRefresh] = [:]
            for outcome in outcomes { byURL[outcome.indexURL] = outcome }
            var updated: [ExtensionStoreRecord] = []
            var newCounts: [String: Int] = self.counts
            for store in self.stores {
                guard let outcome = byURL[store.indexURL] else {
                    updated.append(store)
                    continue
                }
                if let fetched = outcome.fetched {
                    var record = fetched.record
                    record.indexURL = store.indexURL
                    record.resolvedIndexURL = fetched.record.resolvedIndexURL ?? store.resolvedIndexURL
                    updated.append(record)
                    newCounts[store.indexURL] = outcome.count
                } else {
                    updated.append(store.failed(outcome.error ?? YKExtensionStrings.storeDidNotAnswer))
                    newCounts[store.indexURL] = nil
                }
            }
            do {
                try self.registry.save(updated)
                self.stores = updated
                self.counts = newCounts
                self.fatalMessage = nil
                NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
            } catch {
                self.fatalMessage = YKExtensionStrings.storeMetadataNotSaved + " \(error.localizedDescription)"
            }
            self.refreshing = false
            self.spinner.stopAnimating()
            self.table.reloadData()
        }
    }

    private struct StoreRefresh: Sendable {
        var indexURL: String
        var fetched: FetchedExtensionStore?
        var count: Int?
        var error: String?
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        fatalMessage != nil ? 1 : max(stores.count, 1)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if let fatalMessage {
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            cell.configure(title: YKExtensionStrings.storeListUnavailable, body: fatalMessage,
                           primary: YKExtensionCellAction(YKExtensionStrings.tryAgain) { [weak self] in self?.loadLocal() },
                           secondary: nil)
            return cell
        }
        guard !stores.isEmpty else {
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            cell.configure(
                title: YKExtensionStrings.noStores,
                body: YKExtensionStrings.noStoresBody,
                primary: YKExtensionCellAction(YKExtensionStrings.addStoreURL) { [weak self] in self?.showAddStore() },
                secondary: nil)
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "store", for: indexPath)
        guard let cell = cell as? YKExtensionStoreCell else { return cell }
        let store = stores[indexPath.row]
        cell.configure(
            store: store, count: counts[store.indexURL],
            onWebsite: store.websiteURL == nil ? nil : { [weak self] in self?.open(store.websiteURL) },
            onDiscord: store.discordURL == nil ? nil : { [weak self] in self?.open(store.discordURL) },
            onCopy: { [weak self] in self?.copy(store.indexURL) },
            onRemove: { [weak self] in self?.confirmRemove(store) })
        return cell
    }

    // MARK: Actions

    private func showAddStore(preferredURL: String? = nil) {
        guard !refreshing else { return }
        let sheet = YKExtensionAddStoreSheet(registry: registry,
                                             existingURLs: Set(stores.map(\.indexURL)),
                                             initialURL: preferredURL)
        sheet.onResult = { [weak self] record in
            guard let self, record != nil else { return }
            self.loadLocal()
            NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
            self.refreshAll()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func confirmRemove(_ store: ExtensionStoreRecord) {
        guard !refreshing else { return }
        YKAlert.present(
            title: "\(YKExtensionStrings.removeExtensionStore)? \(store.name)",
            message: YKExtensionStrings.installedStays + " \(store.indexURL)",
            actions: [
                YKAlertAction(YKExtensionStrings.cancel, style: .cancel),
                YKAlertAction(YKExtensionStrings.remove, style: .destructive) { [weak self] in
                    guard let self else { return }
                    do {
                        self.stores = try self.registry.remove(indexURL: store.indexURL)
                        self.counts[store.indexURL] = nil
                        self.table.reloadData()
                        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
                    } catch {
                        self.presentAlert(title: YKExtensionStrings.storeNotRemoved,
                                          message: error.localizedDescription)
                    }
                },
            ], from: view)
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        UIAccessibility.post(notification: .announcement, argument: YKExtensionStrings.storeURLCopied)
    }

    private func open(_ url: URL?) {
        guard let url else { return }
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            self?.presentAlert(title: YKExtensionStrings.cannotOpenLink, message: url.absoluteString)
        }
    }

    private func presentAlert(title: String, message: String) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKExtensionStrings.ok, style: .default)], from: view)
    }
}
