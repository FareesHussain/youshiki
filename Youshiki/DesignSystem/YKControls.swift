import UIKit

// MARK: - YKToggle

/// The house switch. It replaces `UISwitch` and SwiftUI `Toggle`.
///
/// Numbers: 51 × 31 pt track, 27 pt white thumb, 2 pt inset. Off: `YKTokens.grabber` track. On: `YKTokens.accent`.
/// The hit area is at least 44 × 44 pt around the track.
/// A tap toggles. A drag moves the thumb, and on release the thumb goes to the nearer side.
/// Both send `.valueChanged` and one selection haptic. `isOn` and `setOn(_:animated:)` send no event and no haptic.
/// RTL mirrors the thumb. Reduce Motion: the thumb jumps and only the color cross-fades.
/// VoiceOver: a toggle button. The value is "1" (on) or "0" (off), as for `UISwitch`.
/// Set `accessibilityLabel` to the title of the row that holds the toggle.
@MainActor
final class YKToggle: UIControl {
    static let trackSize = CGSize(width: 51, height: 31)
    static let thumbDiameter: CGFloat = 27
    static let thumbInset: CGFloat = 2
    private static let dragSlop: CGFloat = 4

    private let offTrack = UIView()
    private let onTrack = UIView()
    private let thumb = UIView()
    private var value = false
    private var dragStartX: CGFloat = 0
    private var dragProgress: CGFloat?

    /// The state. Setting it does not animate and sends no event.
    var isOn: Bool {
        get { value }
        set { setOn(newValue, animated: false) }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4 }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        for track in [offTrack, onTrack] {
            track.isUserInteractionEnabled = false
            track.layer.cornerRadius = Self.trackSize.height / 2
            addSubview(track)
        }
        offTrack.backgroundColor = YKTokens.raised
        onTrack.backgroundColor = YKTokens.accent
        thumb.isUserInteractionEnabled = false
        thumb.backgroundColor = YKTokens.muted
        thumb.layer.cornerRadius = Self.thumbDiameter / 2
        thumb.layer.shadowColor = UIColor.black.cgColor
        thumb.layer.shadowOpacity = 0.2
        thumb.layer.shadowRadius = 2
        thumb.layer.shadowOffset = CGSize(width: 0, height: 1)
        addSubview(thumb)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        isAccessibilityElement = true
        accessibilityTraits = [.button, .toggleButton]
        updateAccessibility()
    }

    convenience init() { self.init(frame: CGRect(origin: .zero, size: Self.trackSize)) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: CGSize { Self.trackSize }

    override func sizeThatFits(_ size: CGSize) -> CGSize { Self.trackSize }

    /// A hit area of at least 44 × 44 pt around the track.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let dx = min(0, bounds.width - YKSpace.hitTarget) / 2
        let dy = min(0, bounds.height - YKSpace.hitTarget) / 2
        return bounds.insetBy(dx: dx, dy: dy).contains(point)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        render(progress: dragProgress ?? (value ? 1 : 0), animated: false)
    }

    func setOn(_ on: Bool, animated: Bool) {
        value = on
        dragProgress = nil
        updateAccessibility()
        render(progress: on ? 1 : 0, animated: animated)
    }

    // MARK: Touch

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        dragStartX = touch.location(in: self).x
        dragProgress = nil
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let dx = touch.location(in: self).x - dragStartX
        guard dragProgress != nil || abs(dx) > Self.dragSlop else { return true }
        let sign: CGFloat = effectiveUserInterfaceLayoutDirection == .rightToLeft ? -1 : 1
        let start: CGFloat = value ? 1 : 0
        let progress = min(1, max(0, start + sign * dx / travel))
        dragProgress = progress
        render(progress: progress, animated: false)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        let target = dragProgress.map { $0 >= 0.5 } ?? !value
        commit(target)
    }

    override func cancelTracking(with event: UIEvent?) {
        setOn(value, animated: true)
    }

    private func commit(_ on: Bool) {
        let changed = on != value
        setOn(on, animated: true)
        guard changed else { return }
        YKHaptics.selection()
        sendActions(for: .valueChanged)
    }

    // MARK: Accessibility

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        commit(!value)
        return true
    }

    private func updateAccessibility() {
        accessibilityValue = value ? "1" : "0"
    }

    // MARK: Drawing

    private var trackFrame: CGRect {
        CGRect(
            x: (bounds.width - Self.trackSize.width) / 2, y: (bounds.height - Self.trackSize.height) / 2,
            width: Self.trackSize.width, height: Self.trackSize.height)
    }

    /// The thumb travel in points, from the off position to the on position.
    private var travel: CGFloat { Self.trackSize.width - 2 * Self.thumbInset - Self.thumbDiameter }

    /// Places the thumb and mixes the tracks. `progress` 0 is off, 1 is on.
    private func render(progress: CGFloat, animated: Bool) {
        let track = trackFrame
        offTrack.frame = track
        onTrack.frame = track
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let x = track.minX + Self.thumbInset + travel * (rtl ? 1 - progress : progress)
        let thumbFrame = CGRect(
            x: x, y: track.midY - Self.thumbDiameter / 2, width: Self.thumbDiameter, height: Self.thumbDiameter)
        let colors = {
            self.onTrack.alpha = progress
            self.thumb.backgroundColor = progress >= 0.5 ? YKTokens.textPrimary : YKTokens.muted
        }
        guard animated, window != nil else {
            thumb.frame = thumbFrame
            colors()
            return
        }
        if YKMotion.reduceMotion {
            thumb.frame = thumbFrame
            UIView.animate(withDuration: YKMotion.quick, animations: colors)
        } else {
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                self.thumb.frame = thumbFrame
                colors()
            }
        }
    }
}

// MARK: - YKPills

/// A row of single-select filter pills. It replaces `UISegmentedControl` and the system filter menus.
///
/// Numbers: a pill is 34 pt tall (it grows with Dynamic Type) inside a 44 pt minimum hit row, 8 pt apart, with 14 pt of
/// text padding on each side. The row scrolls sideways when it overflows. It has no scroll indicator and no overscroll.
/// Selected: `accentSoft` fill, a 1 pt `accent` ring at 50% and `accent` text. Not selected: `surface` fill,
/// a 1 pt `separator` ring and `textSecondary` text. One pill is always selected.
/// A tap selects the pill, plays the selection haptic and calls `onSelect`. Setting `selectedIndex` in code does neither.
/// Each pill has `accessibilityIdentifier` `pill.<index>` and the `selected` trait when selected.
@MainActor
final class YKPills: UIView {
    /// Mihon draws two kinds of row: `TabRow` text tabs with an underline, and filter pills.
    enum Style {
        case pill
        case tab
    }

    /// Runs when the user taps a pill that is not selected.
    var onSelect: ((Int) -> Void)?

    /// Runs when the user presses and holds a pill. A search screen opens its row menu from here;
    /// the library tab row has no long-press action, as Mihon `LibraryTabs` has none.
    var onLongPress: ((Int) -> Void)?

    /// The pill view at an index. A menu anchors to it.
    func pillView(at index: Int) -> UIView? {
        pills.indices.contains(index) ? pills[index] : nil
    }

    /// True when the row is wider than the screen, so a horizontal drag must scroll it instead of
    /// changing the selection.
    var canScrollHorizontally: Bool {
        scrollView.contentSize.width > scrollView.bounds.width + 1
    }

    /// The selected pill. Setting it restyles the pills and scrolls the pill into view. It sends no event.
    var selectedIndex: Int {
        didSet {
            guard selectedIndex != oldValue else { return }
            restyle()
            revealSelected(animated: window != nil)
        }
    }

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var pills: [YKPillView] = []
    private let style: Style
    private let inset: CGFloat

    init(titles: [String], selectedIndex: Int = 0, inset: CGFloat = YKSpace.screen,
         style: Style = .pill) {
        self.selectedIndex = selectedIndex
        self.style = style
        self.inset = inset
        super.init(frame: .zero)
        scrollView.disableOverscroll()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.scrollsToTop = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)
        stack.axis = .horizontal
        stack.spacing = style == .tab ? YKSpace.lg : YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -inset),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            heightAnchor.constraint(equalTo: stack.heightAnchor),
        ])
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pillLongPressed(_:)))
        press.minimumPressDuration = 0.45
        press.allowableMovement = 12
        press.delegate = self
        addGestureRecognizer(press)
        setTitles(titles)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Replaces the pills. An out-of-range `selectedIndex` becomes the last pill.
    /// `badges` adds a count bubble to a pill, as Mihon's category tabs do.
    func setTitles(_ titles: [String], badges: [String?] = []) {
        for pill in pills { pill.removeFromSuperview() }
        pills = titles.enumerated().map { index, title in
            let pill = YKPillView(title: title, style: style)
            pill.setBadge(badges.indices.contains(index) ? badges[index] : nil)
            pill.accessibilityIdentifier = "pill.\(index)"
            pill.addAction(UIAction { [weak self] _ in self?.tapped(index) }, for: .touchUpInside)
            stack.addArrangedSubview(pill)
            return pill
        }
        selectedIndex = min(selectedIndex, max(0, titles.count - 1))
        restyle()
    }

    private func tapped(_ index: Int) {
        guard index != selectedIndex else { return }
        selectedIndex = index
        YKHaptics.selection()
        onSelect?(index)
    }

    /// The pill view for a menu anchor.
    func view(at index: Int) -> UIView? {
        pills.indices.contains(index) ? pills[index] : nil
    }

    @objc private func pillLongPressed(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began else { return }
        let point = stack.convert(press.location(in: self), from: self)
        guard let index = pills.firstIndex(where: { $0.frame.contains(point) }) else { return }
        YKHaptics.selection()
        onLongPress?(index)
    }

    private func restyle() {
        for (index, pill) in pills.enumerated() { pill.setSelected(index == selectedIndex) }
    }

    private func revealSelected(animated: Bool) {
        guard pills.indices.contains(selectedIndex) else { return }
        layoutIfNeeded()
        let frame = pills[selectedIndex].convert(pills[selectedIndex].bounds, to: scrollView)
        scrollView.scrollRectToVisible(frame.insetBy(dx: -YKSpace.screen, dy: 0), animated: animated)
    }
}

/// A pan that begins only on a horizontal drag. A vertical drag fails this recognizer, so the
/// scroll view under it keeps its own pan and still scrolls.
@MainActor
final class YKHorizontalPanGestureRecognizer: UIPanGestureRecognizer {
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard state == .began else { return }
        let velocity = velocity(in: view)
        if abs(velocity.y) > abs(velocity.x) { state = .failed }
    }
}

/// Mihon wraps a short chip group onto a second line when the chips do not fit, with no scrolling.
/// It lays out whole lines of equal height, so every chip keeps its text width.
@MainActor
final class YKWrapStack: UIView {
    private let views: [UIView]
    private var lastHeight: CGFloat = 0
    var spacing: CGFloat = YKSpace.sm { didSet { invalidateIntrinsicContentSize() } }
    var lineSpacing: CGFloat = YKSpace.sm { didSet { invalidateIntrinsicContentSize() } }

    init(views: [UIView]) {
        self.views = views
        super.init(frame: .zero)
        for view in views { addSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// One pass: a frame per chip in the order the chips were given, plus the total height.
    private func plan(for available: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        for view in views {
            let size = view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            let width = min(size.width, available)
            if x > 0, x + width > available {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: width, height: size.height))
            x += width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return (frames, y + lineHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let result = plan(for: bounds.width)
        for (index, view) in views.enumerated() where index < result.frames.count {
            view.frame = result.frames[index]
        }
        if abs(result.height - lastHeight) > 0.5 {
            lastHeight = result.height
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: CGSize {
        let oneLine = views.map { $0.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height }.max() ?? 0
        return CGSize(width: UIView.noIntrinsicMetric, height: max(lastHeight, oneLine))
    }
}

/// One pill: a capsule (34 pt or taller) in a 44 pt minimum hit row.
@MainActor
extension YKPills: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

final class YKPillView: UIControl {
    private static let capsuleHeight: CGFloat = 34
    private let capsule = UIView()
    private let label = UILabel()
    private let badge = UILabel()
    private var labelTrailing: NSLayoutConstraint?
    private var badgeTrailing: NSLayoutConstraint?
    private var badgeLeading: NSLayoutConstraint?
    private var isChosen = false

    override var isHighlighted: Bool {
        didSet { YKMotion.press(capsule, pressed: isHighlighted, scale: 0.96) }
    }

    private let style: YKPills.Style
    private let underline = UIView()

    init(title: String, style: YKPills.Style) {
        self.style = style
        super.init(frame: .zero)
        capsule.layer.borderWidth = style == .tab ? 0 : 1
        capsule.isUserInteractionEnabled = false
        capsule.translatesAutoresizingMaskIntoConstraints = false
        addSubview(capsule)
        label.text = title
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(label)
        badge.font = YKFont.caption(12, .semibold)
        badge.adjustsFontForContentSizeCategory = true
        badge.textAlignment = .center
        badge.layer.cornerRadius = 8
        badge.clipsToBounds = true
        badge.isHidden = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(badge)
        let inset = (YKSpace.hitTarget - Self.capsuleHeight) / 2
        let sideInset: CGFloat = style == .tab ? 0 : 14
        // Mihon's TabRow: 48 dp tall, the text, and a 3 dp underline under the chosen tab.
        NSLayoutConstraint.activate([
            capsule.topAnchor.constraint(equalTo: topAnchor,
                                        constant: style == .tab ? YKSpace.md : inset),
            capsule.bottomAnchor.constraint(equalTo: bottomAnchor,
                                            constant: style == .tab ? -YKSpace.md : -inset),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.capsuleHeight),
            label.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: sideInset),
            label.topAnchor.constraint(equalTo: capsule.topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: capsule.bottomAnchor, constant: -YKSpace.sm),
            badge.centerYAnchor.constraint(equalTo: label.centerYAnchor),
            badge.heightAnchor.constraint(equalToConstant: 16),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
        ])
        labelTrailing = label.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -sideInset)
        badgeTrailing = badge.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -sideInset)
        if style == .tab {
            label.textAlignment = .center
            underline.isUserInteractionEnabled = false
            underline.alpha = 0
            underline.layer.cornerRadius = 1.5
            underline.translatesAutoresizingMaskIntoConstraints = false
            addSubview(underline)
            NSLayoutConstraint.activate([
                underline.leadingAnchor.constraint(equalTo: capsule.leadingAnchor),
                underline.trailingAnchor.constraint(equalTo: capsule.trailingAnchor),
                underline.heightAnchor.constraint(equalToConstant: 3),
                underline.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
        badgeLeading = badge.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 6)
        labelTrailing?.isActive = true
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        isAccessibilityElement = true
        accessibilityLabel = title
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (pill: YKPillView, _) in pill.applyColors() }
        setSelected(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = style == .tab ? 0 : capsule.bounds.height / 2
    }

    /// The count bubble. nil or an empty string hides it, and the title takes the trailing edge.
    func setBadge(_ text: String?) {
        let shows = !(text ?? "").isEmpty
        badge.text = text
        badge.isHidden = !shows
        labelTrailing?.isActive = !shows
        badgeLeading?.isActive = shows
        badgeTrailing?.isActive = shows
        setNeedsLayout()
        if shows {
            accessibilityValue = text
        } else {
            accessibilityValue = nil
        }
    }

    func setSelected(_ selected: Bool) {
        let changed = isChosen != selected
        isChosen = selected
        accessibilityTraits = selected ? [.button, .selected] : .button
        // Audit #2/#3 (Browse): cross-fade colours in 0.2 s; the tab underline grows about its
        // centre. Tab labels stay semibold in both states so a selection never jumps width.
        // Reduce Motion: cross-fade only, no scale.
        let apply = {
            if self.style == .tab {
                self.label.font = YKFont.body(15, .semibold)
                self.label.textColor = YKTokens.textPrimary
                self.underline.backgroundColor = YKTokens.textPrimary
                self.underline.alpha = selected ? 1 : 0
                self.underline.transform = selected || YKMotion.reduceMotion
                    ? .identity
                    : CGAffineTransform(scaleX: 0.01, y: 1)
            } else {
                self.label.font = YKFont.caption(13, .medium)
                self.label.textColor = selected ? YKTokens.accent : YKTokens.textSecondary
            }
            self.applyColors()
        }
        if changed, window != nil {
            if YKMotion.reduceMotion {
                YKMotion.crossfade(duration: YKMotion.quick, apply)
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: apply)
            }
        } else {
            apply()
        }
    }

    private func applyColors() {
        if style == .tab {
            capsule.backgroundColor = .clear
            capsule.layer.borderColor = UIColor.clear.cgColor
            badge.backgroundColor = YKTokens.surface
            badge.textColor = isChosen ? YKTokens.textPrimary : YKTokens.textSecondary
            underline.backgroundColor = YKTokens.textPrimary
            return
        }
        capsule.backgroundColor = isChosen ? YKTokens.accentSoft : YKTokens.surface
        let ring = isChosen ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
        capsule.layer.borderColor = ring.resolvedColor(with: traitCollection).cgColor
        badge.backgroundColor = YKTokens.accent.withAlphaComponent(0.18)
        badge.textColor = isChosen ? YKTokens.accent : YKTokens.textSecondary
    }
}

// MARK: - YKChoiceRow

/// A radio row or a check row. It replaces `UITableViewCell` accessories, `Toggle` lists and menu pickers.
///
/// Numbers: at least 44 pt tall, 16 pt side padding, 12 pt top and bottom padding. The control sits in its own
/// 24 pt column (a 22 pt mark), 12 pt left of the text column, so the text never overlaps the control.
/// The mark centers on the first line of the title. The title is 16 pt semibold. The description is 13 pt
/// `textSecondary` and wraps without a line limit. Both follow Dynamic Type.
/// Selected: `accentSoft` fill and a 1 pt `accent` ring at 50%. Not selected: `surface` fill and a 1 pt `separator` ring.
/// Radio mark: a ring, with a 10 pt `accent` dot when selected. Check mark: a 6 pt rounded square, `accent` with a tick when selected.
/// A tap on a `.check` row toggles `isSelected`. A tap on a `.radio` row selects it and never deselects it.
/// The row sends `.valueChanged` and one selection haptic. The owner deselects the other rows of a radio group.
/// Setting `isSelected` in code sends no event. VoiceOver: one button, "title, description", `selected` trait.
@MainActor
final class YKChoiceRow: UIControl {
    enum Kind: Sendable { case radio, check }

    let kind: Kind
    private static let column: CGFloat = 24
    private static let mark: CGFloat = 22

    /// A row may show a fresh detail, for example the mode a target now stores.
    func setDescription(_ text: String?) {
        descriptionLabel.text = text
        descriptionLabel.isHidden = (text ?? "").isEmpty
    }

    override var isSelected: Bool {
        didSet { refresh(animated: window != nil) }
    }

    override var isHighlighted: Bool {
        didSet {
            // Press feedback is a fill fade, not a whole-row alpha wash (audit #4).
            let color: UIColor = isHighlighted
                ? (isSelected ? YKTokens.separator : YKTokens.accentSoft)
                : (isSelected ? YKTokens.accentSoft : YKTokens.surface)
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.backgroundColor = color
            }
        }
    }

    private let titleLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let markView = UIView()
    private let dot = UIView()
    private let tick = UIImageView()
    private var markCenter = NSLayoutConstraint()

    init(kind: Kind, title: String, description: String? = nil) {
        self.kind = kind
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1

        titleLabel.text = title
        titleLabel.numberOfLines = 0
        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        descriptionLabel.text = description
        descriptionLabel.numberOfLines = 0
        descriptionLabel.font = YKFont.caption(13)
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = YKTokens.textSecondary
        descriptionLabel.isHidden = (description ?? "").isEmpty

        let texts = UIStackView(arrangedSubviews: [titleLabel, descriptionLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        addSubview(texts)

        let column = UIView()
        column.isUserInteractionEnabled = false
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        markView.layer.borderWidth = 1.5
        markView.layer.cornerRadius = kind == .radio ? Self.mark / 2 : 6
        markView.translatesAutoresizingMaskIntoConstraints = false
        column.addSubview(markView)
        switch kind {
        case .radio:
            dot.layer.cornerRadius = 5
            dot.translatesAutoresizingMaskIntoConstraints = false
            markView.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 10),
                dot.heightAnchor.constraint(equalToConstant: 10),
                dot.centerXAnchor.constraint(equalTo: markView.centerXAnchor),
                dot.centerYAnchor.constraint(equalTo: markView.centerYAnchor),
            ])
        case .check:
            tick.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
            tick.contentMode = .center
            tick.translatesAutoresizingMaskIntoConstraints = false
            markView.addSubview(tick)
            NSLayoutConstraint.activate([
                tick.centerXAnchor.constraint(equalTo: markView.centerXAnchor),
                tick.centerYAnchor.constraint(equalTo: markView.centerYAnchor),
            ])
        }

        markCenter = column.centerYAnchor.constraint(equalTo: titleLabel.topAnchor)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.base),
            column.widthAnchor.constraint(equalToConstant: Self.column),
            column.heightAnchor.constraint(equalToConstant: Self.column),
            markCenter,
            markView.centerXAnchor.constraint(equalTo: column.centerXAnchor),
            markView.centerYAnchor.constraint(equalTo: column.centerYAnchor),
            markView.widthAnchor.constraint(equalToConstant: Self.mark),
            markView.heightAnchor.constraint(equalToConstant: Self.mark),
            texts.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
            texts.leadingAnchor.constraint(equalTo: column.trailingAnchor, constant: YKSpace.md),
            texts.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.base),
        ])

        isAccessibilityElement = true
        accessibilityLabel = [title, description].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (row: YKChoiceRow, _) in row.refresh() }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKChoiceRow, _) in row.centerMark() }
        centerMark()
        refresh()
        addAction(UIAction { [weak self] _ in self?.tapped() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func tapped() {
        let next = kind == .check ? !isSelected : true
        guard next != isSelected else { return }
        isSelected = next
        YKHaptics.selection()
        sendActions(for: .valueChanged)
    }

    /// The mark column centers on the middle of the first title line.
    private func centerMark() {
        markCenter.constant = titleLabel.font.lineHeight / 2
    }

    private func refresh(animated: Bool = false) {
        // Audit #2: the dot/tick grows in (scale 0.6 -> 1, spring damping 0.85); Reduce Motion cross-fades.
        let apply = {
            self.backgroundColor = self.isHighlighted
                ? (self.isSelected ? YKTokens.separator : YKTokens.accentSoft)
                : (self.isSelected ? YKTokens.accentSoft : YKTokens.surface)
            let ring = self.isSelected ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
            self.layer.borderColor = ring.resolvedColor(with: self.traitCollection).cgColor
            let markRing = self.isSelected ? YKTokens.accent : YKTokens.textTertiary
            self.markView.layer.borderColor = markRing.resolvedColor(with: self.traitCollection).cgColor
            switch self.kind {
            case .radio:
                self.dot.backgroundColor = YKTokens.accent
                self.markView.backgroundColor = .clear
                self.dot.isHidden = false
                self.dot.alpha = self.isSelected ? 1 : 0
                self.dot.transform = self.isSelected && animated && !YKMotion.reduceMotion
                    ? CGAffineTransform(scaleX: 0.6, y: 0.6)
                    : (self.isSelected || YKMotion.reduceMotion || !animated
                        ? .identity
                        : CGAffineTransform(scaleX: 0.6, y: 0.6))
            case .check:
                self.markView.backgroundColor = self.isSelected ? YKTokens.accent : .clear
                self.tick.tintColor = YKTokens.onAccent
                self.tick.isHidden = false
                self.tick.alpha = self.isSelected ? 1 : 0
                self.tick.transform = self.isSelected && animated && !YKMotion.reduceMotion
                    ? CGAffineTransform(scaleX: 0.6, y: 0.6)
                    : (self.isSelected || YKMotion.reduceMotion || !animated
                        ? .identity
                        : CGAffineTransform(scaleX: 0.6, y: 0.6))
            }
            self.accessibilityTraits = self.isSelected ? [.button, .selected] : .button
        }
        if animated, window != nil {
            if YKMotion.reduceMotion {
                YKMotion.crossfade(duration: YKMotion.quick, apply)
            } else {
                apply()
                let grow: UIView = kind == .radio ? dot : tick
                UIView.animate(
                    withDuration: YKMotion.quick, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    grow.transform = .identity
                }
            }
        } else {
            apply()
        }
    }
}

extension UITextField {
    /// UITextField fits a direct button to its glyph. A container keeps the full hit area.
    func installTrailingControl(_ control: UIControl) {
        let container = UIView(frame: CGRect(
            x: 0, y: 0, width: YKSpace.hitTarget, height: YKSpace.hitTarget))
        control.frame = container.bounds
        container.addSubview(control)
        rightView = container
        rightViewMode = .always
    }
}
