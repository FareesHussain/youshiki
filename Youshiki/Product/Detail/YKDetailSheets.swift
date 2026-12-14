import PhotosUI
import UIKit
import UniformTypeIdentifiers
import WebKit

// MARK: - Sheet base

/// Header, stack content and footer helpers shared by the detail sheets.
/// `YKSheetController` owns the grabber, height and dismiss rules; this adds only content.
@MainActor
class YKDetailSheet: YKSheetController {
    private let headerRow = UIStackView()
    private let titleLabel = UILabel()
    private var closeButton: YKIconButton?

    init(title: String) {
        sheetTitle = title
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private let sheetTitle: String

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.spacing = YKSpace.md
        titleLabel.text = sheetTitle
        titleLabel.font = YKFont.title(20, .semibold)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits = .header
        let close = YKIconButton(symbol: "xmark", label: YKText("Close"), identifier: "sheet.close") { [weak self] in
            self?.dismissSheet()
        }
        closeButton = close
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(UIView())
        headerRow.addArrangedSubview(close)
        stack.addArrangedSubview(headerRow)
    }

    func add(_ view: UIView) {
        stack.addArrangedSubview(view)
        contentDidChange()
    }

    func addSectionLabel(_ text: String) {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.textColor = YKTokens.faint
        label.adjustsFontForContentSizeCategory = true
        add(label)
    }

    /// Inserts an icon button in the header, before Close. Call it from `viewDidLoad` after `super`.
    @discardableResult
    func addHeaderButton(symbol: String, label: String, identifier: String,
                         action: @escaping @MainActor () -> Void) -> YKIconButton {
        let button = YKIconButton(symbol: symbol, label: label, identifier: identifier, handler: action)
        headerRow.insertArrangedSubview(button, at: max(0, headerRow.arrangedSubviews.count - 1))
        return button
    }

    func makeRow(title: String, value: String?, symbol: String? = nil, destructive: Bool = false,
                 action: @escaping @MainActor () -> Void) -> UIControl {
        let row = YKSheetActionRow(title: title, value: value, symbol: symbol, destructive: destructive)
        row.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return row
    }

    @discardableResult
    func addPrimaryButton(_ title: String, action: @escaping @MainActor () -> Void) -> UIButton {
        let button = Self.filledButton(title)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        add(button)
        return button
    }

    static func filledButton(_ title: String) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.baseBackgroundColor = YKTokens.accent
        configuration.baseForegroundColor = YKTokens.onAccent
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 20, bottom: 12, trailing: 20)
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = YKFont.body(16, .semibold)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        return button
    }

    static func plainButton(_ title: String) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.baseForegroundColor = YKTokens.accent
        configuration.cornerStyle = .capsule
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = YKFont.body(15, .semibold)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        return button
    }
}

/// A 48 pt row with an optional icon, a title, a value and a chevron.
/// At accessibility sizes the value drops below the title (design frame `f5RvXP`).
@MainActor
final class YKSheetActionRow: UIControl {
    private let rowStack = UIStackView()
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let spacer = UIView()
    private let chevronView = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let hasValue: Bool
    private var isReflowed = false

    init(title: String, value: String?, symbol: String?, destructive: Bool) {
        hasValue = !(value ?? "").isEmpty
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        backgroundColor = YKTokens.surface
        let icon = UIImageView(image: symbol.flatMap { UIImage(systemName: $0) })
        icon.tintColor = destructive ? YKTokens.destructive : YKTokens.accent
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        titleLabel.text = title
        titleLabel.font = YKFont.body(14)
        titleLabel.textColor = destructive ? YKTokens.destructive : YKTokens.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        valueLabel.text = value
        valueLabel.font = YKFont.caption(13)
        valueLabel.textColor = YKTokens.textTertiary
        valueLabel.textAlignment = .right
        valueLabel.adjustsFontForContentSizeCategory = true
        chevronView.tintColor = YKTokens.faint
        chevronView.contentMode = .center
        chevronView.isUserInteractionEnabled = false
        rowStack.addArrangedSubview(icon)
        rowStack.addArrangedSubview(titleLabel)
        rowStack.addArrangedSubview(spacer)
        rowStack.addArrangedSubview(valueLabel)
        rowStack.addArrangedSubview(chevronView)
        rowStack.axis = .horizontal
        rowStack.spacing = YKSpace.sm
        rowStack.alignment = .center
        rowStack.isUserInteractionEnabled = false
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            rowStack.topAnchor.constraint(equalTo: topAnchor),
            rowStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            chevronView.widthAnchor.constraint(equalToConstant: 16),
            chevronView.heightAnchor.constraint(equalToConstant: 16),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
        ])
        accessibilityLabel = value.map { "\(title), \($0)" } ?? title
        accessibilityTraits = .button
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKSheetActionRow, traits) in
            row.applyLayout(reflowed: traits.preferredContentSizeCategory.isAccessibilityCategory)
        }
        applyLayout(reflowed: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
    }

    private func applyLayout(reflowed: Bool) {
        guard reflowed != isReflowed || rowStack.axis == .vertical || !reflowed else { return }
        isReflowed = reflowed
        rowStack.axis = reflowed ? .vertical : .horizontal
        rowStack.alignment = reflowed ? .leading : .center
        valueLabel.textAlignment = reflowed ? .left : .right
        valueLabel.numberOfLines = reflowed ? 0 : 1
        titleLabel.numberOfLines = reflowed ? 0 : 1
        spacer.isHidden = reflowed
        chevronView.isHidden = reflowed
        valueLabel.isHidden = reflowed && !hasValue
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }
}

/// A row that cycles a value on each tap: the kit has no tri-state control.
@MainActor
final class YKCycleRow: UIControl {
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let rowStack = UIStackView()
    private let spacer = UIView()
    private var isReflowed = false
    var onTap: () -> Void = {}

    init(title: String) {
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        backgroundColor = YKTokens.surface
        titleLabel.text = title
        titleLabel.font = YKFont.body(14)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        valueLabel.font = YKFont.caption(13, .semibold)
        valueLabel.textColor = YKTokens.accent
        valueLabel.textAlignment = .right
        valueLabel.adjustsFontForContentSizeCategory = true
        rowStack.addArrangedSubview(titleLabel)
        rowStack.addArrangedSubview(spacer)
        rowStack.addArrangedSubview(valueLabel)
        rowStack.axis = .horizontal
        rowStack.spacing = YKSpace.sm
        rowStack.isUserInteractionEnabled = false
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            rowStack.topAnchor.constraint(equalTo: topAnchor),
            rowStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
        ])
        addAction(UIAction { [weak self] _ in self?.onTap() }, for: .touchUpInside)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKCycleRow, traits) in
            row.applyLayout(reflowed: traits.preferredContentSizeCategory.isAccessibilityCategory)
        }
        applyLayout(reflowed: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
    }

    /// At accessibility sizes the value drops below the title, left-aligned.
    private func applyLayout(reflowed: Bool) {
        isReflowed = reflowed
        rowStack.axis = reflowed ? .vertical : .horizontal
        rowStack.alignment = reflowed ? .leading : .fill
        valueLabel.textAlignment = reflowed ? .left : .right
        valueLabel.numberOfLines = reflowed ? 0 : 1
        titleLabel.numberOfLines = reflowed ? 0 : 1
        spacer.isHidden = reflowed
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(value: String) {
        valueLabel.text = value
        accessibilityLabel = "\(titleLabel.text ?? ""), \(value)"
        accessibilityHint = YKText("Changes the filter")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }
}

// MARK: - Chapter settings

@MainActor
final class YKChapterSettingsSheet: YKDetailSheet {
    private var flags: YKChapterFlags
    private let defaults: YKChapterDefaults
    private let availableScanlators: [String]
    private let onApply: (YKChapterFlags) -> Void
    private let onSetDefault: (_ flags: YKChapterFlags, _ applyToLibrary: Bool) -> Void

    private let pills = YKPills(titles: [
        YKText("Filter", key: "action_filter"),
        YKText("Sort", key: "action_sort"),
        YKText("Display", key: "action_display"),
    ])
    private let content = UIStackView()
    private weak var menuButton: YKIconButton?

    init(flags: YKChapterFlags, defaults: YKChapterDefaults, availableScanlators: [String],
         onApply: @escaping (YKChapterFlags) -> Void,
         onSetDefault: @escaping (_ flags: YKChapterFlags, _ applyToLibrary: Bool) -> Void) {
        self.flags = flags
        self.defaults = defaults
        self.availableScanlators = availableScanlators
        self.onApply = onApply
        self.onSetDefault = onSetDefault
        super.init(title: YKText("Chapter settings", key: "chapter_settings"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        pills.onSelect = { [weak self] index in
            self?.pills.selectedIndex = index
            self?.rebuild()
        }
        add(pills)
        content.axis = .vertical
        content.spacing = YKSpace.sm
        add(content)

        let menu = addHeaderButton(
            symbol: "ellipsis", label: YKText("Chapter settings menu"),
            identifier: "chapter.menu") { [weak self] in self?.showHeaderMenu() }
        menuButton = menu
        rebuild()
    }

    private func rebuild() {
        for view in content.arrangedSubviews { view.removeFromSuperview() }
        switch pills.selectedIndex {
        case 0: buildFilter()
        case 1: buildSort()
        default: buildDisplay()
        }
        contentDidChange()
    }

    /// Live apply: every change writes at once and the sheet stays open. There is no Apply button.
    private func apply() {
        onApply(flags)
    }

    /// Set as default and Reset stay disabled until the flags differ from the defaults.
    private var isChanged: Bool {
        var current = flags
        current.excludedScanlators = []
        return current != defaults.flags
    }

    private func showHeaderMenu() {
        guard let anchor = menuButton else { return }
        YKMenu.present([
            YKMenuItem(YKText("Set as default", key: "set_chapter_settings_as_default"),
                       icon: UIImage(systemName: "pin"), isEnabled: isChanged) { [weak self] in
                self?.askSetDefault()
            },
            YKMenuItem(YKText("Reset", key: "action_reset"),
                       icon: UIImage(systemName: "arrow.counterclockwise"), isEnabled: isChanged) { [weak self] in
                guard let self else { return }
                self.flags = self.defaults.flags
                self.apply()
                self.rebuild()
            },
        ], from: anchor)
    }

    private func buildFilter() {
        let unread = YKCycleRow(title: flags.unread.rowTitle)
        unread.update(value: flags.unread.valueTitle)
        unread.onTap = { [weak self, weak unread] in
            guard let self else { return }
            self.flags.unread = self.flags.unread.next
            unread?.update(value: self.flags.unread.valueTitle)
            self.apply()
        }
        let bookmarked = YKCycleRow(title: flags.bookmarked.rowTitle)
        bookmarked.update(value: flags.bookmarked.valueTitle)
        bookmarked.onTap = { [weak self, weak bookmarked] in
            guard let self else { return }
            self.flags.bookmarked = self.flags.bookmarked.next
            bookmarked?.update(value: self.flags.bookmarked.valueTitle)
            self.apply()
        }
        let downloaded = YKCycleRow(title: flags.downloaded.rowTitle)
        downloaded.update(value: flags.downloaded.valueTitle)
        downloaded.onTap = { [weak self, weak downloaded] in
            guard let self else { return }
            self.flags.downloaded = self.flags.downloaded.next
            downloaded?.update(value: self.flags.downloaded.valueTitle)
            self.apply()
        }
        let hidden = flags.excludedScanlators.count
        let scanlators = makeRow(
            title: YKText("Scanlator", key: "scanlator"),
            value: hidden == 0 ? YKText("All") : "\(hidden) " + YKText("hidden"),
            symbol: "person.2") { [weak self] in
            guard let self else { return }
            let sheet = YKScanlatorSheet(
                scanlators: self.availableScanlators,
                excluded: self.flags.excludedScanlators) { excluded in
                self.flags.excludedScanlators = excluded
                self.apply()
                self.rebuild()
            }
            YKSheetController.present(sheet, from: self)
        }
        // Row order follows Mihon `ChapterSettingsDialog.FilterPage`.
        for view in [downloaded, unread, bookmarked, scanlators] { content.addArrangedSubview(view) }
        if availableScanlators.isEmpty {
            let note = UILabel()
            note.text = YKText("This source reports no scanlators.")
            note.font = YKFont.caption(12)
            note.textColor = YKTokens.faint
            content.addArrangedSubview(note)
        }
    }

    private func buildSort() {
        for sort in YKChapterSort.allCases {
            let selected = flags.sort == sort
            // Mihon marks the active sort with its direction; a second tap on it flips the direction.
            let title = selected ? sort.localizedTitle + " " + (flags.ascending ? "↑" : "↓") : sort.localizedTitle
            let row = YKChoiceRow(kind: .radio, title: title)
            row.isSelected = selected
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                if self.flags.sort == sort {
                    self.flags.ascending.toggle()
                } else {
                    // Mihon `awaitSetSortingModeOrFlipOrder`: a new type starts ascending.
                    self.flags.sort = sort
                    self.flags.ascending = true
                }
                self.apply()
                self.rebuild()
            }, for: .valueChanged)
            content.addArrangedSubview(row)
        }
    }

    /// Mihon `DisplayPage`: two choices, applied live.
    private func buildDisplay() {
        for display in YKChapterDisplay.allCases {
            let selected = flags.display == display
            let row = YKChoiceRow(kind: .radio, title: display.localizedTitle)
            row.isSelected = selected
            row.addAction(UIAction { [weak self] _ in
                guard let self, self.flags.display != display else { return }
                self.flags.display = display
                self.apply()
                self.rebuild()
            }, for: .valueChanged)
            content.addArrangedSubview(row)
        }
    }

    private func askSetDefault() {
        let current = flags
        YKAlert.present(
            title: YKText("Chapter settings", key: "chapter_settings"),
            message: YKText("Set as default") + "?",
            actions: [
                YKAlertAction(YKText("This title only")) { [weak self] in
                    self?.onSetDefault(current, false)
                    self?.dismissSheet()
                },
                YKAlertAction(YKText("Also apply to all entries in my library")) { [weak self] in
                    self?.onSetDefault(current, true)
                    self?.dismissSheet()
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }
}

// MARK: - Scanlators

@MainActor
final class YKScanlatorSheet: YKDetailSheet {
    private let scanlators: [String]
    private var included: Set<String>
    private let onApply: (Set<String>) -> Void

    init(scanlators: [String], excluded: Set<String>, onApply: @escaping (Set<String>) -> Void) {
        self.scanlators = scanlators
        included = Set(scanlators).subtracting(excluded)
        self.onApply = onApply
        super.init(title: YKText("Scanlator", key: "scanlator"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        if scanlators.isEmpty {
            let note = UILabel()
            note.text = YKText("This source reports no scanlators.")
            note.font = YKFont.body(14)
            note.textColor = YKTokens.textTertiary
            add(note)
        }
        for name in scanlators {
            let row = YKChoiceRow(kind: .check, title: name)
            row.isSelected = included.contains(name)
            row.addAction(UIAction { [weak self, weak row] _ in
                guard let self, let row else { return }
                if row.isSelected {
                    self.included.insert(name)
                } else {
                    self.included.remove(name)
                }
            }, for: .valueChanged)
            add(row)
        }
        let reset = Self.plainButton(YKText("Reset", key: "action_reset"))
        reset.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onApply([])
            self.dismissSheet()
        }, for: .touchUpInside)
        let apply = Self.filledButton(YKText("Apply"))
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let excluded = Set(self.scanlators).subtracting(self.included)
            self.onApply(excluded)
            self.dismissSheet()
        }, for: .touchUpInside)
        setFooter([reset, UIView(), apply])
    }
}

// MARK: - Release interval

@MainActor
final class YKIntervalSheet: YKDetailSheet {
    private let restrictionEnabled: Bool
    private let onSave: (Int?) -> Void
    private var isCustom: Bool
    private var days: Int
    private let toggle = YKToggle()
    private let daysLabel = UILabel()
    private let minus = YKIconButton(symbol: "minus", label: YKText("Fewer days"), identifier: "interval.minus") {}
    private let plus = YKIconButton(symbol: "plus", label: YKText("More days"), identifier: "interval.plus") {}
    private let controls = UIStackView()

    init(interval: Int?, restrictionEnabled: Bool, onSave: @escaping (Int?) -> Void) {
        isCustom = interval != nil
        days = interval ?? YKReleaseTiming.defaultIntervalDays
        self.restrictionEnabled = restrictionEnabled
        self.onSave = onSave
        super.init(title: YKText("Next update"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard restrictionEnabled else {
            let label = UILabel()
            label.text = YKText("Custom intervals need “Outside release period” in the library update restrictions. "
                + "Turn it on in Settings, Library update.")
            label.font = YKFont.body(14)
            label.textColor = YKTokens.textSecondary
            label.numberOfLines = 0
            add(label)
            return
        }
        let note = UILabel()
        note.text = YKText("Mihon checks a title on its own release rhythm. A custom interval uses your value instead.")
        note.font = YKFont.body(14)
        note.textColor = YKTokens.textSecondary
        note.numberOfLines = 0
        add(note)

        let toggleRow = UIView()
        let title = UILabel()
        title.text = YKText("Custom interval")
        title.font = YKFont.body(15)
        title.textColor = YKTokens.textPrimary
        toggle.isOn = isCustom
        toggle.accessibilityLabel = YKText("Custom interval")
        toggle.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.isCustom = self.toggle.isOn
            self.updateControls()
        }, for: .valueChanged)
        for view in [title, toggle] {
            view.translatesAutoresizingMaskIntoConstraints = false
            toggleRow.addSubview(view)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: toggleRow.leadingAnchor),
            title.centerYAnchor.constraint(equalTo: toggleRow.centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: toggleRow.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: toggleRow.centerYAnchor),
            toggleRow.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        add(toggleRow)

        daysLabel.font = YKFont.title(22, .semibold)
        daysLabel.textColor = YKTokens.textPrimary
        daysLabel.textAlignment = .center
        minus.isEnabled = false
        minus.addAction(UIAction { [weak self] _ in self?.step(-1) }, for: .touchUpInside)
        plus.addAction(UIAction { [weak self] _ in self?.step(1) }, for: .touchUpInside)
        controls.axis = .horizontal
        controls.alignment = .center
        controls.spacing = YKSpace.lg
        controls.addArrangedSubview(minus)
        controls.addArrangedSubview(daysLabel)
        controls.addArrangedSubview(plus)
        add(controls)
        addPrimaryButton(YKText("Save")) { [weak self] in
            guard let self else { return }
            self.onSave(self.isCustom ? self.days : nil)
            self.dismissSheet()
        }
        updateControls()
    }

    private func updateControls() {
        controls.isHidden = !isCustom
        daysLabel.text = days == 1 ? "1 day" : "\(days) days"
        minus.isEnabled = isCustom && days > 1
        plus.isEnabled = isCustom && days < YKReleaseTiming.maximumIntervalDays
        minus.alpha = minus.isEnabled ? 1 : 0.35
        plus.alpha = plus.isEnabled ? 1 : 0.35
        contentDidChange()
    }

    private func step(_ delta: Int) {
        days = min(max(days + delta, 1), YKReleaseTiming.maximumIntervalDays)
        updateDaysLabel()
    }

    private func updateDaysLabel() {
        daysLabel.text = days == 1 ? "1 day" : "\(days) days"
        minus.isEnabled = days > 1
        plus.isEnabled = days < YKReleaseTiming.maximumIntervalDays
        minus.alpha = minus.isEnabled ? 1 : 0.35
        plus.alpha = plus.isEnabled ? 1 : 0.35
    }
}

// MARK: - Categories

/// A category name with the 51 × 31 house toggle. The toggle carries the VoiceOver label.
@MainActor
final class YKCategoryToggleRow: UIView {
    let toggle = YKToggle()

    init(name: String, isOn: Bool) {
        super.init(frame: .zero)
        let label = UILabel()
        label.text = name
        label.font = YKFont.body(15)
        label.textColor = YKTokens.textPrimary
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.isAccessibilityElement = false
        toggle.isOn = isOn
        toggle.accessibilityLabel = name
        for view in [label, toggle] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            label.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -YKSpace.md),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// One toggle row per category, a gear to the manager, and one commit button.
/// `.add` commits the set while the caller adds the title to the library. `.edit` commits the set only.
@MainActor
final class YKCategoriesSheet: YKDetailSheet {
    enum Mode: Sendable, Equatable {
        case add
        case edit
    }

    private let mode: Mode
    private var categories: [YKCategory]
    private var selected: Set<String>
    private let loadCategories: @MainActor () async -> [YKCategory]
    private let makeManager: @MainActor () -> UIViewController?
    private let onCommit: @MainActor ([String]) -> Void

    private let rowStack = UIStackView()
    private let emptyLabel = UILabel()
    private lazy var commitButton = YKDetailSheet.filledButton("")
    private var hasAppeared = false

    init(mode: Mode, categories: [YKCategory], selected: [String],
         loadCategories: @escaping @MainActor () async -> [YKCategory],
         makeManager: @escaping @MainActor () -> UIViewController?,
         onCommit: @escaping @MainActor ([String]) -> Void) {
        self.mode = mode
        self.categories = categories.sorted { $0.order < $1.order }
        self.selected = Set(selected)
        self.loadCategories = loadCategories
        self.makeManager = makeManager
        self.onCommit = onCommit
        super.init(title: mode == .add ? YKText("Add manga to...") : YKText("Categories"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit
        addHeaderButton(symbol: "gearshape",
                        label: YKText("Edit categories", key: "action_edit_categories"),
                        identifier: "categories.manage") { [weak self] in self?.manage() }

        rowStack.axis = .vertical
        rowStack.spacing = YKSpace.sm
        add(rowStack)

        emptyLabel.text = YKText("You don't have any categories yet.")
        emptyLabel.font = YKFont.body(14)
        emptyLabel.textColor = YKTokens.textSecondary
        emptyLabel.numberOfLines = 0
        add(emptyLabel)

        let cancel = Self.plainButton(YKText("Cancel", key: "action_cancel"))
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        cancel.setContentHuggingPriority(.required, for: .horizontal)
        commitButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onCommit(self.tickedIDs)
            self.dismissSheet()
        }, for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [cancel, commitButton])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.alignment = .center
        setFooter([footer])

        rebuildRows()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard hasAppeared else {
            hasAppeared = true
            return
        }
        Task { [weak self] in
            guard let self else { return }
            let refreshed = await self.loadCategories()
            self.categories = refreshed.sorted { $0.order < $1.order }
            self.selected.formIntersection(Set(self.categories.map(\.id)))
            self.rebuildRows()
        }
    }

    private var tickedIDs: [String] {
        categories.map(\.id).filter { selected.contains($0) }
    }

    private func rebuildRows() {
        rowStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if mode == .edit {
            // Edit Category sets one category, so the rows are radios. The ticked set stays a set:
            // the write path below takes the single id the radios leave in it.
            var rows: [YKChoiceRow] = []
            for category in categories {
                let row = YKChoiceRow(kind: .radio, title: category.name)
                row.isSelected = selected.contains(category.id)
                row.addAction(UIAction { [weak self] _ in
                    guard let self else { return }
                    self.selected = [category.id]
                    for other in rows { other.isSelected = other === row }
                    self.updateCommitTitle()
                }, for: .touchUpInside)
                rows.append(row)
                rowStack.addArrangedSubview(row)
            }
        } else {
            for category in categories {
                let row = YKCategoryToggleRow(name: category.name, isOn: selected.contains(category.id))
                row.toggle.addAction(UIAction { [weak self, weak row] _ in
                    guard let self, let row else { return }
                    if row.toggle.isOn {
                        self.selected.insert(category.id)
                    } else {
                        self.selected.remove(category.id)
                    }
                    self.updateCommitTitle()
                }, for: .valueChanged)
                rowStack.addArrangedSubview(row)
            }
        }
        rowStack.isHidden = categories.isEmpty
        emptyLabel.isHidden = !categories.isEmpty
        updateCommitTitle()
        contentDidChange()
    }

    private func updateCommitTitle() {
        let title: String
        switch mode {
        case .edit:
            title = YKText("Save", key: "action_save")
        case .add:
            let ticked = tickedIDs
            switch ticked.count {
            case 0:
                title = YKText("Add to default category")
            case 1:
                title = YKText("Add to") + " " + (categories.first { $0.id == ticked[0] }?.name ?? "")
            default:
                title = YKText("Add to") + " \(ticked.count) " + YKText("categories")
            }
        }
        commitButton.configuration?.title = title
        commitButton.accessibilityLabel = title
    }

    private func manage() {
        guard presentedViewController == nil, let controller = makeManager() else { return }
        controller.modalPresentationStyle = .fullScreen
        present(controller, animated: true)
    }
}

// MARK: - Cover

@MainActor
final class YKCoverSheet: YKDetailSheet, PHPickerViewControllerDelegate {
    private let context: YKAppContext
    private let manga: YKManga
    private let image: UIImage?
    private let hasCustomCover: Bool
    private let onChanged: () -> Void
    private let imageView = UIImageView()
    private let statusLabel = UILabel()

    init(context: YKAppContext, manga: YKManga, image: UIImage?, hasCustomCover: Bool,
         onChanged: @escaping () -> Void) {
        self.context = context
        self.manga = manga
        self.image = image
        self.hasCustomCover = hasCustomCover
        self.onChanged = onChanged
        super.init(title: YKText("Cover"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit
        imageView.image = image ?? UIImage(systemName: "photo")
        if image == nil {
            imageView.tintColor = YKTokens.textTertiary
            imageView.contentMode = .center
        } else {
            imageView.contentMode = .scaleAspectFit
        }
        imageView.backgroundColor = YKTokens.surface
        imageView.layer.cornerRadius = YKRadius.card
        imageView.clipsToBounds = true
        imageView.accessibilityLabel = YKText("Cover") + ": " + manga.title
        // Height follows the cover's aspect at a nominal sheet width, clamped to the old box.
        let coverHeight: CGFloat = image.map { cover in
            guard cover.size.width > 0 else { return 320 }
            return min(320, max(160, 350 * cover.size.height / cover.size.width))
        } ?? 200
        imageView.heightAnchor.constraint(equalToConstant: coverHeight).isActive = true
        imageView.isUserInteractionEnabled = true
        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityHint = YKText("Opens the full cover")
        // Komikku's panorama cover: a tap on the art opens the whole image, pinch to zoom.
        imageView.addGestureRecognizer(UITapGestureRecognizer(
            target: self, action: #selector(openFullCover)))
        add(imageView)

        statusLabel.font = YKFont.caption(12)
        statusLabel.textColor = YKTokens.textTertiary
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        add(statusLabel)

        add(makeRow(title: YKText("Save to Files"), value: nil, symbol: "square.and.arrow.down") { [weak self] in
            self?.saveToFiles()
        })
        add(makeRow(title: YKText("Share", key: "action_share"), value: nil, symbol: "square.and.arrow.up") { [weak self] in
            self?.shareCover()
        })
        add(makeRow(title: YKText("Custom cover"), value: nil, symbol: "photo") { [weak self] in
            self?.pickCustomCover()
        })
        if hasCustomCover {
            add(makeRow(title: YKText("Remove custom cover"), value: nil, symbol: "trash", destructive: true) { [weak self] in
                self?.confirmRemoveCustomCover()
            })
        }
        if image == nil {
            statusLabel.text = YKText("The source returned no cover. Choose one from Photos.")
            statusLabel.isHidden = false
        }
        setFooter([])
    }

    @objc private func openFullCover() {
        guard let image else { return }
        present(YKCoverViewerController(image: image, caption: manga.title), animated: true)
    }

    private func show(_ message: String) {
        statusLabel.text = message
        statusLabel.isHidden = false
        contentDidChange()
    }

    private func coverData() async -> Data? {
        if let custom = context.images.customCoverURL(mangaID: manga.id),
           let data = try? Data(contentsOf: custom) {
            return data
        }
        if let image, let data = image.jpegData(compressionQuality: 0.95) {
            return data
        }
        guard let url = manga.thumbnailURL else { return nil }
        guard let loaded = try? await context.images.image(sourceID: manga.sourceID, url: url, kind: .cover),
              let data = loaded.jpegData(compressionQuality: 0.95) else { return nil }
        return data
    }

    /// Both actions write a real file first; the OS picker and the share sheet own the rest.
    private func coverFile() async -> URL? {
        guard let data = await coverData() else {
            show("There is no cover image to save.")
            return nil
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("YKCoverExport", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("cover-\(UUID().uuidString).jpg")
        do {
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            show("Cannot write the cover file. \(error.localizedDescription)")
            return nil
        }
    }

    private func saveToFiles() {
        Task {
            guard let file = await coverFile() else { return }
            let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
            present(picker, animated: true)
        }
    }

    private func shareCover() {
        Task {
            guard let file = await coverFile() else { return }
            let controller = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            controller.popoverPresentationController?.sourceView = imageView
            controller.popoverPresentationController?.sourceRect = imageView.bounds
            present(controller, animated: true)
        }
    }

    private func pickCustomCover() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { return }
        provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] url, error in
            guard let self else { return }
            Task { @MainActor in
                guard let url else {
                    self.show("Cannot read that image. \(error?.localizedDescription ?? "")")
                    return
                }
                let copy = FileManager.default.temporaryDirectory
                    .appendingPathComponent("custom-cover-\(UUID().uuidString).img")
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                    try await self.context.images.setCustomCover(mangaID: self.manga.id, sourceURL: copy)
                    try? FileManager.default.removeItem(at: copy)
                    self.onChanged()
                    self.dismissSheet()
                } catch {
                    self.show("Cannot set the cover. \(error.localizedDescription)")
                }
            }
        }
    }

    private func confirmRemoveCustomCover() {
        YKAlert.present(
            title: YKText("Remove custom cover"),
            message: YKText("The source cover shows again."),
            actions: [
                YKAlertAction(YKText("Remove"), style: .destructive) { [weak self] in
                    guard let self else { return }
                    Task {
                        do {
                            try await self.context.images.removeCustomCover(mangaID: self.manga.id)
                            self.onChanged()
                            self.dismissSheet()
                        } catch {
                            self.show("Cannot remove the cover. \(error.localizedDescription)")
                        }
                    }
                },
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
            ],
            from: view)
    }
}


// MARK: - In-app web view

/// The in-app browser sheet of the detail: the source's public page, a reload button and a close button.
/// It shares no cookies or headers with the engine and injects no script, so a login or a challenge
/// stays exactly as the site serves it.
@MainActor
final class YKWebSheet: YKSheetController, WKNavigationDelegate {
    private let address: URL
    private let pageTitle: String
    private let webView: WKWebView
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let headerRow = UIStackView()
    private var stateView: YKEmptyStateView?

    init(title: String, url: URL) {
        address = url
        pageTitle = title
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.surface

        let titleLabel = UILabel()
        titleLabel.text = pageTitle
        titleLabel.font = YKFont.title(20, .semibold)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits = .header
        let reload = YKIconButton(symbol: "arrow.clockwise", label: YKText("Reload", key: "action_retry"),
                                  identifier: "web.reload") { [weak self] in self?.load() }
        let close = YKIconButton(symbol: "xmark", label: YKText("Close"),
                                 identifier: "web.close") { [weak self] in self?.dismissSheet() }
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = YKSpace.xs
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(UIView())
        headerRow.addArrangedSubview(reload)
        headerRow.addArrangedSubview(close)
        stack.addArrangedSubview(headerRow)

        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.scrollView.disableOverscroll()
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: YKSpace.md),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            webView.bottomAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSheetController.bottomPadding),
            spinner.centerXAnchor.constraint(equalTo: webView.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: webView.centerYAnchor),
        ])
        load()
    }

    private func load() {
        guard let scheme = address.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            showError(YKText("This source has no public website."))
            return
        }
        spinner.startAnimating()
        webView.load(URLRequest(url: address))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        handle(error)
    }

    private func handle(_ error: Error) {
        spinner.stopAnimating()
        // A cancelled navigation is a new load replacing an old one, not a failure.
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        showError(error.localizedDescription)
    }

    private func showError(_ message: String) {
        spinner.stopAnimating()
        webView.isHidden = true
        stateView?.removeFromSuperview()
        let state = YKEmptyStateView(
            symbol: "exclamationmark.triangle",
            title: YKText("The page did not load"),
            body: message,
            actionTitle: YKText("Retry", key: "action_retry")) { [weak self] in
            self?.stateView?.removeFromSuperview()
            self?.stateView = nil
            self?.webView.isHidden = false
            self?.load()
        }
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            state.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: YKSpace.xl),
            state.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor,
                                          constant: -YKSheetController.bottomPadding),
        ])
        stateView = state
    }
}

// MARK: - Localized chapter control labels

@MainActor
extension YKChapterUnreadFilter {
    var rowTitle: String { YKText("Unread", key: "action_filter_unread") }
    var valueTitle: String {
        switch self {
        case .all: YKText("All")
        case .unreadOnly: YKText("Unread", key: "action_filter_unread")
        case .readOnly: YKText("Read")
        }
    }
}

@MainActor
extension YKChapterDownloadFilter {
    var rowTitle: String { YKText("Downloaded", key: "label_downloaded") }
    var valueTitle: String {
        switch self {
        case .all: YKText("All")
        case .downloadedOnly: YKText("Downloaded", key: "label_downloaded")
        case .notDownloadedOnly: YKText("Not downloaded")
        }
    }
}

@MainActor
extension YKChapterBookmarkFilter {
    var rowTitle: String { YKText("Bookmarked", key: "action_filter_bookmarked") }
    var valueTitle: String {
        switch self {
        case .all: YKText("All")
        case .bookmarkedOnly: YKText("Bookmarked", key: "action_filter_bookmarked")
        case .notBookmarkedOnly: YKText("Not bookmarked")
        }
    }
}

@MainActor
extension YKChapterSort {
    var localizedTitle: String {
        switch self {
        case .source: YKText("By source", key: "sort_by_source")
        case .number: YKText("By chapter number", key: "sort_by_number")
        case .uploadDate: YKText("By upload date", key: "sort_by_upload_date")
        case .alphabet: YKText("By name")
        }
    }
}

@MainActor
extension YKChapterDisplay {
    var localizedTitle: String {
        switch self {
        case .name: YKText("Source title", key: "show_title")
        case .number: YKText("Chapter number", key: "show_chapter_number")
        }
    }
}

@MainActor
extension YKChapterSwipeAction {
    var localizedTitle: String {
        switch self {
        case .toggleRead: YKText("Toggle read")
        case .toggleBookmark: YKText("Toggle bookmark")
        case .download: YKText("Download", key: "action_download")
        case .disabled: YKText("Disabled")
        }
    }
}
