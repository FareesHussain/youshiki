import UIKit

/// The full source filter tree in a bottom sheet. It renders every type the Java filter contract
/// reports, edits a working copy, validates it, and applies it or reloads the source defaults.
@MainActor
final class YKSourceFilterSheetController: YKSheetController {
    private var filters: [YKFilter]
    private let onReset: () async throws -> [YKFilter]
    private let onApply: ([YKFilter]) async throws -> Void

    private let content = UIStackView()
    private let resetButton = YKSheetActionButton(title: YKText("Reset", key: "action_reset"), style: .plain)
    private let applyButton = YKSheetActionButton(title: YKText("Apply", key: "action_apply"), style: .filled)
    private var isBusy = false

    init(filters: [YKFilter],
         onReset: @escaping () async throws -> [YKFilter],
         onApply: @escaping ([YKFilter]) async throws -> Void) {
        self.filters = filters
        self.onReset = onReset
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildChrome()
        buildTree()
        setFooter([footerRow()])
        // A source with no filters cannot reset or apply anything, so both commit buttons stay off.
        updateCommitState()
    }

    // MARK: Chrome

    private func buildChrome() {
        let title = UILabel()
        title.text = YKText("Filter", key: "action_filter")
        title.font = YKFont.title(20, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary

        let close = YKIconButton(symbol: "xmark", label: YKText("Close", key: "action_close"),
                                 identifier: "filter.close", handler: { [weak self] in
                                     self?.dismissSheet()
                                 })

        let header = UIStackView(arrangedSubviews: [title, close])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(header)

        content.axis = .vertical
        content.spacing = 4
        stack.addArrangedSubview(content)
    }

    private func footerRow() -> UIView {
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [resetButton, spacer, applyButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        resetButton.addTarget(self, action: #selector(reset), for: .touchUpInside)
        applyButton.addTarget(self, action: #selector(apply), for: .touchUpInside)
        return row
    }

    // MARK: Tree

    private func buildTree() {
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if filters.isEmpty {
            let label = UILabel()
            label.text = YKText("This source has no filters.")
            label.font = YKFont.body(15)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = YKTokens.textSecondary
            label.numberOfLines = 0
            content.addArrangedSubview(label)
            return
        }
        for node in filters {
            content.addArrangedSubview(view(for: node, path: [node.index]))
        }
    }

    private func view(for node: YKFilter, path: [Int]) -> UIView {
        switch node.type {
        case "header":
            return Self.sectionLabel(node.name)
        case "separator":
            return Self.separator()
        case "text":
            return textRow(node, path: path)
        case "check":
            return checkRow(node, path: path)
        case "triState":
            return triStateRow(node, path: path)
        case "select":
            return selectRow(node, path: path)
        case "sort":
            return sortBlock(node, path: path)
        case "group":
            return groupBlock(node, path: path)
        default:
            let label = UILabel()
            label.text = node.name
            label.font = YKFont.caption(13)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = YKTokens.faint
            return label
        }
    }

    private func textRow(_ node: YKFilter, path: [Int]) -> UIView {
        let title = Self.rowTitle(node.name)
        let field = UITextField()
        field.text = node.state.stringValue ?? ""
        field.font = YKFont.body(16)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.backgroundColor = YKTokens.surfaceRaised
        field.layer.cornerRadius = 10
        field.layer.borderWidth = 1
        field.layer.borderColor = YKTokens.separator.cgColor
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        field.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.rightViewMode = .always
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        field.accessibilityLabel = node.name
        field.addAction(UIAction { [weak field] _ in
            guard let field else { return }
            // Bring the focused field clear of the keyboard inside the sheet's scroll view.
            var ancestor = field.superview
            while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
            if let scrollView = ancestor as? UIScrollView {
                let rect = field.convert(field.bounds, to: scrollView)
                scrollView.scrollRectToVisible(rect, animated: true)
            }
        }, for: .editingDidBegin)
        field.addAction(UIAction { [weak self] _ in
            self?.update(path: path) { $0.state = .string(field.text ?? "") }
        }, for: .editingChanged)
        field.addAction(UIAction { [weak field] _ in
            guard let field else { return }
            UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
                field.layer.borderColor = YKTokens.accent.withAlphaComponent(0.5).cgColor
            })
        }, for: .editingDidBegin)
        field.addAction(UIAction { [weak field] _ in
            guard let field else { return }
            UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
                field.layer.borderColor = YKTokens.separator.cgColor
            })
        }, for: .editingDidEnd)

        let column = UIStackView(arrangedSubviews: [title, field])
        column.axis = .vertical
        column.spacing = 6
        return column
    }

    private func checkRow(_ node: YKFilter, path: [Int]) -> UIView {
        let row = YKChoiceRow(kind: .check, title: node.name)
        row.isSelected = node.state.boolValue ?? false
        row.addAction(UIAction { [weak self, weak row] _ in
            guard let self, let row else { return }
            self.update(path: path) { $0.state = .bool(row.isSelected) }
        }, for: .valueChanged)
        return row
    }

    private func triStateRow(_ node: YKFilter, path: [Int]) -> UIView {
        let row = YKFilterTriStateRow(title: node.name, state: node.state.intValue ?? 0)
        row.onChange = { [weak self] state in
            self?.update(path: path) { $0.state = .int(state) }
        }
        return row
    }

    private func selectRow(_ node: YKFilter, path: [Int]) -> UIView {
        let selected = node.state.intValue ?? 0
        let row = YKFilterValueRow(
            title: node.name,
            value: node.values.indices.contains(selected) ? node.values[selected] : ""
        )
        row.onTap = { [weak self, weak row] in
            guard let row else { return }
            let items = node.values.enumerated().map { index, value in
                YKMenuItem(value, isChecked: index == (node.state.intValue ?? 0)) { [weak self, weak row] in
                    row?.setValue(value)
                    self?.update(path: path) { $0.state = .int(index) }
                }
            }
            YKMenu.present(items, from: row, minimumWidth: row.bounds.width)
        }
        return row
    }

    private func sortBlock(_ node: YKFilter, path: [Int]) -> UIView {
        let state = node.state.sortValue
        let title = Self.sectionLabel(node.name)
        let column = UIStackView(arrangedSubviews: [title])
        column.axis = .vertical
        column.spacing = 2
        var rows: [YKFilterSortRow] = []
        for (index, value) in node.values.enumerated() {
            let row = YKFilterSortRow(title: value)
            row.isSelected = state?.index == index
            row.ascending = state?.ascending ?? true
            row.onTap = { [weak self] in
                guard let self else { return }
                let current = self.filters.state(at: path)?.state.sortValue
                let ascending = current?.index == index ? !(current?.ascending ?? true) : (current?.ascending ?? true)
                self.update(path: path) {
                    $0.state = .object(["index": .int(index), "ascending": .bool(ascending)])
                }
                for (rowIndex, item) in rows.enumerated() {
                    item.isSelected = rowIndex == index
                    item.ascending = ascending
                }
            }
            rows.append(row)
            column.addArrangedSubview(row)
        }
        return column
    }

    private func groupBlock(_ node: YKFilter, path: [Int]) -> UIView {
        let column = UIStackView()
        column.axis = .vertical
        column.spacing = 2

        let header = YKFilterGroupHeader(title: node.name)
        let children = UIStackView()
        children.axis = .vertical
        children.spacing = 8
        children.isLayoutMarginsRelativeArrangement = true
        children.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 2, leading: 12, bottom: 6, trailing: 0)
        children.isHidden = true
        for child in node.children {
            children.addArrangedSubview(view(for: child, path: path + [child.index]))
        }
        header.setToggle { [weak self, weak children, weak header] in
            guard let self, let children, let header else { return }
            let expanding = children.isHidden
            header.isExpanded = expanding
            if YKMotion.reduceMotion {
                children.isHidden = !expanding
                children.alpha = 1
                self.contentDidChange()
                return
            }
            if expanding {
                children.isHidden = false
                children.alpha = 0
                self.contentDidChange()
                UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.9,
                               initialSpringVelocity: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
                    children.alpha = 1
                }, completion: { _ in children.alpha = 1 })
            } else {
                UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.9,
                               initialSpringVelocity: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
                    children.alpha = 0
                }, completion: { _ in
                    children.isHidden = true
                    children.alpha = 1
                    self.contentDidChange()
                })
            }
        }
        column.addArrangedSubview(header)
        column.addArrangedSubview(children)
        return column
    }

    // MARK: Actions

    @objc private func reset() {
        guard !isBusy else { return }
        setBusy(true)
        Task { [weak self] in
            guard let self else { return }
            do {
                let defaults = try await onReset()
                filters = defaults
                buildTree()
                setBusy(false)
                contentDidChange()
            } catch {
                setBusy(false)
                showAlert(message: error.localizedDescription)
            }
        }
    }

    @objc private func apply() {
        guard !isBusy else { return }
        do {
            try YKFilterValidation.validate(filters)
        } catch {
            showAlert(message: error.localizedDescription)
            return
        }
        setBusy(true)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await onApply(filters)
                dismissSheet()
            } catch {
                setBusy(false)
                showAlert(message: error.localizedDescription)
            }
        }
    }

    private func setBusy(_ busy: Bool) {
        isBusy = busy
        updateCommitState()
        applyButton.setTitle(busy ? YKText("Applying…") : YKText("Apply", key: "action_apply"))
    }

    /// Both commit buttons need at least one filter and no write in flight.
    private func updateCommitState() {
        let enabled = !isBusy && !filters.isEmpty
        resetButton.isEnabled = enabled
        applyButton.isEnabled = enabled
    }

    private func showAlert(message: String) {
        YKAlert.present(
            title: YKText("The filter did not apply"),
            message: message,
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
            from: view
        )
    }

    private func update(path: [Int], _ change: (inout YKFilter) -> Void) {
        YKFilterTree.update(&filters, path: path, change: change)
    }

    // MARK: Small views

    private static func rowTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = YKFont.body(15, .medium)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        return label
    }

    private static func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.faint
        label.numberOfLines = 0
        return label
    }

    private static func separator() -> UIView {
        let line = UIView()
        line.backgroundColor = YKTokens.separator
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return line
    }
}

// MARK: - Tree helpers

enum YKFilterTree {
    static func update(_ filters: inout [YKFilter], path: [Int],
                       change: (inout YKFilter) -> Void) {
        guard let first = path.first, filters.indices.contains(first) else { return }
        if path.count == 1 {
            change(&filters[first])
        } else {
            update(&filters[first].children, path: Array(path.dropFirst()), change: change)
        }
    }

    static func state(at path: [Int], in filters: [YKFilter]) -> YKFilter? {
        guard let first = path.first, filters.indices.contains(first) else { return nil }
        if path.count == 1 { return filters[first] }
        return state(at: Array(path.dropFirst()), in: filters[first].children)
    }
}

enum YKFilterValidationError: LocalizedError {
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .invalid(let message): message
        }
    }
}

enum YKFilterValidation {
    static func validate(_ filters: [YKFilter]) throws {
        for (index, node) in filters.enumerated() {
            try validate(node, expectedIndex: index, path: "\(index)")
        }
    }

    private static func validate(_ node: YKFilter, expectedIndex: Int, path: String) throws {
        guard node.index == expectedIndex else {
            throw YKFilterValidationError.invalid("Filter \(path) is out of order.")
        }
        switch node.type {
        case "header", "separator":
            guard case .null = node.state else {
                throw YKFilterValidationError.invalid("\(node.type) filter \(path) takes no state.")
            }
            guard node.children.isEmpty else {
                throw YKFilterValidationError.invalid("\(node.type) filter \(path) takes no children.")
            }
        case "text":
            guard case .string = node.state else {
                throw YKFilterValidationError.invalid("Text filter \(path) needs a text value.")
            }
        case "check":
            guard case .bool = node.state else {
                throw YKFilterValidationError.invalid("Check filter \(path) needs on or off.")
            }
        case "triState":
            guard let value = node.state.intValue, (0...2).contains(value) else {
                throw YKFilterValidationError.invalid("Tri-state filter \(path) needs Ignore, Include or Exclude.")
            }
        case "select":
            guard let value = node.state.intValue, node.values.indices.contains(value) else {
                throw YKFilterValidationError.invalid("Select filter \(path) needs a listed option.")
            }
        case "sort":
            guard let sort = node.state.sortValue, node.values.indices.contains(sort.index) else {
                throw YKFilterValidationError.invalid("Sort filter \(path) needs a listed field.")
            }
        case "group":
            for (index, child) in node.children.enumerated() {
                try validate(child, expectedIndex: index, path: "\(path)/\(index)")
            }
        default:
            throw YKFilterValidationError.invalid("Filter \(path) has an unsupported type \(node.type).")
        }
    }
}

private extension Array where Element == YKFilter {
    func state(at path: [Int]) -> YKFilter? { YKFilterTree.state(at: path, in: self) }
}

// MARK: - Filter rows

@MainActor
private final class YKFilterGroupHeader: UIControl {
    private let titleLabel = UILabel()
    private let chevron = UIImageView()
    private var onToggle: (() -> Void)?

    var isExpanded = false {
        didSet { updateChevron() }
    }

    init(title: String) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center
        chevron.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        )

        let row = UIStackView(arrangedSubviews: [titleLabel, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            chevron.widthAnchor.constraint(equalToConstant: 20),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addAction(UIAction { [weak self] _ in self?.toggle() }, for: .touchUpInside)
        updateChevron()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setToggle(_ action: @escaping () -> Void) {
        onToggle = action
    }

    private func toggle() {
        onToggle?()
    }

    private func updateChevron() {
        let target = isExpanded ? CGAffineTransform(rotationAngle: .pi / 2) : .identity
        if chevron.window == nil || YKMotion.reduceMotion {
            chevron.transform = target
        } else {
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.9,
                           initialSpringVelocity: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
                self.chevron.transform = target
            }, completion: { _ in self.chevron.transform = target })
        }
        accessibilityValue = isExpanded ? YKText("Expanded") : YKText("Collapsed")
    }
}

@MainActor
private final class YKFilterTriStateRow: UIControl {
    private let titleLabel = UILabel()
    private let capsule = UIView()
    private let stateLabel = UILabel()
    private let row = UIStackView()
    private var titleWidth: NSLayoutConstraint?
    private var filterState: Int
    var onChange: ((Int) -> Void)?

    init(title: String, state: Int) {
        self.filterState = state
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        capsule.layer.borderWidth = 1
        capsule.isUserInteractionEnabled = false
        capsule.translatesAutoresizingMaskIntoConstraints = false
        stateLabel.font = YKFont.caption(13, .semibold)
        stateLabel.adjustsFontForContentSizeCategory = true
        stateLabel.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(stateLabel)

        row.addArrangedSubview(titleLabel)
        row.addArrangedSubview(capsule)
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            capsule.heightAnchor.constraint(greaterThanOrEqualToConstant: 34),
            stateLabel.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 14),
            stateLabel.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -14),
            stateLabel.topAnchor.constraint(equalTo: capsule.topAnchor, constant: YKSpace.sm),
            stateLabel.bottomAnchor.constraint(equalTo: capsule.bottomAnchor, constant: -YKSpace.sm),
        ])
        titleWidth = titleLabel.widthAnchor.constraint(equalTo: row.widthAnchor)
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKFilterTriStateRow, _) in
            row.updateLayout()
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addAction(UIAction { [weak self] _ in self?.cycle() }, for: .touchUpInside)
        render()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = capsule.bounds.height / 2
    }

    private func updateLayout() {
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        row.axis = largeText ? .vertical : .horizontal
        row.alignment = largeText ? .leading : .center
        titleWidth?.isActive = largeText
    }

    private func cycle() {
        filterState = (filterState + 1) % 3
        render()
        onChange?(filterState)
    }

    private func render() {
        let title: String
        let color: UIColor
        switch filterState {
        case 1:
            title = YKText("Include")
            color = YKTokens.accent
        case 2:
            title = YKText("Exclude")
            color = YKTokens.destructive
        default:
            title = YKText("Ignore")
            color = YKTokens.textSecondary
        }
        stateLabel.text = title
        stateLabel.textColor = color
        capsule.layer.borderColor = color.withAlphaComponent(0.45).cgColor
        capsule.backgroundColor = filterState == 0 ? .clear : color.withAlphaComponent(0.12)
        accessibilityValue = title
    }
}

@MainActor
private final class YKFilterValueRow: UIControl {
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let chevron = UIImageView()
    private let texts = UIStackView()
    private var valueWidth: NSLayoutConstraint?
    var onTap: (() -> Void)?

    init(title: String, value: String) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        valueLabel.text = value
        valueLabel.font = YKFont.caption(13)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 0
        valueLabel.setContentCompressionResistancePriority(UILayoutPriority(751), for: .horizontal)

        chevron.image = UIImage(
            systemName: "chevron.up.chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        )
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center

        texts.addArrangedSubview(titleLabel)
        texts.addArrangedSubview(valueLabel)
        texts.spacing = YKSpace.sm
        let row = UIStackView(arrangedSubviews: [texts, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        valueWidth = valueLabel.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.5)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            chevron.widthAnchor.constraint(equalToConstant: 18),
        ])
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKFilterValueRow, _) in
            row.updateLayout()
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        accessibilityValue = value
        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func updateLayout() {
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        texts.axis = largeText ? .vertical : .horizontal
        texts.alignment = largeText ? .fill : .center
        valueLabel.textAlignment = largeText ? .left : .right
        valueWidth?.isActive = !largeText
    }

    func setValue(_ text: String) {
        valueLabel.text = text
        accessibilityValue = text
    }

    func setTap(_ action: @escaping () -> Void) {
        onTap = action
    }
}

@MainActor
private final class YKFilterSortRow: UIControl {
    private let titleLabel = UILabel()
    private let arrow = UIImageView()
    var onTap: (() -> Void)?

    override var isSelected: Bool {
        didSet { render() }
    }

    var ascending = true {
        didSet { render() }
    }

    init(title: String) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        arrow.tintColor = YKTokens.accent
        arrow.contentMode = .center

        let row = UIStackView(arrangedSubviews: [titleLabel, arrow])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            arrow.widthAnchor.constraint(equalToConstant: 20),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
        render()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func render() {
        arrow.image = isSelected
            ? UIImage(systemName: ascending ? "arrow.up" : "arrow.down",
                      withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
            : nil
        titleLabel.textColor = isSelected ? YKTokens.accent : YKTokens.textPrimary
        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        accessibilityValue = isSelected ? (ascending ? YKText("Ascending") : YKText("Descending")) : nil
    }
}

/// A plain capsule action in the sheet footer.
@MainActor
private final class YKSheetActionButton: UIControl {
    enum Style {
        case filled
        case plain
    }

    private let titleLabel = UILabel()
    private let style: Style

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : 0.45
            accessibilityTraits = isEnabled ? [.button] : [.button, .notEnabled]
        }
    }

    init(title: String, style: Style) {
        self.style = style
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.textColor = style == .filled ? YKTokens.onAccent : YKTokens.accent
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)
        backgroundColor = style == .filled ? YKTokens.accent : .clear
        layer.cornerRadius = 22
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: YKSpace.sm),
            titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -YKSpace.sm),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: style == .filled ? 22 : 4),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: style == .filled ? -22 : -4),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    func setTitle(_ title: String) {
        titleLabel.text = title
        accessibilityLabel = title
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: min(0, bounds.width - YKSpace.hitTarget) / 2,
                       dy: min(0, bounds.height - YKSpace.hitTarget) / 2).contains(point)
    }
}
