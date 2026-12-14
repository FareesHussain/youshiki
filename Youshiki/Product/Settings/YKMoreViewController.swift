import UIKit

/// More tab root. Real queue state, downloaded-only and incognito modes, then the routes
/// to the peer screens. No fake rows.
@MainActor
final class YKMoreViewController: YKViewController {
    private let context: YKAppContext
    private let listView = YKSettingsListView()
    private var downloadedRow: YKSettingRow?
    private var incognitoRow: YKSettingRow?
    private var queueRow: YKSettingRow?

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        listView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listView)
        NSLayoutConstraint.activate([
            listView.topAnchor.constraint(equalTo: view.topAnchor),
            listView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = listView.scrollView
        // Mihon's More top bar holds the title only; Settings is a row.
        installTopBar(YKTopBar(
            style: .root,
            title: YKText("More"),
            actions: []
        ))

        let header = makeHeader()
        let headerSection = YKSettingsSectionView(title: nil)
        headerSection.add(header)
        listView.addSection(headerSection)

        let modes = YKSettingsSectionView(title: nil)
        let downloaded = YKSettingRow(
            symbol: "icloud.slash",
            title: YKText("Downloaded only"),
            subtitle: YKText("Filters all entries in your library"),
            accessory: .toggle,
            identifier: "more.downloadedOnly"
        )
        downloaded.onActivate = { [weak self, weak downloaded] in
            guard let self, let downloaded else { return }
            self.context.preferences.set(downloaded.isOn, for: YKPref.downloadedOnly)
        }
        downloadedRow = downloaded

        let incognito = YKSettingRow(
            symbol: "eyeglasses",
            title: YKText("Incognito mode"),
            subtitle: YKText("Pauses reading history"),
            accessory: .toggle,
            identifier: "more.incognito"
        )
        incognito.onActivate = { [weak self, weak incognito] in
            guard let self, let incognito else { return }
            self.context.preferences.set(incognito.isOn, for: YKPref.incognitoMode)
        }
        incognitoRow = incognito
        modes.add(downloaded)
        modes.add(incognito)
        listView.addSection(modes)

        let library = YKSettingsSectionView(title: nil)
        let queue = makeRow(
            symbol: "arrow.down.circle",
            title: YKText("Download queue"),
            identifier: "more.downloads",
            accessory: .value
        ) { [weak self] in
            guard let self else { return }
            YKSettingsNavigation.push(.downloads, from: self, context: self.context)
        }
        queueRow = queue
        library.add(queue)
        library.add(makeRow(symbol: "tag", title: YKText("Categories"), identifier: "more.categories") { [weak self] in
            guard let self else { return }
            YKSettingsNavigation.push(.categories, from: self, context: self.context)
        })
        library.add(makeRow(symbol: "chart.xyaxis.line", title: YKText("Statistics"), identifier: "more.statistics") { [weak self] in
            guard let self else { return }
            YKSettingsNavigation.push(.statistics, from: self, context: self.context)
        })
        // Mihon lists the source update failures here, between Statistics and Data and storage.
        library.add(makeRow(symbol: "exclamationmark.triangle",
                            title: YKText("Library update errors", key: "library_update_errors"),
                            identifier: "more.updateErrors") { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(
                YKUpdateErrorsViewController(context: self.context), animated: true)
        })
        library.add(makeRow(symbol: "externaldrive", title: YKText("Data and storage"), identifier: "more.storage") { [weak self] in
            guard let self else { return }
            YKSettingsNavigation.push(.group(.dataStorage), from: self, context: self.context)
        })
        // Mihon's `Batch Add`, a paste-many-titles screen. Komikku's version is E-Hentai only.
        library.add(makeRow(symbol: "square.and.pencil",
                            title: YKText("Batch Add", key: "batch_add"),
                            identifier: "more.batchAdd") { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(
                YKBatchAddViewController(context: self.context), animated: true)
        })
        listView.addSection(library)

        let app = YKSettingsSectionView(title: nil)
        app.add(makeRow(symbol: "gearshape", title: YKText("Settings"), identifier: "more.settings") { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(YKSettingsViewController(context: self.context), animated: true)
        })
        // Mihon's order: Settings, About, Help, then the sponsor action last.
        app.add(makeRow(symbol: "info.circle", title: YKText("About"), identifier: "more.about") { [weak self] in
            guard let self else { return }
            YKSettingsNavigation.push(.about, from: self, context: self.context)
        })
        app.add(makeRow(symbol: "questionmark.circle", title: YKText("Help"), identifier: "more.help") { [weak self] in
            guard let self, let url = YKAboutViewController.helpURL else { return }
            self.navigationController?.pushViewController(
                YKHelpViewController(url: url, title: YKText("Help")), animated: true)
        })
        // Mihon closes the list with a bordered sponsor button, not a row.
        let sponsor = YKLibraryActionButton(title: YKText("Sponsor Me", key: "action_sponsor"),
                                            filled: false)
        sponsor.accessibilityIdentifier = "more.support"
        sponsor.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            YKSettingsNavigation.push(.support, from: self, context: self.context)
        }, for: .touchUpInside)
        sponsor.translatesAutoresizingMaskIntoConstraints = false
        let sponsorRow = UIView()
        sponsorRow.addSubview(sponsor)
        NSLayoutConstraint.activate([
            sponsor.centerXAnchor.constraint(equalTo: sponsorRow.centerXAnchor),
            sponsor.topAnchor.constraint(equalTo: sponsorRow.topAnchor, constant: YKSpace.sm),
            sponsor.bottomAnchor.constraint(equalTo: sponsorRow.bottomAnchor, constant: -YKSpace.sm),
        ])
        app.add(sponsorRow)
        listView.addSection(app)

        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh), name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh), name: .ykDownloadsChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh), name: .ykLibraryChanged, object: nil)
        refresh()

        rootRetapAction = { [weak self] in
            guard let self else { return false }
            self.navigationController?.pushViewController(
                YKSettingsViewController(context: self.context), animated: true)
            return true
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
        refreshQueue()
    }

    private func makeHeader() -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        card.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        let title = UILabel()
        // The card names the app the way the Home Screen does, so the two never disagree.
        title.text = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Komikku"
        title.font = YKFont.title(28, .bold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary

        let version = Bundle.main.infoDictionary
        let name = version?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = version?["CFBundleVersion"] as? String ?? "1"
        let subtitle = UILabel()
        // A version row states facts: the app version and the pinned extension API.
        // It does not claim parity, because parity is a goal and not a measurement.
        subtitle.text = YKText("Version \(name) (\(build)) · Mihon v0.21.2 API")
        subtitle.font = YKFont.caption(13)
        subtitle.adjustsFontForContentSizeCategory = true
        subtitle.textColor = YKTokens.textSecondary
        subtitle.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, subtitle])
        stack.axis = .vertical
        stack.spacing = YKSpace.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.base),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.base),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 96),
        ])
        card.isAccessibilityElement = true
        card.accessibilityLabel = "\(YKAppName.current). \(subtitle.text ?? "")"
        card.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: UIView, _) in
            view.layer.borderColor = YKTokens.separator.resolvedColor(with: view.traitCollection).cgColor
        }
        return card
    }

    private func makeRow(
        symbol: String, title: String, identifier: String,
        accessory: YKSettingRow.Accessory = .chevron,
        action: @escaping @MainActor () -> Void
    ) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol, title: title, subtitle: nil, accessory: accessory, identifier: identifier
        )
        row.onActivate = action
        return row
    }

    @objc private func refresh() {
        downloadedRow?.setOn(context.preferences.bool(YKPref.downloadedOnly, default: false))
        incognitoRow?.setOn(context.preferences.bool(YKPref.incognitoMode, default: false))
    }

    private func refreshQueue() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let jobs = (try? await self.context.downloads.jobs()) ?? []
            let pending = jobs.filter { $0.status != .complete }
            let failed = pending.filter { $0.status == .failed }.count
            let paused = self.context.downloads.isPaused
            if pending.isEmpty {
                self.queueRow?.setDetail(nil)
            } else if failed > 0 {
                self.queueRow?.setDetail(YKText("\(failed) failed"))
            } else if paused {
                self.queueRow?.setDetail(YKText("Paused · \(pending.count)"))
            } else {
                self.queueRow?.setDetail(YKText("\(pending.count) in queue"))
            }
        }
    }
}
