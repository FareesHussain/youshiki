import UIKit

/// One installed extension: identity and stats, one switch per source, incognito, trust, uninstall and
/// App info. Enable all, Disable all and Clear cookies sit in the overflow.
/// Source preferences open the shared Browse screen; the engine performs every source action.
final class YKExtensionDetailViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let packageName: String
    private let table = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)

    private var item: InstalledExtension?
    private var trust: [ExtensionTrustEntry] = []
    private var stores: [ExtensionStoreRecord] = []
    private var store: ExtensionStoreRecord?
    private var storeEntry: StoreExtension?
    private var sourceFailures: [YKSourceFailure] = []
    private var sourceMetadata: [String: YKSource] = [:]
    private var configurations: [String: SourceConfiguration] = [:]
    private var enabledSourceIDs: Set<String> = []
    private var incognito = false
    private var sections: [DetailSection] = []
    private var fatalMessage: String?
    private var cookieClearInProgress = false

    private var extensionName: String {
        storeEntry?.name ?? item?.packageName ?? packageName
    }

    init(context: YKAppContext, packageName: String) {
        self.context = context
        self.packageName = packageName
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKExtensionStrings.extensionInfo))
        configureTable()
        load()
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.disableOverscroll()
        table.separatorColor = YKTokens.separator
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 96
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 48
        table.contentInset.bottom = YKSpace.xxl
        table.register(YKExtensionDetailHeaderCell.self, forCellReuseIdentifier: "header")
        table.register(YKExtensionSourceCell.self, forCellReuseIdentifier: "source")
        table.register(YKExtensionToggleCell.self, forCellReuseIdentifier: "toggle")
        table.register(YKExtensionActionRowCell.self, forCellReuseIdentifier: "actions")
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
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        primaryScrollView = table
    }

    // MARK: Load

    private func load() {
        spinner.startAnimating()
        Task { [weak self] in
            guard let self else { return }
            do {
                let installed = try await YKExtensionEngine.installed(paths: self.context.paths)
                guard let item = installed.first(where: { $0.packageName == self.packageName }) else {
                    self.item = nil
                    self.fatalMessage = YKExtensionStrings.notInstalled
                    self.finishLoading()
                    return
                }
                self.item = item
                self.trust = try YKExtensionTrust.entries(paths: self.context.paths)
                let sourceState = await YKExtensionEngine.refreshSources(paths: self.context.paths)
                self.sourceFailures = sourceState.failures
                self.sourceMetadata = sourceState.sources.reduce(into: [:]) { $0[$1.id] = $1 }
                self.stores = try ExtensionStoreRegistry(root: self.context.paths.root).loadOrSeed()
                self.enabledSourceIDs = YKExtensionSettings.disabledSourceIDs(self.context.preferences)
                self.incognito = YKExtensionSettings.isIncognito(
                    packageName: item.packageName, preferences: self.context.preferences)
                self.topBar?.title = item.packageName
                await self.loadStoreMetadata(for: item)
                await self.probeSourcePreferences(for: item)
                self.topBar?.title = self.extensionName
                self.fatalMessage = nil
                self.finishLoading()
            } catch {
                self.fatalMessage = error.localizedDescription
                self.finishLoading()
            }
        }
    }

    private func finishLoading() {
        spinner.stopAnimating()
        rebuildSections()
    }

    /// The store metadata is optional. A failed lookup changes no extension state.
    private func loadStoreMetadata(for item: InstalledExtension) async {
        guard let matching = stores.first(where: {
            !$0.signingKey.isEmpty && $0.signingKey.caseInsensitiveCompare(item.signer) == .orderedSame
        }) else { return }
        store = matching
        guard let extensions = try? await ExtensionStore.listings(for: matching) else { return }
        storeEntry = extensions
            .filter { $0.packageName == item.packageName }
            .max { $0.versionCode < $1.versionCode }
    }

    private func probeSourcePreferences(for item: InstalledExtension) async {
        var result: [String: SourceConfiguration] = [:]
        for source in item.sources {
            result[source.sourceID(packageName: item.packageName)] =
                await YKExtensionEngine.sourceConfiguration(sourceID: source.sourceID(packageName: item.packageName))
        }
        configurations = result
    }

    // MARK: Sections

    private func rebuildSections() {
        // The source actions need a source. An extension without one offers no More button.
        topBar?.actions = (item?.sources.isEmpty ?? true) ? [] : [
            YKTopBar.Action(id: "extension.more", symbol: "ellipsis",
                            label: YKText("More options")) { [weak self] in
                self?.showOverflow()
            },
        ]
        sections = buildSections()
        table.reloadData()
    }

    private func buildSections() -> [DetailSection] {
        if let fatalMessage {
            return [DetailSection(title: YKExtensionStrings.extensionTitle.uppercased(), rows: [.message(
                id: "fatal", title: YKExtensionStrings.extensionUnavailable, body: fatalMessage, primary: nil,
                secondary: YKExtensionCellAction(YKExtensionStrings.goBack) { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                })])]
        }
        guard let item else { return [] }
        var sections: [DetailSection] = [
            DetailSection(title: YKExtensionStrings.extensionTitle.uppercased(), rows: [.header]),
        ]
        var sourceRows = item.sources.map { DetailRow.source($0) }
        if sourceRows.isEmpty {
            sourceRows = [.message(id: "no-sources", title: YKExtensionStrings.noSources,
                                   body: YKExtensionStrings.noSourcesBody, primary: nil, secondary: nil)]
        }
        sections.append(DetailSection(title: YKExtensionStrings.sources.uppercased(), rows: sourceRows))

        let options: [DetailRow] = [.incognito, .trust, .actions]
        sections.append(DetailSection(title: YKExtensionStrings.options.uppercased(), rows: options))
        return sections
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
        case .header:
            let cell = tableView.dequeueReusableCell(withIdentifier: "header", for: indexPath)
            guard let cell = cell as? YKExtensionDetailHeaderCell, let item else { return cell }
            let status = status(for: item)
            let model = YKExtensionDetailHeaderCell.Model(
                name: extensionName, packageName: item.packageName,
                versionName: item.versionName, libraryVersion: item.libraryVersion ?? "",
                language: item.languageLabel, warning: storeEntry?.warning, status: status,
                signer: item.signer, repo: store?.name ?? "",
                storeURL: store?.websiteURL,
                iconURL: YKExtensionIcons.iconURL(forSourceID: item.packageName, paths: context.paths))
            cell.configure(model, onCopy: { [weak self] in self?.copySigner(item.signer) },
                           onStore: { [weak self] in self?.openStore() })
            return cell
        case .source(let source):
            let cell = tableView.dequeueReusableCell(withIdentifier: "source", for: indexPath)
            guard let cell = cell as? YKExtensionSourceCell, let item else { return cell }
            let sourceID = source.sourceID(packageName: item.packageName)
            let configuration = configurations[sourceID] ?? .notConfigurable
            var subtitleParts = [YKExtensionStrings.language([source.language])]
            if let host = URL(string: source.baseURL)?.host { subtitleParts.append(host) }
            if let failure = sourceFailures.first(where: {
                $0.packageName == item.packageName && ($0.index == source.index || $0.sourceID == sourceID)
            }) {
                subtitleParts.append(failure.message)
            }
            if case .failed(let message) = configuration { subtitleParts.append(message) }
            let configurable: Bool
            if case .configurable = configuration { configurable = true } else { configurable = false }
            cell.configure(
                title: source.name,
                subtitle: subtitleParts.filter { !$0.isEmpty }.joined(separator: " · "),
                enabled: !enabledSourceIDs.contains(sourceID),
                configurable: configurable,
                onToggle: { [weak self] enabled in
                    guard let self else { return }
                    YKExtensionSettings.setSource(id: sourceID, enabled: enabled,
                                                  preferences: self.context.preferences)
                    if enabled { self.enabledSourceIDs.remove(sourceID) }
                    else { self.enabledSourceIDs.insert(sourceID) }
                },
                onConfigure: configurable ? { [weak self] in self?.openSourcePreferences(source) } : nil)
            return cell
        case .incognito:
            let cell = tableView.dequeueReusableCell(withIdentifier: "toggle", for: indexPath)
            guard let cell = cell as? YKExtensionToggleCell else { return cell }
            cell.configure(
                title: YKExtensionStrings.incognito,
                subtitle: YKText("Reading in this extension is not added to history or tracking."),
                isOn: incognito
            ) { [weak self] isOn in
                guard let self else { return }
                YKExtensionSettings.setIncognito(packageName: self.packageName, isOn,
                                                 preferences: self.context.preferences)
                self.incognito = isOn
            }
            return cell
        case .actions:
            let cell = tableView.dequeueReusableCell(withIdentifier: "actions", for: indexPath)
            guard let cell = cell as? YKExtensionActionRowCell else { return cell }
            cell.configure(
                first: YKExtensionCellAction(YKText("Uninstall"), destructive: true) { [weak self] in
                    self?.confirmRemove()
                },
                second: YKExtensionCellAction(YKText("App info")) { [weak self] in
                    self?.showAppInfo()
                })
            return cell
        case .trust:
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell, let item else { return cell }
            let trusted = ExtensionTrustPolicy.isTrusted(trust, packageName: item.packageName,
                                                         signer: item.signer)
            cell.configure(
                title: trusted ? YKExtensionStrings.trusted : YKExtensionStrings.notTrusted,
                body: trusted
                    ? YKExtensionStrings.trustedBody
                    : YKExtensionStrings.notTrustedBody,
                primary: trusted
                    ? YKExtensionCellAction(YKExtensionStrings.revokeTrust, destructive: true) { [weak self] in
                        self?.confirmRevokeTrust()
                    }
                    : YKExtensionCellAction(YKExtensionStrings.trustSigner) { [weak self] in
                        self?.presentTrustSheet()
                    },
                secondary: nil)
            return cell
        case .message(let id, let title, let body, let primary, let secondary):
            let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath)
            guard let cell = cell as? YKExtensionMessageCell else { return cell }
            cell.configure(title: title, body: body, primary: primary, secondary: secondary)
            _ = id
            return cell
        }
    }

    // MARK: Actions

    /// The overflow holds the source actions only. The More button hides when the extension has no source.
    private func showOverflow() {
        guard let item, !item.sources.isEmpty else { return }
        var items = [
            YKMenuItem(YKExtensionStrings.enableAll,
                       icon: UIImage(systemName: "checkmark.circle")) { [weak self] in
                self?.setAllSources(enabled: true)
            },
            YKMenuItem(YKExtensionStrings.disableAll,
                       icon: UIImage(systemName: "circle.slash")) { [weak self] in
                self?.setAllSources(enabled: false)
            },
        ]
        if !cookieClearInProgress {
            items.append(YKMenuItem(YKExtensionStrings.clearCookies,
                                    icon: UIImage(systemName: "trash"),
                                    isDestructive: true) { [weak self] in
                self?.clearCookies()
            })
        }
        // The top bar is 44 pt tall and sits inside the safe area, so its trailing button ends at the top inset.
        let barButton = CGRect(x: view.bounds.maxX - 64,
                               y: view.safeAreaInsets.top - YKSpace.hitTarget,
                               width: YKSpace.hitTarget, height: YKSpace.hitTarget)
        YKMenu.present(items, from: view, rect: barButton)
    }

    /// The real files of the package. Extensions are not separate apps, so this shows the package facts.
    private func showAppInfo() {
        guard let item else { return }
        var facts: [(name: String, value: String)] = [
            (YKText("Package"), item.packageName),
            (YKExtensionStrings.version, "\(item.versionName) (\(item.versionCode))"),
        ]
        if let library = item.libraryVersion, !library.isEmpty {
            facts.append((YKText("Library"), library))
        }
        let language = item.languageLabel
        if !language.isEmpty {
            facts.append((YKExtensionStrings.language, language))
        }
        facts.append((YKExtensionStrings.signer,
                      item.signer.isEmpty ? YKExtensionStrings.noSigner : item.signer))
        if !item.apkSHA256.isEmpty {
            facts.append((YKExtensionStrings.apkSHA, item.apkSHA256))
        }
        facts.append((YKText("File"), item.apkPath))
        let apk = context.paths.root.appendingPathComponent(item.apkPath)
        let attributes = try? FileManager.default.attributesOfItem(atPath: apk.path)
        if let size = attributes?[.size] as? Int64 {
            facts.append((YKText("Size"), YKExtensionFormat.bytes(size)))
        }
        let sheet = YKExtensionFactsSheet(title: YKText("App info"), facts: facts)
        YKSheetController.present(sheet, from: self)
    }

    private func status(for item: InstalledExtension) -> ExtensionStatus {
        let declared = item.status(trust: trust, root: context.paths.root)
        guard declared.isActive else { return declared }
        if let failure = sourceFailures.first(where: {
            $0.packageName == item.packageName && $0.index == nil
        }) {
            return .failed(failure.message)
        }
        if context.preferences.bool("apply_content_warnings_to_installed", default: true),
           let warning = storeEntry?.warning,
           !enabledWarnings().contains(warningKey(warning)) {
            return .filtered
        }
        return declared
    }

    private func enabledWarnings() -> Set<String> {
        Set(context.preferences.strings("enabled_content_warnings",
                                        default: ["SAFE", "MIXED", "NSFW"]).map { $0.uppercased() })
    }

    private func warningKey(_ warning: StoreExtension.Warning) -> String {
        switch warning {
        case .safe: "SAFE"
        case .mixed: "MIXED"
        case .nsfw: "NSFW"
        }
    }

    private func copySigner(_ signer: String) {
        UIPasteboard.general.string = signer
        UIAccessibility.post(notification: .announcement, argument: YKExtensionStrings.signerCopied)
    }

    private func openStore() {
        guard let url = store?.websiteURL else { return }
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            self?.presentAlert(title: YKExtensionStrings.cannotOpenStoreWebsite, message: url.absoluteString)
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard sections.indices.contains(indexPath.section),
              sections[indexPath.section].rows.indices.contains(indexPath.row),
              case .source(let source) = sections[indexPath.section].rows[indexPath.row]
        else { return }
        openSource(source)
    }

    /// Mihon opens the browse screen when a source row is tapped. The gear opens its settings.
    private func openSource(_ source: InstalledExtension.Source) {
        navigationController?.pushViewController(
            YKSourceSearchViewController(context: context, source: ykSource(for: source)),
            animated: true)
    }

    private func ykSource(for source: InstalledExtension.Source) -> YKSource {
        let id = source.sourceID(packageName: item?.packageName ?? "")
        let metadata = sourceMetadata[id]
        return YKSource(
            id: id, stableID: metadata?.stableID ?? "", packageName: item?.packageName ?? "",
            name: metadata?.name ?? source.name, language: metadata?.language ?? source.language,
            baseURL: metadata?.baseURL ?? source.baseURL,
            supportsLatest: metadata?.supportsLatest ?? source.supportsLatest)
    }

    private func openSourcePreferences(_ source: InstalledExtension.Source) {
        navigationController?.pushViewController(
            YKSourcePreferencesViewController(context: context, source: ykSource(for: source)),
            animated: true)
    }

    private func setAllSources(enabled: Bool) {
        guard let item else { return }
        for source in item.sources {
            let id = source.sourceID(packageName: item.packageName)
            YKExtensionSettings.setSource(id: id, enabled: enabled, preferences: context.preferences)
            if enabled { enabledSourceIDs.remove(id) } else { enabledSourceIDs.insert(id) }
        }
        rebuildSections()
    }

    private func clearCookies() {
        guard let item, !cookieClearInProgress else { return }
        cookieClearInProgress = true
        rebuildSections()
        Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await YKExtensionEngine.clearCookies(
                    sourceIDs: item.sources.map { $0.sourceID(packageName: item.packageName) })
                self.cookieClearInProgress = false
                self.rebuildSections()
                self.presentAlert(title: YKExtensionStrings.cookies, message: result.summary)
            } catch {
                self.cookieClearInProgress = false
                self.rebuildSections()
                self.presentAlert(title: YKExtensionStrings.cookies, message: error.localizedDescription)
            }
        }
    }

    private func presentTrustSheet() {
        guard let item else { return }
        guard ExtensionTrustPolicy.normalized(item.signer) != nil else {
            presentAlert(title: YKExtensionStrings.cannotTrust,
                         message: YKExtensionStrings.cannotTrustNoSigner)
            return
        }
        let request = YKExtensionTrustRequest(
            packageName: item.packageName, name: extensionName,
            versionName: item.versionName, versionCode: item.versionCode,
            libraryVersion: item.libraryVersion ?? "", signer: item.signer,
            warning: storeEntry?.warning ?? .safe, storeName: store?.name,
            installedVersionCode: item.versionCode, action: .trustOnly)
        let sheet = YKExtensionTrustSheet(request: request)
        sheet.onResult = { [weak self] approved in
            guard let self, approved else { return }
            do {
                try YKExtensionTrust.trust(packageName: item.packageName, signer: item.signer,
                                           paths: self.context.paths)
                self.trust = try YKExtensionTrust.entries(paths: self.context.paths)
                self.rebuildSections()
                UIAccessibility.post(notification: .announcement, argument: "\(request.name) trusted")
            } catch {
                self.presentAlert(title: YKExtensionStrings.cannotTrust, message: error.localizedDescription)
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func confirmRevokeTrust() {
        guard let item else { return }
        YKAlert.present(
            title: YKText("Revoke trust") + " · \(item.packageName)?",
            message: YKText("The extension stays installed. This app will not treat it as trusted until you approve its package and signer again. The copy already in memory stays until the app restarts."),
            actions: [
                YKAlertAction(YKExtensionStrings.cancel, style: .cancel),
                YKAlertAction(YKExtensionStrings.revokeTrust, style: .destructive) { [weak self] in
                    guard let self else { return }
                    do {
                        try YKExtensionTrust.revoke(packageName: item.packageName, paths: self.context.paths)
                        self.trust = try YKExtensionTrust.entries(paths: self.context.paths)
                        self.rebuildSections()
                    } catch {
                        self.presentAlert(title: YKExtensionStrings.revokeTrust, message: error.localizedDescription)
                    }
                },
            ], from: view)
    }

    private func confirmRemove() {
        guard item != nil else { return }
        YKAlert.present(
            title: "\(YKText("Uninstall")) · \(extensionName)?",
            message: YKText("Only this package is removed. Library entries, reading history and other extensions stay."),
            actions: [
                YKAlertAction(YKExtensionStrings.cancel, style: .cancel),
                YKAlertAction(YKText("Uninstall"), style: .destructive) { [weak self] in self?.remove() },
            ], from: view)
    }

    private func remove() {
        guard let item else { return }
        Task { [weak self] in
            guard let self else { return }
            do {
                let outcome = try await YKExtensionEngine.remove(packageName: item.packageName,
                                                                paths: self.context.paths)
                try? YKExtensionTrust.revoke(packageName: item.packageName, paths: self.context.paths)
                NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
                let refresh = await YKExtensionEngine.refreshSources(paths: self.context.paths)
                if let partial = outcome.partialError {
                    self.presentAlertThenPop(
                        title: YKExtensionStrings.extensionRemovedFilesLeft,
                        message: YKText("The package left the extension list, but its files could not all be deleted.") + " \(partial)")
                } else if let warning = refresh.warning {
                    self.presentAlertThenPop(
                        title: YKExtensionStrings.extensionRemoved,
                        message: YKExtensionStrings.sourceListNotRefreshed + " \(warning)")
                } else {
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                self.presentAlert(title: YKExtensionStrings.extensionNotRemoved, message: error.localizedDescription)
            }
        }
    }

    private func presentAlert(title: String, message: String) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKExtensionStrings.ok, style: .default)], from: view)
    }

    private func presentAlertThenPop(title: String, message: String) {
        YKAlert.present(
            title: title, message: message,
            actions: [YKAlertAction(YKExtensionStrings.ok, style: .default) { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            }], from: view)
    }
}

// MARK: - Section model

private struct DetailSection {
    var title: String
    var rows: [DetailRow]
}

private enum DetailRow {
    case header
    case source(InstalledExtension.Source)
    case incognito
    case actions
    case trust
    case message(id: String, title: String, body: String,
                 primary: YKExtensionCellAction?, secondary: YKExtensionCellAction?)
}
