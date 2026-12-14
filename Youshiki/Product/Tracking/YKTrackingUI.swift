import UIKit

/// Localized tracking labels. Static UI strings use the native Mihon tables through YKText.
/// Manga, author, chapter and tracked titles are data and are never passed through YKText.
@MainActor
enum YKTrackerText {
    static func status(_ status: YKTrackerStatus) -> String {
        YKText(status.title, key: key(for: status.title))
    }

    static func status(value: Int, kind: YKTrackerID) -> String {
        guard let status = kind.statuses.first(where: { $0.value == value }) else { return "" }
        return self.status(status)
    }

    static func key(for title: String) -> String {
        switch title {
        case "Reading": "reading"
        case "Completed": "completed"
        case "On hold": "on_hold"
        case "Dropped": "dropped"
        case "Plan to read": "plan_to_read"
        case "Rereading": "repeating"
        case "Considering": "considering"
        case "Paused": "paused"
        case "Unread": "unread"
        case "Reading List": "reading_list"
        case "Wish List": "wish_list"
        case "Complete List": "complete_list"
        case "On Hold List": "on_hold_list"
        case "Unfinished List": "unfinished_list"
        default: ""
        }
    }

    static var tracking: String { YKText("Tracking", key: "track") }
    static var trackers: String { YKText("Trackers", key: "services") }
    static var statusLabel: String { YKText("Status", key: "track_status") }
    static var chapters: String { YKText("Chapters", key: "chapters") }
    static var score: String { YKText("Score", key: "score") }
    static var startDate: String { YKText("Start date", key: "track_started_reading_date") }
    static var finishDate: String { YKText("Finish date", key: "track_finished_reading_date") }
    static var login: String { YKText("Login", key: "login") }
    static var logout: String { YKText("Log out", key: "logout") }
    static var remove: String { YKText("Remove", key: "action_remove") }
    static var cancel: String { YKText("Cancel", key: "action_cancel") }
    static var save: String { YKText("OK", key: "action_ok") }
    static var close: String { YKText("Close", key: "action_close") }
    static var refresh: String { YKText("Refresh", key: "action_refresh") }
    static var retry: String { YKText("Retry", key: "action_retry") }
    static var noResults: String { YKText("No results found", key: "no_results_found") }
    static var searchHint: String { YKText("Search…", key: "action_search_hint") }
    static var addTracking: String { YKText("Add tracking", key: "add_tracking") }
    static var track: String { YKText("Track", key: "action_track") }
    static var privateOn: String { YKText("Track privately", key: "action_toggle_private_on") }
    static var privateOff: String { YKText("Track publicly", key: "action_toggle_private_off") }
    static var trackingInfo: String {
        YKText("One-way sync to update the chapter progress in external tracker services.",
               key: "tracking_info")
    }
    static var enhancedInfo: String {
        YKText("Provides enhanced features for specific sources. Entries are automatically tracked when added to your library.",
               key: "enhanced_tracking_info")
    }
    static var openInBrowser: String {
        YKText("Open in browser", key: "action_open_in_browser")
    }
    static var copyLink: String { YKText("Copy link", key: "action_copy_link") }
    static var newSearch: String { YKText("Search", key: "action_search_hint") }
    static var apiKey: String { YKText("API key", key: "api_key") }
    static var serverURL: String { YKText("Server URL", key: "server_url") }
    static var clientID: String { YKText("Client ID", key: "client_id") }
    static var clientSecret: String { YKText("Client secret", key: "client_secret") }
    static var username: String { YKText("Username", key: "username") }
    static var email: String { YKText("Email address", key: "email") }
    static var password: String { YKText("Password", key: "password") }
    static var connected: String { YKText("Connected", key: "connected") }
    static var notConnected: String { YKText("Not connected", key: "not_connected") }
    static var loginExpired: String { YKText("Login expired", key: "login_expired") }
    static var clientRequired: String {
        YKText("Client registration required", key: "client_registration_required")
    }
    static var register: String { YKText("Register", key: "register") }
}

/// A bordered pill button. 44 pt high, Dynamic Type, one accessibility element.
@MainActor
final class YKTrackingButton: UIControl {
    enum Role: Sendable { case normal, destructive, filled }

    private let label = UILabel()
    var onTap: (@MainActor () -> Void)?

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : (isEnabled ? 1 : 0.4) }
    }

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : 0.4
            accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        }
    }

    init(title: String, role: Role = .normal, handler: (@MainActor () -> Void)? = nil) {
        self.onTap = handler
        super.init(frame: .zero)
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        label.text = title
        label.font = YKFont.body(14, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])
        switch role {
        case .normal:
            label.textColor = YKTokens.accent
            layer.borderColor = YKTokens.accent.withAlphaComponent(0.6).cgColor
        case .filled:
            label.textColor = YKTokens.background
            layer.borderColor = YKTokens.accent.cgColor
            backgroundColor = YKTokens.accent
        case .destructive:
            label.textColor = YKTokens.destructive
            layer.borderColor = YKTokens.destructive.withAlphaComponent(0.6).cgColor
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setTitle(_ title: String) {
        label.text = title
        accessibilityLabel = title
    }

    @objc private func tapped() {
        YKHaptics.selection()
        onTap?()
    }
}

/// A tappable label/value row with a chevron inside its 44 pt target.
@MainActor
final class YKTrackingValueRow: UIControl {
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let chevron = UIImageView()
    var onTap: (@MainActor () -> Void)?

    init(title: String, value: String, onTap: (@MainActor () -> Void)? = nil) {
        self.onTap = onTap
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.text
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        valueLabel.text = value
        valueLabel.font = YKFont.body(15, .medium)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.muted
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 1
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        chevron.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        chevron.tintColor = YKTokens.muted
        chevron.contentMode = .center
        chevron.isHidden = onTap == nil
        let row = UIStackView(arrangedSubviews: [titleLabel, valueLabel, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.xs),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.xs),
            chevron.widthAnchor.constraint(equalToConstant: 16),
        ])
        isAccessibilityElement = true
        accessibilityTraits = onTap == nil ? [] : [.button]
        accessibilityLabel = title
        accessibilityValue = value
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setValue(_ value: String) {
        valueLabel.text = value
        accessibilityValue = value
        accessibilityTraits = onTap == nil ? [] : [.button]
        chevron.isHidden = onTap == nil
    }

    @objc private func tapped() { onTap?() }
}

/// A title + subtitle row with the 51 × 31 toggle in a 44 pt target.
@MainActor
final class YKTrackingToggleRow: UIView {
    let toggle = YKToggle()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var handler: (@MainActor (Bool) -> Void)?

    init(title: String, subtitle: String? = nil, isOn: Bool, handler: @escaping @MainActor (Bool) -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.text
        titleLabel.numberOfLines = 0
        subtitleLabel.text = subtitle
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.muted
        subtitleLabel.numberOfLines = 0
        subtitleLabel.isHidden = (subtitle ?? "").isEmpty
        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        let row = UIStackView(arrangedSubviews: [texts, toggle])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.md
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])
        toggle.addTarget(self, action: #selector(changed), for: .valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func changed() {
        YKHaptics.selection()
        handler?(toggle.isOn)
    }
}

/// Section label used inside sheets and the settings screen.
@MainActor
func YKTrackingSectionLabel(_ text: String) -> UILabel {
    let label = UILabel()
    label.text = text.uppercased()
    label.font = YKFont.caption(12, .semibold)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = YKTokens.muted
    label.accessibilityTraits = .header
    return label
}

@MainActor
func YKTrackingErrorLabel() -> UILabel {
    let label = UILabel()
    label.font = YKFont.caption(13)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = YKTokens.destructive
    label.numberOfLines = 0
    label.isHidden = true
    return label
}

@MainActor
func YKTrackingBodyLabel(_ text: String) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = YKFont.caption(13)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = YKTokens.muted
    label.numberOfLines = 0
    return label
}

/// A styled text field. The keyboard is OS-owned.
@MainActor
final class YKTrackingField: UITextField {
    init(placeholder: String, secure: Bool = false) {
        super.init(frame: .zero)
        font = YKFont.body(16)
        adjustsFontForContentSizeCategory = true
        textColor = YKTokens.text
        attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: YKTokens.muted, .font: YKFont.body(16)])
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1
        layer.borderColor = YKTokens.border.cgColor
        isSecureTextEntry = secure
        autocorrectionType = .no
        autocapitalizationType = .none
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        let inset = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.md, height: YKSpace.hitTarget))
        leftView = inset
        leftViewMode = .always
        accessibilityLabel = placeholder
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
