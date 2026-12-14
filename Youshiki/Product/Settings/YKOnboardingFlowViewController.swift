import UIKit
import UserNotifications

/// Mihon `OnboardingScreen`: four steps — theme, storage, permissions and guides — with Back,
/// Next/Finish and Skip. A fresh install sees it after the first launch; Advanced › Onboarding guide
/// presents it again. The step set follows Mihon; iOS replaces the storage picker with a note, since
/// an app has one storage area there.
@MainActor
final class YKOnboardingFlowViewController: YKViewController {
    /// The same key on the device, so a completed flow never shows again.
    static let completedKey = "onboarding_completed"
    private let context: YKAppContext
    private let onRestoreBackup: (@MainActor () -> Void)?
    private var step: Int = 0
    private var notificationsGranted = false

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let stepLabel = UILabel()
    private let nextButton = YKSettingsButton(
        title: YKText("Next", key: "onboarding_action_next"), emphasis: .filled)
    private let backButton = YKIconButton(
        symbol: "chevron.left", label: YKText("Back"),
        identifier: "onboarding.back", handler: {})
    private let skipButton = UIButton(type: .system)
    private var nextTitleKey = "onboarding_action_next"

    init(context: YKAppContext, onRestoreBackup: (@MainActor () -> Void)? = nil) {
        self.context = context
        self.onRestoreBackup = onRestoreBackup
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.background

        backButton.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        backButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backButton)

        skipButton.setTitle(YKText("Skip", key: "onboarding_action_skip"), for: .normal)
        skipButton.titleLabel?.font = YKFont.body(15, .semibold)
        skipButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        skipButton.widthAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        skipButton.addAction(UIAction { [weak self] _ in self?.finish() }, for: .touchUpInside)
        skipButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(skipButton)

        scrollView.disableOverscroll()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        primaryScrollView = scrollView

        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        stepLabel.font = YKFont.body(13, .semibold)
        stepLabel.textColor = YKTokens.textTertiary
        stepLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stepLabel)

        nextButton.addAction(UIAction { [weak self] _ in self?.goNext() }, for: .touchUpInside)
        nextButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(nextButton)

        let content = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.sm),
            skipButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            skipButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            scrollView.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: YKSpace.md),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: stepLabel.topAnchor, constant: -YKSpace.md),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: YKSpace.md),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -YKSpace.screen),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor,
                                         constant: -2 * YKSpace.screen),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -YKSpace.xl),
            stepLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stepLabel.bottomAnchor.constraint(equalTo: nextButton.topAnchor, constant: -YKSpace.md),
            nextButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            nextButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            nextButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                                               constant: -YKSpace.md),
        ])
        render()
    }

    // MARK: - Steps

    private func render() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stepLabel.text = "\(step + 1) / 4"

        let icon = UIImageView(image: UIImage(
            systemName: "paperplane", withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)))
        icon.tintColor = YKTokens.accent
        icon.contentMode = .scaleAspectFit
        icon.isAccessibilityElement = false
        stack.addArrangedSubview(icon)

        let heading = UILabel()
        heading.text = YKText("Welcome!", key: "onboarding_heading")
        heading.font = YKFont.title(30, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0
        stack.addArrangedSubview(heading)

        let subtitle = UILabel()
        subtitle.text = YKText("Let's set some things up first. You can always change these in the settings later too.",
                               key: "onboarding_description")
        subtitle.font = YKFont.body(15)
        subtitle.textColor = YKTokens.textSecondary
        subtitle.numberOfLines = 0
        stack.addArrangedSubview(subtitle)

        switch step {
        case 0: addThemeStep()
        case 1: addStorageStep()
        case 2: addPermissionsStep()
        default: addGuidesStep()
        }

        let last = step == 3
        nextButton.setTitle(
            last ? YKText("Finish", key: "onboarding_action_finish")
                 : YKText("Next", key: "onboarding_action_next"),
            for: .normal)
        nextButton.isEnabled = step == 2 ? notificationsGranted : true
        nextButton.alpha = nextButton.isEnabled ? 1 : 0.4
    }

    private func addThemeStep() {
        let mode = YKAppearance.mode(context.preferences.string(
            YKAppearance.modeKey, default: YKAppearance.defaultMode.rawValue))
        let theme = YKAppearance.theme(context.preferences.string(
            YKAppearance.themeKey, default: YKAppearance.defaultTheme.rawValue))

        let modeRow = YKSettingRow(
            symbol: "circle.lefthalf.filled",
            title: YKText("Theme mode", key: "pref_theme_mode_key"),
            subtitle: nil, accessory: .value, identifier: "onboarding.themeMode")
        modeRow.setDetail(Self.modeTitle(mode))
        modeRow.onActivate = { [weak self, weak modeRow] in
            guard let self else { return }
            let sheet = YKChoiceSheet(
                title: YKText("Theme mode", key: "pref_theme_mode_key"),
                options: YKSettingOptions.themeModes,
                selectedID: mode.rawValue.uppercased()
            ) { [weak self, weak modeRow] id in
                guard let self else { return }
                self.context.preferences.set(id, for: YKAppearance.modeKey)
                let next = YKAppearance.mode(id)
                modeRow?.setDetail(Self.modeTitle(next))
                self.applyAppearance()
            }
            YKSheetController.present(sheet, from: self)
        }
        stack.addArrangedSubview(modeRow)

        let themeRow = YKSettingRow(
            symbol: "paintpalette",
            title: YKText("Theme", key: "pref_app_theme"),
            subtitle: nil, accessory: .value, identifier: "onboarding.theme")
        themeRow.setDetail(Self.themeTitle(theme))
        themeRow.onActivate = { [weak self, weak themeRow] in
            guard let self else { return }
            let sheet = YKChoiceSheet(
                title: YKText("Theme", key: "pref_app_theme"),
                options: YKSettingOptions.themes,
                selectedID: theme.rawValue.uppercased()
            ) { [weak self, weak themeRow] id in
                guard let self else { return }
                self.context.preferences.set(id, for: YKAppearance.themeKey)
                themeRow?.setDetail(Self.themeTitle(YKAppearance.theme(id)))
                self.applyAppearance()
            }
            YKSheetController.present(sheet, from: self)
        }
        stack.addArrangedSubview(themeRow)
    }

    private func addStorageStep() {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "Komikku"
        let info = UILabel()
        info.font = YKFont.body(15)
        info.textColor = YKTokens.textPrimary
        info.numberOfLines = 0
        info.text = YKText("onboarding_storage_info", key: "onboarding_storage_info")
            .replacingOccurrences(of: "%1$@", with: appName)
            .replacingOccurrences(of: "%2$@", with: "this iPhone")
        stack.addArrangedSubview(info)

        let limit = UILabel()
        limit.font = YKFont.body(13)
        limit.textColor = YKTokens.textSecondary
        limit.numberOfLines = 0
        limit.text = YKText("iOS gives every app one storage area, so this build keeps chapters, backups and covers there. The Debug information screen shows the exact path and size.")
        stack.addArrangedSubview(limit)
    }

    private func addPermissionsStep() {
        let info = UILabel()
        info.font = YKFont.body(15)
        info.textColor = YKTokens.textPrimary
        info.numberOfLines = 0
        info.text = YKText("onboarding_permission_notifications", key: "onboarding_permission_notifications")
        stack.addArrangedSubview(info)

        let detail = UILabel()
        detail.font = YKFont.body(13)
        detail.textColor = YKTokens.textSecondary
        detail.numberOfLines = 0
        detail.text = YKText("onboarding_permission_notifications_description",
                             key: "onboarding_permission_notifications_description")
        stack.addArrangedSubview(detail)

        let grant = YKSettingsButton(
            title: YKText("Grant", key: "onboarding_permission_action_grant"), emphasis: .plain)
        grant.addAction(UIAction { [weak self] _ in self?.askNotifications() }, for: .touchUpInside)
        grant.isEnabled = !notificationsGranted
        grant.alpha = notificationsGranted ? 0.4 : 1
        stack.addArrangedSubview(grant)

        let state = UILabel()
        state.font = YKFont.body(13, .semibold)
        state.textColor = notificationsGranted ? YKTokens.accent : YKTokens.textTertiary
        state.numberOfLines = 0
        state.text = notificationsGranted
            ? YKText("Notifications are on.")
            : YKText("Notifications are off. Skip if you do not want them.")
        stack.addArrangedSubview(state)
    }

    private func addGuidesStep() {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "Komikku"
        let newUser = UILabel()
        newUser.font = YKFont.body(15)
        newUser.textColor = YKTokens.textPrimary
        newUser.numberOfLines = 0
        newUser.text = YKText("onboarding_guides_new_user", key: "onboarding_guides_new_user")
            .replacingOccurrences(of: "%1$@", with: appName)
        stack.addArrangedSubview(newUser)

        let guide = YKSettingsButton(
            title: YKText("Getting started guide", key: "getting_started_guide"), emphasis: .plain)
        guide.addAction(UIAction { [weak self] _ in
            guard let url = URL(string: "https://mihon.app/docs/guides/getting-started") else { return }
            UIApplication.shared.open(url)
            self?.stack.layoutIfNeeded()
        }, for: .touchUpInside)
        stack.addArrangedSubview(guide)

        let returning = UILabel()
        returning.font = YKFont.body(15)
        returning.textColor = YKTokens.textPrimary
        returning.numberOfLines = 0
        returning.text = YKText("onboarding_guides_returning_user", key: "onboarding_guides_returning_user")
            .replacingOccurrences(of: "%1$@", with: appName)
        stack.addArrangedSubview(returning)

        let restore = YKSettingsButton(
            title: YKText("Restore backup", key: "pref_restore_backup"), emphasis: .plain)
        restore.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let backup = YKBackupViewController(context: self.context)
            if let nav = self.navigationController, nav.viewControllers.contains(self) {
                nav.pushViewController(backup, animated: true)
            } else {
                let handler = self.onRestoreBackup
                self.finish()
                handler?()
            }
        }, for: .touchUpInside)
        stack.addArrangedSubview(restore)
    }

    // MARK: - Actions

    private func goNext() {
        if step == 3 { finish(); return }
        step += 1
        render()
        scrollView.setContentOffset(.zero, animated: false)
    }

    private func goBack() {
        guard step > 0 else {
            if let nav = navigationController, nav.viewControllers.contains(self) {
                nav.popViewController(animated: true)
            } else {
                dismiss(animated: true)
            }
            return
        }
        step -= 1
        render()
        scrollView.setContentOffset(.zero, animated: false)
    }

    private func finish() {
        context.preferences.set(true, for: Self.completedKey)
        if let nav = navigationController, nav.viewControllers.contains(self) {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    private func askNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound]
        ) { [weak self] granted, _ in
            Task { @MainActor in
                guard let self else { return }
                self.notificationsGranted = granted
                self.render()
            }
        }
    }

    private func applyAppearance() {
        guard let window = view.window else { return }
        let preferences = context.preferences
        YKAppearance.apply(
            theme: YKAppearance.theme(preferences.string(
                YKAppearance.themeKey, default: YKAppearance.defaultTheme.rawValue)),
            mode: YKAppearance.mode(preferences.string(
                YKAppearance.modeKey, default: YKAppearance.defaultMode.rawValue)),
            trueBlack: preferences.bool(YKAppearance.trueBlackKey),
            to: window)
    }


    private static func modeTitle(_ mode: YKAppearanceMode) -> String {
        YKSettingOptions.themeModes.first { $0.id == mode.rawValue.uppercased() }?.title
            ?? mode.rawValue.capitalized
    }

    private static func themeTitle(_ theme: YKTheme) -> String {
        YKSettingOptions.themes.first { $0.id == theme.rawValue.uppercased() }?.title
            ?? theme.rawValue.capitalized
    }
}
