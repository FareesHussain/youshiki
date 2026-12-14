import UIKit

@MainActor
private func makeMessageLabel(_ text: String?) -> UILabel? {
    guard let text, !text.isEmpty else { return nil }
    let label = UILabel()
    label.text = text
    label.font = YKFont.caption(13)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = YKTokens.textSecondary
    label.numberOfLines = 0
    return label
}

// MARK: - Single choice

@MainActor
final class YKChoiceSheet: YKSheetController {
    private let sheetTitle: String
    private let message: String?
    private let options: [YKSettingOption]
    private let selectedID: String
    private let onSelect: @MainActor (String) -> Void

    init(title: String, message: String? = nil, options: [YKSettingOption], selectedID: String,
         onSelect: @escaping @MainActor (String) -> Void) {
        sheetTitle = title
        self.message = message
        self.options = options
        self.selectedID = selectedID
        self.onSelect = onSelect
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: sheetTitle) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        if let message, let label = makeMessageLabel(message) {
            stack.addArrangedSubview(label)
        }
        var rows: [YKChoiceRow] = []
        for option in options {
            let detail = option.detail
            let row = YKChoiceRow(kind: .radio, title: option.title, description: detail)
            row.isSelected = option.id == selectedID
            row.addAction(UIAction { [weak self, weak row] _ in
                guard let self else { return }
                for other in rows where other !== row { other.isSelected = false }
                row?.isSelected = true
                self.onSelect(option.id)
                self.dismissSheet()
            }, for: .valueChanged)
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        // One commit model: the tap applies at once, so Cancel is the only other action.
        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([cancel])
        contentDidChange()
    }
}

// MARK: - Multi choice

@MainActor
final class YKMultiChoiceSheet: YKSheetController {
    private let sheetTitle: String
    private let message: String?
    private let options: [YKSettingOption]
    private let selected: Set<String>
    private let onApply: @MainActor (Set<String>) -> Void
    private var rows: [(option: YKSettingOption, row: YKChoiceRow)] = []

    init(title: String, message: String? = nil, options: [YKSettingOption], selected: Set<String>,
         onApply: @escaping @MainActor (Set<String>) -> Void) {
        sheetTitle = title
        self.message = message
        self.options = options
        self.selected = selected
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: sheetTitle) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        if let message, let label = makeMessageLabel(message) {
            stack.addArrangedSubview(label)
        }
        for option in options {
            let row = YKChoiceRow(kind: .check, title: option.title, description: option.detail)
            row.isSelected = selected.contains(option.id)
            rows.append((option, row))
            stack.addArrangedSubview(row)
        }
        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let apply = YKSettingsButton(title: YKText("Apply"))
        apply.addAction(UIAction { [weak self] _ in self?.apply() }, for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [cancel, apply])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        contentDidChange()
    }

    private func apply() {
        onApply(Set(rows.filter { $0.row.isSelected }.map { $0.option.id }))
        dismissSheet()
    }
}

// MARK: - Category include / exclude

@MainActor
final class YKCategorySelectionSheet: YKSheetController {
    private let sheetTitle: String
    private let message: String?
    private let categories: [YKCategory]
    private let included: Set<String>
    private let excluded: Set<String>
    private let onApply: @MainActor (Set<String>, Set<String>) -> Void
    private var includeRows: [String: YKChoiceRow] = [:]
    private var excludeRows: [String: YKChoiceRow] = [:]

    init(title: String, message: String?, categories: [YKCategory], included: Set<String>, excluded: Set<String>,
         onApply: @escaping @MainActor (Set<String>, Set<String>) -> Void) {
        sheetTitle = title
        self.message = message
        self.categories = categories.filter { $0.id != "-1" }
        self.included = included
        self.excluded = excluded
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: sheetTitle) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        if let message, let label = makeMessageLabel(message) {
            stack.addArrangedSubview(label)
        }
        guard !categories.isEmpty else {
            let empty = YKSettingInfoView(YKText("There are no user categories yet. Create one on the Library screen first."))
            stack.addArrangedSubview(empty)
            let close = YKSettingsButton(title: YKText("Close"), emphasis: .plain)
            close.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
            setFooter([close])
            contentDidChange()
            return
        }

        let includeHeader = makeSectionLabel(YKText("INCLUDE"))
        stack.addArrangedSubview(includeHeader)
        for category in categories {
            let row = YKChoiceRow(kind: .check, title: category.name)
            row.isSelected = included.contains(category.id)
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                if row.isSelected {
                    self.excludeRows[category.id]?.isSelected = false
                }
            }, for: .valueChanged)
            includeRows[category.id] = row
            stack.addArrangedSubview(row)
        }

        let excludeHeader = makeSectionLabel(YKText("EXCLUDE"))
        stack.addArrangedSubview(excludeHeader)
        for category in categories {
            let row = YKChoiceRow(kind: .check, title: category.name)
            row.isSelected = excluded.contains(category.id)
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                if row.isSelected {
                    self.includeRows[category.id]?.isSelected = false
                }
            }, for: .valueChanged)
            excludeRows[category.id] = row
            stack.addArrangedSubview(row)
        }

        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let apply = YKSettingsButton(title: YKText("Apply"))
        apply.addAction(UIAction { [weak self] _ in self?.apply() }, for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [cancel, apply])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        contentDidChange()
    }

    private func apply() {
        let include = Set(includeRows.filter { $0.value.isSelected }.keys)
        let exclude = Set(excludeRows.filter { $0.value.isSelected }.keys)
        onApply(include, exclude)
        dismissSheet()
    }

    private func makeSectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = YKFont.caption(12, .semibold)
        label.textColor = YKTokens.textTertiary
        label.adjustsFontForContentSizeCategory = true
        return label
    }
}

// MARK: - Text input

@MainActor
final class YKTextInputSheet: YKSheetController, UITextFieldDelegate {
    private let sheetTitle: String
    private let message: String?
    private let initial: String
    private let placeholder: String
    private let validate: @MainActor (String) -> String?
    private let onSave: @MainActor (String) -> Void
    private let field = UITextField()
    private let errorLabel = UILabel()
    private var saveButton: YKSettingsButton?

    init(title: String, message: String? = nil, initial: String, placeholder: String,
         validate: @escaping @MainActor (String) -> String?,
         onSave: @escaping @MainActor (String) -> Void) {
        sheetTitle = title
        self.message = message
        self.initial = initial
        self.placeholder = placeholder
        self.validate = validate
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: sheetTitle) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        if let message, let label = makeMessageLabel(message) {
            stack.addArrangedSubview(label)
        }

        field.text = initial
        field.placeholder = placeholder
        field.font = YKFont.body(15)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.clearButtonMode = .never
        field.returnKeyType = .done
        field.delegate = self
        field.accessibilityLabel = sheetTitle
        field.translatesAutoresizingMaskIntoConstraints = false
        let host = UIView()
        host.backgroundColor = YKTokens.surfaceRaised
        host.layer.cornerRadius = YKRadius.control
        host.layer.cornerCurve = .continuous
        host.addSubview(field)
        NSLayoutConstraint.activate([
            host.heightAnchor.constraint(equalToConstant: 48),
            field.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: YKSpace.md),
            field.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -YKSpace.md),
            field.topAnchor.constraint(equalTo: host.topAnchor),
            field.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        stack.addArrangedSubview(host)

        errorLabel.font = YKFont.caption(12)
        errorLabel.textColor = YKTokens.destructive
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true
        stack.addArrangedSubview(errorLabel)

        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let save = YKSettingsButton(title: YKText("Save"))
        save.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        saveButton = save
        let footer = UIStackView(arrangedSubviews: [cancel, save])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        field.addTarget(self, action: #selector(edited), for: .editingChanged)
        validateField(announce: false)
        contentDidChange()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        field.becomeFirstResponder()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        save()
        return false
    }

    private func save() {
        guard validateField(announce: true) else { return }
        let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(text)
        dismissSheet()
    }

    @objc private func edited() {
        validateField(announce: false)
    }

    /// A commit stays disabled until the input is valid. Bad input never closes the card.
    @discardableResult
    private func validateField(announce: Bool) -> Bool {
        let text = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let error = validate(text)
        saveButton?.isEnabled = error == nil
        errorLabel.text = error
        errorLabel.isHidden = error == nil
        contentDidChange()
        if announce, let error {
            UIAccessibility.post(notification: .announcement, argument: error)
        }
        return error == nil
    }
}

// MARK: - Info

@MainActor
final class YKInfoSheet: YKSheetController {
    private let sheetTitle: String
    private let message: String
    private let details: [(String, String)]

    init(title: String, message: String, details: [(String, String)] = []) {
        sheetTitle = title
        self.message = message
        self.details = details
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: sheetTitle) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        stack.addArrangedSubview(YKSettingInfoView(message))
        for (name, value) in details {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = YKSpace.md
            let nameLabel = UILabel()
            nameLabel.text = name
            nameLabel.font = YKFont.caption(13)
            nameLabel.textColor = YKTokens.textSecondary
            nameLabel.numberOfLines = 0
            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = YKFont.caption(13, .medium)
            valueLabel.textColor = YKTokens.textPrimary
            valueLabel.textAlignment = .right
            valueLabel.numberOfLines = 0
            valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(nameLabel)
            row.addArrangedSubview(valueLabel)
            row.isAccessibilityElement = true
            row.accessibilityLabel = "\(name), \(value)"
            stack.addArrangedSubview(row)
        }
        let close = YKSettingsButton(title: YKText("Close"), emphasis: .plain)
        close.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([close])
        contentDidChange()
    }
}

// MARK: - Color

@MainActor
final class YKColorChoiceSheet: YKSheetController {
    private let selected: Int
    private let onSelect: @MainActor (Int) -> Void
    private let options = YKSettingOptions.colorFilterValues

    init(selected: Int, onSelect: @escaping @MainActor (Int) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: YKText("Filter color")) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        stack.addArrangedSubview(YKSettingInfoView(YKText("Choose a tint. The reader blends it over every page while the color filter is on.")))

        var row: UIStackView?
        for (index, option) in options.enumerated() {
            if index % 4 == 0 {
                let next = UIStackView()
                next.axis = .horizontal
                next.spacing = YKSpace.sm
                next.distribution = .fillEqually
                stack.addArrangedSubview(next)
                row = next
            }
            let value = Int(option.id.replacingOccurrences(of: "0x", with: ""), radix: 16) ?? 0
            let button = SwatchButton(option: option, selected: value == selected)
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.onSelect(value)
                self.dismissSheet()
            }, for: .touchUpInside)
            row?.addArrangedSubview(button)
        }
        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([cancel])
        contentDidChange()
    }
}

@MainActor
private final class SwatchButton: UIControl {
    private let swatch = UIView()
    private let ring = UIView()
    private let label = UILabel()

    init(option: YKSettingOption, selected: Bool) {
        super.init(frame: .zero)
        let color = option.swatch.map { YKTokens.hex($0) } ?? YKTokens.textTertiary
        swatch.backgroundColor = color
        swatch.layer.cornerRadius = 12
        swatch.layer.cornerCurve = .continuous
        swatch.isUserInteractionEnabled = false
        swatch.translatesAutoresizingMaskIntoConstraints = false
        addSubview(swatch)

        ring.layer.cornerRadius = 16
        ring.layer.cornerCurve = .continuous
        ring.layer.borderWidth = 2
        ring.layer.borderColor = (selected ? YKTokens.accent : UIColor.clear).resolvedColor(with: traitCollection).cgColor
        ring.isUserInteractionEnabled = false
        ring.translatesAutoresizingMaskIntoConstraints = false
        addSubview(ring)

        label.text = YKText(option.title)
        label.font = YKFont.caption(11)
        label.textColor = YKTokens.textSecondary
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.numberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            swatch.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.xs),
            swatch.centerXAnchor.constraint(equalTo: centerXAnchor),
            swatch.widthAnchor.constraint(equalToConstant: 24),
            swatch.heightAnchor.constraint(equalToConstant: 24),
            ring.centerXAnchor.constraint(equalTo: swatch.centerXAnchor),
            ring.centerYAnchor.constraint(equalTo: swatch.centerYAnchor),
            ring.widthAnchor.constraint(equalToConstant: 32),
            ring.heightAnchor.constraint(equalToConstant: 32),
            label.topAnchor.constraint(equalTo: swatch.bottomAnchor, constant: YKSpace.xs),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        isAccessibilityElement = true
        accessibilityLabel = option.title
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { YKMotion.press(self, pressed: isHighlighted, scale: 0.96) }
    }
}

// MARK: - App icon

@MainActor
final class YKAppIconSheet: YKSheetController {
    private let selected: YKAppIcon
    private let onSelect: @MainActor (YKAppIcon) -> Void

    init(selected: YKAppIcon, onSelect: @escaping @MainActor (YKAppIcon) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = YKSheetHeader(title: YKText("App icon")) { [weak self] in self?.dismissSheet() }
        stack.addArrangedSubview(header)
        stack.addArrangedSubview(YKSettingInfoView(YKText("Choose the icon on the home screen. iOS shows its own notice when the icon changes.")))
        var cells: [YKAppIconCell] = []
        // 3-column grid, so all nine icons fit inside the sheet's 90% cap with the footer visible.
        for start in stride(from: 0, to: YKAppIcon.all.count, by: 3) {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = YKSpace.md
            rowStack.distribution = .fillEqually
            rowStack.translatesAutoresizingMaskIntoConstraints = false
            for icon in YKAppIcon.all[start..<min(start + 3, YKAppIcon.all.count)] {
                let cell = YKAppIconCell(icon: icon, selected: icon == selected)
                cell.addAction(UIAction { [weak self, weak cell] _ in
                    guard let self else { return }
                    for other in cells where other !== cell { other.isSelected = false }
                    cell?.isSelected = true
                    self.onSelect(icon)
                    self.dismissSheet()
                }, for: .touchUpInside)
                cells.append(cell)
                rowStack.addArrangedSubview(cell)
            }
            // Pad a short last row so the columns stay aligned.
            for _ in rowStack.arrangedSubviews.count..<3 { rowStack.addArrangedSubview(UIView()) }
            stack.addArrangedSubview(rowStack)
        }
        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([cancel])
        contentDidChange()
    }
}

@MainActor
private final class YKAppIconCell: UIControl {
    private static let preview: CGFloat = 52
    private let mark = UIView()
    private let dot = UIView()
    private let preview = UIImageView()

    override var isSelected: Bool {
        didSet { refresh() }
    }

    override var isHighlighted: Bool {
        didSet { YKMotion.press(self, pressed: isHighlighted, scale: 0.96) }
    }

    init(icon: YKAppIcon, selected: Bool) {
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1

        preview.image = UIImage(named: icon.previewAsset)
        preview.contentMode = .scaleAspectFill
        preview.clipsToBounds = true
        preview.layer.cornerRadius = Self.preview * 0.2237
        preview.layer.cornerCurve = .continuous
        preview.layer.borderWidth = 1
        preview.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        preview.isUserInteractionEnabled = false
        preview.translatesAutoresizingMaskIntoConstraints = false
        addSubview(preview)

        let title = UILabel()
        title.text = YKText(icon.title)
        title.font = YKFont.body(13, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 2
        title.textAlignment = .center
        title.isUserInteractionEnabled = false
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)

        mark.layer.borderWidth = 1.5
        mark.layer.cornerRadius = 11
        mark.isUserInteractionEnabled = false
        mark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mark)
        dot.layer.cornerRadius = 5
        dot.translatesAutoresizingMaskIntoConstraints = false
        mark.addSubview(dot)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            preview.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            preview.centerXAnchor.constraint(equalTo: centerXAnchor),
            preview.widthAnchor.constraint(equalToConstant: Self.preview),
            preview.heightAnchor.constraint(equalToConstant: Self.preview),
            title.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: YKSpace.sm),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.xs),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.xs),
            title.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
            mark.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.xs),
            mark.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.xs),
            mark.widthAnchor.constraint(equalToConstant: 22),
            mark.heightAnchor.constraint(equalToConstant: 22),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            dot.centerXAnchor.constraint(equalTo: mark.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: mark.centerYAnchor),
        ])

        isAccessibilityElement = true
        accessibilityLabel = YKText(icon.title)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) { (cell: YKAppIconCell, _) in cell.refresh() }
        isSelected = selected
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func refresh() {
        backgroundColor = isSelected ? YKTokens.accentSoft : YKTokens.surface
        let ring = isSelected ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
        layer.borderColor = ring.resolvedColor(with: traitCollection).cgColor
        let markRing = isSelected ? YKTokens.accent : YKTokens.textTertiary
        mark.layer.borderColor = markRing.resolvedColor(with: traitCollection).cgColor
        dot.backgroundColor = isSelected ? YKTokens.accent : .clear
        preview.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}

// MARK: - CSV choice

@MainActor
final class YKCSVSheet: YKSheetController {
    private let onExport: @MainActor (YKCSVChoice) -> Void
    private var choice = YKCSVChoice()
    private var authorRow: YKChoiceRow?
    private var artistRow: YKChoiceRow?
    private var exportButton: YKSettingsButton?

    init(onExport: @escaping @MainActor (YKCSVChoice) -> Void) {
        self.onExport = onExport
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(YKSheetHeader(title: YKText("Export library CSV")) { [weak self] in self?.dismissSheet() })
        stack.addArrangedSubview(YKSettingInfoView(YKText("Writes one row per library entry. A field is quoted only when it needs quotes.")))

        let title = YKChoiceRow(kind: .check, title: YKText("Title"))
        title.isSelected = true
        title.addAction(UIAction { [weak self, weak title] _ in
            guard let self, let title else { return }
            self.choice.title = title.isSelected
            if !title.isSelected {
                self.authorRow?.isSelected = false
                self.artistRow?.isSelected = false
                self.authorRow?.isEnabled = false
                self.artistRow?.isEnabled = false
            } else {
                self.authorRow?.isEnabled = true
                self.artistRow?.isEnabled = true
            }
            self.refreshExport()
        }, for: .valueChanged)

        let author = YKChoiceRow(kind: .check, title: YKText("Author"))
        author.isSelected = true
        author.addAction(UIAction { [weak self, weak author] _ in
            guard let self, let author else { return }
            self.choice.author = author.isSelected
            self.refreshExport()
        }, for: .valueChanged)
        authorRow = author

        let artist = YKChoiceRow(kind: .check, title: YKText("Artist"))
        artist.isSelected = true
        artist.addAction(UIAction { [weak self, weak artist] _ in
            guard let self, let artist else { return }
            self.choice.artist = artist.isSelected
            self.refreshExport()
        }, for: .valueChanged)
        artistRow = artist

        for row in [title, author, artist] { stack.addArrangedSubview(row) }

        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let export = YKSettingsButton(title: YKText("Export"))
        export.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let value = self.choice
            self.dismissSheet()
            self.onExport(value)
        }, for: .touchUpInside)
        exportButton = export
        let footer = UIStackView(arrangedSubviews: [cancel, export])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        contentDidChange()
    }

    private func refreshExport() {
        exportButton?.isEnabled = choice.isExportable
    }
}

// MARK: - Brightness

@MainActor
final class YKBrightnessSheet: YKSheetController {
    private let initial: Int
    private let onApply: @MainActor (Int) -> Void
    private let slider = UISlider()
    private let valueLabel = UILabel()

    init(initial: Int, onApply: @escaping @MainActor (Int) -> Void) {
        self.initial = min(100, max(-75, initial))
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(YKSheetHeader(title: YKText("Brightness")) { [weak self] in self?.dismissSheet() })
        stack.addArrangedSubview(YKSettingInfoView(YKText("−75 is darkest, 0 uses the system brightness, and 100 is brightest.")))

        valueLabel.font = YKFont.title(28, .semibold)
        valueLabel.textColor = YKTokens.textPrimary
        valueLabel.textAlignment = .center

        slider.minimumValue = -75
        slider.maximumValue = 100
        slider.value = Float(initial)
        slider.minimumTrackTintColor = YKTokens.accent
        slider.maximumTrackTintColor = YKTokens.separator
        slider.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.updateValue(Int(self.slider.value.rounded()))
        }, for: .valueChanged)
        slider.accessibilityLabel = YKText("Brightness")
        slider.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true

        let reset = YKSettingsButton(title: YKText("Reset to 0"), emphasis: .plain)
        reset.accessibilityLabel = YKText("Reset brightness to the default 0")
        reset.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.slider.value = Float(Self.defaultValue)
            self.updateValue(Self.defaultValue)
            UIAccessibility.post(
                notification: .announcement,
                argument: "\(YKText("Brightness")) \(Self.defaultValue)")
        }, for: .touchUpInside)

        stack.addArrangedSubview(valueLabel)
        stack.addArrangedSubview(slider)
        stack.addArrangedSubview(reset)
        updateValue(initial)

        let cancel = YKSettingsButton(title: YKText("Cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let apply = YKSettingsButton(title: YKText("Apply"))
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let value = Int(self.slider.value.rounded())
            self.dismissSheet()
            self.onApply(value)
        }, for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [cancel, apply])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        contentDidChange()
    }

    /// The documented default. Zero uses the system brightness.
    private static let defaultValue = 0

    private func updateValue(_ value: Int) {
        valueLabel.text = "\(value)"
        valueLabel.accessibilityLabel = YKText("Brightness") + " \(value)"
        slider.accessibilityValue = "\(value)"
    }
}
