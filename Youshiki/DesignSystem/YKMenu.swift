import UIKit

// MARK: - YKMenuItem

/// One row of a `YKMenu`. Source: Berry `BerryMenu` (row anatomy, placement), without `UIMenu`.
struct YKMenuItem {
    let title: String
    /// Optional 24 pt leading icon. When one row has an icon, all rows reserve the icon column.
    let icon: UIImage?
    /// Shows a trailing checkmark, a soft accent tint behind the row, and the VoiceOver trait "selected".
    let isChecked: Bool
    /// Title and icon use `YKTokens.destructive`.
    let isDestructive: Bool
    /// A disabled row dims, ignores a tap and announces "dimmed".
    let isEnabled: Bool
    /// Runs after the menu closed.
    let action: @MainActor () -> Void

    init(
        _ title: String, icon: UIImage? = nil, isChecked: Bool = false, isDestructive: Bool = false,
        isEnabled: Bool = true, action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.isChecked = isChecked
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
        self.action = action
    }
}

// MARK: - YKMenu

/// A menu card anchored to a source view or rect. It replaces `UIMenu`, `UIContextMenuInteraction` and popovers.
/// For a long-press menu, call `present` from a `UILongPressGestureRecognizer` with the pressed cell as `source`.
///
/// - Rows: at least 48 pt high, 16 pt side padding, icon 24 pt, checkmark 24 pt, 12 pt between the parts.
/// - Card: width fits the widest row, between 200 and 320 pt (and never wider than the safe area). Radius `YKRadius.card`.
/// - Place: 8 pt below the source. Above it when there is not enough room below. The card starts at the source's
///   leading edge, clamped 12 pt inside the safe area (the animation anchor corner follows the source's half).
///   A tall card scrolls (no bounce, no indicator), capped to the room on its side even below 120 pt.
/// - Dim: `YKTokens.scrim` at half strength. A tap outside the card, or the VoiceOver escape gesture, closes it.
/// - Motion: scale 0.92 → 1 and fade, from the anchor corner, `YKMotion.quick`. Reduce Motion: fade only.
/// - A rotation or a window resize moves the anchor and re-runs the placement. The menu stays open.
/// - A division band (iOS 27.1+) flips the card to the other side of the anchor. `ykDivisionBands()` reports
///   nothing on an older system, so the card keeps its first placement there.
@MainActor
final class YKMenu: UIView, UIGestureRecognizerDelegate {
    static let minWidth: CGFloat = 200
    static let maxWidth: CGFloat = 320
    static let gap: CGFloat = 8
    static let edgeInset: CGFloat = 12
    static let rowHeight: CGFloat = 48
    /// Smallest card height that still scrolls inside instead of jumping to the other side of the source.
    static let minScrollHeight: CGFloat = 120
    static let collapsedScale: CGFloat = 0.92
    static let dimStrength: CGFloat = 0.5

    private static weak var open: YKMenu?

    private let backdrop = UIView()
    private let card = UIView()
    private let clip = UIView()
    private let scroll = YKMenuScrollView()
    private let rows = UIStackView()
    private var anchorInWindow: CGRect
    private let sourceRect: CGRect?
    private let minimumWidth: CGFloat
    private weak var source: UIView?
    private var onClose: (@MainActor () -> Void)?
    private var anchorUnit = CGPoint(x: 1, y: 0)
    private var shownSize: CGSize?
    private var isClosing = false

    /// Shows `items` in a card next to `source` (or `rect`, in the coordinates of `source`). Returns nil, and shows
    /// nothing, when there is no window, no item, or another menu is open.
    /// `minimumWidth` makes the card at least as wide as a drop-down button. `onClose` runs when the menu is gone.
    @discardableResult
    static func present(
        _ items: [YKMenuItem], from source: UIView, rect: CGRect? = nil, minimumWidth: CGFloat = 0,
        onClose: (@MainActor () -> Void)? = nil
    ) -> YKMenu? {
        guard let window = source.window, !items.isEmpty, open == nil else { return nil }
        let menu = YKMenu(
            items: items, anchorInWindow: source.convert(rect ?? source.bounds, to: window),
            sourceRect: rect, minimumWidth: minimumWidth, source: source, onClose: onClose)
        menu.overrideUserInterfaceStyle = source.traitCollection.userInterfaceStyle
        menu.frame = window.bounds
        menu.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(menu)
        open = menu
        YKHaptics.selection()
        menu.show()
        return menu
    }

    private init(
        items: [YKMenuItem], anchorInWindow: CGRect, sourceRect: CGRect?, minimumWidth: CGFloat, source: UIView,
        onClose: (@MainActor () -> Void)?
    ) {
        self.anchorInWindow = anchorInWindow
        self.sourceRect = sourceRect
        self.minimumWidth = minimumWidth
        self.source = source
        self.onClose = onClose
        super.init(frame: .zero)

        backdrop.backgroundColor = YKTokens.scrim
        backdrop.alpha = 0
        backdrop.isAccessibilityElement = false
        addSubview(backdrop)
        addGestureRecognizer({
            let tap = UITapGestureRecognizer(target: self, action: #selector(backdropTapped))
            tap.delegate = self
            return tap
        }())

        card.backgroundColor = YKTokens.mantle
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous
        card.layer.shadowColor = YKTokens.shadow.resolvedColor(with: traitCollection).cgColor
        card.layer.shadowOpacity = 1
        card.layer.shadowRadius = 16
        card.layer.shadowOffset = CGSize(width: 0, height: 6)
        card.accessibilityViewIsModal = true
        addSubview(card)

        clip.layer.cornerRadius = YKRadius.card
        clip.layer.cornerCurve = .continuous
        clip.clipsToBounds = true
        card.addSubview(clip)

        scroll.bounces = false
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        clip.addSubview(scroll)

        rows.axis = .vertical
        rows.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])

        let reserveIcon = items.contains { $0.icon != nil }
        for item in items {
            let row = YKMenuRow(item: item, reserveIcon: reserveIcon)
            row.addAction(
                UIAction { [weak self] _ in
                    MainActor.assumeIsolated {
                        YKHaptics.selection()
                        self?.dismiss(animated: true, then: item.action)
                    }
                }, for: .touchUpInside)
            rows.addArrangedSubview(row)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Show and hide

    private func show() {
        layoutIfNeeded()
        shownSize = bounds.size
        let collapsed = collapsedTransform
        card.transform = collapsed
        card.alpha = 0
        UIView.animate(
            withDuration: YKMotion.reduceMotion ? YKMotion.quick : YKMotion.standard, delay: 0,
            usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.curveEaseOut]
        ) {
            self.backdrop.alpha = Self.dimStrength
            self.card.alpha = 1
            self.card.transform = .identity
        }
        UIAccessibility.post(notification: .screenChanged, argument: rows.arrangedSubviews.first)
    }

    /// Closes the menu. `then` runs after the animation. Does nothing when it is already closing.
    func dismiss(animated: Bool = true, then action: (@MainActor () -> Void)? = nil) {
        guard !isClosing else { return }
        isClosing = true
        let collapsed = collapsedTransform
        let finish: @MainActor (Bool) -> Void = { [weak self] _ in
            guard let self else { return }
            self.removeFromSuperview()
            if Self.open === self { Self.open = nil }
            UIAccessibility.post(notification: .screenChanged, argument: self.source)
            let close = self.onClose
            self.onClose = nil
            close?()
            action?()
        }
        guard animated else {
            finish(true)
            return
        }
        UIView.animate(
            withDuration: YKMotion.quick, delay: 0, options: [.curveEaseIn, .beginFromCurrentState],
            animations: {
                self.backdrop.alpha = 0
                self.card.alpha = 0
                self.card.transform = collapsed
            }, completion: finish)
    }

    @objc private func backdropTapped() {
        dismiss()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view?.isDescendant(of: card) != true
    }

    override func accessibilityPerformEscape() -> Bool {
        dismiss()
        return true
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        if let shownSize, shownSize != bounds.size {
            // A rotation or a Split View resize moves the anchor and changes the free room. Re-place the card and
            // keep the menu open; the anchor is measured again from the source view.
            self.shownSize = bounds.size
            if let source, let window = source.window {
                anchorInWindow = source.convert(sourceRect ?? source.bounds, to: window)
            }
        }
        backdrop.frame = bounds
        layoutCard()
    }

    private func contentSize(maxWidth: CGFloat) -> CGSize {
        let widest = rows.arrangedSubviews
            .map { $0.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width }
            .max() ?? 0
        let natural = min(max(widest, Self.minWidth), Self.maxWidth)
        let width = min(max(natural, minimumWidth), maxWidth)
        let height = rows.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        ).height
        return CGSize(width: width, height: height)
    }

    private func layoutCard() {
        let safe = bounds.inset(by: safeAreaInsets).insetBy(dx: Self.edgeInset, dy: Self.edgeInset)
        let anchor = convert(anchorInWindow, from: nil)
        let size = contentSize(maxWidth: safe.width)
        let roomBelow = safe.maxY - (anchor.maxY + Self.gap)
        let roomAbove = (anchor.minY - Self.gap) - safe.minY
        var below = size.height <= roomBelow || (size.height > roomAbove && roomBelow >= roomAbove)
        let room = below ? roomBelow : roomAbove
        var height = min(size.height, safe.height)
        // Cap to the room on this side unconditionally (the card scrolls), so it never covers the anchor.
        if height > room { height = max(room, 0) }
        let alignRight = anchor.midX > bounds.midX
        // The card starts at the anchor's leading edge, as a drop-down under its button does. A
        // trailing anchor used to pull the whole card to the left of the screen.
        var x = anchor.minX
        x = min(max(x, safe.minX), safe.maxX - size.width)
        func placedY(below: Bool) -> CGFloat {
            let y = below ? anchor.maxY + Self.gap : anchor.minY - Self.gap - height
            return min(max(y, safe.minY), safe.maxY - height)
        }
        var y = placedY(below: below)
        // A division band across the card flips it to the other side of the anchor. The room on the new side
        // may be smaller, so the height is capped again. With no band the placement does not change.
        let cardFrame = { CGRect(x: x, y: y, width: size.width, height: height) }
        if ykDivisionBands().contains(where: { $0.intersects(cardFrame()) }) {
            below.toggle()
            let flippedRoom = below ? roomBelow : roomAbove
            if height > flippedRoom { height = max(flippedRoom, 0) }
            y = placedY(below: below)
        }
        anchorUnit = CGPoint(x: alignRight ? 1 : 0, y: below ? 0 : 1)
        // bounds + center, not frame: the card carries a transform while it animates.
        card.bounds = CGRect(origin: .zero, size: CGSize(width: size.width, height: height))
        card.center = CGPoint(x: x + size.width / 2, y: y + height / 2)
        clip.frame = card.bounds
        scroll.frame = clip.bounds
    }

    /// The start and end pose of the card: scale 0.92 about the anchor corner. Reduce Motion: no scale.
    private var collapsedTransform: CGAffineTransform {
        guard !YKMotion.reduceMotion else { return .identity }
        let scale = Self.collapsedScale
        let dx = (anchorUnit.x - 0.5) * card.bounds.width * (1 - scale)
        let dy = (anchorUnit.y - 0.5) * card.bounds.height * (1 - scale)
        return CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: dx, y: dy))
    }
}

/// A scroll view that still scrolls when the drag starts on a row (a `UIControl` blocks scrolling by default).
private final class YKMenuScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

/// One row: [icon 24] [title] [checkmark 24]. At least 48 pt high, 16 pt side padding, 12 pt between the parts.
@MainActor
private final class YKMenuRow: UIControl {
    private let isChecked: Bool

    init(item: YKMenuItem, reserveIcon: Bool) {
        isChecked = item.isChecked
        super.init(frame: .zero)
        let tint = item.isDestructive ? YKTokens.destructive : YKTokens.textPrimary

        let title = UILabel()
        title.text = item.title
        title.font = YKFont.body(16, item.isChecked ? .semibold : .regular)
        title.textColor = tint
        title.numberOfLines = 0
        title.adjustsFontForContentSizeCategory = true
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let icon = UIImageView(image: item.icon?.withRenderingMode(.alwaysTemplate))
        icon.tintColor = tint
        icon.contentMode = .center
        icon.isHidden = item.icon == nil && !reserveIcon

        let check = UIImageView(
            image: UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
        check.tintColor = YKTokens.accent
        check.contentMode = .center
        check.isHidden = !item.isChecked

        for accessory in [icon, check] {
            accessory.setContentHuggingPriority(.required, for: .horizontal)
            accessory.setContentCompressionResistancePriority(.required, for: .horizontal)
            accessory.widthAnchor.constraint(equalToConstant: 24).isActive = true
        }

        let content = UIStackView(arrangedSubviews: [icon, title, check])
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = YKSpace.md
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKMenu.rowHeight),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.base),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.base),
            content.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
        ])

        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityTraits = item.isChecked ? [.button, .selected] : .button
        if !item.isEnabled {
            isEnabled = false
            alpha = 0.35
            accessibilityTraits.insert(.notEnabled)
        }
        updateBackground()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet { updateBackground() }
    }

    private func updateBackground() {
        let color: UIColor = isHighlighted ? YKTokens.separator : (isChecked ? YKTokens.accentSoft : .clear)
        UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            self.backgroundColor = color
        }
    }
}

// MARK: - YKDropdownButton

/// A field-like button: a label and a chevron. A tap opens a `YKMenu` with `options`; the selected one has a checkmark.
/// Use it for a choice such as "Monthly cycle / Salary cycle / Custom range…".
///
/// - At least 44 pt high. 14 pt side padding, 8 pt between the label and the chevron. Border 1 pt `YKTokens.separator`.
/// - The chevron is 16 × 16 pt and never shrinks. A long label truncates, so the chevron stays inside the bounds.
/// - The chevron turns 180° while the menu is open (not with Reduce Motion).
/// - The menu is at least as wide as the button.
///
/// A choice that needs more input (for example "Custom range…") calls `onSelect`. The app opens its sheet there and
/// sets `selectedIndex` back when the user cancels.
@MainActor
final class YKDropdownButton: UIControl {
    static let chevronSize: CGFloat = 16
    static let sidePadding: CGFloat = 14

    /// The menu rows, in order.
    var options: [String] = [] {
        didSet { updateTitle() }
    }

    /// The checked option. nil shows `placeholder`.
    var selectedIndex: Int? {
        didSet { updateTitle() }
    }

    /// The label when `selectedIndex` is nil.
    var placeholder = "" {
        didSet { updateTitle() }
    }

    /// Runs when the user picks an option. `selectedIndex` is already set. `.valueChanged` fires too.
    var onSelect: (@MainActor (Int) -> Void)?

    private let label = UILabel()
    private let chevron = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        label.font = YKFont.body(16, .medium)
        label.textColor = YKTokens.textPrimary
        label.adjustsFontForContentSizeCategory = true
        label.lineBreakMode = .byTruncatingTail
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        chevron.image = UIImage(
            systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        chevron.tintColor = YKTokens.textSecondary
        chevron.contentMode = .center
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        chevron.isAccessibilityElement = false

        let content = UIStackView(arrangedSubviews: [label, chevron])
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = YKSpace.sm
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            chevron.widthAnchor.constraint(equalToConstant: Self.chevronSize),
            chevron.heightAnchor.constraint(equalToConstant: Self.chevronSize),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.sidePadding),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.sidePadding),
            content.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = YKText("Shows options")
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (button: YKDropdownButton, _) in
            button.layer.borderColor = YKTokens.separator.resolvedColor(with: button.traitCollection).cgColor
        }
        addAction(UIAction { [weak self] _ in MainActor.assumeIsolated { self?.openMenu() } }, for: .touchUpInside)
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? YKTokens.accentSoft : YKTokens.surface }
    }

    private func updateTitle() {
        let title = selectedIndex.flatMap { options.indices.contains($0) ? options[$0] : nil } ?? placeholder
        label.text = title
        accessibilityLabel = title
    }

    private func openMenu() {
        let items = options.enumerated().map { index, title in
            YKMenuItem(title, isChecked: index == selectedIndex) { [weak self] in
                guard let self else { return }
                self.selectedIndex = index
                self.onSelect?(index)
                self.sendActions(for: .valueChanged)
            }
        }
        let opened = YKMenu.present(items, from: self, minimumWidth: bounds.width) { [weak self] in
            self?.setChevron(open: false)
        }
        if opened != nil { setChevron(open: true) }
    }

    private func setChevron(open: Bool) {
        let transform = open ? CGAffineTransform(rotationAngle: .pi) : .identity
        guard !YKMotion.reduceMotion else {
            chevron.transform = transform
            return
        }
        UIView.animate(withDuration: YKMotion.quick) { self.chevron.transform = transform }
    }
}
