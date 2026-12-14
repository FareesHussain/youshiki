import UIKit

/// The source's own settings, read from the extension's real preference screen and written back
/// through the Java model, which validates and runs each change listener.
@MainActor
final class YKSourcePreferencesViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let source: YKSource
    private let table = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let stateHost = UIView()
    private var stateView: YKEmptyStateView?
    private var items: [YKSourcePreference] = []
    private var isApplying = false

    private var visibleItems: [YKSourcePreference] {
        items.filter(\.visible)
    }

    init(context: YKAppContext, source: YKSource) {
        self.context = context
        self.source = source
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: source.name))
        configureTable()
        configureState()
        load()
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.register(YKPreferenceCell.self, forCellReuseIdentifier: YKPreferenceCell.reuseIdentifier)
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        primaryScrollView = table
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        table.isHidden = true
    }

    private func configureState() {
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        stateHost.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stateHost)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stateHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: Loading

    private func load() {
        spinner.startAnimating()
        table.isHidden = true
        clearState()
        Task { [weak self] in
            guard let self else { return }
            do {
                let list = try await YKEngineAPI.sourcePreferences(sourceID: source.id)
                items = list
                spinner.stopAnimating()
                if visibleItems.isEmpty {
                    showState(
                        symbol: "slider.horizontal.3",
                        title: YKText("This source has no settings."),
                        body: source.name
                    )
                } else {
                    table.isHidden = false
                    table.reloadData()
                }
            } catch {
                spinner.stopAnimating()
                showState(
                    symbol: "exclamationmark.triangle",
                    title: YKText("Couldn't read the source settings"),
                    body: error.localizedDescription,
                    actionTitle: YKText("Retry", key: "action_retry")
                ) { [weak self] in
                    self?.load()
                }
            }
        }
    }

    private func showState(symbol: String, title: String, body: String = "",
                           actionTitle: String? = nil, action: (() -> Void)? = nil) {
        clearState()
        stateHost.isHidden = false
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                    actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = state
    }

    private func clearState() {
        stateHost.isHidden = true
        stateView?.removeFromSuperview()
        stateView = nil
    }

    // MARK: Writes

    private func apply(_ value: YKValue, for key: String, revert: @escaping () -> Void) {
        guard !isApplying else { return }
        isApplying = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let update = try await YKEngineAPI.setSourcePreferences(
                    sourceID: source.id, values: [key: value]
                )
                isApplying = false
                if update.rejected.contains(key) {
                    revert()
                    showAlert(YKText("The source rejected this value."))
                    return
                }
                let before = visibleItems
                items = update.preferences
                let after = visibleItems
                if before.count == after.count {
                    // Only rows whose preference actually changed reload (the edited one and
                    // any dependency the source re-evaluated); the rest of the list stays put.
                    let changed = zip(before, after).enumerated().compactMap { index, pair in
                        pair.0 == pair.1 ? nil : IndexPath(row: index, section: 0)
                    }
                    if !changed.isEmpty {
                        UIView.performWithoutAnimation { table.reloadRows(at: changed, with: .none) }
                    }
                } else {
                    table.reloadData()
                }
            } catch {
                isApplying = false
                revert()
                showAlert(error.localizedDescription)
            }
        }
    }

    private func showAlert(_ message: String) {
        YKAlert.present(
            title: YKText("The setting did not save"),
            message: message,
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
            from: view
        )
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        visibleItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let list = visibleItems
        guard list.indices.contains(indexPath.row) else { return UITableViewCell() }
        let item = list[indexPath.row]
        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKPreferenceCell.reuseIdentifier, for: indexPath) as? YKPreferenceCell
        cell?.configure(item: item) { [weak self, weak cell] isOn, previous in
            guard let self else { return }
            apply(.bool(isOn), for: item.key) { [weak cell] in
                cell?.setToggle(previous)
            }
        }
        return cell ?? UITableViewCell()
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        let list = visibleItems
        guard list.indices.contains(indexPath.row) else { return }
        let item = list[indexPath.row]
        guard item.enabled else { return }
        switch item.type {
        case "editText":
            presentTextEditor(item)
        case "list":
            presentListMenu(item, from: tableView.cellForRow(at: indexPath))
        case "multiSelect":
            presentMultiSelect(item)
        default:
            break
        }
    }

    private func presentTextEditor(_ item: YKSourcePreference) {
        let sheet = YKTextPreferenceSheet(
            title: item.title,
            value: item.value.stringValue ?? "",
            input: item.input,
            credential: YKBackupCredentialPolicy.isCredential(key: item.key, inputType: item.input?.inputType)
        ) { [weak self] value in
            self?.apply(.string(value), for: item.key) {}
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentListMenu(_ item: YKSourcePreference, from view: UIView?) {
        guard let view else { return }
        let selected = item.value.stringValue
        let items = item.entries.indices.map { index in
            let entryValue = item.entryValues.indices.contains(index) ? item.entryValues[index] : item.entries[index]
            return YKMenuItem(item.entries[index], isChecked: entryValue == selected) { [weak self] in
                self?.apply(.string(entryValue), for: item.key) {}
            }
        }
        YKMenu.present(items, from: view)
    }

    private func presentMultiSelect(_ item: YKSourcePreference) {
        let selected = Set(item.value.stringArrayValue ?? [])
        let sheet = YKMultiSelectPreferenceSheet(
            title: item.title,
            entries: item.entries,
            entryValues: item.entryValues,
            selected: selected
        ) { [weak self] values in
            self?.apply(.array(values.map { .string($0) }), for: item.key) {}
        }
        YKSheetController.present(sheet, from: self)
    }
}

// MARK: - Preference cell

@MainActor
private final class YKPreferenceCell: UITableViewCell {
    static let reuseIdentifier = "YKPreferenceCell"

    private let titleLabel = UILabel()
    private let summaryLabel = UILabel()
    private let valueLabel = UILabel()
    private let toggle = YKToggle()
    private let chevron = UIImageView()
    private var onToggle: ((Bool, Bool) -> Void)?
    private(set) var isToggleOn = false
    private var committedToggle = false
    private var hasToggle = false
    private let textStack = UIStackView()
    private let trailingStack = UIStackView()
    private var valueWidth: NSLayoutConstraint?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        summaryLabel.font = YKFont.caption(12)
        summaryLabel.adjustsFontForContentSizeCategory = true
        summaryLabel.textColor = YKTokens.textSecondary
        summaryLabel.numberOfLines = 3

        valueLabel.font = YKFont.caption(13)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 0

        chevron.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        )
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center

        let texts = textStack
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.addArrangedSubview(titleLabel)
        texts.addArrangedSubview(summaryLabel)

        let trailing = trailingStack
        trailing.axis = .horizontal
        trailing.alignment = .center
        trailing.spacing = 6
        trailing.isUserInteractionEnabled = true
        trailing.addArrangedSubview(valueLabel)
        trailing.addArrangedSubview(chevron)
        trailing.addArrangedSubview(toggle)

        for view in [texts, trailing] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        toggle.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
        valueWidth = valueLabel.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor, multiplier: 0.45)
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -12),
            trailing.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            trailing.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 14),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKPreferenceCell, _) in
            cell.updateLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// At accessibility sizes the value moves under the title/summary at full width, the way the
    /// filter sheet's value row does; otherwise it stays right-aligned beside the title.
    private func updateLayout() {
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        if largeText {
            if valueLabel.superview !== textStack {
                trailingStack.removeArrangedSubview(valueLabel)
                textStack.addArrangedSubview(valueLabel)
            }
            valueWidth?.isActive = false
            valueLabel.textAlignment = .left
        } else {
            if valueLabel.superview !== trailingStack {
                textStack.removeArrangedSubview(valueLabel)
                trailingStack.insertArrangedSubview(valueLabel, at: 0)
            }
            valueWidth?.isActive = true
            valueLabel.textAlignment = .right
        }
    }

    func configure(item: YKSourcePreference, onToggle: @escaping (Bool, Bool) -> Void) {
        titleLabel.text = item.title
        let sensitive = YKBackupCredentialPolicy.isCredential(key: item.key, inputType: item.input?.inputType)
        summaryLabel.text = sensitive ? nil : item.summary
        summaryLabel.isHidden = sensitive || item.summary.isEmpty
        self.onToggle = onToggle
        toggle.accessibilityLabel = item.title
        toggle.isEnabled = item.enabled

        switch item.type {
        case "switch", "checkBox":
            hasToggle = true
            committedToggle = item.value.boolValue ?? false
            isToggleOn = committedToggle
            toggle.isHidden = false
            toggle.isOn = committedToggle
            valueLabel.isHidden = true
            chevron.isHidden = true
            isAccessibilityElement = false
            selectionStyle = .none
        case "editText", "list", "multiSelect":
            hasToggle = false
            toggle.isHidden = true
            valueLabel.isHidden = false
            chevron.isHidden = false
            valueLabel.text = Self.displayValue(item)
            isAccessibilityElement = true
            accessibilityTraits = item.enabled ? .button : .staticText
            accessibilityLabel = item.title
            accessibilityValue = valueLabel.text
            selectionStyle = item.enabled ? .default : .none
        default:
            hasToggle = false
            toggle.isHidden = true
            valueLabel.isHidden = true
            chevron.isHidden = true
            isAccessibilityElement = true
            accessibilityTraits = .staticText
            accessibilityLabel = item.title
            accessibilityValue = item.summary.isEmpty ? nil : item.summary
            selectionStyle = .none
        }
        alpha = item.enabled ? 1 : 0.5
    }

    func setToggle(_ on: Bool) {
        committedToggle = on
        isToggleOn = on
        toggle.isOn = on
    }

    @objc private func toggleChanged() {
        guard hasToggle else { return }
        let previous = committedToggle
        committedToggle = toggle.isOn
        isToggleOn = toggle.isOn
        onToggle?(toggle.isOn, previous)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onToggle = nil
        hasToggle = false
        isToggleOn = false
        committedToggle = false
        toggle.isHidden = true
        valueLabel.isHidden = true
        chevron.isHidden = true
        alpha = 1
        accessibilityLabel = nil
        accessibilityValue = nil
    }

    private static func displayValue(_ item: YKSourcePreference) -> String {
        switch item.type {
        case "editText":
            let value = item.value.stringValue ?? ""
            return YKBackupCredentialPolicy.isCredential(key: item.key, inputType: item.input?.inputType)
                ? (value.isEmpty ? YKText("Not set") : "••••••") : value
        case "list":
            let value = item.value.stringValue ?? ""
            if let index = item.entryValues.firstIndex(of: value), item.entries.indices.contains(index) {
                return item.entries[index]
            }
            return value
        case "multiSelect":
            let selected = Set(item.value.stringArrayValue ?? [])
            let names = zip(item.entryValues, item.entries).compactMap { value, name in
                selected.contains(value) ? name : nil
            }
            return names.isEmpty ? YKText("None") : names.joined(separator: ", ")
        default:
            return ""
        }
    }
}

// MARK: - Editors

@MainActor
private final class YKTextPreferenceSheet: YKSheetController, UITextFieldDelegate, UITextViewDelegate {
    private let titleText: String
    private let initialValue: String
    private let input: YKSourcePreferenceInput?
    private let credential: Bool
    private let onSave: (String) -> Void
    private lazy var field = UITextField()
    private lazy var textView = UITextView()
    private let hintLabel = UILabel()
    private var isMultiline: Bool { input?.singleLine == false }
    private let revealButton = UIButton(type: .system)
    private var isSecure = false

    init(title: String, value: String, input: YKSourcePreferenceInput?, credential: Bool,
         onSave: @escaping (String) -> Void) {
        titleText = title
        initialValue = value
        self.input = input
        self.credential = credential
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = titleText
        title.font = YKFont.title(20, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        var policy = YKTextInputPolicy.settings(
            inputType: input?.inputType ?? 0,
            bound: input?.bound ?? false
        )
        if credential {
            policy.secure = true
            policy.capitalization = .none
            policy.autocorrection = .no
            policy.contentType = nil
        }
        isSecure = policy.secure
        let value = input?.bound == true ? (input?.text ?? "") : initialValue
        if isMultiline {
            textView.text = value
            textView.font = YKFont.body(16)
            textView.adjustsFontForContentSizeCategory = true
            textView.textColor = YKTokens.textPrimary
            textView.tintColor = YKTokens.accent
            textView.backgroundColor = YKTokens.surface
            textView.layer.cornerRadius = YKRadius.control
            textView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: isSecure ? 56 : 12)
            textView.keyboardType = policy.keyboard
            textView.autocapitalizationType = policy.capitalization
            textView.autocorrectionType = policy.autocorrection
            textView.textContentType = policy.contentType
            textView.spellCheckingType = policy.autocorrection == .no ? .no : .default
            textView.isSecureTextEntry = isSecure
            textView.isScrollEnabled = false
            textView.disableOverscroll()
            textView.delegate = self
            textView.accessibilityLabel = titleText
            textView.accessibilityHint = input?.hint
            textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true
            hintLabel.text = input?.hint
            hintLabel.font = textView.font
            hintLabel.textColor = YKTokens.muted
            hintLabel.numberOfLines = 0
            hintLabel.isHidden = !value.isEmpty
            hintLabel.isAccessibilityElement = false
            hintLabel.translatesAutoresizingMaskIntoConstraints = false
            textView.addSubview(hintLabel)
            NSLayoutConstraint.activate([
                hintLabel.topAnchor.constraint(equalTo: textView.topAnchor, constant: 12),
                hintLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor, constant: 12),
                hintLabel.trailingAnchor.constraint(equalTo: textView.trailingAnchor, constant: -12),
            ])
            stack.addArrangedSubview(textView)
        } else {
            field.text = value
            field.placeholder = (input?.hint).flatMap { $0.isEmpty ? nil : $0 }
            field.font = YKFont.body(16)
            field.adjustsFontForContentSizeCategory = true
            field.textColor = YKTokens.textPrimary
            field.tintColor = YKTokens.accent
            field.backgroundColor = YKTokens.surface
            field.layer.cornerRadius = YKRadius.control
            field.layer.borderWidth = 1
            field.layer.borderColor = YKTokens.separator.cgColor
            field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
            field.leftViewMode = .always
            field.keyboardType = policy.keyboard
            field.autocapitalizationType = policy.capitalization
            field.autocorrectionType = policy.autocorrection
            field.textContentType = policy.contentType
            field.spellCheckingType = policy.autocorrection == .no ? .no : .default
            field.isSecureTextEntry = isSecure
            field.returnKeyType = .done
            field.delegate = self
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            field.accessibilityLabel = titleText
            stack.addArrangedSubview(field)
        }
        configureRightView()

        if let message = validationMessage {
            let error = UILabel()
            error.text = message
            error.font = YKFont.caption(12)
            error.adjustsFontForContentSizeCategory = true
            error.textColor = YKTokens.destructive
            error.numberOfLines = 0
            stack.addArrangedSubview(error)
        }

        let cancel = YKSheetButton(title: YKText("Cancel", key: "action_cancel"), filled: false)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let save = YKSheetButton(title: YKText("Save", key: "action_save"), filled: true)
        save.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let value = isMultiline ? (textView.text ?? "") : (field.text ?? "")
            view.endEditing(true)
            dismiss(animated: !YKMotion.reduceMotion) { [onSave] in onSave(value) }
        }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [cancel, UIView(), save])
        row.axis = .horizontal
        row.spacing = 12
        setFooter([row])
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    func textViewDidChange(_ textView: UITextView) {
        hintLabel.isHidden = !textView.text.isEmpty
        contentDidChange()
    }

    private var validationMessage: String? {
        let values = [input?.errorText, input?.error].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        return values.isEmpty ? nil : values.joined(separator: "\n")
    }

    private func configureRightView() {
        guard isSecure else {
            if !isMultiline {
                field.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
                field.rightViewMode = .always
            }
            return
        }
        revealButton.setImage(UIImage(
            systemName: "eye",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        ), for: .normal)
        revealButton.tintColor = YKTokens.faint
        revealButton.accessibilityLabel = YKText("Show value")
        revealButton.addTarget(self, action: #selector(toggleReveal), for: .touchUpInside)
        if isMultiline {
            revealButton.translatesAutoresizingMaskIntoConstraints = false
            textView.addSubview(revealButton)
            NSLayoutConstraint.activate([
                revealButton.topAnchor.constraint(equalTo: textView.topAnchor),
                revealButton.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                revealButton.widthAnchor.constraint(equalToConstant: 44),
                revealButton.heightAnchor.constraint(equalToConstant: 44),
            ])
        } else {
            field.installTrailingControl(revealButton)
        }
    }

    @objc private func toggleReveal() {
        isSecure.toggle()
        if isMultiline {
            let text = textView.text
            textView.isSecureTextEntry = isSecure
            textView.text = text
            textView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: isSecure ? 56 : 12)
        } else {
            let text = field.text
            field.isSecureTextEntry = isSecure
            field.text = text
        }
        revealButton.setImage(UIImage(
            systemName: isSecure ? "eye" : "eye.slash",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        ), for: .normal)
        revealButton.accessibilityLabel = isSecure ? YKText("Show value") : YKText("Hide value")
    }
}

/// Maps the Java editText input contract to a safe native field. The source may ask for a
/// password, email, URL, phone or number keyboard; a secure field never autocorrects or capitalizes.
enum YKTextInputPolicy {
    struct Settings {
        var keyboard: UIKeyboardType = .default
        var secure = false
        var capitalization: UITextAutocapitalizationType = .sentences
        var autocorrection: UITextAutocorrectionType = .default
        var contentType: UITextContentType?
    }

    static func settings(inputType: Int, bound: Bool) -> Settings {
        var settings = Settings()
        guard bound, inputType != 0 else { return settings }
        let textClass = inputType & 0x0F
        let variation = inputType & 0xF0
        switch textClass {
        case 0x01:
            switch variation {
            case 0x80, 0x90, 0xE0:
                settings.secure = true
                settings.keyboard = .default
                settings.capitalization = .none
                settings.autocorrection = .no
                settings.contentType = nil
            case 0x20:
                settings.keyboard = .emailAddress
                settings.capitalization = .none
                settings.autocorrection = .no
                settings.contentType = .emailAddress
            case 0x10:
                settings.keyboard = .URL
                settings.capitalization = .none
                settings.autocorrection = .no
                settings.contentType = .URL
            default:
                if inputType & 0x1000 != 0 {
                    settings.capitalization = .allCharacters
                } else if inputType & 0x2000 != 0 {
                    settings.capitalization = .words
                } else if inputType & 0x4000 != 0 {
                    settings.capitalization = .sentences
                } else {
                    settings.capitalization = .none
                }
            }
        case 0x02:
            settings.keyboard = .numberPad
            settings.capitalization = .none
            settings.autocorrection = .no
            if variation == 0x10 {
                settings.secure = true
            }
        case 0x03:
            settings.keyboard = .phonePad
            settings.capitalization = .none
            settings.autocorrection = .no
            settings.contentType = .telephoneNumber
        default:
            break
        }
        return settings
    }
}

@MainActor
private final class YKMultiSelectPreferenceSheet: YKSheetController {
    private let titleText: String
    private let entries: [String]
    private let entryValues: [String]
    private var selection: Set<String>
    private let onApply: ([String]) -> Void

    init(title: String, entries: [String], entryValues: [String],
         selected: Set<String>, onApply: @escaping ([String]) -> Void) {
        titleText = title
        self.entries = entries
        self.entryValues = entryValues
        selection = selected
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = titleText
        title.font = YKFont.title(20, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.textPrimary
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        for (index, name) in entries.enumerated() {
            guard entryValues.indices.contains(index) else { continue }
            let value = entryValues[index]
            let row = YKChoiceRow(kind: .check, title: name)
            row.isSelected = selection.contains(value)
            row.addAction(UIAction { [weak self, weak row] _ in
                guard let self, let row else { return }
                if row.isSelected {
                    selection.insert(value)
                } else {
                    selection.remove(value)
                }
            }, for: .valueChanged)
            stack.addArrangedSubview(row)
        }

        let cancel = YKSheetButton(title: YKText("Cancel", key: "action_cancel"), filled: false)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let apply = YKSheetButton(title: YKText("Apply", key: "action_apply"), filled: true)
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            onApply(entryValues.filter { selection.contains($0) })
            dismissSheet()
        }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [cancel, UIView(), apply])
        row.axis = .horizontal
        row.spacing = 12
        setFooter([row])
    }
}

@MainActor
private final class YKSheetButton: UIControl {
    private let label = UILabel()

    init(title: String, filled: Bool) {
        super.init(frame: .zero)
        label.text = title
        label.font = YKFont.body(15, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = filled ? YKTokens.onAccent : YKTokens.accent
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        backgroundColor = filled ? YKTokens.accent : .clear
        layer.cornerRadius = 22
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: filled ? 22 : 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: filled ? -22 : -4),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
