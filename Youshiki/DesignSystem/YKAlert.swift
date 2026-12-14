import UIKit

// MARK: - YKAlertAction

/// One button of a `YKAlert`.
struct YKAlertAction {
    enum Style: Sendable {
        /// The main choice. A lone default action is filled with `YKTokens.accent`.
        case `default`
        /// The scrim tap and the VoiceOver escape gesture run it. Sits first in a two-button row, last in a column.
        case cancel
        /// Soft `YKTokens.destructive` tint and red title.
        case destructive
    }

    let title: String
    let style: Style
    /// Runs after the alert left the screen.
    let handler: (@MainActor () -> Void)?

    init(_ title: String, style: Style = .default, handler: (@MainActor () -> Void)? = nil) {
        self.title = title
        self.style = style
        self.handler = handler
    }
}

// MARK: - YKAlert

/// A centered alert card that replaces `UIAlertController` and `confirmationDialog`.
/// Source: Berry `BerryAlertController` (layout, actions, escape), Minto sheet (scrim).
///
/// - Card: 300 pt wide (at most 90% of the screen and at most the safe area), radius `YKRadius.card`, centered in
///   the safe area. A long message scrolls inside the card (no bounce, no indicator).
///   On iOS 27.1+, an active division band moves the card into the larger free region and caps its width there.
/// - Text: 24 pt top padding, title and message centered, 8 pt between them, 20 pt side padding.
/// - Actions: 1 to 3, 48 pt high, 8 pt apart. Two actions sit side by side, cancel first. One or three stack in a
///   column, cancel last.
/// - Scrim: `YKTokens.scrim`. A tap on it, or the VoiceOver escape gesture, runs the cancel action. With no cancel action, it does nothing.
/// - Motion: scale 0.9 → 1 with a spring (`YKMotion.standard`) and a fade in. Out: fade, `YKMotion.quick`.
///   Reduce Motion: fade only.
/// - One alert at a time. `present` does nothing while another alert is open.
@MainActor
final class YKAlert: UIView, UIGestureRecognizerDelegate {
    static let cardWidth: CGFloat = 300
    static let maxWidthFraction: CGFloat = 0.9
    static let buttonHeight: CGFloat = 48
    static let startScale: CGFloat = 0.9

    private static weak var open: YKAlert?

    private let backdrop = UIView()
    private let card = UIView()
    private let titleLabel = UILabel()
    private let actions: [YKAlertAction]
    private var isClosing = false
    /// The center offsets that move the card out of a division band on iOS 27.1+. Zero on every other system.
    private var cardCenterX: NSLayoutConstraint?
    private var cardCenterY: NSLayoutConstraint?
    private var divisionWidthCap: NSLayoutConstraint?
    private var divisionHeightCap: NSLayoutConstraint?

    /// Shows the alert in the window of `view`, or in the key window of the foreground scene when `view` is nil.
    /// Needs 1 to 3 actions: an alert with no action traps the user, so zero or four actions stop the app (`precondition`).
    @discardableResult
    static func present(
        title: String, message: String? = nil, actions: [YKAlertAction], from view: UIView? = nil
    ) -> YKAlert? {
        precondition((1...3).contains(actions.count), "YKAlert needs 1 to 3 actions")
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = view?.window ?? scene?.keyWindow
        guard let window, open == nil else { return nil }
        window.endEditing(true)
        let alert = YKAlert(title: title, message: message, actions: actions)
        alert.frame = window.bounds
        alert.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(alert)
        open = alert
        alert.show()
        return alert
    }

    private init(title: String, message: String?, actions: [YKAlertAction]) {
        self.actions = actions
        super.init(frame: .zero)

        backdrop.backgroundColor = YKTokens.scrim
        backdrop.alpha = 0
        backdrop.frame = bounds
        backdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.isAccessibilityElement = false
        addSubview(backdrop)
        let tap = UITapGestureRecognizer(target: self, action: #selector(scrimTapped))
        tap.delegate = self
        addGestureRecognizer(tap)

        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.accessibilityViewIsModal = true
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        let scroll = UIScrollView()
        scroll.bounces = false
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(scroll)

        let content = UIStackView()
        content.axis = .vertical
        content.spacing = YKSpace.sm
        content.isLayoutMarginsRelativeArrangement = true
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: YKSpace.xl, leading: YKSpace.lg, bottom: YKSpace.lg, trailing: YKSpace.lg)
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        titleLabel.text = title
        titleLabel.font = YKFont.title(18)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits = .header
        content.addArrangedSubview(titleLabel)

        if let message, !message.isEmpty {
            let label = UILabel()
            label.text = message
            label.font = YKFont.body(15)
            label.textColor = YKTokens.textSecondary
            label.textAlignment = .center
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            content.addArrangedSubview(label)
        }
        content.setCustomSpacing(YKSpace.lg, after: content.arrangedSubviews.last ?? titleLabel)
        content.addArrangedSubview(makeButtons())

        // The card centers in the safe area. Long text shrinks the scroll view (priority 750) before the card
        // leaves the safe area.
        let width = card.widthAnchor.constraint(equalToConstant: Self.cardWidth)
        width.priority = UILayoutPriority(999)
        let centerX = card.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor)
        let centerY = card.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor)
        cardCenterX = centerX
        cardCenterY = centerY
        let widthCap = card.widthAnchor.constraint(lessThanOrEqualToConstant: CGFloat.greatestFiniteMagnitude)
        let heightCap = card.heightAnchor.constraint(lessThanOrEqualToConstant: CGFloat.greatestFiniteMagnitude)
        widthCap.isActive = false
        heightCap.isActive = false
        divisionWidthCap = widthCap
        divisionHeightCap = heightCap
        let fit = scroll.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        fit.priority = UILayoutPriority(750)
        NSLayoutConstraint.activate([
            centerX,
            centerY,
            width,
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: Self.maxWidthFraction),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: YKSpace.md),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -YKSpace.md),
            card.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: YKSpace.md),
            card.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.md),
            scroll.topAnchor.constraint(equalTo: card.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            fit,
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Division bands

    override func layoutSubviews() {
        super.layoutSubviews()
        updateDivisionPlacement()
    }

    /// Keeps the card clear of an active division band. The card moves to the center of the larger free region,
    /// and that region caps its size. Below iOS 27.1 there is no band, so the offsets stay zero.
    private func updateDivisionPlacement() {
        guard #available(iOS 27.1, *) else { return }
        let safe = safeAreaLayoutGuide.layoutFrame
        guard safe.width > 0, safe.height > 0 else { return }
        let neutralWidth = min(Self.cardWidth, bounds.width * Self.maxWidthFraction)
        let cardHeight = max(card.bounds.height, Self.buttonHeight)
        let neutral = CGRect(
            x: safe.midX - neutralWidth / 2, y: safe.midY - cardHeight / 2,
            width: neutralWidth, height: cardHeight)
        let region = ykDivisionBands().contains { $0.intersects(neutral) }
            ? ykUsableRegions()
                .map { $0.intersection(safe) }
                .filter { $0.width > 2 * YKSpace.md && $0.height > 2 * YKSpace.md }
                .max { $0.width * $0.height < $1.width * $1.height }
            : nil
        setDivisionPlacement(region, safe: safe)
    }

    private func setDivisionPlacement(_ region: CGRect?, safe: CGRect) {
        let offsetX = region.map { $0.midX - safe.midX } ?? 0
        let offsetY = region.map { $0.midY - safe.midY } ?? 0
        if cardCenterX?.constant != offsetX { cardCenterX?.constant = offsetX }
        if cardCenterY?.constant != offsetY { cardCenterY?.constant = offsetY }
        if let region {
            let width = max(0, region.width - 2 * YKSpace.md)
            let height = max(0, region.height - 2 * YKSpace.md)
            if divisionWidthCap?.constant != width { divisionWidthCap?.constant = width }
            if divisionHeightCap?.constant != height { divisionHeightCap?.constant = height }
        }
        if divisionWidthCap?.isActive != (region != nil) { divisionWidthCap?.isActive = region != nil }
        if divisionHeightCap?.isActive != (region != nil) { divisionHeightCap?.isActive = region != nil }
    }

    // MARK: Buttons

    private func makeButtons() -> UIStackView {
        let cancels = actions.filter { $0.style == .cancel }
        let others = actions.filter { $0.style != .cancel }
        let filled = others.count == 1 && others[0].style == .default ? others[0].title : nil
        let stack = UIStackView()
        stack.spacing = YKSpace.sm
        let ordered: [YKAlertAction]
        if actions.count == 2 {
            stack.axis = .horizontal
            stack.distribution = .fillEqually
            ordered = cancels + others
        } else {
            stack.axis = .vertical
            ordered = others + cancels
        }
        for action in ordered {
            stack.addArrangedSubview(makeButton(action, isMain: action.style == .default && action.title == filled))
        }
        return stack
    }

    private func makeButton(_ action: YKAlertAction, isMain: Bool) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = action.title
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = YKRadius.control
        configuration.titleAlignment = .center
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: YKSpace.md, leading: YKSpace.sm, bottom: YKSpace.md, trailing: YKSpace.sm)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = YKFont.body(16, .semibold)
            return attributes
        }
        switch action.style {
        case .destructive:
            configuration.baseBackgroundColor = YKTokens.destructive.withAlphaComponent(0.12)
            configuration.baseForegroundColor = YKTokens.destructive
        case .default where isMain:
            configuration.baseBackgroundColor = YKTokens.accent
            configuration.baseForegroundColor = YKTokens.onAccent
        case .default, .cancel:
            configuration.baseBackgroundColor = YKTokens.background
            configuration.baseForegroundColor = YKTokens.textPrimary
        }
        let button = UIButton(configuration: configuration)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.buttonHeight).isActive = true
        button.addAction(
            UIAction { [weak self] _ in MainActor.assumeIsolated { self?.run(action) } }, for: .touchUpInside)
        return button
    }

    // MARK: Show, run, hide

    private func show() {
        layoutIfNeeded()
        let reduceMotion = YKMotion.reduceMotion
        card.alpha = 0
        card.transform = reduceMotion ? .identity : CGAffineTransform(scaleX: Self.startScale, y: Self.startScale)
        UIView.animate(
            withDuration: reduceMotion ? YKMotion.quick : YKMotion.standard, delay: 0,
            usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: []
        ) {
            self.backdrop.alpha = 1
            self.card.alpha = 1
            self.card.transform = .identity
        }
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    private func run(_ action: YKAlertAction) {
        guard !isClosing else { return }
        isClosing = true
        let reduceMotion = YKMotion.reduceMotion
        UIView.animate(
            withDuration: YKMotion.quick, delay: 0, options: [.curveEaseIn],
            animations: {
                self.backdrop.alpha = 0
                self.card.alpha = 0
                if !reduceMotion { self.card.transform = CGAffineTransform(scaleX: 0.96, y: 0.96) }
            },
            completion: { _ in
                MainActor.assumeIsolated {
                    self.removeFromSuperview()
                    if Self.open === self { Self.open = nil }
                    action.handler?()
                }
            })
    }

    /// Runs the cancel action. Returns false when there is none.
    @discardableResult
    private func runCancel() -> Bool {
        guard let cancel = actions.first(where: { $0.style == .cancel }) else { return false }
        run(cancel)
        return true
    }

    @objc private func scrimTapped() {
        runCancel()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view?.isDescendant(of: card) != true
    }

    override func accessibilityPerformEscape() -> Bool {
        runCancel()
    }
}
