import UIKit
import UniformTypeIdentifiers

/// The Extensions tab content: installed, untrusted, failed, update and available extensions.
/// It is a content controller: Browse owns the top bar and the pills.
final class YKExtensionsViewController: YKViewController, UITableViewDataSource, UITableViewDelegate,
    UITextFieldDelegate, UIDocumentPickerDelegate, YKExtensionTabActions {
    private let context: YKAppContext
    private let searchField = UITextField()
    private let refreshButton = YKExtensionIconButton(symbol: "arrow.clockwise", label: YKExtensionStrings.refreshExtensions)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let table = UITableView(frame: .zero, style: .plain)
    private let banner = YKExtensionUpdateBanner()
    private let body = UIStackView()
    private var bannerHost: UIView?

    private let registry: ExtensionStoreRegistry
    private var stores: [ExtensionStoreRecord] = []
    private var trust: [ExtensionTrustEntry] = []
    private var installed: [InstalledExtension] = []
    private var listings: [ExtensionListing] = []
    private var storeErrors: [String: String] = [:]
    private var phases: [String: ExtensionInstallPhase] = [:]
    private var actionErrors: [String: String] = [:]
    private var activeTasks: [String: Task<Void, Never>] = [:]
    private var importPhase: ExtensionInstallPhase?
    private var importInProgress = false
    private var sourceRefreshWarning: String?
    private var sourceFailures: [YKSourceFailure] = []
    private var sourceMetadata: [String: YKSource] = [:]
    private var hasCheckedStores = false
    private var fatalMessage: String?
    private var storeFileError: String?
    private var isLoading = false
    private var loadToken = 0
    private var needsReload = false
    private var sections: [ExtensionListSection] = []

    init(context: YKAppContext) {
        self.context = context
        registry = ExtensionStoreRegistry(root: context.paths.root)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureHeader()
        configureTable()
        NotificationCenter.default.addObserver(self, selector: #selector(extensionsChanged),
                                               name: .ykExtensionsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appForegrounded),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        loadAll(refreshStores: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if needsReload || (!isLoading && sections.isEmpty) {
            needsReload = false
            loadAll(refreshStores: true)
        }
    }

    // MARK: Chrome

    private func configureHeader() {
        searchField.backgroundColor = YKTokens.surface
        searchField.layer.cornerRadius = 22
        searchField.layer.cornerCurve = .continuous
        searchField.layer.borderWidth = 1
        searchField.layer.borderColor = YKTokens.separator.cgColor
        searchField.textColor = YKTokens.textPrimary
        searchField.tintColor = YKTokens.accent
        searchField.font = YKFont.body(15)
        searchField.adjustsFontForContentSizeCategory = true
        searchField.attributedPlaceholder = NSAttributedString(
            string: YKExtensionStrings.searchPlaceholder,
            attributes: [.foregroundColor: YKTokens.textTertiary])
        searchField.autocorrectionType = .no
        searchField.autocapitalizationType = .none
        searchField.returnKeyType = .search
        searchField.clearButtonMode = .whileEditing
        searchField.delegate = self
        searchField.accessibilityLabel = YKExtensionStrings.searchExtensions
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.addTarget(self, action: #selector(queryChanged), for: .editingChanged)
        addSearchIcon()

        refreshButton.addAction(UIAction { [weak self] _ in
            self?.loadAll(refreshStores: true)
        }, for: .touchUpInside)
        spinner.color = YKTokens.textSecondary
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false

        banner.onUpdateAll = { [weak self] in self?.updateAll() }

        view.addSubview(searchField)
        view.addSubview(refreshButton)
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.sm),
            searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            searchField.trailingAnchor.constraint(equalTo: refreshButton.leadingAnchor, constant: -YKSpace.sm),
            searchField.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            refreshButton.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            refreshButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            spinner.centerXAnchor.constraint(equalTo: refreshButton.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: refreshButton.centerYAnchor),
        ])
    }

    private func addSearchIcon() {
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = YKTokens.textTertiary
        icon.contentMode = .center
        icon.frame = CGRect(x: 0, y: 0, width: 38, height: 24)
        searchField.leftView = icon
        searchField.leftViewMode = .always
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.disableOverscroll()
        table.separatorColor = YKTokens.separator
        table.dataSource = self
        table.delegate = self
        table.keyboardDismissMode = .onDrag
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 48
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 96
        table.contentInset.bottom = YKSpace.xxl
        table.register(YKExtensionInstalledCell.self, forCellReuseIdentifier: "installed")
        table.register(YKExtensionItemCell.self, forCellReuseIdentifier: "extension")
        table.register(YKExtensionMessageCell.self, forCellReuseIdentifier: "message")
        table.translatesAutoresizingMaskIntoConstraints = false

        body.axis = .vertical
        body.spacing = YKSpace.sm
        body.translatesAutoresizingMaskIntoConstraints = false
        let bannerHost = UIView()
        bannerHost.translatesAutoresizingMaskIntoConstraints = false
        bannerHost.isHidden = true
        banner.translatesAutoresizingMaskIntoConstraints = false
        bannerHost.addSubview(banner)
        body.addArrangedSubview(bannerHost)
        body.addArrangedSubview(table)
        view.addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: YKSpace.sm),
            body.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            banner.topAnchor.constraint(equalTo: bannerHost.topAnchor),
            banner.bottomAnchor.constraint(equalTo: bannerHost.bottomAnchor),
            banner.leadingAnchor.constraint(equalTo: bannerHost.leadingAnchor, constant: YKSpace.screen),
            banner.trailingAnchor.constraint(equalTo: bannerHost.trailingAnchor, constant: -YKSpace.screen),
        ])
        self.bannerHost = bannerHost
        primaryScrollView = table
    }

    // MARK: Loading

    private func loadAll(refreshStores: Bool) {
        loadToken += 1
        let token = loadToken
        isLoading = true
        spinner.startAnimating()
        refreshButton.isEnabled = false
        Task { [weak self] in
            guard let self else { return }
            var loadedStores: [ExtensionStoreRecord] = []
            var storeLoadError: String?
            do {
                loadedStores = try self.registry.loadOrSeed()
            } catch {
                storeLoadError = YKExtensionStrings.storeListCannotBeRead + " \(error.localizedDescription)"
            }
            do {
                let loadedInstalled = try await YKExtensionEngine.installed(paths: self.context.paths)
                try YKExtensionTrust.migratePriorInstalls(loadedInstalled, paths: self.context.paths)
                let loadedTrust = try YKExtensionTrust.entries(paths: self.context.paths)
                let sourceState = await YKExtensionEngine.refreshSources(paths: self.context.paths)
                guard token == self.loadToken else { return }
                self.stores = loadedStores
                self.installed = loadedInstalled
                self.trust = loadedTrust
                self.sourceFailures = sourceState.failures
                self.sourceMetadata = sourceState.sources.reduce(into: [:]) { $0[$1.id] = $1 }
                self.sourceRefreshWarning = sourceState.warning
                self.storeFileError = storeLoadError
                self.fatalMessage = nil
                // Rows appear before the store fetch: the local registry and the engine answer are
                // enough to draw, and the network only refreshes versions.
                self.isLoading = false
                self.spinner.stopAnimating()
                self.refreshButton.isEnabled = true
                self.rebuildSections()
                if refreshStores, !loadedStores.isEmpty {
                    let fetched = await self.fetchStores(loadedStores)
                    guard token == self.loadToken else { return }
                    self.stores = fetched.records
                    self.listings = fetched.listings
                    YKExtensionIcons.remember(fetched.listings.map(\.entry), paths: self.context.paths)
                    self.storeErrors = fetched.errors
                    self.hasCheckedStores = !(!loadedStores.isEmpty && fetched.errors.count == loadedStores.count)
                    do {
                        try self.registry.save(fetched.records)
                    } catch {
                        self.storeFileError = YKExtensionStrings.storeMetadataNotSaved
                            + " \(error.localizedDescription)"
                    }
                }
                self.isLoading = false
                self.spinner.stopAnimating()
                self.refreshButton.isEnabled = true
                self.publishUpdateCount()
                self.rebuildSections()
            } catch {
                guard token == self.loadToken else { return }
                self.isLoading = false
                self.spinner.stopAnimating()
                self.refreshButton.isEnabled = true
                self.fatalMessage = error.localizedDescription
                self.rebuildSections()
            }
        }
    }

    private struct StoreFetchOutcome: Sendable {
        var indexURL: String
        var fetched: FetchedExtensionStore?
        var error: String?
    }

    private func fetchStores(_ records: [ExtensionStoreRecord]) async
        -> (records: [ExtensionStoreRecord], listings: [ExtensionListing], errors: [String: String]) {
        let results = await withTaskGroup(of: StoreFetchOutcome.self) { group -> [StoreFetchOutcome] in
            for record in records {
                group.addTask {
                    guard let url = record.resolvedURL ?? record.url else {
                        return StoreFetchOutcome(indexURL: record.indexURL, fetched: nil,
                                                 error: "The store URL is not valid.")
                    }
                    do {
                        return StoreFetchOutcome(indexURL: record.indexURL,
                                                 fetched: try await ExtensionStore.fetchStore(url), error: nil)
                    } catch {
                        return StoreFetchOutcome(indexURL: record.indexURL, fetched: nil,
                                                 error: error.localizedDescription)
                    }
                }
            }
            var outcomes: [StoreFetchOutcome] = []
            for await outcome in group { outcomes.append(outcome) }
            return outcomes
        }
        var byURL: [String: StoreFetchOutcome] = [:]
        for result in results { byURL[result.indexURL] = result }

        var updatedRecords: [ExtensionStoreRecord] = []
        var mergedListings: [ExtensionListing] = []
        var errors: [String: String] = [:]
        for original in records {
            guard let result = byURL[original.indexURL] else { continue }
            if let fetched = result.fetched {
                var record = fetched.record
                record.indexURL = original.indexURL
                record.resolvedIndexURL = fetched.record.resolvedIndexURL ?? original.resolvedIndexURL
                updatedRecords.append(record)
                mergedListings += fetched.extensions.map { ExtensionListing(store: record, entry: $0) }
            } else {
                let message = result.error ?? YKExtensionStrings.storeDidNotAnswer
                errors[original.indexURL] = message
                updatedRecords.append(original.failed(message))
            }
        }
        return (updatedRecords, mergedListings, errors)
    }

    // MARK: Sections

    private func rebuildSections() {
        sections = buildSections()
        table.reloadData()
    }

    private func buildSections() -> [ExtensionListSection] {
        if let fatalMessage {
            bannerHost?.isHidden = true
            return [ExtensionListSection(title: YKExtensionStrings.extensionTitle.uppercased(), rows: [.fatal(fatalMessage)])]
        }
        let query = ExtensionQuery(searchField.text ?? "")
        var sections: [ExtensionListSection] = []

        if importInProgress {
            sections.append(ExtensionListSection(
                title: YKExtensionStrings.importing.uppercased(),
                rows: [.notice(id: "import", title: YKExtensionStrings.importing,
                               body: YKExtensionFormat.phase(importPhase ?? .preparing),
                               primary: nil, secondary: nil)]))
        }

        var updateRows: [ExtensionListRow] = []
        var notLoadedRows: [ExtensionListRow] = []
        var installedRows: [ExtensionListRow] = []
        let sortedInstalled = installed.sorted {
            $0.displayName(in: listings).localizedCaseInsensitiveCompare($1.displayName(in: listings))
                == .orderedAscending
        }
        var hiddenByLanguage = 0
        for item in sortedInstalled {
            let status = status(for: item)
            let update = ExtensionUpdatePolicy.update(for: item, in: listings)
            if !matches(item: item, query: query) { continue }
            if !YKExtensionSettings.isLanguageVisible(item.sources.map(\.language),
                                                      preferences: context.preferences) {
                hiddenByLanguage += 1
                continue
            }
            if let update {
                updateRows.append(.installed(item, status, update))
            } else if status.isActive {
                installedRows.append(.installed(item, status, nil))
            } else {
                notLoadedRows.append(.installed(item, status, nil))
            }
        }
        if !updateRows.isEmpty {
            sections.append(ExtensionListSection(title: YKText("Updates").uppercased(), rows: updateRows))
        }
        if !notLoadedRows.isEmpty {
            sections.append(ExtensionListSection(title: YKExtensionStrings.notLoaded.uppercased(), rows: notLoadedRows))
        }
        if !installedRows.isEmpty {
            sections.append(ExtensionListSection(title: YKExtensionStrings.installed.uppercased(), rows: installedRows))
        }
        if hiddenByLanguage > 0 {
            sections.append(ExtensionListSection(
                title: YKText("Language filter").uppercased(),
                rows: [.notice(
                    id: "language-hidden",
                    title: YKText("Hidden by the language filter"),
                    body: hiddenByLanguage == 1
                        ? YKText("1 installed extension is hidden. Turn its language on to show it.")
                        : YKText("\(hiddenByLanguage) installed extensions are hidden. Turn their languages on to show them."),
                    primary: .languageFilter, secondary: nil)]))
        }

        if !storeErrors.isEmpty {
            let names = stores.filter { storeErrors[$0.indexURL] != nil }.map(\.name).sorted()
            let first = storeErrors.values.sorted().first ?? ""
            sections.append(ExtensionListSection(
                title: YKExtensionStrings.extensionStores.uppercased(),
                rows: [.notice(id: "stores-error",
                               title: YKExtensionStrings.storeReadFailure,
                               body: names.joined(separator: ", ") + ". " + first, primary: .retryStores, secondary: .stores)]))
        }
        if let storeFileError {
            sections.append(ExtensionListSection(
                title: YKExtensionStrings.extensionStores.uppercased(),
                rows: [.notice(id: "store-file-error", title: YKExtensionStrings.storeFileError, body: storeFileError,
                               primary: .retryAll, secondary: .stores)]))
        }
        if let sourceRefreshWarning {
            sections.append(ExtensionListSection(
                title: YKExtensionStrings.sources.uppercased(),
                rows: [.notice(id: "source-refresh", title: YKExtensionStrings.sourceListNotRefreshed,
                               body: sourceRefreshWarning, primary: .retrySources, secondary: nil)]))
        }

        let available = availableGroups(query: query)
        for group in available.groups {
            sections.append(ExtensionListSection(title: group.title, rows: group.rows))
        }

        let storesUnreadable = storeFileError != nil
            || (!stores.isEmpty && storeErrors.count == stores.count)
        if storesUnreadable, !importInProgress, query.isEmpty {
            sections.append(ExtensionListSection(
                title: YKText("Import").uppercased(),
                rows: [.notice(id: "import-apk",
                               title: YKText("Install from an APK file"),
                               body: YKText("Store results are unavailable. A local APK file can still be checked and installed."),
                               primary: .chooseAPK, secondary: nil)]))
        }

        let hasExtensionRows = !updateRows.isEmpty || !notLoadedRows.isEmpty || !installedRows.isEmpty
            || !available.groups.isEmpty
        if !hasExtensionRows, hiddenByLanguage == 0, query.isEmpty,
           storeErrors.isEmpty, storeFileError == nil {
            sections.append(ExtensionListSection(title: YKExtensionStrings.available.uppercased(), rows: [.emptyAvailable]))
        } else if !hasExtensionRows, !query.isEmpty {
            let hiddenResults = available.hiddenByLanguage
            let body = hiddenResults > 0
                ? (hiddenResults == 1
                    ? YKText("1 match is hidden by the language filter. Turn its language on to show it.")
                    : YKText("\(hiddenResults) matches are hidden by the language filter. Turn their languages on to show them."))
                : YKExtensionStrings.noMatchBody
            sections.append(ExtensionListSection(
                title: YKExtensionStrings.results.uppercased(),
                rows: [.notice(id: "no-results", title: YKExtensionStrings.noMatch,
                               body: body,
                               primary: hiddenResults > 0 ? .languageFilter : nil,
                               secondary: nil)]))
        }
        applyBanner()
        return sections
    }

    /// The banner and the tab badge use the same count: every installed extension with a newer store version.
    private var pendingUpdateCount: Int {
        installed.reduce(0) { count, item in
            count + (ExtensionUpdatePolicy.update(for: item, in: listings) == nil ? 0 : 1)
        }
    }

    private func applyBanner() {
        let count = pendingUpdateCount
        bannerHost?.isHidden = count == 0
        banner.configure(count: count)
    }

    private func availableGroups(query: ExtensionQuery)
        -> (groups: [(title: String, rows: [ExtensionListRow])], hiddenByLanguage: Int) {
        var installedSigners: [String: Set<String>] = [:]
        for item in installed {
            installedSigners[item.packageName, default: []].insert(item.signer.lowercased())
        }
        let warnings = enabledWarnings()
        var best: [String: ExtensionListing] = [:]
        var hidden: Set<String> = []
        for listing in listings {
            if installedSigners[listing.entry.packageName]?.contains(
                listing.store.signingKey.lowercased()) == true { continue }
            let warningKey = warningKey(listing.entry.warning)
            guard warnings.contains(warningKey) else { continue }
            guard query.matches(
                name: listing.entry.name,
                sourceNames: listing.entry.sources.map(\.name),
                sourceURLs: listing.entry.sources.map(\.homeURL),
                sourceIDs: listing.entry.sources.map(\.id)) else { continue }
            let key = listing.entry.packageName + "\u{1F}" + listing.store.signingKey.lowercased()
            guard YKExtensionSettings.isLanguageVisible(listing.entry.sources.map(\.language),
                                                        preferences: context.preferences) else {
                hidden.insert(key)
                continue
            }
            if let current = best[key] {
                if listing.entry.versionCode > current.entry.versionCode
                    || (listing.entry.versionCode == current.entry.versionCode
                        && (listing.entry.libraryVersionValue ?? 0) > (current.entry.libraryVersionValue ?? 0)) {
                    best[key] = listing
                }
            } else {
                best[key] = listing
            }
        }
        var groups: [String: [ExtensionListing]] = [:]
        for listing in best.values {
            let label = YKExtensionStrings.language(listing.entry.sources.map(\.language))
            groups[label.isEmpty ? YKExtensionStrings.available : label, default: []].append(listing)
        }
        let sorted = groups.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { key in
                let rows = (groups[key] ?? []).sorted {
                    $0.entry.name.localizedCaseInsensitiveCompare($1.entry.name) == .orderedAscending
                }.map { ExtensionListRow.available($0) }
                return (title: key, rows: rows)
            }
        return (sorted, hidden.count)
    }

    private func matches(item: InstalledExtension, query: ExtensionQuery) -> Bool {
        let listing = item.listing(in: listings)
        var ids = listing?.entry.sources.filter { storeSource in
            item.sources.contains { $0.name == storeSource.name }
        }.map(\.id) ?? []
        for source in item.sources {
            if let stable = sourceMetadata[source.sourceID(packageName: item.packageName)]?.stableID,
               !stable.isEmpty {
                ids.append(stable)
            }
        }
        return query.matches(name: item.displayName(in: listings),
                             sourceNames: item.sources.map(\.name),
                             sourceURLs: item.sources.map(\.baseURL),
                             sourceIDs: ids)
    }

    private func enabledWarnings() -> Set<String> {
        let values = context.preferences.strings("enabled_content_warnings",
                                                 default: ["SAFE", "MIXED", "NSFW"])
        return Set(values.map { $0.uppercased() })
    }

    private func warningKey(_ warning: StoreExtension.Warning) -> String {
        switch warning {
        case .safe: "SAFE"
        case .mixed: "MIXED"
        case .nsfw: "NSFW"
        }
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        YKExtensionSectionHeader(title: sections[section].title)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .installed(let item, let status, let update):
            let cell = tableView.dequeueReusableCell(withIdentifier: "installed", for: indexPath)
            guard let cell = cell as? YKExtensionInstalledCell else { return cell }
            let model = installedModel(item, status: status, update: update)
            cell.configure(model, onSettings: { [weak self] in
                self?.openDetail(item)
            }, onSecond: secondAction(item: item, status: status, update: update))
            return cell
        case .available(let listing):
            let cell = tableView.dequeueReusableCell(withIdentifier: "extension", for: indexPath)
            guard let cell = cell as? YKExtensionItemCell else { return cell }
            let model = availableModel(listing)
            cell.configure(model, onAction: { [weak self] in self?.install(listing: listing) })
            return cell
        case .notice(let id, let title, let body, let primary, let secondary):
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            configureNotice(cell, id: id, title: title, body: body, primary: primary, secondary: secondary)
            return cell
        case .emptyAvailable:
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            let body = stores.isEmpty
                ? YKText("No extension repository is configured. Choose an APK file that you supply, or add an extension store.")
                : YKText("The extension stores returned no matching extension. Check your connection and try again.")
            cell.configure(title: stores.isEmpty ? YKExtensionStrings.noExtensionsAvailable : YKExtensionStrings.noMatchInStores,
                           body: body,
                           primary: importInProgress ? nil : YKExtensionCellAction(YKExtensionStrings.chooseAPK) {
                               [weak self] in self?.chooseAPKFile()
                           },
                           secondary: YKExtensionCellAction(YKExtensionStrings.extensionStores) {
                               [weak self] in self?.openStores()
                           })
            return cell
        case .fatal(let message):
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            cell.configure(title: YKExtensionStrings.extensionsUnavailable, body: message,
                           primary: YKExtensionCellAction(YKExtensionStrings.tryAgain) {
                               [weak self] in self?.loadAll(refreshStores: true)
                           }, secondary: nil)
            return cell
        }
    }

    func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? {
        if case .installed = sections[indexPath.section].rows[indexPath.row] { return indexPath }
        return nil
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard case .installed(let item, _, _) = sections[indexPath.section].rows[indexPath.row] else { return }
        openDetail(item)
    }

    private func openDetail(_ item: InstalledExtension) {
        navigationController?.pushViewController(
            YKExtensionDetailViewController(context: context, packageName: item.packageName), animated: true)
    }

    // MARK: Cells

    private func installedModel(_ item: InstalledExtension, status: ExtensionStatus,
                                update: ExtensionListing?) -> YKExtensionInstalledModel {
        let name = item.displayName(in: listings)
        let repo = item.store(in: listings, stores: stores)?.name
        let language = YKExtensionStrings.language(item.sources.map(\.language))
        var model = YKExtensionInstalledModel(
            title: name,
            repo: repo ?? YKText("Unknown store"),
            meta: [language, item.versionName].filter { !$0.isEmpty }.joined(separator: " · "),
            settingsLabel: "\(YKText("Settings")) \(name)")
        model.iconURL = (update ?? item.listing(in: listings))?.entry.iconURL
        if let warning = update?.entry.warning ?? item.listing(in: listings)?.entry.warning,
           let label = YKExtensionStrings.warning(warning) {
            model.pills.append((label, YKTokens.destructive, YKTokens.surface))
        }
        if status.isActive {
            model.pills.append((YKExtensionStrings.trusted, YKTokens.accent, YKTokens.accentSoft))
        } else if let label = YKExtensionStrings.status(status) {
            model.pills.append((label, YKTokens.destructive, YKTokens.surface))
        }
        if update != nil {
            model.updateLabel = "\(YKExtensionStrings.update) \(name)"
        } else if case .untrusted = status {
            model.trustLabel = "\(YKExtensionStrings.trust) \(name)"
        }
        if let partial = sourceFailures.first(where: {
            $0.packageName == item.packageName && $0.index != nil
        }) {
            model.pills.append((YKExtensionStrings.sourceError, YKTokens.destructive, YKTokens.surface))
            model.error = model.error ?? partial.message
        }
        model.phase = phases[item.packageName]
        model.error = model.error ?? actionErrors[item.packageName]
        return model
    }

    /// Combines declared trust and library metadata with the engine's actual load result.
    private func status(for item: InstalledExtension) -> ExtensionStatus {
        let declared = item.status(trust: trust, root: context.paths.root)
        guard declared.isActive else { return declared }
        if let failure = sourceFailures.first(where: {
            $0.packageName == item.packageName && $0.index == nil
        }) {
            return .failed(failure.message)
        }
        if context.preferences.bool("apply_content_warnings_to_installed", default: true),
           let warning = item.listing(in: listings)?.entry.warning,
           !enabledWarnings().contains(warningKey(warning)) {
            return .filtered
        }
        return declared
    }

    /// The real pending-update count for the shell badge. It is written only after a store check.
    private func publishUpdateCount() {
        guard storeFileError == nil else { return }
        guard hasCheckedStores || stores.isEmpty else { return }
        context.preferences.set(pendingUpdateCount, for: "ext_updates_count")
    }

    private func applySourceRefresh(_ result: SourceRefreshResult) {
        sourceRefreshWarning = result.warning
        sourceFailures = result.failures
        sourceMetadata = result.sources.reduce(into: [:]) { $0[$1.id] = $1 }
    }

    private func availableModel(_ listing: ExtensionListing) -> YKExtensionItemModel {
        var model = YKExtensionItemModel(
            title: listing.entry.name,
            subtitle: listing.store.name,
            meta: ["v\(listing.entry.versionName)", YKExtensionStrings.libraryLabel(listing.entry.libraryVersion),
                   YKExtensionStrings.language(listing.entry.sources.map(\.language))].joined(separator: " · "))
        if let label = YKExtensionStrings.warning(listing.entry.warning) {
            model.pills.append((label, YKTokens.destructive, YKTokens.surface))
        }
        if let current = installed.first(where: { $0.packageName == listing.entry.packageName }),
           current.signer.caseInsensitiveCompare(listing.store.signingKey) != .orderedSame {
            model.pills.append((YKExtensionStrings.differentSigner, YKTokens.destructive, YKTokens.surface))
            model.subtitle = YKExtensionStrings.installedDifferentSigner
        } else {
            model.actionSymbol = "arrow.down.circle"
            model.actionLabel = "\(YKExtensionStrings.install) \(listing.entry.name)"
        }
        model.showsChevron = false
        model.iconURL = listing.entry.iconURL
        model.phase = phases[listing.entry.packageName]
        model.error = actionErrors[listing.entry.packageName]
        return model
    }

    private func configureNotice(_ cell: YKExtensionMessageCell, id: String, title: String, body: String,
                                 primary: ExtensionNoticeAction?, secondary: ExtensionNoticeAction?) {
        func closure(_ action: ExtensionNoticeAction) -> @MainActor () -> Void {
            { [weak self] in self?.perform(action) }
        }
        cell.configure(title: title, body: body,
                       primary: primary.map { action in
                           YKExtensionCellAction(action.title, handler: closure(action))
                       },
                       secondary: secondary.map { action in
                           YKExtensionCellAction(action.title, handler: closure(action))
                       })
    }

    private func perform(_ action: ExtensionNoticeAction) {
        switch action {
        case .chooseAPK: chooseAPKFile()
        case .stores: openStores()
        case .retryStores, .retryAll: loadAll(refreshStores: true)
        case .retrySources:
            Task { [weak self] in
                guard let self else { return }
                self.applySourceRefresh(await YKExtensionEngine.refreshSources(paths: self.context.paths))
                self.rebuildSections()
            }
        case .languageFilter:
            openLanguageFilter()
        case .trust(let item):
            presentTrustOnly(item)
        }
    }

    // MARK: Extension tab actions (the Browse top bar)

    func focusExtensionSearch() {
        searchField.becomeFirstResponder()
    }

    func presentExtensionOverflow(from source: UIView) {
        let items = [
            YKMenuItem(YKText("Filter"), icon: UIImage(systemName: "line.3.horizontal.decrease")) { [weak self] in
                self?.openLanguageFilter()
            },
            YKMenuItem(YKText("Install from file"), icon: UIImage(systemName: "doc.badge.plus")) { [weak self] in
                self?.chooseAPKFile()
            },
            YKMenuItem(YKExtensionStrings.extensionStores,
                       icon: UIImage(systemName: "shippingbox")) { [weak self] in
                self?.openStores()
            },
        ]
        YKMenu.present(items, from: source)
    }

    // MARK: Actions

    /// The one conditional action of an installed row: Update while one exists, else Trust.
    private func secondAction(item: InstalledExtension, status: ExtensionStatus,
                              update: ExtensionListing?) -> (@MainActor () -> Void)? {
        if let update {
            return { [weak self] in self?.install(listing: update) }
        }
        if case .untrusted = status {
            return { [weak self] in self?.presentTrustOnly(item) }
        }
        return nil
    }

    private func install(listing: ExtensionListing) {
        let packageName = listing.entry.packageName
        guard activeTasks[packageName] == nil else { return }
        actionErrors[packageName] = nil
        phases[packageName] = .preparing
        reloadRow(packageName)
        activeTasks[packageName] = Task { [weak self] in
            guard let self else { return }
            defer {
                self.activeTasks[packageName] = nil
                self.phases[packageName] = nil
                self.reloadRow(packageName)
            }
            do {
                print("[ext] start \(packageName)")
                let prepared = try await ExtensionInstaller.download(
                    listing, installed: self.installed
                ) { [weak self] phase in self?.setPhase(packageName, phase) }
                let trusted = try YKExtensionTrust.isTrusted(
                    packageName: packageName, signer: prepared.inspection.signer, paths: self.context.paths)
                if !trusted {
                    guard await self.askTrust(prepared: prepared) else { return }
                    try YKExtensionTrust.trust(packageName: packageName,
                                               signer: prepared.inspection.signer, paths: self.context.paths)
                }
                print("[ext] prepared \(packageName), signer trusted")
                try await self.finishInstall(prepared, packageName: packageName)
            } catch {
                print("[ext] failed \(packageName): \(error)")
                self.failInstall(packageName, error)
            }
        }
    }

    /// A trust-only action for a package whose code is already on the device.
    private func presentTrustOnly(_ item: InstalledExtension) {
        guard ExtensionTrustPolicy.normalized(item.signer) != nil else {
            presentAlert(title: YKExtensionStrings.cannotTrust, message: YKExtensionStrings.cannotTrustNoSigner)
            return
        }
        let request = YKExtensionTrustRequest(
            packageName: item.packageName, name: item.displayName(in: listings),
            versionName: item.versionName, versionCode: item.versionCode,
            libraryVersion: item.libraryVersion ?? "", signer: item.signer,
            warning: item.listing(in: listings)?.entry.warning ?? .safe,
            storeName: item.store(in: listings, stores: stores)?.name,
            installedVersionCode: item.versionCode, action: .trustOnly)
        let sheet = YKExtensionTrustSheet(request: request)
        sheet.onResult = { [weak self] approved in
            guard let self, approved else { return }
            do {
                try YKExtensionTrust.trust(packageName: item.packageName, signer: item.signer,
                                           paths: self.context.paths)
                UIAccessibility.post(notification: .announcement,
                                     argument: "\(request.name) \(YKExtensionStrings.trusted)")
                Task { await self.loadLocal() }
            } catch {
                self.presentAlert(title: YKExtensionStrings.cannotTrust, message: error.localizedDescription)
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func askTrust(prepared: PreparedExtension, signerTrusted: Bool = false) async -> Bool {
        guard view.window != nil else { return false }
        let current = installed.first { $0.packageName == prepared.inspection.packageName }
        let request = YKExtensionTrustRequest(
            packageName: prepared.inspection.packageName, name: prepared.inspection.name,
            versionName: prepared.inspection.versionName, versionCode: prepared.inspection.versionCode,
            libraryVersion: prepared.inspection.libraryVersion, signer: prepared.inspection.signer,
            warning: prepared.inspection.warning, storeName: prepared.storeName,
            installedVersionCode: current?.versionCode,
            action: current == nil ? .install : .update,
            apkSHA256: prepared.inspection.apkSHA256, signerTrusted: signerTrusted)
        return await withCheckedContinuation { continuation in
            let sheet = YKExtensionTrustSheet(request: request)
            sheet.onResult = { approved in continuation.resume(returning: approved) }
            YKSheetController.present(sheet, from: self)
        }
    }

    private func finishInstall(_ prepared: PreparedExtension, packageName: String) async throws {
        print("[ext] engine install \(packageName)")
        let installedItem = try await ExtensionInstaller.install(
            prepared, paths: context.paths
        ) { [weak self] phase in self?.setPhase(packageName, phase) }
        YKEngineAPI.invalidateSourceCache()
        print("[ext] engine ok \(installedItem.packageName)")
        phases[packageName] = nil
        actionErrors[packageName] = nil
        UIAccessibility.post(notification: .announcement,
                             argument: "\(installedItem.packageName) \(YKExtensionStrings.installed)")
        await loadLocal()
        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
        applySourceRefresh(await YKExtensionEngine.refreshSources(paths: context.paths))
        rebuildSections()
    }

    private func updateAll() {
        guard !isLoading else { return }
        let targets = installed.filter { item in
            ExtensionUpdatePolicy.update(for: item, in: listings) != nil
        }
        guard !targets.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            var failures: [String] = []
            for item in targets {
                guard let listing = ExtensionUpdatePolicy.update(for: item, in: self.listings) else { continue }
                let packageName = item.packageName
                guard self.activeTasks[packageName] == nil else { continue }
                let status = self.status(for: item)
                guard status.isActive else {
                    // No install without trust, so an inactive row stays as it is and says why.
                    let reason = YKExtensionStrings.status(status) ?? YKText("This extension is not available.")
                    failures.append("\(item.displayName(in: self.listings)): \(reason)")
                    continue
                }
                self.phases[packageName] = .preparing
                self.reloadRow(packageName)
                do {
                    let prepared = try await ExtensionInstaller.download(
                        listing, installed: self.installed
                    ) { [weak self] phase in self?.setPhase(packageName, phase) }
                    let trusted = try YKExtensionTrust.isTrusted(
                        packageName: packageName, signer: prepared.inspection.signer, paths: self.context.paths)
                    guard trusted else { throw ExtensionInstallError.notTrusted(packageName) }
                    _ = try await ExtensionInstaller.install(
                        prepared, paths: self.context.paths
                    ) { [weak self] phase in self?.setPhase(packageName, phase) }
                } catch {
                    failures.append("\(item.displayName(in: self.listings)): \(error.localizedDescription)")
                }
                self.phases[packageName] = nil
                self.reloadRow(packageName)
            }
            await self.loadLocal()
            NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
            self.applySourceRefresh(await YKExtensionEngine.refreshSources(paths: self.context.paths))
            self.rebuildSections()
            if failures.isEmpty {
                UIAccessibility.post(notification: .announcement,
                                     argument: YKExtensionStrings.extensionsUpdated)
            } else {
                self.presentAlert(title: YKExtensionStrings.extensionsDidNotUpdate,
                                  message: failures.joined(separator: "\n"))
            }
        }
    }

    private func failInstall(_ packageName: String, _ error: Error) {
        actionErrors[packageName] = error.localizedDescription
        phases[packageName] = nil
        reloadRow(packageName)
        UIAccessibility.post(notification: .announcement,
                             argument: "\(packageName): \(error.localizedDescription)")
    }

    private func setPhase(_ packageName: String, _ phase: ExtensionInstallPhase) {
        phases[packageName] = phase
        reloadRow(packageName)
    }

    private func loadLocal() async {
        do {
            installed = try await YKExtensionEngine.installed(paths: context.paths)
            trust = try YKExtensionTrust.entries(paths: context.paths)
            fatalMessage = nil
            if hasCheckedStores { publishUpdateCount() }
            rebuildSections()
        } catch {
            fatalMessage = error.localizedDescription
            rebuildSections()
        }
    }

    private func reloadRow(_ packageName: String) {
        for (sectionIndex, section) in sections.enumerated() {
            for (rowIndex, row) in section.rows.enumerated() {
                guard case .installed(let item, _, _) = row else { continue }
                if item.packageName == packageName {
                    table.reloadRows(at: [IndexPath(row: rowIndex, section: sectionIndex)], with: .none)
                    return
                }
            }
        }
        for (sectionIndex, section) in sections.enumerated() {
            for (rowIndex, row) in section.rows.enumerated() {
                guard case .available(let listing) = row else { continue }
                if listing.entry.packageName == packageName {
                    table.reloadRows(at: [IndexPath(row: rowIndex, section: sectionIndex)], with: .none)
                    return
                }
            }
        }
    }

    // MARK: APK import

    private func chooseAPKFile() {
        guard !importInProgress else { return }
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [UTType(filenameExtension: "apk") ?? .data], asCopy: false)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, !importInProgress else { return }
        importInProgress = true
        importPhase = .preparing
        rebuildSections()
        let beginImport: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            Task { [weak self] in
                guard let self else { return }
                do {
                    let prepared = try await ExtensionInstaller.importCopy(
                        from: url, installed: self.installed
                    ) { [weak self] phase in
                        self?.importPhase = phase
                        self?.rebuildSections()
                    }
                    let trusted = try YKExtensionTrust.isTrusted(
                        packageName: prepared.inspection.packageName,
                        signer: prepared.inspection.signer, paths: self.context.paths)
                    importPhase = nil
                    importInProgress = false
                    rebuildSections()
                    guard await self.askTrust(prepared: prepared, signerTrusted: trusted) else { return }
                    if !trusted {
                        try YKExtensionTrust.trust(packageName: prepared.inspection.packageName,
                                                   signer: prepared.inspection.signer, paths: self.context.paths)
                    }
                    try await self.finishInstall(prepared, packageName: prepared.inspection.packageName)
                    importInProgress = false
                    importPhase = nil
                    rebuildSections()
                } catch {
                    importInProgress = false
                    importPhase = nil
                    rebuildSections()
                    self.presentAlert(title: YKExtensionStrings.apkNotInstalled, message: error.localizedDescription)
                }
            }
        }
        // The trust sheet must not appear while the document picker leaves the screen, or it can take no touches.
        if controller.presentingViewController != nil, !controller.isBeingDismissed {
            controller.dismiss(animated: true, completion: beginImport)
        } else {
            beginImport()
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        importInProgress = false
        importPhase = nil
        rebuildSections()
    }

    // MARK: Stores

    private func openStores() {
        navigationController?.pushViewController(
            YKExtensionStoresViewController(context: context), animated: true)
    }

    private func openLanguageFilter() {
        navigationController?.pushViewController(
            YKExtensionFilterViewController(context: context, languages: languageCounts()), animated: true)
    }

    /// Every language that an installed or a listed extension declares, with its extension count.
    private func languageCounts() -> [(code: String, count: Int)] {
        var counts: [String: Set<String>] = [:]
        func add(_ codes: [String], id: String) {
            for code in Set(codes.filter { !$0.isEmpty }) {
                counts[code, default: []].insert(id)
            }
        }
        for item in installed {
            add(item.sources.map(\.language), id: "i:" + item.packageName)
        }
        for listing in listings {
            add(listing.entry.sources.map(\.language), id: "l:" + listing.entry.packageName)
        }
        return counts.map { (code: $0.key, count: $0.value.count) }
            .sorted { YKSourceLanguage.sortKey($0.code) < YKSourceLanguage.sortKey($1.code) }
    }

    // MARK: Query

    @objc private func queryChanged() {
        rebuildSections()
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
        rebuildSections()
        return true
    }

    // MARK: Notifications

    @objc private func extensionsChanged() {
        guard isViewLoaded, view.window != nil, presentedViewController == nil else {
            needsReload = true
            return
        }
        Task { [weak self] in await self?.loadLocal() }
    }

    @objc private func appForegrounded() {
        guard isViewLoaded, view.window != nil else {
            needsReload = true
            return
        }
        loadAll(refreshStores: true)
    }

    private func presentAlert(title: String, message: String) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKExtensionStrings.ok, style: .default)], from: view)
    }
}

// MARK: - Section model

private struct ExtensionListSection {
    var title: String
    var rows: [ExtensionListRow]
}

private enum ExtensionNoticeAction: Sendable {
    case chooseAPK
    case stores
    case retryStores
    case retryAll
    case retrySources
    case languageFilter
    case trust(InstalledExtension)

    @MainActor
    var title: String {
        switch self {
        case .chooseAPK: YKExtensionStrings.chooseAPK
        case .stores: YKExtensionStrings.extensionStores
        case .retryStores: YKExtensionStrings.retryStores
        case .retryAll: YKExtensionStrings.tryAgain
        case .retrySources: YKExtensionStrings.refreshSources
        case .languageFilter: YKText("Filter by language")
        case .trust: YKExtensionStrings.trust
        }
    }
}

private enum ExtensionListRow {
    case installed(InstalledExtension, ExtensionStatus, ExtensionListing?)
    case available(ExtensionListing)
    case notice(id: String, title: String, body: String,
                primary: ExtensionNoticeAction?, secondary: ExtensionNoticeAction?)
    case emptyAvailable
    case fatal(String)
}

/// One switch row per language. A change filters the installed list and the store list at once.
private final class YKExtensionFilterViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let languages: [(code: String, count: Int)]
    private let table = UITableView(frame: .zero, style: .plain)
    private let stateHost = UIView()

    init(context: YKAppContext, languages: [(code: String, count: Int)]) {
        self.context = context
        self.languages = languages
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Filter extensions")))
        table.backgroundColor = .clear
        table.disableOverscroll()
        table.separatorColor = YKTokens.separator
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 60
        table.register(YKExtensionToggleCell.self, forCellReuseIdentifier: "language")
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = table
        if languages.isEmpty {
            table.isHidden = true
            showEmptyState()
        }
    }

    private func showEmptyState() {
        stateHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stateHost)
        let state = YKEmptyStateView(
            symbol: "globe",
            title: YKText("No extension languages"),
            body: YKText("Install an extension or add an extension store to filter by language."))
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            stateHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        languages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "language", for: indexPath)
        guard let cell = cell as? YKExtensionToggleCell, languages.indices.contains(indexPath.row) else {
            return cell
        }
        let language = languages[indexPath.row]
        cell.configure(
            title: YKSourceLanguage.displayName(language.code),
            subtitle: YKExtensionStrings.extensionCount(language.count),
            isOn: YKExtensionSettings.isLanguageEnabled(language.code, preferences: context.preferences)
        ) { [weak self] isOn in
            guard let self else { return }
            YKExtensionSettings.setLanguage(language.code, enabled: isOn, preferences: self.context.preferences)
        }
        return cell
    }
}
