import UIKit

/// Records a launch that reaches its first frame. A flag still set at the next launch means the
/// previous one died early, and Mihon's crash screen shows once. iOS keeps the crash log itself, so
/// the screen names the path in the system settings instead of pretending to read it.
@MainActor
enum YKCrashNote {
    static let sessionKey = "session_active"
    static let pendingKey = "crash_report_pending"

    /// Called from the delegate before any screen exists: a stale session flag marks this launch.
    static func markLaunch(context: YKAppContext) {
        if context.preferences.bool(sessionKey) {
            context.preferences.set(true, for: pendingKey)
        }
        context.preferences.set(true, for: sessionKey)
    }

    /// Called after the first frame, so a live session never reports itself.
    static func markLive(context: YKAppContext) {
        context.preferences.set(false, for: sessionKey)
    }
}

/// Mihon `CrashScreen` for the next launch after an early exit.
@MainActor
final class YKCrashNoteViewController: YKViewController {
    private let onClose: @MainActor () -> Void

    init(onClose: @escaping @MainActor () -> Void) {
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.background

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let icon = UIImageView(image: UIImage(
            systemName: "exclamationmark.triangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)))
        icon.tintColor = YKTokens.accent
        icon.contentMode = .scaleAspectFit
        icon.isAccessibilityElement = false
        stack.addArrangedSubview(icon)

        let title = UILabel()
        title.text = YKText("Whoops!", key: "crash_screen_title")
        title.font = YKFont.title(30, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "Komikku"
        let body = UILabel()
        body.font = YKFont.body(15)
        body.textColor = YKTokens.textPrimary
        body.numberOfLines = 0
        body.text = YKText("crash_screen_description", key: "crash_screen_description")
            .replacingOccurrences(of: "%1$@", with: appName)
            + " "
            + YKText("The app closed before it drew a frame. iOS keeps the crash log on this iPhone.")
        stack.addArrangedSubview(body)

        let path = UILabel()
        path.font = YKFont.body(13)
        path.textColor = YKTokens.textSecondary
        path.numberOfLines = 0
        path.text = YKText("Open Settings › Privacy & Security › Analytics & Improvements › Analytics Data and look for an entry that starts with \(appName).")
        stack.addArrangedSubview(path)

        let copy = YKSettingsButton(title: YKText("Copy this path"), emphasis: .plain)
        copy.addAction(UIAction { _ in
            UIPasteboard.general.string =
                "Settings › Privacy & Security › Analytics & Improvements › Analytics Data"
        }, for: .touchUpInside)
        stack.addArrangedSubview(copy)

        let close = YKSettingsButton(
            title: YKText("Continue", key: "action_ok"), emphasis: .filled)
        close.addAction(UIAction { [weak self] _ in self?.onClose() }, for: .touchUpInside)
        stack.addArrangedSubview(close)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }
}
