import UIKit

/// Komikku `save_search`: the name field for a saved search of the current source query.
/// A blank name or a name this source already has keeps the sheet open and shows the reason.
final class YKSavedSearchSheet: YKResultSheetController<YKSavedSearch>, UITextFieldDelegate {
    private let query: String
    private let isNameTaken: (String) -> Bool
    private let field = UITextField()
    private let statusLabel = UILabel()

    init(query: String, isNameTaken: @escaping (String) -> Bool) {
        self.query = query
        self.isNameTaken = isNameTaken
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit

        let heading = UILabel()
        heading.text = YKText("Save current search query?", key: "save_search")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0
        stack.addArrangedSubview(heading)

        let caption = UILabel()
        caption.text = query
        caption.font = YKFont.caption(13)
        caption.adjustsFontForContentSizeCategory = true
        caption.textColor = YKTokens.textSecondary
        caption.numberOfLines = 0
        stack.addArrangedSubview(caption)

        field.backgroundColor = YKTokens.surfaceRaised
        field.layer.cornerRadius = YKRadius.control
        field.layer.cornerCurve = .continuous
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.font = YKFont.body(15)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: YKText("My search name", key: "save_search_hint"),
            attributes: [.foregroundColor: YKTokens.textTertiary])
        field.text = query
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.delegate = self
        // A house 44 pt clear control instead of the system's ~20 pt glyph.
        let clearButton = UIButton(type: .system)
        clearButton.setImage(UIImage(
            systemName: "xmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        ), for: .normal)
        clearButton.tintColor = YKTokens.faint
        clearButton.accessibilityLabel = YKText("Clear search")
        clearButton.frame = CGRect(x: 0, y: 0, width: YKSpace.hitTarget, height: YKSpace.hitTarget)
        clearButton.addAction(UIAction { [weak field] _ in
            field?.text = nil
            field?.sendActions(for: .editingChanged)
        }, for: .touchUpInside)
        field.installTrailingControl(clearButton)
        field.accessibilityIdentifier = "savedSearch.name"
        field.accessibilityLabel = YKText("My search name", key: "save_search_hint")
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        stack.addArrangedSubview(field)

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.destructive
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        stack.addArrangedSubview(statusLabel)

        let save = YKSettingsButton(title: YKText("Save", key: "action_save"), emphasis: .filled)
        save.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside)
        let cancel = YKSettingsButton(title: YKText("Cancel", key: "action_cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([save, cancel])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        field.becomeFirstResponder()
    }

    private func submit() {
        let name = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            showStatus(YKText("Invalid saved search name", key: "save_search_invalid_name"))
            return
        }
        guard !isNameTaken(name) else {
            showStatus(YKText("Invalid saved search name", key: "save_search_invalid_name"))
            return
        }
        finish(YKSavedSearch(name: name, query: query))
    }

    private func showStatus(_ text: String) {
        statusLabel.text = text
        statusLabel.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        submit()
        return true
    }
}
