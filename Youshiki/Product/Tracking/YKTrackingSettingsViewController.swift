import UIKit

/// Settings → Tracking. Pushed from More/Settings. It owns the two real Mihon sync settings and the
/// twelve provider accounts. Login UI lives in YKTrackingLoginSheet.
@MainActor
final class YKTrackingSettingsViewController: YKViewController {
    private let context: YKAppContext
    private var service: YKTrackingService { context.tracking }
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private let syncToggle: YKTrackingToggleRow
    private let pills: YKPills
    private var rows: [YKTrackerID: YKTrackingAccountRow] = [:]
    private let errorLabel = YKTrackingErrorLabel()

    init(context: YKAppContext) {
        self.context = context
        let sync = context.preferences.bool("pref_auto_update_manga_sync_key", default: true)
        syncToggle = YKTrackingToggleRow(
            title: YKText("Update progress after reading", key: "pref_auto_update_manga_sync"),
            isOn: sync
        ) { value in
            context.preferences.set(value, for: "pref_auto_update_manga_sync_key")
        }
        pills = YKPills(
            titles: [
                YKText("Always", key: "lock_always"),
                YKText("Ask"),
                YKText("Never", key: "lock_never"),
            ],
            selectedIndex: 0)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bar = YKTopBar(style: .pushed, title: YKTrackerText.tracking)
        bar.onBack = { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
        bar.actions = [YKTopBar.Action(
            id: "tracking.refresh", symbol: "arrow.clockwise", label: YKTrackerText.refresh
        ) { [weak self] in
            guard let self else { return }
            Task { await self.reload() }
        }]
        installTopBar(bar)

        scroll.disableOverscroll()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = scroll

        content.axis = .vertical
        content.spacing = YKSpace.base
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: YKSpace.lg),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -YKSpace.xxl),
            content.leadingAnchor.constraint(
                equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: YKSpace.screen),
            content.trailingAnchor.constraint(
                equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
        ])

        content.addArrangedSubview(syncToggle)
        content.addArrangedSubview(YKTrackingSectionLabel(
            YKText("Update progress when marked as read", key: "pref_auto_update_manga_on_mark_read")))
        pills.onSelect = { [weak self] index in
            guard let self else { return }
            let values = ["ALWAYS", "ASK", "NEVER"]
            self.context.preferences.set(values[max(0, min(index, 2))],
                                         for: "pref_auto_update_manga_on_mark_read")
        }
        content.addArrangedSubview(pills)

        content.addArrangedSubview(YKTrackingSectionLabel(YKTrackerText.trackers))
        for kind in YKTrackerID.displayOrder where !kind.isEnhanced {
            addRow(kind)
        }
        content.addArrangedSubview(YKTrackingSectionLabel(
            YKText("Enhanced trackers", key: "enhanced_services")))
        content.addArrangedSubview(YKTrackingBodyLabel(YKTrackerText.enhancedInfo))
        for kind in YKTrackerID.displayOrder where kind.isEnhanced {
            addRow(kind)
        }
        content.addArrangedSubview(YKTrackingBodyLabel(YKText(
            "Progress goes one way, from this app to the service. Youshiki has no server, so nothing arrives from the service and nothing moves between devices.")))
        content.addArrangedSubview(YKTrackingBodyLabel(YKTrackerText.trackingInfo))
        content.addArrangedSubview(errorLabel)

        let selected = context.preferences.string(
            "pref_auto_update_manga_on_mark_read", default: "ALWAYS").uppercased()
        pills.selectedIndex = ["ALWAYS": 0, "ASK": 1, "NEVER": 2][selected] ?? 0
        syncToggle.toggle.isOn = context.preferences.bool(
            "pref_auto_update_manga_sync_key", default: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task { await reload() }
    }

    private func addRow(_ kind: YKTrackerID) {
        let row = YKTrackingAccountRow(kind: kind)
        row.onAction = { [weak self, weak row] in
            guard let self, let row else { return }
            Task { await self.authenticate(kind, from: row) }
        }
        rows[kind] = row
        content.addArrangedSubview(row)
    }

    private func reload() async {
        // A failed engine read must not claim that a source is missing. Only a real listing gates a row.
        let listing = try? await YKEngineAPI.sources(paths: context.paths)
        for kind in YKTrackerID.displayOrder {
            guard let row = rows[kind] else { continue }
            let account = await service.account(kind)
            row.configure(account: account)
            // A connected account keeps its Log out action even when its source is gone.
            if kind.isEnhanced, let listing, account.isConnected == false {
                row.setSourceInstalled(
                    listing.contains { kind.accepts(sourceName: $0.name, packageName: $0.packageName) },
                    name: kind.name
                )
            }
        }
    }

    private func authenticate(_ kind: YKTrackerID, from row: YKTrackingAccountRow) async {
        errorLabel.isHidden = true
        let account = await service.account(kind)
        if account.isConnected {
            YKAlert.present(
                title: "\(YKTrackerText.logout) \(kind.name)?",
                message: YKText("The stored token leaves this iPhone. Progress already sent stays on \(kind.name), and reading stops updating it."),
                actions: [
                    YKAlertAction(YKTrackerText.cancel, style: .cancel),
                    YKAlertAction(YKTrackerText.logout, style: .destructive) { [weak self] in
                        guard let self else { return }
                        Task {
                            do {
                                try await self.service.logout(kind: kind)
                                await self.reload()
                            } catch {
                                row.showError(error.localizedDescription)
                            }
                        }
                    },
                ],
                from: view)
            return
        }
        if kind == .kavita {
            do {
                try await service.connectEnhanced(kind: .kavita)
                await reload()
                return
            } catch YKTrackingError.configurationRequired(_, _) {
                // The real source has no APIURL/APIKEY yet; ask for the pair explicitly.
            } catch {
                row.showError(error.localizedDescription)
                return
            }
            let sheet = YKTrackingServerSheet(kind: .kavita)
            sheet.onResult = { [weak self] config in
                guard let self, let config else { return }
                Task {
                    do {
                        try await self.service.connectEnhanced(
                            kind: .kavita, serverURL: config.serverURL, apiKey: config.apiKey)
                        await self.reload()
                    } catch {
                        row.showError(error.localizedDescription)
                    }
                }
            }
            YKSheetController.present(sheet, from: self)
            return
        }
        if kind.isEnhanced {
            do {
                try await service.connectEnhanced(kind: kind)
                await reload()
            } catch {
                row.showError(error.localizedDescription)
            }
            return
        }
        let sheet = YKTrackingLoginSheet(context: context, kind: kind)
        sheet.onResult = { [weak self] success in
            guard success, let self else { return }
            Task { await self.reload() }
        }
        YKSheetController.present(sheet, from: self)
    }
}

@MainActor
private final class YKTrackingAccountRow: UIView {
    let kind: YKTrackerID
    var onAction: (@MainActor () -> Void)?

    private let actionButton = YKTrackingButton(title: "")
    private let detailLabel = UILabel()
    private let errorLabel = YKTrackingErrorLabel()

    init(kind: YKTrackerID) {
        self.kind = kind
        super.init(frame: .zero)
        let name = UILabel()
        name.text = kind.name
        name.font = YKFont.body(16, .semibold)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = YKTokens.text
        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.muted
        detailLabel.numberOfLines = 2
        let texts = UIStackView(arrangedSubviews: [name, detailLabel])
        texts.axis = .vertical
        texts.spacing = 2
        let top = UIStackView(arrangedSubviews: [texts, actionButton])
        top.axis = .horizontal
        top.alignment = .center
        top.spacing = YKSpace.md
        let root = UIStackView(arrangedSubviews: [top, errorLabel])
        root.axis = .vertical
        root.spacing = YKSpace.xs
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.xs),
            root.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.xs),
        ])
        actionButton.onTap = { [weak self] in self?.onAction?() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(account: YKTrackerAccount) {
        detailLabel.text = account.detail ?? (account.isConnected
            ? YKTrackerText.connected : YKTrackerText.notConnected)
        detailLabel.textColor = account.error == nil ? YKTokens.muted : YKTokens.destructive
        actionButton.setTitle(account.isConnected ? YKTrackerText.logout : YKTrackerText.login)
        actionButton.accessibilityLabel = "\(kind.name), \(account.isConnected ? YKTrackerText.logout : YKTrackerText.login)"
        if let error = account.error {
            errorLabel.text = error
            errorLabel.isHidden = false
        } else {
            errorLabel.text = nil
            errorLabel.isHidden = true
        }
        isAccessibilityElement = false
    }

    /// An enhanced tracker with no installed source shows the reason and keeps its one action off.
    /// The message and the action set are the same on Komga, Kavita and Suwayomi.
    func setSourceInstalled(_ installed: Bool, name: String) {
        guard installed == false else {
            actionButton.isEnabled = true
            detailLabel.textColor = YKTokens.muted
            return
        }
        detailLabel.text = String(
            format: YKText("Available but source not installed: %1$@", key: "enhanced_services_not_installed"),
            name
        )
        detailLabel.textColor = YKTokens.muted
        actionButton.isEnabled = false
        errorLabel.text = nil
        errorLabel.isHidden = true
    }

    func showError(_ message: String) {
        errorLabel.text = message
        errorLabel.isHidden = false
    }
}
