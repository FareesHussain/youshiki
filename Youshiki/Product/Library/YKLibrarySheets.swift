import UIKit

// MARK: - Settings result

struct YKLibrarySettingsResult {
    var mode: YKLibraryDisplayMode
    var portraitColumns: Int
    var landscapeColumns: Int
    var sort: YKLibrarySort
    var reseedRandom: Bool
    var unreadBadge: Bool
    var downloadBadge: Bool
    var localBadge: Bool
    var languageBadge: Bool
    var continueReading: Bool
    var categoryTabs: Bool
    var numberOfItems: Bool
    var filters: YKLibraryFilterState
    var trackerStates: [Int: YKLibraryTriState]
    var grouping: YKLibraryGroupMode
}

/// Filter, sort and display tabs in one edge-attached sheet. Every control commits at
/// once: there is no Apply button, and each tab body scrolls so the last row is reachable.
@MainActor
final class YKLibrarySettingsSheet: YKSheetController {
    /// Tachimanga order: Filter, Sort, Display in one row.
    enum Tab: Int, CaseIterable {
        case filter, sort, display, group
    }

    private func title(for tab: Tab) -> String {
        switch tab {
        case .filter: YKText("Filter", key: "action_filter")
        case .sort: YKText("Sort", key: "action_sort")
        case .display: YKText("Display", key: "action_display")
        case .group: YKText("Group", key: "group")
        }
    }

    /// Runs after every change, with the whole state. The screen behind applies it in place.
    var onChange: ((YKLibrarySettingsResult) -> Void)?
    /// Saves the current sort as the default sort.
    var onSetDefaultSort: ((YKLibrarySort) -> Void)?
    var onDismiss: (() -> Void)?

    private let isLandscape: Bool
    private let trackers: [(id: Int, name: String)]
    private let skipOutsideReleasePeriod: Bool
    private let sources: [(id: String, name: String)]
    /// Every tag in the library, in owner order.
    private let tags: [String]
    /// Every category, for the Categories filter.
    private let categories: [YKLibraryCategoryInfo]
    /// Opens the category manager. The sheet dismisses itself first.
    var onEditCategories: (() -> Void)?
    private var mode: YKLibraryDisplayMode
    private var portraitColumns: Int
    private var landscapeColumns: Int
    private var sort: YKLibrarySort
    private var defaultSort: YKLibrarySort
    private var unreadBadge: Bool
    private var downloadBadge: Bool
    private var localBadge: Bool
    private var languageBadge: Bool
    private var continueReading: Bool
    private var categoryTabs: Bool
    private var numberOfItems: Bool
    private var filters: YKLibraryFilterState
    private var trackerStates: [Int: YKLibraryTriState]
    private var grouping: YKLibraryGroupMode
    private var currentTab: Tab

    private let pageStack = UIStackView()

    init(mode: YKLibraryDisplayMode, portraitColumns: Int, landscapeColumns: Int, isLandscape: Bool,
         sort: YKLibrarySort, defaultSort: YKLibrarySort, unreadBadge: Bool, downloadBadge: Bool,
         localBadge: Bool, languageBadge: Bool, continueReading: Bool, categoryTabs: Bool,
         numberOfItems: Bool, filters: YKLibraryFilterState,
         trackers: [(id: Int, name: String)], trackerStates: [Int: YKLibraryTriState],
         sources: [(id: String, name: String)], tags: [String] = [],
         categories: [YKLibraryCategoryInfo] = [], grouping: YKLibraryGroupMode = .categories,
         skipOutsideReleasePeriod: Bool, initialTab: Tab) {
        self.mode = mode
        self.portraitColumns = portraitColumns
        self.landscapeColumns = landscapeColumns
        self.isLandscape = isLandscape
        self.sort = sort
        self.defaultSort = defaultSort
        self.unreadBadge = unreadBadge
        self.downloadBadge = downloadBadge
        self.localBadge = localBadge
        self.languageBadge = languageBadge
        self.continueReading = continueReading
        self.categoryTabs = categoryTabs
        self.numberOfItems = numberOfItems
        self.filters = filters
        self.trackers = trackers
        self.trackerStates = trackerStates
        self.sources = sources
        self.tags = tags
        self.categories = categories
        self.grouping = grouping
        self.skipOutsideReleasePeriod = skipOutsideReleasePeriod
        currentTab = initialTab
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()

        stack.spacing = YKSpace.base
        stack.addArrangedSubview(header(title: YKText("Library", key: "label_library")))
        // Mihon's LibrarySettingsDialog: a TabRow of Filter | Sort | Display, not capsules.
        let tabPills = YKPills(titles: Tab.allCases.map { title(for: $0) },
                               selectedIndex: currentTab.rawValue,
                               style: .tab)
        tabPills.onSelect = { [weak self] index in
            guard let self, let tab = Tab(rawValue: index) else { return }
            self.currentTab = tab
            self.rebuildPage()
        }
        stack.addArrangedSubview(pillHolder(tabPills))

        pageStack.axis = .vertical
        pageStack.spacing = YKSpace.sm
        stack.addArrangedSubview(pageStack)

        rebuildPage()
    }

    /// A pill row inside a fixed-height holder. In a sheet stack, a bare `YKPills`
    /// lays out but takes no touches, so the holder gives it a stable frame.
    private func pillHolder(_ pills: YKPills) -> UIView {
        let holder = UIView()
        holder.translatesAutoresizingMaskIntoConstraints = false
        pills.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(pills)
        NSLayoutConstraint.activate([
            pills.topAnchor.constraint(equalTo: holder.topAnchor),
            pills.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            pills.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            pills.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            holder.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget + 8),
        ])
        return holder
    }

    private func rebuildPage() {
        pageStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        switch currentTab {
        case .filter: buildFilterPage()
        case .sort: buildSortPage()
        case .display: buildDisplayPage()
        case .group: buildGroupPage()
        }
        contentDidChange()
    }

    /// The whole state after a change. `reseed` is true only for a tap on Random.
    private func emit(reseed: Bool = false) {
        onChange?(YKLibrarySettingsResult(
            mode: mode.offeredMode, portraitColumns: portraitColumns, landscapeColumns: landscapeColumns,
            sort: sort, reseedRandom: reseed,
            unreadBadge: unreadBadge, downloadBadge: downloadBadge,
            localBadge: localBadge, languageBadge: languageBadge,
            continueReading: continueReading, categoryTabs: categoryTabs,
            numberOfItems: numberOfItems, filters: filters, trackerStates: trackerStates,
            grouping: grouping))
    }

    // MARK: Group

    /// Komikku `GroupPage`: one radio row per group mode.
    private func buildGroupPage() {
        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Group", key: "group")))
        let modes: [YKLibraryGroupMode] = [.categories, .source, .status, .ungrouped]
        var rows: [YKChoiceRow] = []
        for mode in modes {
            let row = YKChoiceRow(kind: .radio, title: mode.title)
            row.isSelected = grouping == mode
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.grouping = mode
                rows.enumerated().forEach { $0.element.isSelected = modes[$0.offset] == mode }
                self.emit()
            }, for: .touchUpInside)
            pageStack.addArrangedSubview(row)
            rows.append(row)
        }
        pageStack.addArrangedSubview(YKLibrarySectionLabel(
            YKText("Tracking status", key: "tracking_status")))
        let note = UILabel()
        note.text = YKText("This app keeps no tracker status per entry, so a tracking group has nothing to read.",
                           key: "group_tracking_note")
        note.font = YKFont.caption(13)
        note.adjustsFontForContentSizeCategory = true
        note.textColor = YKTokens.textSecondary
        note.numberOfLines = 0
        pageStack.addArrangedSubview(note)
    }

    // MARK: Sort

    private func buildSortPage() {
        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Sort", key: "action_sort")))
        let keys = YKLibrarySortType.menuOrder.filter { $0 != .trackerMean || !trackers.isEmpty }
        for type in keys {
            let active = sort.type == type
            let row = YKChoiceRow(
                kind: .radio, title: type.title,
                description: active && type != .random ? directionText : nil)
            row.isSelected = active
            if active, type != .random { row.accessibilityValue = directionText }
            row.addAction(UIAction { [weak self] _ in self?.chooseSort(type) }, for: .touchUpInside)
            pageStack.addArrangedSubview(row)
        }

        let setDefault = YKLibraryActionButton(
            title: YKText("Set as default", key: "action_set_as_default"), filled: false)
        setDefault.isEnabled = sort != defaultSort
        setDefault.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.defaultSort = self.sort
            self.onSetDefaultSort?(self.sort)
            self.rebuildPage()
        }, for: .touchUpInside)
        let resetDefault = YKLibraryActionButton(
            title: YKText("Reset to default", key: "action_reset_to_default"), filled: false)
        resetDefault.isEnabled = sort != defaultSort
        resetDefault.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.sort = self.defaultSort
            self.emit()
            self.rebuildPage()
        }, for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [setDefault, resetDefault])
        buttons.axis = .horizontal
        buttons.spacing = YKSpace.sm
        buttons.distribution = .fillEqually
        pageStack.addArrangedSubview(buttons)
    }

    private var directionText: String {
        sort.ascending
            ? "↑ " + YKText("Ascending") : "↓ " + YKText("Descending")
    }

    /// A tap on the active key flips the direction; a different key keeps the direction.
    private func chooseSort(_ type: YKLibrarySortType) {
        sort = sort.clicking(type)
        emit(reseed: type == .random)
        rebuildPage()
    }

    // MARK: Display

    private func buildDisplayPage() {
        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Display mode")))

        // Mihon wraps the four mode chips onto a second line instead of scrolling one row.
        let modes = YKLibraryDisplayMode.offered
        let modeChips = modes.map { offered -> YKPillView in
            let chip = YKPillView(title: offered.title, style: .pill)
            chip.setSelected(offered == mode.offeredMode)
            chip.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.mode = offered
                self.emit()
                self.rebuildPage()
            }, for: .touchUpInside)
            return chip
        }
        pageStack.addArrangedSubview(YKWrapStack(views: modeChips))

        if mode.isGrid {
            let columns = isLandscape ? landscapeColumns : portraitColumns
            let value = columns == 0 ? YKText("Auto", key: "label_auto") : "\(columns)"
            let sizeRow = YKLibrarySettingRow(
                symbol: "square.grid.2x2", title: YKText("Items per row", key: "pref_library_columns"),
                subtitle: nil, value: value)
            sizeRow.onTap = { [weak self, weak sizeRow] in
                guard let self, let sizeRow else { return }
                let items = (0...10).map { number in
                    YKMenuItem(number == 0 ? YKText("Auto", key: "label_auto") : "\(number)",
                               isChecked: (self.isLandscape ? self.landscapeColumns : self.portraitColumns) == number) {
                        [weak self] in
                        guard let self else { return }
                        if self.isLandscape { self.landscapeColumns = number } else { self.portraitColumns = number }
                        self.emit()
                        self.rebuildPage()
                    }
                }
                YKMenu.present(items, from: sizeRow)
            }
            pageStack.addArrangedSubview(sizeRow)
        }

        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Overlay")))
        pageStack.addArrangedSubview(toggleRow(
            symbol: "arrow.down.circle", title: YKText("Downloaded chapters", key: "action_display_download_badge"),
            isOn: downloadBadge) { [weak self] on in self?.downloadBadge = on })
        pageStack.addArrangedSubview(toggleRow(
            symbol: "circle.dashed", title: YKText("Unread chapters", key: "action_display_unread_badge"),
            isOn: unreadBadge) { [weak self] on in self?.unreadBadge = on })
        pageStack.addArrangedSubview(toggleRow(
            symbol: "folder", title: YKText("Local source", key: "action_display_local_badge"),
            isOn: localBadge) { [weak self] on in self?.localBadge = on })
        pageStack.addArrangedSubview(toggleRow(
            symbol: "globe", title: YKText("Language", key: "action_display_language_badge"),
            isOn: languageBadge) { [weak self] on in self?.languageBadge = on })
        pageStack.addArrangedSubview(toggleRow(
            symbol: "play.circle", title: YKText("Continue reading button",
                                               key: "action_display_show_continue_reading_button"),
            isOn: continueReading) { [weak self] on in self?.continueReading = on })

        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Tabs", key: "tabs_header")))
        pageStack.addArrangedSubview(toggleRow(
            symbol: "rectangle.split.3x1", title: YKText("Show category tabs", key: "action_display_show_tabs"),
            isOn: categoryTabs) { [weak self] on in self?.categoryTabs = on })
        pageStack.addArrangedSubview(toggleRow(
            symbol: "number", title: YKText("Show number of items",
                                            key: "action_display_show_number_of_items"),
            isOn: numberOfItems) { [weak self] on in self?.numberOfItems = on })
    }

    // MARK: Filter

    private func presentCategoryFilter() {
        guard !categories.isEmpty else { return }
        let sheet = YKLibraryCategorySheet(
            categories: categories,
            states: categories.map { filters.categoryIDs.contains($0.id) ? .included : .disabled },
            headerTitle: YKText("Categories", key: "label_categories"),
            allowsExclusion: false)
        sheet.onConfirm = { [weak self] include, _ in
            guard let self else { return }
            self.filters.categoryIDs = Set(include)
            self.emit()
            self.rebuildPage()
        }
        sheet.onEditCategories = { [weak self] in
            self?.dismissSheet()
            self?.onEditCategories?()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func buildFilterPage() {
        pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Status", key: "action_filter")))
        let downloadedRow = triStateRow(
            YKText("Downloaded", key: "label_downloaded"),
            filters.downloadedOnly ? .included : filters.downloaded) { [weak self] state in
            self?.filters.downloaded = state
        }
        downloadedRow.isEnabled = !filters.downloadedOnly
        pageStack.addArrangedSubview(downloadedRow)
        pageStack.addArrangedSubview(triStateRow(
            YKText("Unread", key: "action_filter_unread"), filters.unread) { [weak self] state in
            self?.filters.unread = state
        })
        pageStack.addArrangedSubview(triStateRow(
            YKText("Started", key: "label_started"), filters.started) { [weak self] state in
            self?.filters.started = state
        })
        pageStack.addArrangedSubview(triStateRow(
            YKText("Bookmarked", key: "action_filter_bookmarked"), filters.bookmarked) { [weak self] state in
            self?.filters.bookmarked = state
        })
        pageStack.addArrangedSubview(triStateRow(
            YKText("Completed", key: "completed"), filters.completed) { [weak self] state in
            self?.filters.completed = state
        })
        // Komikku `isLewd`, a status filter in the same list.
        pageStack.addArrangedSubview(triStateRow(
            YKText("Lewd", key: "action_filter_lewd"), filters.lewd) { [weak self] state in
            self?.filters.lewd = state
        })

        let sourcesRow = YKLibrarySettingRow(
            symbol: "globe", title: YKText("Sources"), subtitle: nil, value: sourcesValue)
        sourcesRow.isEnabled = !sources.isEmpty
        sourcesRow.onTap = { [weak self] in self?.presentSources() }
        pageStack.addArrangedSubview(sourcesRow)

        // Komikku `CategoriesFilter`: the same tri-state rows as the category sheet.
        let categoryValue: String
        if filters.categoryIDs.isEmpty {
            categoryValue = YKText("All", key: "all")
        } else {
            categoryValue = "\(filters.categoryIDs.count)"
        }
        let categoriesRow = YKLibrarySettingRow(
            symbol: "tag", title: YKText("Categories", key: "label_categories"),
            subtitle: nil, value: categoryValue)
        categoriesRow.isEnabled = !categories.isEmpty
        categoriesRow.onTap = { [weak self] in self?.presentCategoryFilter() }
        pageStack.addArrangedSubview(categoriesRow)
        if !tags.isEmpty {
            pageStack.addArrangedSubview(YKLibrarySectionLabel(YKText("Tags")))
            // One tag at a time, with All to clear it: a chip row, not a dialog.
            let selectedTag = filters.tags.first.flatMap { tags.firstIndex(of: $0).map { $0 + 1 } }
            let pills = YKPills(titles: [YKText("All", key: "all")] + tags,
                                selectedIndex: selectedTag ?? 0)
            pills.onSelect = { [weak self] index in
                guard let self else { return }
                self.filters.tags = index == 0 ? [] : [self.tags[index - 1]]
                self.emit()
            }
            pageStack.addArrangedSubview(pillHolder(pills))
        }
        if skipOutsideReleasePeriod {
            pageStack.addArrangedSubview(triStateRow(
                YKText("Customized update frequency", key: "action_filter_interval_custom"),
                filters.intervalCustom) { [weak self] state in
                self?.filters.intervalCustom = state
            })
        }
        if !trackers.isEmpty {
            pageStack.addArrangedSubview(YKLibrarySectionLabel(
                YKText("Tracked", key: "action_filter_tracked")))
            for tracker in trackers {
                let state = trackerStates[tracker.id] ?? .disabled
                pageStack.addArrangedSubview(triStateRow(tracker.name, state) { [weak self] state in
                    self?.trackerStates[tracker.id] = state
                })
            }
        }
        let reset = YKLibraryActionButton(title: YKText("Reset", key: "action_reset"), filled: false)
        reset.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.filters = YKLibraryFilterState()
            self.trackerStates = self.trackerStates.mapValues { _ in .disabled }
            self.emit()
            self.rebuildPage()
        }, for: .touchUpInside)
        pageStack.addArrangedSubview(reset)
    }

    private var sourcesValue: String {
        filters.sourceIDs.isEmpty
            ? YKText("All", key: "all")
            : "\(filters.sourceIDs.count) / \(sources.count)"
    }

    /// The per-source dialog. Clear turns every source off; OK keeps the ones that are on.
    private func presentSources() {
        guard !sources.isEmpty, presentedViewController == nil else { return }
        // An empty filter means every source, so every toggle starts on.
        let current = filters.sourceIDs.isEmpty ? Set(sources.map(\.id)) : filters.sourceIDs
        let sheet = YKLibrarySourceSheet(sources: sources, selected: current)
        sheet.onConfirm = { [weak self] selected in
            guard let self else { return }
            self.filters.sourceIDs = selected
            self.emit()
            self.rebuildPage()
        }
        YKSheetController.present(sheet, from: self)
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        onDismiss?()
    }

    private func toggleRow(symbol: String, title: String, isOn: Bool,
                           onChange: @escaping (Bool) -> Void) -> YKLibrarySettingRow {
        let row = YKLibrarySettingRow(symbol: symbol, title: title, subtitle: nil, value: nil)
        let toggle = YKToggle()
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        toggle.addAction(UIAction { [weak self] _ in
            onChange(toggle.isOn)
            self?.emit()
        }, for: .valueChanged)
        row.setAccessory(toggle)
        return row
    }

    private func triStateRow(_ title: String, _ state: YKLibraryTriState,
                             onChange: @escaping (YKLibraryTriState) -> Void) -> YKLibraryTriStateRow {
        let row = YKLibraryTriStateRow(title: title, state: state)
        row.onChange = { [weak self, weak row] next in
            row?.triState = next
            onChange(next)
            self?.emit()
        }
        return row
    }
}

// MARK: - Source filter sheet

/// One toggle per library source, with Clear and OK. A source that is off is left out of the library.
@MainActor
final class YKLibrarySourceSheet: YKSheetController {
    /// Runs with the included source IDs. An empty set means every source.
    var onConfirm: ((Set<String>) -> Void)?

    private let sources: [(id: String, name: String)]
    private let selected: Set<String>
    private var rows: [(id: String, toggle: YKToggle)] = []
    private lazy var clear = YKLibraryActionButton(title: YKText("Clear", key: "action_clear"), filled: false)

    init(sources: [(id: String, name: String)], selected: Set<String>) {
        self.sources = sources
        self.selected = selected
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        stack.addArrangedSubview(header(title: YKText("Sources")))
        for source in sources {
            let setting = YKLibrarySettingRow(symbol: "globe", title: source.name,
                                              subtitle: nil, value: nil)
            let toggle = YKToggle()
            toggle.isOn = selected.contains(source.id)
            toggle.accessibilityLabel = source.name
            toggle.addAction(UIAction { [weak self] _ in self?.refreshClear() }, for: .valueChanged)
            setting.setAccessory(toggle)
            rows.append((source.id, toggle))
            stack.addArrangedSubview(setting)
        }
        clear.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            for row in self.rows { row.toggle.setOn(false, animated: true) }
            self.refreshClear()
        }, for: .touchUpInside)
        let ok = YKLibraryActionButton(title: YKText("OK", key: "action_ok"), filled: true)
        ok.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let included = Set(self.rows.filter { $0.toggle.isOn }.map(\.id))
            self.dismissSheet()
            self.onConfirm?(included)
        }, for: .touchUpInside)
        let footer = UIStackView(arrangedSubviews: [clear, ok])
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.distribution = .fillEqually
        setFooter([footer])
        refreshClear()
    }

    private func refreshClear() {
        clear.isEnabled = rows.contains { $0.toggle.isOn }
    }
}

// MARK: - Selection bar

/// The four bulk actions while a selection is active. It replaces the tab bar, which slides out.
@MainActor
final class YKLibrarySelectionBar: UIView {
    let categoriesButton = YKLibrarySelectionBar.button(symbol: "folder", label: "Categories")
    let readButton = YKLibrarySelectionBar.button(symbol: "checkmark.circle", label: "Mark as read")
    let unreadButton = YKLibrarySelectionBar.button(symbol: "circle", label: "Mark as unread")
    let moreButton = YKLibrarySelectionBar.button(symbol: "ellipsis", label: "More")

    override init(frame: CGRect) {
        super.init(frame: frame)
        categoriesButton.accessibilityLabel = YKText("Categories")
        readButton.accessibilityLabel = YKText("Mark as read", key: "action_mark_as_read")
        unreadButton.accessibilityLabel = YKText("Mark as unread", key: "action_mark_as_unread")
        moreButton.accessibilityLabel = YKText("More")
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        let stack = UIStackView(arrangedSubviews: [categoriesButton, readButton, unreadButton, moreButton])
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.sm),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.sm),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            heightAnchor.constraint(equalToConstant: 56),
        ])
        registerForTraitChanges([
            UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self,
        ]) { (bar: YKLibrarySelectionBar, _) in
            bar.layer.borderColor = YKTokens.separator.resolvedColor(with: bar.traitCollection).cgColor
        }
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var presented = false

    /// Springs up from 12 pt below rest; Reduce Motion fades instead. A repeat
    /// call with the current state is a no-op, so callers may invoke it freely.
    func setVisible(_ visible: Bool, animated: Bool = true) {
        guard visible != presented else { return }
        presented = visible
        if visible {
            isHidden = false
            if animated, window != nil {
                if YKMotion.reduceMotion {
                    transform = .identity
                    alpha = 0
                    UIView.animate(withDuration: YKMotion.quick, animations: { self.alpha = 1 })
                } else {
                    alpha = 0
                    transform = CGAffineTransform(translationX: 0, y: 12)
                    let animator = YKMotion.spring()
                    animator.addAnimations {
                        self.alpha = 1
                        self.transform = .identity
                    }
                    animator.startAnimation()
                }
            } else {
                alpha = 1
                transform = .identity
            }
        } else if animated, window != nil {
            if YKMotion.reduceMotion {
                UIView.animate(withDuration: YKMotion.quick, animations: { self.alpha = 0 }) { _ in
                    guard !self.presented else { return }
                    self.isHidden = true
                    self.alpha = 1
                }
            } else {
                let animator = YKMotion.spring()
                animator.addAnimations {
                    self.alpha = 0
                    self.transform = CGAffineTransform(translationX: 0, y: 12)
                }
                animator.addCompletion { _ in
                    guard !self.presented else { return }
                    self.isHidden = true
                    self.alpha = 1
                    self.transform = .identity
                }
                animator.startAnimation()
            }
        } else {
            isHidden = true
            alpha = 1
            transform = .identity
        }
    }

    private static func button(symbol: String, label: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.tintColor = YKTokens.textPrimary
        button.accessibilityLabel = label
        // The stack shares the width; the bar height gives every button its 44 pt target.
        button.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        return button
    }
}

// MARK: - Category selection sheet

@MainActor
final class YKLibraryCategorySheet: YKSheetController {
    var onConfirm: (([String], [String]) -> Void)?
    var onEditCategories: (() -> Void)?

    private let categories: [YKLibraryCategoryInfo]
    private var states: [YKLibraryTriState]
    private var rows: [YKLibraryTriStateRow] = []
    /// The sheet serves two callers: the category filter (a check only, as Komikku's filter is) and
    /// "add to categories" (a full tri-state).
    private let headerTitle: String
    private let allowsExclusion: Bool

    init(categories: [YKLibraryCategoryInfo], states: [YKLibraryTriState],
         headerTitle: String? = nil, allowsExclusion: Bool = true) {
        self.categories = categories
        self.states = states
        self.headerTitle = headerTitle ?? YKText("Set categories", key: "action_move_category")
        self.allowsExclusion = allowsExclusion
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(header(title: headerTitle))
        for (index, category) in categories.enumerated() {
            let state = states.indices.contains(index) ? states[index] : .disabled
            let row = YKLibraryTriStateRow(title: category.name, state: state)
            row.onChange = { [weak self, weak row] next in
                let state = (self?.allowsExclusion == false && next == .excluded) ? .disabled : next
                row?.triState = state
                self?.states[index] = state
            }
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        let edit = YKLibraryActionButton(title: YKText("Edit categories", key: "action_edit_categories"),
                                         filled: false)
        edit.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.dismissSheet()
            self.onEditCategories?()
        }, for: .touchUpInside)
        let cancel = YKLibraryActionButton(title: YKText("Cancel", key: "action_cancel"), filled: false)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let ok = YKLibraryActionButton(title: YKText("OK", key: "action_ok"), filled: true)
        ok.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let include = zip(self.categories, self.states).filter { $0.1 == .included }.map { $0.0.id }
            let exclude = zip(self.categories, self.states).filter { $0.1 != .included }.map { $0.0.id }
            self.dismissSheet()
            self.onConfirm?(include, exclude)
        }, for: .touchUpInside)
        let actions = UIStackView(arrangedSubviews: [edit, UIView(), cancel, ok])
        actions.axis = .horizontal
        actions.spacing = YKSpace.sm
        setFooter([actions])
    }
}

// MARK: - Remove sheet

@MainActor
final class YKLibraryRemoveSheet: YKSheetController {
    var onConfirm: ((Bool, Bool) -> Void)?

    private let containsLocal: Bool
    private lazy var libraryRow = YKChoiceRow(kind: .check,
        title: YKText("From library", key: "manga_from_library"))
    private lazy var downloadRow = YKChoiceRow(kind: .check,
        title: YKText("Downloaded chapters", key: "downloaded_chapters"))
    private lazy var remove = YKLibraryActionButton(title: YKText("Remove", key: "action_remove"), filled: true)

    init(containsLocal: Bool) {
        self.containsLocal = containsLocal
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(header(title: YKText("Remove", key: "action_remove")))
        libraryRow.addTarget(self, action: #selector(changed), for: .valueChanged)
        stack.addArrangedSubview(libraryRow)
        if !containsLocal {
            downloadRow.addTarget(self, action: #selector(changed), for: .valueChanged)
            stack.addArrangedSubview(downloadRow)
        }
        let cancel = YKLibraryActionButton(title: YKText("Cancel", key: "action_cancel"), filled: false)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        remove.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let library = self.libraryRow.isSelected
            let downloads = !self.containsLocal && self.downloadRow.isSelected
            self.dismissSheet()
            self.onConfirm?(library, downloads)
        }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [cancel, remove])
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.distribution = .fillEqually
        setFooter([row])
        changed()
    }

    @objc private func changed() {
        remove.isEnabled = libraryRow.isSelected || (!containsLocal && downloadRow.isSelected)
    }
}

// MARK: - Category name sheet

@MainActor
final class YKLibraryCategoryNameSheet: YKSheetController {
    var onSubmit: ((String) -> Void)?

    private let existing: [String]
    private let renaming: String?
    private let submitTitle: String
    private let field = UITextField()
    private let errorLabel = UILabel()
    private lazy var submit = YKLibraryActionButton(title: submitTitle, filled: true)

    init(title: String, initial: String?, existing: [String], submitTitle: String) {
        self.existing = existing
        renaming = initial
        self.submitTitle = submitTitle
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        stack.addArrangedSubview(header(title: title ?? YKText("Add category", key: "action_add_category")))
        field.text = renaming
        field.font = YKFont.body(16)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = YKRadius.control
        field.layer.borderWidth = 1
        field.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        field.placeholder = YKText("Name", key: "name")
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.delegate = self
        field.addTarget(self, action: #selector(changed), for: .editingChanged)
        let inset = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftView = inset
        field.leftViewMode = .always
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        stack.addArrangedSubview(field)

        errorLabel.font = YKFont.caption(12)
        errorLabel.textColor = YKTokens.destructive
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true
        stack.addArrangedSubview(errorLabel)

        let cancel = YKLibraryActionButton(title: YKText("Cancel", key: "action_cancel"), filled: false)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        submit.addAction(UIAction { [weak self] _ in self?.commit() }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [cancel, submit])
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.distribution = .fillEqually
        setFooter([row])
        changed()
    }

    @objc private func changed() {
        let name = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = existing.contains { $0 == name && $0 != renaming }
        let valid = !name.isEmpty && !duplicate
        submit.isEnabled = valid
        errorLabel.isHidden = name.isEmpty || !duplicate
        errorLabel.text = duplicate ? YKText("A category with this name already exists!",
                                             key: "error_category_exists") : nil
    }

    private func commit() {
        let name = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !existing.contains(where: { $0 == name && $0 != renaming }) else { return }
        dismissSheet()
        onSubmit?(name)
    }
}

extension YKLibraryCategoryNameSheet: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        commit()
        return true
    }
}

// MARK: - Pieces

@MainActor
final class YKLibrarySectionLabel: UILabel {
    init(_ text: String) {
        super.init(frame: .zero)
        self.text = text.uppercased()
        font = YKFont.caption(12, .semibold)
        textColor = YKTokens.textTertiary
        accessibilityTraits = .header
        numberOfLines = 0
        setContentHuggingPriority(.required, for: .vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

@MainActor
final class YKLibraryActionButton: UIControl {
    private let label = UILabel()

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : 0.4
            isUserInteractionEnabled = isEnabled
            accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : (isEnabled ? 1 : 0.4) }
    }

    init(title: String, filled: Bool) {
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        backgroundColor = filled ? YKTokens.accent : YKTokens.surface
        layer.borderWidth = filled ? 0 : 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        label.text = title
        label.font = YKFont.body(15, .semibold)
        label.textColor = filled ? YKTokens.onAccent : YKTokens.textPrimary
        label.textAlignment = .center
        label.numberOfLines = 1
        label.adjustsFontForContentSizeCategory = true
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// A setting row: icon box, title, subtitle, value and a chevron or a toggle.
@MainActor
final class YKLibrarySettingRow: UIControl {
    var onTap: (() -> Void)?

    private let iconBox = UIView()
    private let icon = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let valueLabel = UILabel()
    private let chevron = UIImageView()
    private let texts = UIStackView()
    private let details = UIStackView()
    private let accessories = UIStackView()
    private var accessory: UIView?

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.4; isUserInteractionEnabled = isEnabled }
    }

    init(symbol: String, title: String, subtitle: String?, value: String?) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: YKSpace.sm, leading: YKSpace.md, bottom: YKSpace.sm, trailing: YKSpace.md)

        iconBox.backgroundColor = YKTokens.accentSoft
        iconBox.layer.cornerRadius = 10
        iconBox.isUserInteractionEnabled = false
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        icon.image = UIImage(systemName: symbol)
        icon.tintColor = YKTokens.accent
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(icon)

        titleLabel.text = title
        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        subtitleLabel.text = subtitle
        subtitleLabel.font = YKFont.caption(12)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0
        subtitleLabel.isHidden = (subtitle ?? "").isEmpty
        texts.axis = .vertical
        texts.spacing = 2
        texts.addArrangedSubview(titleLabel)
        texts.addArrangedSubview(subtitleLabel)
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false

        valueLabel.text = value
        valueLabel.font = YKFont.body(15)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.numberOfLines = 0
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(UILayoutPriority(751), for: .horizontal)
        valueLabel.isHidden = value == nil
        valueLabel.isUserInteractionEnabled = false
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        chevron.image = UIImage(systemName: "chevron.right")
        chevron.tintColor = YKTokens.textTertiary
        chevron.contentMode = .center
        chevron.isUserInteractionEnabled = false
        chevron.translatesAutoresizingMaskIntoConstraints = false

        details.spacing = YKSpace.sm
        details.addArrangedSubview(texts)
        details.addArrangedSubview(valueLabel)
        details.isUserInteractionEnabled = false
        details.translatesAutoresizingMaskIntoConstraints = false
        accessories.axis = .horizontal
        accessories.alignment = .center
        accessories.addArrangedSubview(chevron)
        accessories.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconBox)
        addSubview(details)
        addSubview(accessories)

        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            iconBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconBox.widthAnchor.constraint(equalToConstant: 36),
            iconBox.heightAnchor.constraint(equalToConstant: 36),
            icon.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            details.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: YKSpace.md),
            details.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            details.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            details.trailingAnchor.constraint(equalTo: accessories.leadingAnchor, constant: -YKSpace.sm),
            accessories.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            accessories.centerYAnchor.constraint(equalTo: centerYAnchor),
            accessories.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            chevron.widthAnchor.constraint(equalToConstant: 18),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])
        updateLayout()
        isAccessibilityElement = true
        accessibilityLabel = [title, subtitle, value].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: ", ")
        accessibilityTraits = .button
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]) { (row: YKLibrarySettingRow, _) in
            row.updateLayout()
            row.layer.borderColor = YKTokens.separator.resolvedColor(with: row.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func updateLayout() {
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        details.axis = largeText ? .vertical : .horizontal
        details.alignment = largeText ? .fill : .center
        valueLabel.textAlignment = largeText ? .left : .right
    }

    func setAccessory(_ view: UIView) {
        accessory?.removeFromSuperview()
        accessory = view
        accessories.removeArrangedSubview(chevron)
        chevron.removeFromSuperview()
        valueLabel.isHidden = true
        view.translatesAutoresizingMaskIntoConstraints = false
        accessories.addArrangedSubview(view)
        isAccessibilityElement = false
        accessibilityElements = [texts, view]
    }

    /// Replaces the title, for a row whose text follows the screen state.
    func setTitle(_ text: String) {
        titleLabel.text = text
        accessibilityLabel = text
    }
}

/// Mihon `TriStateItem`: unchecked → include → exclude.
@MainActor
final class YKLibraryTriStateRow: UIControl {
    var onChange: ((YKLibraryTriState) -> Void)?

    var triState: YKLibraryTriState = .disabled {
        didSet { refresh() }
    }

    private let mark = UIView()
    private let tick = UIImageView()
    private let titleLabel = UILabel()

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : 0.4
            isUserInteractionEnabled = isEnabled
            accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        }
    }

    init(title: String, state: YKLibraryTriState) {
        super.init(frame: .zero)
        // Mihon's filter rows are plain on the sheet, with a square checkbox and no card.
        backgroundColor = .clear
        layer.cornerRadius = 0
        layer.borderWidth = 0
        titleLabel.text = title
        titleLabel.font = YKFont.body(16)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        mark.layer.cornerRadius = 4
        mark.layer.borderWidth = 2
        mark.translatesAutoresizingMaskIntoConstraints = false
        tick.image = UIImage(systemName: "checkmark", withConfiguration:
                                UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
        tick.contentMode = .center
        tick.translatesAutoresizingMaskIntoConstraints = false
        mark.addSubview(tick)
        addSubview(mark)
        addSubview(titleLabel)
        addAction(UIAction { [weak self] _ in self?.tapped() }, for: .touchUpInside)
        NSLayoutConstraint.activate([
            mark.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.base),
            mark.centerYAnchor.constraint(equalTo: centerYAnchor),
            mark.widthAnchor.constraint(equalToConstant: 22),
            mark.heightAnchor.constraint(equalToConstant: 22),
            tick.centerXAnchor.constraint(equalTo: mark.centerXAnchor),
            tick.centerYAnchor.constraint(equalTo: mark.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: mark.trailingAnchor, constant: YKSpace.md),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.base),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
        triState = state
        refresh()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (row: YKLibraryTriStateRow, _) in
            row.refresh()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func tapped() {
        triState = triState.next
        YKHaptics.selection()
        onChange?(triState)
        sendActions(for: .valueChanged)
    }

    private func refresh() {
        switch triState {
        case .disabled:
            tick.image = nil
            mark.backgroundColor = .clear
            mark.layer.borderColor = YKTokens.textSecondary.resolvedColor(with: traitCollection).cgColor
            accessibilityValue = nil
        case .included:
            tick.image = UIImage(systemName: "checkmark", withConfiguration:
                                    UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
            tick.tintColor = YKTokens.onAccent
            mark.backgroundColor = YKTokens.accent
            mark.layer.borderColor = YKTokens.accent.resolvedColor(with: traitCollection).cgColor
            accessibilityValue = YKText("Included")
        case .excluded:
            // Mihon's indeterminate mark: a filled accent square with a white bar.
            tick.image = UIImage(systemName: "minus", withConfiguration:
                                    UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
            tick.tintColor = YKTokens.onAccent
            mark.backgroundColor = YKTokens.accent
            mark.layer.borderColor = YKTokens.accent.resolvedColor(with: traitCollection).cgColor
            accessibilityValue = YKText("Excluded")
        }
    }
}

// MARK: - Header helper

extension YKSheetController {
    /// Sheet header: title, spacer, close button. The grabber is already above it.
    @MainActor
    func header(title: String) -> UIView {
        let label = UILabel()
        label.font = YKFont.body(20, .semibold)
        label.textColor = YKTokens.textPrimary
        label.text = title
        label.numberOfLines = 0
        let close = YKIconButton(symbol: "xmark", label: YKText("Close", key: "action_close"),
                                 identifier: "sheet.close") { [weak self] in self?.dismissSheet() }
        let row = UIStackView(arrangedSubviews: [label, UIView(), close])
        row.axis = .horizontal
        row.alignment = .center
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return row
    }
}
