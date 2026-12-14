import UIKit

// MARK: - Lock screen

/// The locked screen. It starts the system authentication prompt; the app never checks the iPhone
/// passcode itself, because iOS does not expose it.
/// The design's 6-digit keypad cannot be used for that reason: an app cannot verify the device
/// passcode, and a second app passcode would be a weaker gate in front of the Keychain token.
final class YKLockView: UIView {
    var onUnlock: (@MainActor () -> Void)?

    private let methodLabel = UILabel()
    private let statusLabel = UILabel()
    private let unlockButton = YKLockButton(title: YKText("Unlock"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.background
        accessibilityViewIsModal = true

        let badge = UIView()
        badge.backgroundColor = YKTokens.surface
        badge.layer.cornerRadius = 48
        badge.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(
            image: UIImage(
                systemName: "lock.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 32, weight: .semibold)
            )
        )
        icon.tintColor = YKTokens.accent
        icon.contentMode = .center
        icon.isAccessibilityElement = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(icon)

        let title = UILabel()
        title.text = YKText("\(YKAppName.current) is locked")
        title.font = YKFont.title(24, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.textAlignment = .center
        title.numberOfLines = 0
        title.accessibilityTraits = .header

        methodLabel.font = YKFont.body(15)
        methodLabel.adjustsFontForContentSizeCategory = true
        methodLabel.textColor = YKTokens.textSecondary
        methodLabel.textAlignment = .center
        methodLabel.numberOfLines = 0

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.destructive
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        unlockButton.accessibilityLabel = YKText("Unlock Youshiki")
        unlockButton.addAction(UIAction { [weak self] _ in self?.onUnlock?() }, for: .touchUpInside)

        let column = UIStackView(arrangedSubviews: [badge, title, methodLabel, statusLabel, unlockButton])
        column.axis = .vertical
        column.alignment = .center
        column.spacing = YKSpace.md
        column.setCustomSpacing(YKSpace.lg, after: title)
        column.setCustomSpacing(YKSpace.xl, after: statusLabel)
        column.translatesAutoresizingMaskIntoConstraints = false

        let note = UILabel()
        note.text = YKText("iOS asks for Face ID, Touch ID or the iPhone passcode. The app never sees it.")
        note.font = YKFont.caption(12)
        note.adjustsFontForContentSizeCategory = true
        note.textColor = YKTokens.textTertiary
        note.textAlignment = .center
        note.numberOfLines = 0
        note.translatesAutoresizingMaskIntoConstraints = false

        let centered = column.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor, constant: -24)
        centered.priority = .init(750)

        addSubview(column)
        addSubview(note)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 96),
            badge.heightAnchor.constraint(equalToConstant: 96),
            icon.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            unlockButton.widthAnchor.constraint(equalTo: column.widthAnchor),
            unlockButton.heightAnchor.constraint(equalToConstant: 52),
            centered,
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            column.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 24),
            note.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            note.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            note.topAnchor.constraint(greaterThanOrEqualTo: column.bottomAnchor, constant: 24),
            note.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -24),
        ])
        updateMethod()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setStatus(_ message: String?) {
        statusLabel.text = message
        statusLabel.isHidden = (message ?? "").isEmpty
    }

    func setBusy(_ busy: Bool) {
        unlockButton.isEnabled = !busy
        unlockButton.alpha = busy ? 0.5 : 1
    }

    func focusForAccessibility() {
        UIAccessibility.post(notification: .screenChanged, argument: unlockButton)
    }

    private func updateMethod() {
        let availability = YKBiometry.availability()
        methodLabel.text = availability.hasBiometrics
            ? String(format: YKText("Use %@, or your iPhone passcode."), availability.name)
            : YKText("Use your iPhone passcode.")
    }
}

/// A 52 pt primary button with the house colors and a 44 pt minimum target.
private final class YKLockButton: UIControl {
    private let label = UILabel()

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.75 : 1 }
    }

    override var isEnabled: Bool {
        didSet { isUserInteractionEnabled = isEnabled }
    }

    init(title: String) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.accent
        layer.cornerRadius = YKRadius.control
        label.text = title
        label.font = YKFont.body(17, .semibold)
        label.textColor = YKTokens.onAccent
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: YKSpace.base),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A plain `UIControl` does not turn a VoiceOver double tap into `.touchUpInside` by itself.
    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        sendActions(for: .touchUpInside)
        return true
    }
}

// MARK: - Privacy cover

/// Covers every app window in the active scene while the app is in the app switcher or captured.
/// iOS cannot block a screenshot (there is no `FLAG_SECURE`), so this is the real limit of the feature.
final class YKPrivacyCoverView: UIView {
    enum Reason: Sendable {
        case switching
        case capture
    }

    private let messageLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.background
        accessibilityViewIsModal = true

        let badge = UIView()
        badge.backgroundColor = YKTokens.surface
        badge.layer.cornerRadius = 40
        badge.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(
            image: UIImage(
                systemName: "lock.shield.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            )
        )
        icon.tintColor = YKTokens.accent
        icon.contentMode = .center
        icon.isAccessibilityElement = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(icon)

        let title = UILabel()
        title.text = YKAppName.current
        title.font = YKFont.title(24, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.textAlignment = .center

        messageLabel.font = YKFont.body(15)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = YKTokens.textSecondary
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        let column = UIStackView(arrangedSubviews: [badge, title, messageLabel])
        column.axis = .vertical
        column.alignment = .center
        column.spacing = YKSpace.md
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 80),
            badge.heightAnchor.constraint(equalToConstant: 80),
            icon.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            column.centerXAnchor.constraint(equalTo: centerXAnchor),
            column.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            column.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
        ])
        setReason(.switching)
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setReason(_ reason: Reason) {
        switch reason {
        case .switching:
            messageLabel.text = YKText("Hidden while the app is away.")
            accessibilityLabel = YKText("\(YKAppName.current) is hidden for privacy.")
        case .capture:
            messageLabel.text = YKText("Screen recording. Content stays hidden.")
            accessibilityLabel = YKText("\(YKAppName.current) hides its content while the screen is recorded.")
        }
    }
}

// MARK: - Overlay root

/// A clear root that hosts the lock screen or the privacy cover in the overlay window.
final class YKOverlayRootViewController: UIViewController {
    private var content: UIView?

    override func loadView() {
        let root = UIView()
        root.backgroundColor = .clear
        view = root
    }

    func show(_ next: UIView) {
        loadViewIfNeeded()
        guard content !== next else { return }
        content?.removeFromSuperview()
        content = next
        next.frame = view.bounds
        next.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(next)
        setNeedsStatusBarAppearanceUpdate()
    }

    func clear() {
        content?.removeFromSuperview()
        content = nil
    }
}
