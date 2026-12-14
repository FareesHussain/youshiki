import UIKit

/// Customize tabs: show or hide a tab, move it, and turn the tab labels on or off.
/// Every change writes `visible_tab_ids` / `tab_labels` and reaches the shell at once, so no screen reloads.
/// Library and More stay visible: their toggle is off and a one-line reason says why.
@MainActor
final class YKCustomizeTabsSheet: YKSheetController {
    private let shell: YKTabShell
    private let preferences: YKPreferences
    private let allIDs: [String]
    private let rowsStack = UIStackView()
    private var rows: [YKCustomizeTabRow] = []
    private var visible: Set<String>
    private var showsLabels: Bool

    init(shell: YKTabShell, preferences: YKPreferences) {
        self.shell = shell
        self.preferences = preferences
        let ids = shell.tabInfos.map(\.id)
        allIDs = ids
        visible = YKTabConfig.visibleIDs(
            stored: preferences.strings(YKPref.visibleTabIDs),
            allIDs: ids,
            required: YKTabConfig.requiredIDs)
        showsLabels = preferences.bool(YKPref.tabLabels, default: true)
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(makeHeader())

        let labelsRow = YKSettingRow(
            symbol: "character",
            title: YKText("Show labels"),
            subtitle: YKText("Show the name below each tab icon"),
            accessory: .toggle,
            identifier: "customize.labels"
        )
        labelsRow.setOn(showsLabels)
        labelsRow.onActivate = { [weak self, weak labelsRow] in
            guard let self, let labelsRow else { return }
            self.showsLabels = labelsRow.isOn
            self.apply()
        }
        stack.addArrangedSubview(labelsRow)

        rowsStack.axis = .vertical
        rowsStack.spacing = YKSpace.sm
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(rowsStack)

        let infos = shell.tabInfos
        let titles = Dictionary(uniqueKeysWithValues: infos.map { ($0.id, $0.title) })
        let order = YKTabConfig.rowOrder(
            stored: preferences.strings(YKPref.visibleTabIDs),
            allIDs: allIDs,
            required: YKTabConfig.requiredIDs)
        for id in order {
            guard let title = titles[id] else { continue }
            let row = YKCustomizeTabRow(
                tabID: id,
                title: title,
                canHide: !YKTabConfig.requiredIDs.contains(id))
            row.toggle.setOn(visible.contains(id), animated: false)
            row.onToggle = { [weak self, weak row] shown in self?.setVisible(shown, row: row) }
            row.onMove = { [weak self, weak row] offset in self?.move(row, by: offset) }
            rows.append(row)
            rowsStack.addArrangedSubview(row)
        }
        updateMoveButtons()
        contentDidChange()
    }

    // MARK: - Header

    private func makeHeader() -> UIView {
        YKSheetHeader(
            title: YKText("Customize tabs"),
            trailingTitle: YKText("Reset"),
            trailingLabel: YKText("Reset the tab order and labels"),
            onTrailing: { [weak self] in self?.resetConfiguration() }
        ) { [weak self] in self?.dismissSheet() }
    }

    /// Tachimanga has the same Reset on this screen. It asks once and names what it overwrites.
    private func resetConfiguration() {
        YKAlert.present(
            title: YKText("Reset the tabs?"),
            message: YKText("This shows all five tabs in the default order and turns the tab labels back on. No other setting changes."),
            actions: [
                YKAlertAction(YKText("Cancel"), style: .cancel),
                YKAlertAction(YKText("Reset"), style: .destructive) { [weak self] in
                    guard let self else { return }
                    self.preferences.set([], for: YKPref.visibleTabIDs)
                    self.preferences.set(true, for: YKPref.tabLabels)
                    self.dismissSheet()
                },
            ],
            from: view
        )
    }

    // MARK: - Changes

    private func setVisible(_ shown: Bool, row: YKCustomizeTabRow?) {
        guard let row else { return }
        guard shown || !YKTabConfig.requiredIDs.contains(row.tabID) else {
            row.toggle.setOn(true, animated: true)
            return
        }
        if shown {
            visible.insert(row.tabID)
        } else {
            visible.remove(row.tabID)
        }
        reorderRows()
        apply()
        UIAccessibility.post(
            notification: .announcement,
            argument: "\(row.title) \(YKText(shown ? "shown" : "hidden"))")
    }

    private func move(_ row: YKCustomizeTabRow?, by offset: Int) {
        guard let row, let index = rows.firstIndex(where: { $0 === row }) else { return }
        let target = index + offset
        let shownCount = rows.filter { visible.contains($0.tabID) }.count
        let range = visible.contains(row.tabID) ? 0..<shownCount : shownCount..<rows.count
        guard range.contains(target) else { return }
        rows.swapAt(index, target)
        reorderRows()
        apply()
        UIAccessibility.post(
            notification: .announcement,
            argument: "\(row.title), \(target + 1) \(YKText("of")) \(rows.count)")
    }

    /// Shown rows stay first, so the bar order and the row order agree. Hidden rows follow.
    private func reorderRows() {
        rows = rows.filter { visible.contains($0.tabID) } + rows.filter { !visible.contains($0.tabID) }
        for view in rows { view.removeFromSuperview() }
        for view in rows { rowsStack.addArrangedSubview(view) }
        updateMoveButtons()
    }

    private func updateMoveButtons() {
        let shownCount = rows.filter { visible.contains($0.tabID) }.count
        for (index, row) in rows.enumerated() {
            if visible.contains(row.tabID) {
                row.setMoveEnabled(up: index > 0, down: index < shownCount - 1)
            } else {
                // ponytail: The bar stores only shown ids, so a hidden row's order is session-only.
                row.setMoveEnabled(up: index > shownCount, down: index < rows.count - 1)
            }
        }
    }

    /// Writes only a changed value, then applies the whole working order to the shell.
    private func apply() {
        let order = rows.map(\.tabID)
        let visibleOrder = order.filter { visible.contains($0) }
        let stored = preferences.strings(YKPref.visibleTabIDs)
        let storedOrder = YKTabConfig.visibleOrder(
            stored: stored, allIDs: allIDs, required: YKTabConfig.requiredIDs)
        if storedOrder != visibleOrder {
            preferences.set(visibleOrder, for: YKPref.visibleTabIDs)
        }
        if preferences.bool(YKPref.tabLabels, default: true) != showsLabels {
            preferences.set(showsLabels, for: YKPref.tabLabels)
        }
        shell.setTabConfiguration(order: order, visible: visible, showsLabels: showsLabels)
    }
}

// MARK: - Row

/// One tab: its real name, a show/hide toggle and two reorder buttons.
@MainActor
private final class YKCustomizeTabRow: UIView {
    let tabID: String
    let title: String
    let toggle = YKToggle()
    private let titleLabel = UILabel()
    private let reasonLabel = UILabel()
    private var upButton: YKIconButton!
    private var downButton: YKIconButton!

    var onToggle: ((Bool) -> Void)?
    var onMove: ((Int) -> Void)?

    init(tabID: String, title: String, canHide: Bool) {
        self.tabID = tabID
        self.title = title
        super.init(frame: .zero)
        backgroundColor = .clear

        titleLabel.text = title
        titleLabel.font = YKFont.body(17, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        reasonLabel.text = YKText("Always shown")
        reasonLabel.font = YKFont.body(15)
        reasonLabel.adjustsFontForContentSizeCategory = true
        reasonLabel.textColor = YKTokens.textSecondary
        reasonLabel.numberOfLines = 1
        reasonLabel.isHidden = canHide
        reasonLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let texts = UIStackView(arrangedSubviews: [titleLabel, reasonLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.setContentHuggingPriority(.defaultLow, for: .horizontal)
        texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        toggle.accessibilityLabel = "\(YKText("Show")) \(title)"
        toggle.setOn(true, animated: false)
        toggle.isEnabled = canHide
        if !canHide { toggle.accessibilityTraits.insert(.notEnabled) }
        toggle.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onToggle?(self.toggle.isOn)
        }, for: .valueChanged)

        upButton = YKIconButton(
            symbol: "chevron.up", label: "\(title), \(YKText("Move up"))",
            identifier: "customize.up.\(tabID)"
        ) { [weak self] in self?.onMove?(-1) }
        downButton = YKIconButton(
            symbol: "chevron.down", label: "\(title), \(YKText("Move down"))",
            identifier: "customize.down.\(tabID)"
        ) { [weak self] in self?.onMove?(1) }

        let content = UIStackView(arrangedSubviews: [texts, toggle, upButton, downButton] as [UIView])
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = YKSpace.sm
        content.isLayoutMarginsRelativeArrangement = true
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: YKSpace.sm, leading: YKSpace.screen, bottom: YKSpace.sm, trailing: YKSpace.screen)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setMoveEnabled(up: Bool, down: Bool) {
        set(upButton, enabled: up)
        set(downButton, enabled: down)
    }

    private func set(_ button: YKIconButton, enabled: Bool) {
        button.isEnabled = enabled
        button.alpha = enabled ? 1 : 0.4
        if enabled {
            button.accessibilityTraits.remove(.notEnabled)
        } else {
            button.accessibilityTraits.insert(.notEnabled)
        }
    }
}
