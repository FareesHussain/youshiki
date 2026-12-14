import UIKit

/// Komikku sort tags for one entry: pick from the tags already in use, or type a new one.
/// The write goes through the reading store, so `reading.json` carries the tags.
@MainActor
final class YKTagsSheet: YKDetailSheet {
    private let context: YKAppContext
    private let manga: YKManga

    private var knownTags: [String] = []
    private var selected: Set<String> = []
    private var rowButtons: [(tag: String, button: UIButton)] = []
    private let list = UIStackView()
    private let field = UITextField()
    private let statusLabel = UILabel()

    init(context: YKAppContext, manga: YKManga) {
        self.context = context
        self.manga = manga
        super.init(title: YKText("Tags"))
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        list.axis = .vertical
        list.spacing = YKSpace.xs
        add(list)

        statusLabel.font = YKFont.caption()
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        add(statusLabel)

        let addRow = UIStackView()
        addRow.axis = .horizontal
        addRow.spacing = YKSpace.sm
        field.placeholder = YKText("New tag")
        field.font = YKFont.body(16)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = YKTokens.textPrimary
        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = YKRadius.control
        field.layer.cornerCurve = .continuous
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.accessibilityLabel = YKText("New tag")
        field.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.sm, height: 1))
        field.leftViewMode = .always
        field.delegate = self
        addRow.addArrangedSubview(field)
        let addButton = Self.filledButton(YKText("Add", key: "action_add"))
        addButton.addAction(UIAction { [weak self] _ in self?.addTypedTag() }, for: .touchUpInside)
        addRow.addArrangedSubview(addButton)
        add(addRow)

        let done = Self.filledButton(YKText("Done"))
        done.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        setFooter([UIView(), done])
        load()
    }

    private func load() {
        Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await self.context.reading.snapshot()
                var seen: Set<String> = []
                var names: [String] = []
                for tags in snapshot.tags.values {
                    for tag in tags where seen.insert(tag).inserted { names.append(tag) }
                }
                self.knownTags = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                self.selected = Set(snapshot.tags[self.manga.id] ?? [])
                self.rebuildRows()
            } catch {
                self.statusLabel.text = YKText("Cannot read the tags.") + " " + error.localizedDescription
                self.statusLabel.isHidden = false
            }
        }
    }

    private func rebuildRows() {
        for view in list.arrangedSubviews { view.removeFromSuperview() }
        rowButtons.removeAll()
        guard knownTags.isEmpty == false else {
            statusLabel.text = YKText("No tags yet. Type one below.")
            statusLabel.isHidden = false
            return
        }
        // The empty hint and an earlier error both go away once a row exists.
        statusLabel.text = nil
        statusLabel.isHidden = true
        for tag in knownTags {
            let button = UIButton(type: .system)
            button.contentHorizontalAlignment = .leading
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
            button.accessibilityLabel = tag
            button.addAction(UIAction { [weak self] _ in self?.toggle(tag) }, for: .touchUpInside)
            list.addArrangedSubview(button)
            rowButtons.append((tag, button))
            updateRow(tag: tag, button: button)
        }
    }

    /// Refreshes one row's selected face in place; other rows keep their scroll position.
    private func updateRow(tag: String, button: UIButton) {
        let isSelected = selected.contains(tag)
        var configuration = UIButton.Configuration.plain()
        configuration.title = tag
        configuration.image = UIImage(systemName: isSelected ? "checkmark.circle.fill" : "circle")
        configuration.imagePadding = YKSpace.sm
        configuration.baseForegroundColor = isSelected ? YKTokens.accent : YKTokens.textPrimary
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: YKSpace.sm, leading: YKSpace.sm, bottom: YKSpace.sm, trailing: YKSpace.sm)
        button.configuration = configuration
        button.accessibilityValue = isSelected ? YKText("On") : YKText("Off")
    }

    private func toggle(_ tag: String) {
        if selected.contains(tag) {
            selected.remove(tag)
        } else {
            selected.insert(tag)
        }
        if let row = rowButtons.first(where: { $0.tag == tag }) {
            updateRow(tag: tag, button: row.button)
        }
    }

    private func addTypedTag() {
        let name = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.isEmpty == false else { return }
        if knownTags.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) == false {
            knownTags.append(name)
            knownTags.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        }
        selected.insert(knownTags.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name)
        field.text = ""
        field.resignFirstResponder()
        rebuildRows()
    }

    private func save() {
        let tags = knownTags.filter { selected.contains($0) }
        let id = manga.id
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    if tags.isEmpty {
                        state.tags.removeValue(forKey: id)
                    } else {
                        state.tags[id] = tags
                    }
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.dismissSheet()
            } catch {
                self.statusLabel.text = YKText("Cannot save the tags.") + " " + error.localizedDescription
                self.statusLabel.isHidden = false
            }
        }
    }
}

extension YKTagsSheet: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        addTypedTag()
        return true
    }
}
