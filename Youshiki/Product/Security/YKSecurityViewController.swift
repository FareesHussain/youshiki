import UIKit

/// Settings · Security and privacy (design frame `KnVtY`).
///
/// App lock is the OS gate: a Keychain token behind `.userPresence`, so iOS asks for Face ID, Touch ID
/// or the iPhone passcode. The app never sees the passcode. The designed keypad screen is not used:
/// an app cannot verify the device passcode, and a second app passcode would be a weaker parallel
/// secret. Secure screen has the real iOS limit: no screenshot blocking exists.
final class YKSecurityViewController: YKViewController {
    private let context: YKAppContext
    private var settings: YKSecuritySettings { YKSecuritySettings(preferences: context.preferences) }

    private let list = YKSettingsListView()
    private var requireUnlockRow: YKSettingRow!
    private var incognitoRow: YKSettingRow!
    private var lockAfterRow: YKSettingRow!
    private var secureScreenRow: YKSettingRow!
    private var notificationRow: YKSettingRow!
    private var appLockBusy = false

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: View

    override func viewDidLoad() {
        super.viewDidLoad()
        build()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Security and privacy", key: "pref_category_security")))
        refreshRows()
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged),
            name: .ykPreferencesChanged, object: nil
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshRows()
    }

    private func build() {
        list.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(list)
        NSLayoutConstraint.activate([
            list.topAnchor.constraint(equalTo: view.topAnchor),
            list.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = list.scrollView

        let lockSection = YKSettingsSectionView(title: nil)

        requireUnlockRow = YKSettingRow(
            symbol: "faceid",
            title: YKText("Require unlock"),
            subtitle: nil,
            accessory: .value,
            identifier: "security.requireUnlock"
        )
        requireUnlockRow.onActivate = { [weak self] in self?.showRequireUnlock() }
        lockSection.add(requireUnlockRow)

        incognitoRow = YKSettingRow(
            symbol: "eyeglasses",
            title: YKText("Incognito mode"),
            subtitle: YKText("No history entry and no tracker update."),
            accessory: .toggle,
            identifier: "security.incognito"
        )
        incognitoRow.onActivate = { [weak self, weak incognitoRow] in
            guard let self, let incognitoRow else { return }
            self.settings.isIncognito = incognitoRow.isOn
            self.refreshRows()
        }
        lockSection.add(incognitoRow)

        secureScreenRow = YKSettingRow(
            symbol: "shield",
            title: YKText("Secure screen", key: "secure_screen"),
            subtitle: nil,
            accessory: .value,
            identifier: "security.secureScreen"
        )
        secureScreenRow.onActivate = { [weak self] in self?.showSecureScreen() }
        lockSection.add(secureScreenRow)

        lockSection.add(YKSettingInfoView(
            String(
                format: YKText("iOS picks the unlock prompt: %@ first when one is enrolled, the iPhone passcode otherwise. Incognito mode stores no history. Secure screen covers the app in the switcher."),
                YKBiometry.availability().hasBiometrics ? YKBiometry.availability().name : YKText("a biometric")
            )
        ))
        list.addSection(lockSection)

        let behaviour = YKSettingsSectionView(title: nil)
        let lockTypeRow = YKSettingRow(
            symbol: "key",
            title: YKText("Lock type"),
            subtitle: YKText("Set in iOS Settings"),
            accessory: .chevron,
            identifier: "security.lockType"
        )
        lockTypeRow.onActivate = { [weak self] in self?.showLockType() }
        behaviour.add(lockTypeRow)

        lockAfterRow = YKSettingRow(
            symbol: "clock",
            title: YKText("Lock after"),
            subtitle: YKText("Leaving the app"),
            accessory: .value,
            identifier: "security.lockAfter"
        )
        lockAfterRow.onActivate = { [weak self] in self?.showLockAfter() }
        behaviour.add(lockAfterRow)
        list.addSection(behaviour)

        notificationRow = YKSettingRow(
            symbol: "bell.slash",
            title: YKText("Hide notification content", key: "hide_notification_content"),
            subtitle: YKText("No titles on the lock screen"),
            accessory: .toggle,
            identifier: "security.hideNotificationContent"
        )
        notificationRow.onActivate = { [weak self] in self?.notificationSwitched() }
        list.addSection(notificationSection())
    }

    private func notificationSection() -> YKSettingsSectionView {
        let privacy = YKSettingsSectionView(title: YKText("Privacy"))
        privacy.add(notificationRow)
        let telemetry = YKSettingRow(
            symbol: "waveform.path.ecg",
            title: YKText("Telemetry"),
            subtitle: YKText("Nothing leaves the device"),
            accessory: .value,
            identifier: "security.telemetry"
        )
        telemetry.setDetail(YKText("Off"))
        telemetry.onActivate = { [weak self] in self?.showTelemetry() }
        privacy.add(telemetry)
        privacy.add(YKSettingInfoView(
            YKText("No analytics, no account and no AI. Reads and library data stay on this iPhone.")
        ))
        privacy.add(YKSettingInfoView(
            YKText("iOS cannot block screenshots. Secure screen covers the app in the switcher and while the screen is recorded. No app on iOS can stop a screenshot.")
        ))
        return privacy
    }

    // MARK: State

    private func refreshRows() {
        let settings = self.settings
        let availability = YKBiometry.availability()
        requireUnlockRow.setDetail(settings.requireUnlock.title(availability))
        incognitoRow.setOn(settings.isIncognito)
        lockAfterRow.setDetail(lockAfterTitle(settings.lockAfter))
        lockAfterRow.isHidden = settings.appLock == false
        secureScreenRow.setDetail(secureScreenTitle(settings.secureScreenMode))
        notificationRow.setOn(settings.hidesNotificationContent)
        list.refreshVisibility()
    }

    @objc private func preferencesChanged() {
        refreshRows()
    }

    private func setRequireUnlock(_ method: YKRequireUnlock) {
        guard appLockBusy == false else { return }
        let availability = YKBiometry.availability()
        guard availability.canAuthenticate else {
            showError(YKText("Set an iPhone passcode first. iOS needs it for app lock and Face ID."))
            return
        }
        guard method != .biometrics || availability.hasBiometrics else {
            YKAlert.present(
                title: YKText("No biometric is enrolled"),
                message: YKText("Set up Face ID or Touch ID in iOS Settings, or choose Passcode."),
                actions: [
                    YKAlertAction(YKText("Open iOS Settings")) { [weak self] in self?.openSystemSettings() },
                    YKAlertAction(YKText("Cancel"), style: .cancel),
                ],
                from: view
            )
            return
        }
        let enabled = method != .off
        guard enabled != settings.appLock || method != settings.requireUnlock else { return }
        guard enabled == false else {
            applyRequireUnlock(method)
            return
        }
        // Turning the gate off names what is lost before the system prompt runs.
        YKAlert.present(
            title: YKText("Turn off app lock?"),
            message: YKText("The app opens without a prompt. Anyone who holds this iPhone can read the library, the history and the downloads."),
            actions: [
                YKAlertAction(YKText("Turn off app lock")) { [weak self] in
                    self?.applyRequireUnlock(method)
                },
                YKAlertAction(YKText("Cancel"), style: .cancel),
            ],
            from: view
        )
    }

    private func applyRequireUnlock(_ method: YKRequireUnlock) {
        let enabled = method != .off
        appLockBusy = true
        requireUnlockRow.isEnabled = false
        Task { @MainActor in
            defer {
                appLockBusy = false
                requireUnlockRow.isEnabled = true
                refreshRows()
            }
            do {
                let changed = try await YKAppLockController.shared.setAppLockEnabled(enabled)
                guard changed, self.settings.appLock == enabled else { return }
                self.settings.requireUnlock = method
            } catch {
                showError(message(for: error))
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func notificationSwitched() {
        settings.hidesNotificationContent = notificationRow.isOn
        refreshRows()
    }

    private func lockAfterTitle(_ value: YKLockAfter) -> String {
        switch value {
        case .immediately:
            return YKText("Immediately")
        case .never:
            return YKText("Never", key: "lock_never")
        default:
            return YKPlural("lock_after_mins", count: value.rawValue)
        }
    }

    private func lockAfterDetail(_ value: YKLockAfter) -> String? {
        value == .never ? YKText("Only a new process locks the app.") : nil
    }

    private func secureScreenTitle(_ mode: YKSecureScreenMode) -> String {
        switch mode {
        case .always: return YKText("Always", key: "lock_always")
        case .incognito: return YKText("Incognito mode", key: "pref_incognito_mode")
        case .never: return YKText("Off")
        }
    }

    private func secureScreenSummary(_ mode: YKSecureScreenMode) -> String {
        switch mode {
        case .always:
            return YKText("Cover the app in the switcher and while the screen is recorded. Screenshots stay possible.")
        case .incognito:
            return YKText("Same as Always, but only while incognito mode is on.")
        case .never:
            return YKText("Never cover the app. Screenshots stay possible on every setting.")
        }
    }

    private func message(for error: Error) -> String {
        if let appLock = error as? YKAppLockError, appLock == .ownerAuthenticationUnavailable {
            return YKText("Set an iPhone passcode first. iOS needs it for app lock and Face ID.")
        }
        return error.localizedDescription
    }

    // MARK: Actions

    private func showRequireUnlock() {
        let availability = YKBiometry.availability()
        let current = settings.requireUnlock
        let options = YKRequireUnlock.allCases.map { method in
            YKSettingOption(id: method.rawValue, title: method.title(availability),
                            detail: method.help(availability))
        }
        let sheet = YKChoiceSheet(
            title: YKText("Require unlock"),
            message: YKText("iOS runs the prompt. The app holds its unlock token in the Keychain, so a copied preference cannot open it."),
            options: options,
            selectedID: current.rawValue
        ) { [weak self] id in
            guard let method = YKRequireUnlock(rawValue: id) else { return }
            self?.setRequireUnlock(method)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func showLockType() {
        let availability = YKBiometry.availability()
        var message = YKText("An app cannot check the iPhone passcode itself. App lock keeps its unlock secret behind the system prompt, so no second passcode is stored in the app.")
        if availability.canAuthenticate == false {
            message += "\n\n" + YKText("Set an iPhone passcode first. iOS needs it for app lock and Face ID.")
        }
        YKAlert.present(
            title: YKText("Lock type"),
            message: message,
            actions: [
                YKAlertAction(YKText("Open iOS Settings")) { [weak self] in self?.openSystemSettings() },
                YKAlertAction(YKText("Close", key: "action_close"), style: .cancel),
            ],
            from: view
        )
    }

    private func showLockAfter() {
        let current = settings.lockAfter
        Task { @MainActor in
            // Mihon asks for authentication before a protected security change.
            guard await YKAppLockController.shared.authenticateOwner(
                reason: YKText("Change when App Lock locks")
            ) else { return }
            let options = YKLockAfter.choices.map { choice in
                YKSettingOption(
                    id: String(choice.rawValue),
                    title: lockAfterTitle(choice),
                    detail: lockAfterDetail(choice)
                )
            }
            let sheet = YKChoiceSheet(
                title: YKText("Lock after"),
                message: YKText("App lock uses the system prompt. A new process always starts locked."),
                options: options,
                selectedID: String(current.rawValue)
            ) { id in
                guard let raw = Int(id) else { return }
                self.settings.lockAfter = YKLockAfter.resolve(raw)
            }
            YKSheetController.present(sheet, from: self)
        }
    }

    private func showSecureScreen() {
        let modes: [YKSecureScreenMode] = [.never, .incognito, .always]
        let options = modes.map { mode in
            YKSettingOption(id: mode.rawValue, title: secureScreenTitle(mode), detail: secureScreenSummary(mode))
        }
        let sheet = YKChoiceSheet(
            title: YKText("Secure screen", key: "secure_screen"),
            message: YKText("iOS cannot block screenshots. Secure screen only covers the app in the switcher and while the screen is recorded."),
            options: options,
            selectedID: settings.secureScreenMode.rawValue
        ) { id in
            YKAppLockController.shared.setSecureScreenMode(YKSecureScreenMode.resolve(id))
        }
        YKSheetController.present(sheet, from: self)
    }

    private func showTelemetry() {
        let sheet = YKInfoSheet(
            title: YKText("Telemetry"),
            message: YKText("This app sends no analytics, crash reports, account data or AI requests. Nothing leaves this iPhone, and there is no switch to turn collection on."),
            details: [(YKText("Collection"), YKText("Off"))]
        )
        YKSheetController.present(sheet, from: self)
    }

    private func showError(_ message: String) {
        YKAlert.present(
            title: YKText("Security setting not changed"),
            message: message,
            actions: [YKAlertAction(YKText("OK"))],
            from: view
        )
    }
}
