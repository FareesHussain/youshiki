import UIKit

/// `YKText` for an optional label. Keeps the localization call on the main actor.
@MainActor
func YKOptionalText(_ value: String?) -> String? {
    guard let value else { return nil }
    return YKText(value)
}

// MARK: - Row

/// One settings row, the same shape on every screen: a 28 pt icon, a 17 pt title,
/// one 15 pt secondary sub-label, one trailing accessory, a 64 pt row and a hairline below.
/// A value row shows its value as the sub-label. A row with no value shows no sub-label.
/// The whole row reacts to a tap. A toggle row keeps the 51 × 31 pt toggle.
@MainActor
final class YKSettingRow: UIControl, YKSeparatorRow {
    enum Accessory {
        case none
        case chevron
        case value
        case toggle
    }

    /// Search metadata. The catalog fills it from the same item that made the row.
    let searchTitle: String
    let searchSubtitle: String?

    private let iconView = UIImageView()
    private let iconBox = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let valueLabel = UILabel()
    private let texts = UIStackView()
    private let separator = UIView()
    private let trailing = UIStackView()
    private let accessory: Accessory
    private(set) var toggle: YKToggle?
    private var descriptionText: String?
    private var detailText: String?

    /// Runs on a tap of the row or the toggle. The owner writes the preference.
    var onActivate: (() -> Void)?

    var isOn: Bool { toggle?.isOn ?? false }

    /// The hairline below this row. A section hides it on its last visible row.
    var showsSeparator: Bool {
        get { !separator.isHidden }
        set { separator.isHidden = !newValue }
    }

    override var isHighlighted: Bool {
        didSet {
            // Press feedback is an accentSoft fill fade, not a whole-row alpha wash (audit #4).
            let color: UIColor = isHighlighted && isEnabled ? YKTokens.accentSoft : .clear
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.backgroundColor = color
            }
        }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.45; toggle?.isEnabled = isEnabled }
    }

    init(symbol: String, title: String, subtitle: String?, accessory: Accessory, identifier: String) {
        self.searchTitle = title
        self.searchSubtitle = subtitle
        self.accessory = accessory
        self.descriptionText = subtitle
        super.init(frame: .zero)

        backgroundColor = .clear
        accessibilityIdentifier = identifier

        iconView.image = YKImage.named(
            symbol, configuration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))
        // INDEX K2krSC: a 36 pt icon box (radius 10, surface fill) with a mauve/accent glyph.
        iconView.tintColor = YKTokens.accent
        iconView.contentMode = .scaleAspectFit
        iconView.isAccessibilityElement = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.backgroundColor = YKTokens.surface
        iconBox.layer.cornerRadius = 10
        iconBox.layer.cornerCurve = .continuous
        iconBox.isAccessibilityElement = false
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconBox)
        iconBox.addSubview(iconView)

        titleLabel.text = title
        titleLabel.font = YKFont.body(16, .medium, maximumPointSize: 22)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        subtitleLabel.font = YKFont.caption(12, maximumPointSize: 17)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.muted
        subtitleLabel.numberOfLines = 0

        valueLabel.font = YKFont.body(15, maximumPointSize: 20)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.numberOfLines = 0
        valueLabel.isHidden = true

        texts.addArrangedSubview(titleLabel)
        texts.addArrangedSubview(subtitleLabel)
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        addSubview(texts)

        trailing.axis = .horizontal
        trailing.alignment = .center
        trailing.spacing = YKSpace.sm
        trailing.isUserInteractionEnabled = false
        trailing.translatesAutoresizingMaskIntoConstraints = false
        addSubview(trailing)

        switch accessory {
        case .none:
            break
        case .chevron, .value:
            if accessory == .value {
                trailing.addArrangedSubview(valueLabel)
            }
            let chevron = UIImageView(image: YKImage.named(
                "chevron.right", configuration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)))
            chevron.tintColor = YKTokens.faint
            chevron.contentMode = .scaleAspectFit
            chevron.isAccessibilityElement = false
            chevron.translatesAutoresizingMaskIntoConstraints = false
            chevron.widthAnchor.constraint(equalToConstant: 18).isActive = true
            trailing.addArrangedSubview(chevron)
        case .toggle:
            trailing.isUserInteractionEnabled = true
            let toggle = YKToggle()
            toggle.isAccessibilityElement = false
            toggle.addAction(UIAction { [weak self] _ in self?.onActivate?() }, for: .valueChanged)
            trailing.addArrangedSubview(toggle)
            self.toggle = toggle
        }

        separator.backgroundColor = YKTokens.separator
        separator.isUserInteractionEnabled = false
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconBox.widthAnchor.constraint(equalToConstant: 36),
            iconBox.heightAnchor.constraint(equalToConstant: 36),
            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),

            texts.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: YKSpace.md),
            texts.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -YKSpace.md),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -YKSpace.sm),

            trailing.trailingAnchor.constraint(equalTo: trailingAnchor),
            trailing.centerYAnchor.constraint(equalTo: centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.hairlineHeight(),

            heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])
        applySubtitle()

        isAccessibilityElement = true
        accessibilityTraits = .button
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (row: YKSettingRow, _) in
            row.separator.backgroundColor = YKTokens.separator
        }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKSettingRow, _) in
            row.relocateValue()
        }
        relocateValue()
        addAction(UIAction { [weak self] _ in self?.activate() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setOn(_ on: Bool) {
        toggle?.setOn(on, animated: false)
        applySubtitle()
    }

    /// The value of a value row. It fills the sub-label slot. Nil hides the sub-label.
    func setDetail(_ text: String?) {
        detailText = text
        applySubtitle()
    }

    /// Shows an honest iOS-limit row: readable, not tappable, no fake action.
    func setUnavailable(_ unavailable: Bool) {
        isEnabled = !unavailable
        isUserInteractionEnabled = !unavailable
        accessibilityTraits = unavailable ? [.staticText] : .button
    }

    /// At accessibility sizes the value drops below title/subtitle (INDEX f5RvXP); normally it trails.
    private func relocateValue() {
        guard accessory == .value else { return }
        if traitCollection.preferredContentSizeCategory.isAccessibilityCategory {
            if valueLabel.superview !== texts {
                trailing.removeArrangedSubview(valueLabel)
                valueLabel.removeFromSuperview()
                texts.addArrangedSubview(valueLabel)
            }
        } else if valueLabel.superview !== trailing {
            texts.removeArrangedSubview(valueLabel)
            valueLabel.removeFromSuperview()
            trailing.insertArrangedSubview(valueLabel, at: 0)
        }
    }

    private func applySubtitle() {
        subtitleLabel.text = descriptionText
        subtitleLabel.isHidden = (descriptionText ?? "").isEmpty
        if accessory == .value {
            valueLabel.text = detailText
            valueLabel.isHidden = (detailText ?? "").isEmpty
            accessibilityLabel = searchTitle
            accessibilityValue = detailText
            accessibilityHint = detailText.map { _ in YKText("Shows options") }
        } else {
            accessibilityHint = nil
            let text = descriptionText
            accessibilityLabel = text.map { "\(searchTitle), \($0)" } ?? searchTitle
            // The .toggleButton trait already conveys On/Off; an explicit value speaks it twice.
            accessibilityValue = nil
        }
        if let toggle {
            accessibilityTraits = toggle.isEnabled ? [.toggleButton] : [.toggleButton, .notEnabled]
        }
    }

    private func activate() {
        guard isEnabled else { return }
        if let toggle {
            toggle.setOn(!toggle.isOn, animated: true)
            UIAccessibility.post(
                notification: .announcement,
                argument: "\(searchTitle) \(YKText(toggle.isOn ? "On" : "Off"))")
            applySubtitle()
        }
        onActivate?()
    }

    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }
}

// MARK: - Stepper

/// A settings row that holds one or two integer values. It shows `−`, the value and `+` for
/// each axis, and it is one adjustable accessibility element with its own name and values.
@MainActor
final class YKStepperRow: UIControl, YKSeparatorRow {
    struct Axis {
        /// "Portrait" or nil for a single value.
        let name: String?
        let range: ClosedRange<Int>
        /// The title shown instead of a value below the range. Nil forbids such a value.
        let zeroTitle: String?
    }

    @MainActor
    private final class Line {
        let valueLabel = UILabel()
        var minus: YKStepButton!
        var plus: YKStepButton!
    }

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let separator = UIView()
    private let axes: [Axis]
    private var lines: [Line] = []
    private var values: [Int] = []

    /// Reports the axis index and the new value. The owner writes the preference.
    var onChange: ((Int, Int) -> Void)?

    var showsSeparator: Bool {
        get { !separator.isHidden }
        set { separator.isHidden = !newValue }
    }

    override var isHighlighted: Bool {
        didSet {
            let color: UIColor = isHighlighted ? YKTokens.accentSoft : .clear
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.backgroundColor = color
            }
        }
    }

    init(symbol: String, title: String, axes: [Axis], values: [Int], identifier: String) {
        self.axes = axes
        self.values = axes.indices.map { index in
            let value = values.indices.contains(index) ? values[index] : axes[index].range.lowerBound
            return min(axes[index].range.upperBound, max(0, value))
        }
        super.init(frame: .zero)
        backgroundColor = .clear
        accessibilityIdentifier = identifier

        iconView.image = YKImage.named(
            symbol, configuration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))
        iconView.tintColor = YKTokens.accent
        iconView.contentMode = .scaleAspectFit
        iconView.isAccessibilityElement = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        let iconBox = UIView()
        iconBox.backgroundColor = YKTokens.surface
        iconBox.layer.cornerRadius = 10
        iconBox.layer.cornerCurve = .continuous
        iconBox.isAccessibilityElement = false
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconBox)
        iconBox.addSubview(iconView)

        titleLabel.text = title
        titleLabel.font = YKFont.body(16, .medium, maximumPointSize: 22)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        for (index, axis) in axes.enumerated() {
            let line = Line()
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = YKSpace.sm

            if let name = axis.name {
                let nameLabel = UILabel()
                nameLabel.text = name
                nameLabel.font = YKFont.body(15)
                nameLabel.adjustsFontForContentSizeCategory = true
                nameLabel.textColor = YKTokens.textSecondary
                row.addArrangedSubview(nameLabel)
            }

            line.valueLabel.font = YKFont.body(17, .medium)
            line.valueLabel.adjustsFontForContentSizeCategory = true
            line.valueLabel.textColor = YKTokens.textPrimary
            line.valueLabel.textAlignment = .right
            line.valueLabel.setContentHuggingPriority(.required, for: .horizontal)
            line.valueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            row.addArrangedSubview(line.valueLabel)

            line.minus = YKStepButton(symbol: "minus") { [weak self] in self?.step(axis: index, by: -1) }
            line.plus = YKStepButton(symbol: "plus") { [weak self] in self?.step(axis: index, by: 1) }
            row.addArrangedSubview(line.minus)
            row.addArrangedSubview(line.plus)

            lines.append(line)
            stack.addArrangedSubview(row)
        }

        separator.backgroundColor = YKTokens.separator
        separator.isUserInteractionEnabled = false
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: leadingAnchor),
            iconBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconBox.widthAnchor.constraint(equalToConstant: 36),
            iconBox.heightAnchor.constraint(equalToConstant: 36),
            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),

            titleLabel.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: YKSpace.md),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: YKSpace.md),
            titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -YKSpace.md),

            stack.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: YKSpace.sm),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.hairlineHeight(),

            heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])

        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .adjustable
        updateLabels()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (row: YKStepperRow, _) in
            row.separator.backgroundColor = YKTokens.separator
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Sets the values from the preferences. Sends no change event.
    func setValues(_ newValues: [Int]) {
        for (index, value) in newValues.enumerated() where values.indices.contains(index) {
            values[index] = min(axes[index].range.upperBound, max(0, value))
        }
        updateLabels()
    }

    private func updateLabels() {
        for (index, line) in lines.enumerated() {
            line.valueLabel.text = display(index)
            let axis = axes[index]
            let value = values[index]
            line.minus.isEnabled = value > axis.range.lowerBound
            line.plus.isEnabled = value < axis.range.upperBound
        }
        accessibilityValue = lines.indices.map { index in
            guard let name = axes[index].name else { return display(index) }
            return "\(name) \(display(index))"
        }.joined(separator: ", ")
        accessibilityCustomActions = axes.indices.map { index in
            let prefix = axes[index].name.map { "\($0): " } ?? ""
            return UIAccessibilityCustomAction(
                name: "\(prefix)\(YKText("Increase"))", target: self, selector: #selector(increaseAction))
        } + axes.indices.map { index in
            let prefix = axes[index].name.map { "\($0): " } ?? ""
            return UIAccessibilityCustomAction(
                name: "\(prefix)\(YKText("Decrease"))", target: self, selector: #selector(decreaseAction))
        }
    }

    private func display(_ index: Int) -> String {
        let axis = axes[index]
        let value = values[index]
        guard value < axis.range.lowerBound else { return "\(value)" }
        return axis.zeroTitle ?? "\(axis.range.lowerBound)"
    }

    private func step(axis: Int, by delta: Int) {
        guard axes.indices.contains(axis) else { return }
        let range = axes[axis].range
        let next = min(range.upperBound, max(range.lowerBound, values[axis] + delta))
        guard next != values[axis] else { return }
        values[axis] = next
        updateLabels()
        onChange?(axis, next)
    }

    override func accessibilityIncrement() { step(axis: 0, by: 1) }
    override func accessibilityDecrement() { step(axis: 0, by: -1) }

    // A custom action receives the action alone, so the sender names the axis.
    @objc private func increaseAction(_ action: UIAccessibilityCustomAction) -> Bool {
        guard let axis = axisIndex(for: action.name) else { return false }
        step(axis: axis, by: 1)
        return true
    }

    @objc private func decreaseAction(_ action: UIAccessibilityCustomAction) -> Bool {
        guard let axis = axisIndex(for: action.name) else { return false }
        step(axis: axis, by: -1)
        return true
    }

    private func axisIndex(for name: String) -> Int? {
        if axes.count == 1 { return 0 }
        return axes.firstIndex { axis in
            guard let axisName = axis.name else { return false }
            return name.hasPrefix(axisName)
        }
    }
}

// MARK: - Step button

/// One `−` or `+` with a 44 × 44 pt hit target. The row is the accessible element.
@MainActor
private final class YKStepButton: UIControl {
    override var isHighlighted: Bool {
        didSet { if isEnabled { YKMotion.press(self, pressed: isHighlighted, scale: 0.9) } }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.35 }
    }

    init(symbol: String, handler: @escaping @MainActor () -> Void) {
        super.init(frame: .zero)
        let icon = UIImageView(image: YKImage.named(
            symbol, configuration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)))
        icon.tintColor = YKTokens.textPrimary
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = false
        addAction(UIAction { _ in handler() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

// MARK: - Separator

/// A list row that draws its own hairline. A section hides the hairline on the last visible row.
@MainActor
protocol YKSeparatorRow: AnyObject {
    var showsSeparator: Bool { get set }
}

// MARK: - Info

@MainActor
final class YKSettingInfoView: UIView {
    private let label = UILabel()
    private let iconView = UIImageView()
    private let dismissButton = UIButton(type: .custom)

    /// Runs when the trailing dismiss button is tapped (banner use only).
    var onDismiss: (@MainActor () -> Void)?

    /// Banner language (audit #11): a leading status icon plus an optional dismiss
    /// button. Plain info cards keep the icon hidden, as before.
    func setBanner(isError: Bool, showsDismiss: Bool = true) {
        iconView.image = UIImage(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
        iconView.tintColor = isError ? YKTokens.destructive : YKTokens.accent
        iconView.isHidden = false
        dismissButton.isHidden = !showsDismiss
    }

    func hideBannerIcon() {
        iconView.isHidden = true
        dismissButton.isHidden = true
    }

    init(_ text: String) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        label.text = text
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false

        iconView.contentMode = .scaleAspectFit
        iconView.isHidden = true
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 20).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 20).isActive = true
        iconView.setContentHuggingPriority(.required, for: .horizontal)

        dismissButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)), for: .normal)
        dismissButton.tintColor = YKTokens.textSecondary
        dismissButton.accessibilityLabel = YKText("Dismiss")
        dismissButton.isHidden = true
        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        dismissButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        dismissButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        dismissButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [iconView, label, dismissButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.base),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.base),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
        ])
        isAccessibilityElement = true
        accessibilityLabel = text
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: YKSettingInfoView, _) in
            view.layer.borderColor = YKTokens.separator.resolvedColor(with: view.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setText(_ text: String) {
        label.text = text
        label.textColor = YKTokens.textSecondary
        accessibilityLabel = text
    }

    func setError(_ text: String) {
        label.text = text
        label.textColor = YKTokens.destructive
        accessibilityLabel = text
        accessibilityTraits = .staticText
    }
}

// MARK: - Section

@MainActor
final class YKSettingsSectionView: UIView {
    private let header = UILabel()
    private let rows = UIStackView()
    private var added: [UIView] = []

    init(title: String?) {
        super.init(frame: .zero)
        header.text = title?.uppercased()
        header.font = YKFont.caption(12, .semibold, maximumPointSize: 15)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textTertiary
        header.isHidden = (title ?? "").isEmpty
        header.accessibilityTraits = .header

        rows.axis = .vertical
        rows.spacing = YKSpace.sm
        rows.translatesAutoresizingMaskIntoConstraints = false
        header.translatesAutoresizingMaskIntoConstraints = false
        addSubview(header)
        addSubview(rows)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor),
            header.leadingAnchor.constraint(equalTo: leadingAnchor),
            header.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.topAnchor.constraint(equalTo: header.bottomAnchor, constant: header.isHidden ? 0 : YKSpace.sm),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func add(_ view: UIView) {
        // Two list rows touch, so the hairline is the only divider. Any other view keeps the gap.
        if let last = added.last, isRow(last), isRow(view) {
            rows.setCustomSpacing(0, after: last)
        }
        added.append(view)
        rows.addArrangedSubview(view)
    }

    /// Hides the header when every row is hidden. A section with no visible row disappears.
    /// The hairline shows only between two visible rows, never below the last one.
    func refreshVisibility() {
        let anyVisible = added.contains { !$0.isHidden }
        isHidden = !anyVisible
        header.isHidden = !anyVisible || (header.text ?? "").isEmpty
        let visible = added.filter { !$0.isHidden }
        for (index, view) in visible.enumerated() {
            let nextIsRow = index + 1 < visible.count && isRow(visible[index + 1])
            (view as? YKSeparatorRow)?.showsSeparator = nextIsRow
        }
    }

    private func isRow(_ view: UIView) -> Bool {
        view is YKSettingRow || view is YKStepperRow
    }
}

// MARK: - List

@MainActor
final class YKSettingsListView: UIView {
    /// The row measure on a wide window. The rows stay readable and do not stretch across the screen.
    static let maximumRowWidth: CGFloat = 640
    /// Below this window width the rows keep the whole safe area.
    private static let wideWindowWidth: CGFloat = 700

    let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let maximumWidth: CGFloat
    private lazy var maximumWidthConstraint =
        stack.widthAnchor.constraint(lessThanOrEqualToConstant: maximumWidth)

    init(maxContentWidth: CGFloat = YKSettingsListView.maximumRowWidth) {
        maximumWidth = maxContentWidth
        super.init(frame: .zero)
        scrollView.disableOverscroll()
        scrollView.contentInsetAdjustmentBehavior = .always
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = YKSpace.xl
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        let width = stack.widthAnchor.constraint(
            equalTo: scrollView.safeAreaLayoutGuide.widthAnchor, constant: -YKSpace.screen * 2)
        width.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: YKSpace.sm),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -YKSpace.xl),
            stack.centerXAnchor.constraint(equalTo: scrollView.safeAreaLayoutGuide.centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.safeAreaLayoutGuide.leadingAnchor,
                                           constant: YKSpace.screen),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.safeAreaLayoutGuide.trailingAnchor,
                                            constant: -YKSpace.screen),
            width,
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isWide = bounds.width >= Self.wideWindowWidth
        guard maximumWidthConstraint.isActive != isWide else { return }
        maximumWidthConstraint.isActive = isWide
    }

    func addSection(_ section: YKSettingsSectionView) {
        stack.addArrangedSubview(section)
        // The last visible row of a section has no hairline below it.
        section.refreshVisibility()
    }

    func refreshVisibility() {
        for case let section as YKSettingsSectionView in stack.arrangedSubviews {
            section.refreshVisibility()
        }
    }

    /// Removes every section. The search screen reuses the list for each query.
    func reset() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }
}

// MARK: - Search field

@MainActor
final class YKSearchFieldView: UIView, UITextFieldDelegate {
    let textField = UITextField()
    private let clearButton = UIButton(type: .custom)
    var onChange: ((String) -> Void)?
    var onSubmit: (() -> Void)?

    init(placeholder: String) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = YKTokens.textTertiary
        icon.contentMode = .center
        icon.isAccessibilityElement = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)

        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: YKTokens.textTertiary]
        )
        textField.font = YKFont.body(16)
        textField.adjustsFontForContentSizeCategory = true
        textField.textColor = YKTokens.textPrimary
        textField.tintColor = YKTokens.accent
        textField.clearButtonMode = .never
        textField.returnKeyType = .search
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.delegate = self
        textField.accessibilityLabel = placeholder
        textField.addTarget(self, action: #selector(edited), for: .editingChanged)
        textField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textField)

        clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        clearButton.tintColor = YKTokens.textTertiary
        clearButton.accessibilityLabel = "Clear search"
        clearButton.isHidden = true
        clearButton.addAction(UIAction { [weak self] _ in self?.clear() }, for: .touchUpInside)
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(clearButton)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            textField.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: YKSpace.sm),
            textField.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -YKSpace.xs),
            textField.topAnchor.constraint(equalTo: topAnchor),
            textField.bottomAnchor.constraint(equalTo: bottomAnchor),
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.xs),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            clearButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (field: YKSearchFieldView, _) in
            field.layer.borderColor = YKTokens.separator.resolvedColor(with: field.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func focus() { textField.becomeFirstResponder() }

    private func clear() {
        textField.text = ""
        edited()
        textField.becomeFirstResponder()
    }

    @objc private func edited() {
        let text = textField.text ?? ""
        clearButton.isHidden = text.isEmpty
        onChange?(text)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onSubmit?()
        return false
    }
}

// MARK: - Button

@MainActor
final class YKSettingsButton: UIButton {
    enum Emphasis { case filled, plain, destructive }

    private let emphasis: Emphasis

    init(title: String, emphasis: Emphasis = .filled) {
        self.emphasis = emphasis
        super.init(frame: .zero)
        setTitle(title, for: .normal)
        titleLabel?.font = YKFont.body(16, .semibold)
        titleLabel?.adjustsFontForContentSizeCategory = true
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        switch emphasis {
        case .filled:
            backgroundColor = YKTokens.accent
            setTitleColor(YKTokens.onAccent, for: .normal)
        case .plain:
            backgroundColor = YKTokens.surface
            setTitleColor(YKTokens.textPrimary, for: .normal)
            layer.borderWidth = 1
            layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        case .destructive:
            backgroundColor = YKTokens.surface
            setTitleColor(YKTokens.destructive, for: .normal)
            layer.borderWidth = 1
            layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (button: YKSettingsButton, _) in
            button.layer.borderColor = YKTokens.separator.resolvedColor(with: button.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet {
            // Filled buttons darken; outlined buttons fill accentSoft. No whole-button alpha (audit #4).
            let color: UIColor
            switch emphasis {
            case .filled:
                color = isHighlighted ? YKTokens.accent.withAlphaComponent(0.85) : YKTokens.accent
            case .plain, .destructive:
                color = isHighlighted ? YKTokens.accentSoft : YKTokens.surface
            }
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.backgroundColor = color
                self.alpha = self.isEnabled ? 1 : 0.45
            }
        }
    }
}
