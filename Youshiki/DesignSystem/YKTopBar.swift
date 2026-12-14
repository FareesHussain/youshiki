import UIKit

// MARK: - YKTopBar

/// The custom top bar. It replaces `UINavigationBar`, `navigationItem` titles, bar buttons and large titles.
/// Never show the system navigation bar. `YKViewController.installTopBar(_:)` places this bar.
///
/// Two styles, fixed at init:
/// - `.root` (a tab root): a leading title (34 pt semibold) and an optional subtitle (13 pt, secondary).
///   The title wraps and scales to 44 pt. Trailing actions keep their 44 pt targets.
/// - `.pushed`: a leading back button, a centered title (20 pt semibold, 44 pt maximum), and trailing actions.
///   The back button pops the owner's navigation controller. Set `onBack` to replace that.
///
/// Numbers: the row is at least 44 pt tall. Every button has a 44 × 44 pt hit target and a 44 pt circle.
/// The button circles end 20 pt (`YKSpace.screen`) from the safe area edge. Buttons are 8 pt apart.
/// The bar paints `YKTokens.background` from the top edge of the screen, so content scrolls under it.
/// The background stays full-bleed. The title, the back button and the trailing actions stay inside the safe area,
/// so they clear the notch, an iPad Split View edge and the side rail. The width is measured, never a device name.
/// A one-pixel `YKTokens.separator` hairline shows at the bottom edge when the tracked scroll view
/// scrolls under the bar (`track(_:)`). `YKViewController` tracks `primaryScrollView` for you.
@MainActor
final class YKTopBar: UIView {
    enum Style: Sendable { case root, pushed }

    /// A trailing icon button. `id` becomes `accessibilityIdentifier` `topbar.<id>`.
    struct Action {
        let id: String
        /// An SF Symbol name.
        let symbol: String
        /// The VoiceOver label. An icon-only control REQUIRES one.
        let label: String
        let handler: @MainActor () -> Void
    }

    let style: Style

    var title: String {
        didSet {
            if oldValue != title, window != nil {
                UIView.transition(with: titleLabel, duration: YKMotion.quick, options: [.transitionCrossDissolve, .beginFromCurrentState]) {
                    self.titleLabel.text = self.title
                }
            } else {
                titleLabel.text = title
            }
        }
    }

    /// Root style only. nil or empty hides the line.
    var subtitle: String? {
        didSet { applySubtitle() }
    }

    /// Root style only. Mihon puts a small count chip beside the title. nil or empty hides it.
    var badge: String? {
        didSet { applyBadge() }
    }

    var actions: [Action] = [] {
        didSet { rebuildActions() }
    }

    /// Pushed style: replaces the default back action (pop the owner's navigation controller).
    var onBack: (() -> Void)?

    /// The status-bar height above the row. `YKViewController` sets it. The bar height is this value
    /// plus the row, so `bounds.height - statusInset` is the part of the bar that content must clear.
    var statusInset: CGFloat = 0 {
        didSet { if statusInset != oldValue { stackTop.constant = statusInset } }
    }

    static let rowHeight: CGFloat = 44
    private static let circle: CGFloat = 44
    private static let buttonSpacing: CGFloat = YKSpace.sm
    /// The hit target is 44 pt and the circle is 40 pt, so the circle sits 2 pt inside the margin.
    private static let edge = YKSpace.screen - (YKSpace.hitTarget - circle) / 2

    private let titleLabel = UILabel()
    private let badgeLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let subtitleHost = UIView()
    private let actionStack = UIStackView()
    private let separator = UIView()
    private var stackTop = NSLayoutConstraint()
    /// Active only while the badge shows, so a hidden badge reserves no width from the title.
    private var badgeLayoutConstraints: [NSLayoutConstraint] = []
    private var titleToBadgeConstraint: NSLayoutConstraint?
    private var titleToActionsConstraint: NSLayoutConstraint?
    private weak var tracked: UIScrollView?
    private var offsetObservation: NSKeyValueObservation?

    init(style: Style, title: String, subtitle: String? = nil, actions: [Action] = []) {
        self.style = style
        self.title = title
        super.init(frame: .zero)
        backgroundColor = YKTokens.background
        build()
        titleLabel.text = title
        // Property observers do not run inside the initializer, so apply the values by hand.
        self.subtitle = subtitle
        self.actions = actions
        applySubtitle()
        applyBadge()
        rebuildActions()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Shows the hairline while `scrollView` scrolls under the bar. The bar tracks one scroll view at a time.
    func track(_ scrollView: UIScrollView) {
        guard tracked !== scrollView else { return }
        tracked = scrollView
        offsetObservation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateHairline() }
        }
    }

    // MARK: Build

    private func build() {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.accessibilityTraits = .header
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        actionStack.axis = .horizontal
        actionStack.alignment = .center
        actionStack.spacing = Self.buttonSpacing
        actionStack.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = YKFont.caption()
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0

        badgeLabel.font = YKFont.caption(13, .semibold)
        badgeLabel.adjustsFontForContentSizeCategory = true
        badgeLabel.textColor = YKTokens.textPrimary
        badgeLabel.textAlignment = .center
        badgeLabel.backgroundColor = YKTokens.surface
        badgeLabel.layer.cornerRadius = 12
        badgeLabel.clipsToBounds = true
        badgeLabel.isHidden = true
        badgeLabel.isAccessibilityElement = false
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(titleLabel)
        row.addSubview(badgeLabel)
        row.addSubview(actionStack)
        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.rowHeight),
            actionStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.edge),
            actionStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            titleLabel.topAnchor.constraint(equalTo: row.topAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: row.bottomAnchor),
        ])

        switch style {
        case .root:
            titleLabel.font = YKFont.title(34, .semibold, maximumPointSize: 44)
            titleLabel.numberOfLines = 0
            let titleToBadge = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -YKSpace.sm)
            let titleToActions = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionStack.leadingAnchor, constant: -YKSpace.md)
            titleToBadgeConstraint = titleToBadge
            titleToActionsConstraint = titleToActions
            badgeLayoutConstraints = [
                badgeLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: YKSpace.sm),
                badgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionStack.leadingAnchor,
                                                     constant: -YKSpace.md),
                // Anchor to the first line's top, not a fixed baseline offset that drifts when the title wraps.
                badgeLabel.topAnchor.constraint(equalTo: titleLabel.topAnchor, constant: 6),
                badgeLabel.heightAnchor.constraint(equalToConstant: 24),
                badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 32),
            ]
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: YKSpace.screen),
                titleToActions,
            ])
        case .pushed:
            titleLabel.font = YKFont.title(20, .semibold, maximumPointSize: 44)
            titleLabel.numberOfLines = 1
            titleLabel.lineBreakMode = .byTruncatingTail
            titleLabel.textAlignment = .center
            let back = YKIconButton(symbol: "chevron.left", label: YKText("Back"), identifier: "back") { [weak self] in
                self?.goBack()
            }
            back.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(back)
            let centered = titleLabel.centerXAnchor.constraint(equalTo: row.centerXAnchor)
            centered.priority = .defaultHigh
            NSLayoutConstraint.activate([
                back.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.edge),
                back.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                centered,
                titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: back.trailingAnchor, constant: YKSpace.sm),
                titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionStack.leadingAnchor, constant: -YKSpace.sm),
            ])
        }

        let column = UIStackView(arrangedSubviews: [row])
        if style == .root {
            let padded = subtitleHost
            padded.translatesAutoresizingMaskIntoConstraints = false
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            padded.addSubview(subtitleLabel)
            NSLayoutConstraint.activate([
                subtitleLabel.topAnchor.constraint(equalTo: padded.topAnchor),
                subtitleLabel.bottomAnchor.constraint(equalTo: padded.bottomAnchor),
                subtitleLabel.leadingAnchor.constraint(equalTo: padded.leadingAnchor, constant: YKSpace.screen),
                subtitleLabel.trailingAnchor.constraint(equalTo: padded.trailingAnchor, constant: -YKSpace.screen),
            ])
            column.addArrangedSubview(padded)
        }
        column.axis = .vertical
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        stackTop = column.topAnchor.constraint(equalTo: topAnchor, constant: statusInset)
        NSLayoutConstraint.activate([
            stackTop,
            // The background stays full-bleed. The content column follows the bar's own safe area, which carries
            // the notch and the tab rail insets. Every 44 pt target stays inside it.
            column.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            column.bottomAnchor.constraint(
                equalTo: bottomAnchor, constant: style == .root ? -YKSpace.sm : -YKSpace.xs),
        ])

        separator.backgroundColor = YKTokens.separator
        separator.alpha = 0
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)
        NSLayoutConstraint.activate([
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.hairlineHeight(),
        ])
    }

    private func applySubtitle() {
        let wasHidden = subtitleHost.isHidden
        subtitleLabel.text = subtitle
        subtitleHost.isHidden = style != .root || (subtitle ?? "").isEmpty
        // Cross-fade + height settle when the subtitle line appears/disappears (audit #7).
        // Reduce Motion still fades; the column height is not animated separately then.
        if window != nil, wasHidden != subtitleHost.isHidden {
            if YKMotion.reduceMotion {
                subtitleLabel.alpha = subtitleHost.isHidden ? 0 : 1
                layoutIfNeeded()
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
                    self.layoutIfNeeded()
                }
            }
        }
    }

    private func applyBadge() {
        let text = badge ?? ""
        let showsBadge = style == .root && !text.isEmpty
        badgeLabel.isHidden = !showsBadge
        badgeLayoutConstraints.forEach { $0.isActive = showsBadge }
        titleToBadgeConstraint?.isActive = showsBadge
        titleToActionsConstraint?.isActive = !showsBadge
        // A bare label has no side padding, so the chip text carries 8 pt margins of its own.
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = 8
        paragraph.headIndent = 8
        badgeLabel.attributedText = text.isEmpty ? nil : NSAttributedString(
            string: text,
            attributes: [
                .paragraphStyle: paragraph,
                .font: badgeLabel.font as Any,
                .foregroundColor: YKTokens.textPrimary,
            ])
    }

    /// The circular button for an action id. Menu callers anchor to it, so a trailing menu opens
    /// from the trailing edge instead of the bar's leading edge.
    func actionButton(id: String) -> UIView? {
        actionStack.arrangedSubviews.first { $0.accessibilityIdentifier == "topbar.\(id)" }
    }

    private func rebuildActions() {
        for view in actionStack.arrangedSubviews {
            actionStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for action in actions {
            let button = YKIconButton(symbol: action.symbol, label: action.label, identifier: action.id, handler: action.handler)
            actionStack.addArrangedSubview(button)
            if window != nil, !YKMotion.reduceMotion {
                button.alpha = 0
                button.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
                    button.alpha = 1
                    button.transform = .identity
                }
            }
        }
    }

    private func updateHairline() {
        guard let scroll = tracked else { return }
        let visible = scroll.contentOffset.y + scroll.adjustedContentInset.top > 1
        let target: CGFloat = visible ? 1 : 0
        guard separator.alpha != target else { return }
        UIView.animate(withDuration: window == nil ? 0 : YKMotion.quick) { self.separator.alpha = target }
    }

    private func goBack() {
        if let onBack { return onBack() }
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let controller = next as? UIViewController {
                controller.navigationController?.popViewController(animated: true)
                return
            }
            responder = next
        }
    }
}

// MARK: - YKIconButton

/// A 44 × 44 pt icon button with a 44 pt circle (`YKTokens.surface`, 1 pt `separator` ring).
/// The SF Symbol is 20 pt. Pressed alpha is 0.6. The identifier is `topbar.<identifier>`.
@MainActor
final class YKIconButton: UIControl {
    private static let circle: CGFloat = 44
    private let disc = UIView()

    override var isHighlighted: Bool {
        didSet { YKMotion.press(disc, pressed: isHighlighted, scale: 0.94) }
    }

    init(symbol: String, label: String, identifier: String, handler: @escaping @MainActor () -> Void) {
        super.init(frame: .zero)
        disc.backgroundColor = YKTokens.surface
        disc.layer.cornerRadius = Self.circle / 2
        disc.layer.borderWidth = 1
        disc.isUserInteractionEnabled = false
        disc.translatesAutoresizingMaskIntoConstraints = false
        addSubview(disc)

        let icon = UIImageView(
            image: YKImage.named(
                symbol, configuration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)))
        icon.tintColor = YKTokens.textPrimary
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false
        disc.addSubview(icon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            disc.centerXAnchor.constraint(equalTo: centerXAnchor),
            disc.centerYAnchor.constraint(equalTo: centerYAnchor),
            disc.widthAnchor.constraint(equalToConstant: Self.circle),
            disc.heightAnchor.constraint(equalToConstant: Self.circle),
            icon.centerXAnchor.constraint(equalTo: disc.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: disc.centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = label
        accessibilityIdentifier = "topbar.\(identifier)"
        showsLargeContentViewer = true
        largeContentTitle = label
        largeContentImage = icon.image
        addInteraction(UILargeContentViewerInteraction())
        updateBorder()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (button: YKIconButton, _) in button.updateBorder() }
        addAction(UIAction { _ in handler() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func updateBorder() {
        disc.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - YKNavigationController

/// A `UINavigationController` for the house shell. It replaces the system bar chrome:
/// - The navigation bar is always hidden.
/// - The edge-swipe back gesture keeps working. A hidden bar turns `interactivePopGestureRecognizer` off,
///   so this controller is its delegate. The gesture begins only with two or more screens and no running transition.
/// `YKTabShell` makes one per tab. Use it also for a flow that you present or embed yourself.
@MainActor
final class YKNavigationController: UINavigationController, UIGestureRecognizerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        setNavigationBarHidden(true, animated: false)
        interactivePopGestureRecognizer?.delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1 && transitionCoordinator == nil
    }
}

// MARK: - Hairline

extension UIView {
    /// A height constraint of one device pixel (1 / display scale). It follows a change of the display scale.
    func hairlineHeight() -> NSLayoutConstraint {
        let height = heightAnchor.constraint(equalToConstant: 1 / max(1, traitCollection.displayScale))
        registerForTraitChanges([UITraitDisplayScale.self]) { (view: UIView, _) in
            height.constant = 1 / max(1, view.traitCollection.displayScale)
        }
        return height
    }
}
