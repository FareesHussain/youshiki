import UIKit

// MARK: - Scope store

/// One write path for every reader setting. The global scope writes `YKPreferences`; the series
/// scope writes `mangaOptions` for one series. Both the in-reader sheet and the Settings → Reader
/// screens use this store, so a value has one writer and one reader.
@MainActor
final class YKReaderSettingsStore {
    enum Scope: Sendable {
        case allSeries
        case thisSeries
    }

    /// Where a mode pick lands when the sheet is in the series scope.
    enum ModeTarget: Equatable, Sendable {
        case manga
        case category(id: String, name: String)
        case source(id: String, name: String)
    }

    let preferences: YKPreferences
    let manga: YKManga?
    private(set) var mangaOptions: [String: YKValue]
    var scope: Scope {
        didSet { loaded = nil }
    }

    /// One load serves every row of one refresh. A write drops it.
    private var loaded: YKReaderSettings?

    /// Runs after every write, on the main actor. The host refreshes its rows here.
    var onChange: (@MainActor () -> Void)?

    /// The categories of this entry, its source name, and the writer for a category mode.
    var categoryTargets: [(id: String, name: String)] = []
    var sourceName: String = ""
    var writeCategoryMode: ((String, Int) -> Void)?

    init(
        preferences: YKPreferences,
        manga: YKManga? = nil,
        mangaOptions: [String: YKValue] = [:],
        scope: Scope = .allSeries
    ) {
        self.preferences = preferences
        self.manga = manga
        self.mangaOptions = mangaOptions
        self.scope = scope
    }

    /// The targets the series scope offers, in priority order.
    var modeTargets: [ModeTarget] {
        var targets: [ModeTarget] = [.manga]
        targets += categoryTargets.map { .category(id: $0.id, name: $0.name) }
        if let manga, !sourceName.isEmpty {
            targets.append(.source(id: manga.sourceID, name: sourceName))
        }
        return targets
    }

    func modeTitle(for target: ModeTarget) -> String {
        switch target {
        case .manga: return YKRText("This manga")
        case .category(_, let name): return YKRText("Category") + ": \(name)"
        case .source(_, let name): return YKRText("Source") + ": \(name)"
        }
    }

    /// A category write lands after its store update, so the sheet shows it at once.
    private var pendingCategoryModes: [String: Int] = [:]

    /// The mode stored at one target, or nil when it sets none.
    func storedMode(at target: ModeTarget) -> YKReadingMode? {
        let raw: Int?
        switch target {
        case .manga:
            raw = mangaOptions.int(YKReaderKey.mangaReadingMode)
        case .category(let id, _):
            raw = pendingCategoryModes[id] ?? categoryModeValue(id)
        case .source(let id, _):
            raw = preferences.int(YKReaderModeResolver.sourceKey(id))
        }
        guard let raw, let mode = YKReadingMode(rawValue: raw), mode != .defaultMode else { return nil }
        return mode
    }

    /// The mode a target writes. Nil clears that target.
    func setMode(_ mode: YKReadingMode?, at target: ModeTarget) {
        let raw = mode?.rawValue ?? 0
        switch target {
        case .manga:
            set(raw, YKReaderKey.mangaReadingMode)
        case .category(let id, _):
            pendingCategoryModes[id] = raw
            writeCategoryMode?(id, raw)
            loaded = nil
            onChange?()
        case .source(let id, _):
            preferences.set(raw, for: YKReaderModeResolver.sourceKey(id))
            loaded = nil
            onChange?()
        }
    }

    /// Reads a category mode as the reader sees it.
    var categoryModeValue: (String) -> Int? = { _ in nil }

    /// Every stored value for the active scope. The global scope reads no series overlay, so a
    /// series value never leaks into a global row.
    var settings: YKReaderSettings {
        if let loaded { return loaded }
        let value: YKReaderSettings
        switch scope {
        case .allSeries:
            value = YKReaderSettings.load(preferences: preferences, mangaOptions: [:], manga: nil)
        case .thisSeries:
            value = YKReaderSettings.load(preferences: preferences, mangaOptions: mangaOptions, manga: manga)
        }
        loaded = value
        return value
    }

    /// Reads any reader key through the active scope, then the shipped default.
    var overrides: YKReaderOverrides {
        YKReaderOverrides(
            preferences: preferences,
            mangaOptions: scope == .thisSeries ? mangaOptions : [:]
        )
    }

    var hasSeriesOverrides: Bool {
        YKReaderKey.perSeriesKeys.contains { mangaOptions[$0] != nil }
    }

    // MARK: Row values

    /// The mode plus the home it comes from, so a user sees which level they are reading at.
    var readingModeValue: String {
        let settings = settings
        guard scope == .thisSeries else {
            return YKRText("Default") + " (\(settings.mode.displayName))"
        }
        for target in modeTargets {
            guard let mode = storedMode(at: target) else { continue }
            switch target {
            case .manga: return mode.displayName + " \u{00B7} " + YKRText("This manga")
            case .category(_, let name): return mode.displayName + " \u{00B7} " + name
            case .source(_, let name): return mode.displayName + " \u{00B7} " + name
            }
        }
        return YKRText("Default") + " (\(settings.mode.displayName))"
    }

    var pageLayoutValue: String { settings.pageLayout.displayName }
    var backgroundValue: String { settings.theme.displayName }
    var tapZonesValue: String { settings.activeTapLayout.displayName }
    var bottomToolbarValue: String { settings.bottomToolbar.displayName }

    var sidePaddingValue: String {
        let settings = settings
        return "\(YKRText("Webtoon")) \(settings.webtoonSidePadding) % · \(YKRText("Paged")) \(settings.sidePaddingPaged) %"
    }

    // MARK: Writes

    func set(_ value: Bool, _ key: String) { write(.bool(value), key) }
    func set(_ value: Int, _ key: String) { write(.int(value), key) }
    func set(_ value: String, _ key: String) { write(.string(value), key) }
    func set(_ value: [String], _ key: String) { write(.array(value.map { .string($0) }), key) }

    /// Writes the shipped default in the global scope. In the series scope the override drops, so
    /// the series follows the global value again — a series reset never changes a global value.
    func reset(_ keys: [String], defaults: [String: YKValue]) {
        for key in keys {
            switch scope {
            case .thisSeries:
                mangaOptions[key] = nil
            case .allSeries:
                guard let value = defaults[key] else { continue }
                write(value, key, notify: false)
            }
        }
        loaded = nil
        onChange?()
    }

    /// Drops the series overrides, so the global values apply again.
    func clearSeriesOverrides(_ keys: Set<String> = YKReaderKey.perSeriesKeys) {
        for key in keys { mangaOptions[key] = nil }
        loaded = nil
        onChange?()
    }

    private func write(_ value: YKValue, _ key: String, notify: Bool = true) {
        switch scope {
        case .allSeries:
            switch value {
            case .bool(let flag): preferences.set(flag, for: key)
            case .int(let number): preferences.set(number, for: key)
            case .double(let number): preferences.set(number, for: key)
            case .string(let text): preferences.set(text, for: key)
            case .array(let list):
                preferences.set(list.compactMap { item in
                    if case .string(let text) = item { return text }
                    return nil
                }, for: key)
            case .null, .object: break
            }
        case .thisSeries:
            mangaOptions[key] = value
        }
        loaded = nil
        guard notify else { return }
        onChange?()
    }
}

// MARK: - Section

/// One reader settings section. The sheet hosts `view` inline or wraps it in a card sheet, and
/// calls `refresh` after a write. `message` is one help line shown above the section.
@MainActor
struct YKReaderSection {
    let view: UIView
    var message: String?
    let refresh: @MainActor () -> Void
}

// MARK: - Screen identity

/// The seven reader controls. Settings → Reader pushes one screen each; the reader sheet shows the
/// same sections as cards or inline pages.
enum YKReaderSettingsScreen: Sendable, CaseIterable, Hashable {
    case readingMode
    case pageLayout
    case tapZones
    case bottomToolbar
    case background
    case sidePadding
    case advanced

    @MainActor var title: String {
        switch self {
        case .readingMode: YKRText("Reading mode")
        case .pageLayout: YKRText("Page layout")
        case .tapZones: YKRText("Tap zones")
        case .bottomToolbar: YKRText("Bottom toolbar")
        case .background: YKRText("Background color")
        case .sidePadding: YKRText("Side padding")
        case .advanced: YKRText("Advanced")
        }
    }
}

// MARK: - Sections

extension YKReaderSection {
    static func make(_ screen: YKReaderSettingsScreen, store: YKReaderSettingsStore) -> YKReaderSection {
        switch screen {
        case .readingMode: readingMode(store)
        case .pageLayout: pageLayout(store)
        case .tapZones: tapZones(store)
        case .bottomToolbar: bottomToolbar(store)
        case .background: background(store)
        case .sidePadding: sidePadding(store)
        case .advanced: advanced(store)
        }
    }

    // MARK: Reading mode

    /// The card offers the modes the viewer honours. Tachimanga lists 7 fixed modes; the two
    /// continuous horizontal ones need a free-scroll axis that `YKReaderPagerView` does not have,
    /// so they are absent instead of inert. Only the series scope adds Default.
    static func readingMode(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        let resolved = store.settings.mode

        guard store.scope == .thisSeries else {
            // App default: the mode list writes the global key.
            let stack = UIStackView()
            stack.axis = .vertical
            stack.spacing = YKSpace.sm
            var rows: [YKChoiceRow] = []
            for mode in YKReadingMode.allCases where mode != .defaultMode {
                let row = YKChoiceRow(kind: .radio, title: mode.displayName)
                row.isSelected = mode == resolved
                row.addAction(UIAction { _ in
                    store.set(mode.rawValue, YKReaderKey.defaultReadingMode)
                    for other in rows where other !== row { other.isSelected = false }
                    row.isSelected = true
                }, for: .valueChanged)
                rows.append(row)
                stack.addArrangedSubview(row)
            }
            return YKReaderSection(view: stack, message: nil, refresh: {})
        }

        // Series scope: the level first, then the mode that level stores. The mode rows never
        // rebuild, so a live card keeps its hit areas.
        let targets = store.modeTargets
        var selectedTarget: YKReaderSettingsStore.ModeTarget =
            targets.first { store.storedMode(at: $0) != nil } ?? .manga
        var targetRows: [YKChoiceRow] = []
        var modeRows: [YKChoiceRow] = []
        var inheritRow: YKChoiceRow?

        func refreshSelection() {
            let current = store.storedMode(at: selectedTarget)
            for (index, mode) in YKReadingMode.allCases.filter({ $0 != .defaultMode }).enumerated()
            where modeRows.indices.contains(index) {
                modeRows[index].isSelected = mode == current
            }
            inheritRow?.isSelected = current == nil
            for (index, target) in targets.enumerated() where targetRows.indices.contains(index) {
                targetRows[index].isSelected = target == selectedTarget
                targetRows[index].setDescription(store.storedMode(at: target)?.displayName)
            }
        }

        for target in targets {
            let row = YKChoiceRow(kind: .radio, title: store.modeTitle(for: target),
                                  description: store.storedMode(at: target)?.displayName)
            row.isSelected = target == selectedTarget
            row.addAction(UIAction { _ in
                selectedTarget = target
                refreshSelection()
            }, for: .valueChanged)
            targetRows.append(row)
            stack.addArrangedSubview(row)
        }

        for mode in YKReadingMode.allCases where mode != .defaultMode {
            let row = YKChoiceRow(kind: .radio, title: mode.displayName)
            row.isSelected = mode == store.storedMode(at: selectedTarget)
            row.addAction(UIAction { _ in
                store.setMode(mode, at: selectedTarget)
                refreshSelection()
            }, for: .valueChanged)
            modeRows.append(row)
            stack.addArrangedSubview(row)
        }

        // Clearing a level is a real choice: it hands the mode down the chain.
        let inherit = YKChoiceRow(kind: .radio, title: YKRText("Inherit"),
                                  description: YKRText("Use the next level in the chain"))
        inherit.isSelected = store.storedMode(at: selectedTarget) == nil
        inherit.addAction(UIAction { _ in
            store.setMode(nil, at: selectedTarget)
            refreshSelection()
        }, for: .valueChanged)
        inheritRow = inherit
        stack.addArrangedSubview(inherit)
        return YKReaderSection(view: stack, message: nil, refresh: {})
    }

    // MARK: Page layout

    /// The two switches are the reader's real split keys, wired to the viewer that is open. They
    /// stay disabled on Single page, and the invert switch also needs the split.
    static func pageLayout(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        let settings = store.settings
        var rows: [YKChoiceRow] = []
        for layout in YKPageLayout.allCases {
            let row = YKChoiceRow(kind: .radio, title: layout.displayName)
            row.isSelected = layout == settings.pageLayout
            row.addAction(UIAction { _ in
                store.set(layout.rawValue, YKReaderKey.pageLayout)
                for other in rows where other !== row { other.isSelected = false }
                row.isSelected = true
            }, for: .valueChanged)
            rows.append(row)
            stack.addArrangedSubview(row)
        }

        let split = toggle(
            title: YKRText("Split wide pages"),
            symbol: "rectangle.split.2x1",
            key: settings.isWebtoonMode ? YKReaderKey.dualPageSplitWebtoon : YKReaderKey.dualPageSplit,
            fallback: false,
            store: store,
            identifier: "reader.pageLayout.split"
        )
        let invert = toggle(
            title: YKRText("Invert split side"),
            symbol: "rectangle.split.2x1",
            key: settings.isWebtoonMode ? YKReaderKey.dualPageInvertWebtoon : YKReaderKey.dualPageInvert,
            fallback: false,
            store: store,
            identifier: "reader.pageLayout.invert"
        )
        stack.addArrangedSubview(split)
        stack.addArrangedSubview(invert)

        let refresh: @MainActor @Sendable () -> Void = {
            let settings = store.settings
            let radioRows = stack.arrangedSubviews.compactMap { $0 as? YKChoiceRow }
            for (layout, row) in zip(YKPageLayout.allCases, radioRows) {
                row.isSelected = layout == settings.pageLayout
            }
            let pairs = settings.pageLayout.pairsPages
            split.setUnavailable(!pairs)
            invert.setUnavailable(!pairs || !split.isOn)
        }
        refresh()
        return YKReaderSection(
            view: stack,
            message: YKRText("Page layout only takes effect in paging reading mode. The two split switches need Double page or Automatic."),
            refresh: refresh
        )
    }

    // MARK: Tap zones

    static func tapZones(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.base

        let segments = YKPills(
            titles: [YKRText("Paged"), YKRText("Webtoon")],
            selectedIndex: store.settings.mode.isWebtoon ? 1 : 0,
            inset: 0
        )
        stack.addArrangedSubview(segments)

        let cards = UIStackView()
        cards.axis = .horizontal
        cards.spacing = YKSpace.md
        cards.alignment = .top
        let cardScroll = UIScrollView()
        cardScroll.disableOverscroll()
        cardScroll.contentInsetAdjustmentBehavior = .never
        cardScroll.translatesAutoresizingMaskIntoConstraints = false
        cards.translatesAutoresizingMaskIntoConstraints = false
        cardScroll.addSubview(cards)
        stack.addArrangedSubview(cardScroll)
        NSLayoutConstraint.activate([
            cards.topAnchor.constraint(equalTo: cardScroll.contentLayoutGuide.topAnchor),
            cards.bottomAnchor.constraint(equalTo: cardScroll.contentLayoutGuide.bottomAnchor),
            cards.leadingAnchor.constraint(equalTo: cardScroll.contentLayoutGuide.leadingAnchor),
            cards.trailingAnchor.constraint(equalTo: cardScroll.contentLayoutGuide.trailingAnchor),
            cardScroll.heightAnchor.constraint(equalTo: cards.heightAnchor),
        ])

        for layout in YKTapZoneLayout.allCases {
            let card = YKTapZoneCard(layout: layout, mode: store.settings.mode)
            card.addAction(UIAction { _ in
                let key = segments.selectedIndex == 1
                    ? YKReaderKey.navigationModeWebtoon
                    : YKReaderKey.navigationModePager
                store.set(layout.rawValue, key)
                let selected = store.settings.activeTapLayout
                for case let other as YKTapZoneCard in cards.arrangedSubviews {
                    other.isSelected = other.layout == selected
                }
            }, for: .touchUpInside)
            cards.addArrangedSubview(card)
        }

        let invert = value(
            title: YKRText("Invert tap zones"),
            symbol: "arrow.left.arrow.right",
            detail: store.settings.activeTapInvert.displayName,
            identifier: "reader.tapZones.invert"
        )
        invert.onActivate = {
            YKReaderSettingsCards.show(
                YKReaderSettingsCards.invert(store: store),
                title: YKRText("Invert tap zones"),
                store: store
            )
        }
        stack.addArrangedSubview(invert)

        let transitions = toggle(
            title: YKRText("Animate page transitions"),
            symbol: "rectangle.on.rectangle",
            key: YKReaderKey.pageTransitions,
            fallback: true,
            store: store,
            identifier: "reader.tapZones.transitions"
        )
        let hint = toggle(
            title: YKRText("Show tap zones when starting reading"),
            symbol: "hand.tap",
            key: YKReaderKey.navigationOverlayOnStart,
            fallback: false,
            store: store,
            identifier: "reader.tapZones.hint"
        )
        stack.addArrangedSubview(transitions)
        stack.addArrangedSubview(hint)

        let refresh: @MainActor @Sendable () -> Void = {
            let settings = store.settings
            let selected = segments.selectedIndex == 1
                ? settings.navigationModeWebtoon
                : settings.navigationModePager
            for case let card as YKTapZoneCard in cards.arrangedSubviews {
                card.isSelected = card.layout == selected
            }
            invert.setDetail(settings.activeTapInvert.displayName)
            // A zone-less layout has nothing to invert and no zone hint worth showing.
            let hasZones = selected != .disabled
            invert.setUnavailable(!hasZones)
            hint.setUnavailable(!hasZones)
            transitions.setUnavailable(!settings.mode.isPager)
        }
        segments.onSelect = { _ in
            refresh()
        }
        refresh()
        return YKReaderSection(
            view: stack,
            message: YKRText("A tap on the page turns it, or shows the reader controls."),
            refresh: refresh
        )
    }

    // MARK: Bottom toolbar

    static func bottomToolbar(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        let layouts = YKReaderBottomToolbar.allCases
        let segments = YKPills(
            titles: layouts.map(\.displayName),
            selectedIndex: layouts.firstIndex(of: store.settings.bottomToolbar) ?? 0,
            inset: 0
        )
        stack.addArrangedSubview(segments)

        let preview = YKReaderToolbarPreview()
        stack.addArrangedSubview(preview)

        let note = info(YKRText("Only a Custom bar uses this list. Settings always stays in the toolbar."))
        let customStack = UIStackView()
        customStack.axis = .vertical
        customStack.spacing = YKSpace.xs
        stack.addArrangedSubview(note)
        stack.addArrangedSubview(customStack)

        for button in YKReaderToolbarButton.allCases where button.isRemovable {
            let row = YKReaderPillRow(
                title: button.displayName,
                pillTitle: YKRText("Add"),
                identifier: "reader.toolbar.\(button.rawValue)"
            )
            row.toolbarButton = button
            row.onActivate = {
                var buttons = store.settings.toolbarButtons
                if let index = buttons.firstIndex(of: button) {
                    buttons.remove(at: index)
                } else {
                    buttons.append(button)
                }
                let ids = YKReaderSettings.toolbarButtons(buttons.map(\.rawValue)).map(\.rawValue)
                store.set(ids, YKReaderKey.bottomToolbarButtons)
            }
            customStack.addArrangedSubview(row)
        }

        let refresh: @MainActor @Sendable () -> Void = {
            let settings = store.settings
            segments.selectedIndex = layouts.firstIndex(of: settings.bottomToolbar) ?? 0
            preview.configure(layout: settings.bottomToolbar, buttons: settings.activeToolbarButtons)
            let custom = settings.bottomToolbar == .custom
            customStack.isHidden = !custom
            note.isHidden = !custom
            guard custom else { return }
            for case let row as YKReaderPillRow in customStack.arrangedSubviews {
                guard let button = row.toolbarButton else { continue }
                row.pillTitle = settings.toolbarButtons.contains(button) ? YKRText("Remove") : YKRText("Add")
            }
        }
        segments.onSelect = { index in
            store.set(layouts[index].rawValue, YKReaderKey.bottomToolbar)
        }
        refresh()
        return YKReaderSection(view: stack, message: nil, refresh: refresh)
    }

    // MARK: Background color

    static func background(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        var rows: [YKChoiceRow] = []
        for theme in YKReaderTheme.allCases {
            let row = YKChoiceRow(kind: .radio, title: theme.displayName)
            row.isSelected = theme == store.settings.theme
            row.addAction(UIAction { _ in
                store.set(theme.rawValue, YKReaderKey.readerTheme)
                for other in rows where other !== row { other.isSelected = false }
                row.isSelected = true
            }, for: .valueChanged)
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        let refresh: @MainActor @Sendable () -> Void = {
            let theme = store.settings.theme
            let radioRows = stack.arrangedSubviews.compactMap { $0 as? YKChoiceRow }
            for (value, row) in zip(YKReaderTheme.allCases, radioRows) { row.isSelected = value == theme }
        }
        return YKReaderSection(
            view: stack,
            message: YKRText("Automatic follows the app appearance."),
            refresh: refresh
        )
    }

    // MARK: Side padding

    static func sidePadding(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        let settings = store.settings

        let webtoon = YKReaderSliderRow(
            title: YKRText("Webtoon"),
            value: Float(settings.webtoonSidePadding),
            range: 0...40,
            resetTitle: YKRText("Reset Webtoon side padding"),
            identifier: "reader.sidePadding.webtoon",
            commitsContinuously: store.scope == .allSeries
        )
        webtoon.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.webtoonSidePadding)
        }
        stack.addArrangedSubview(webtoon)

        let paged = YKReaderSliderRow(
            title: YKRText("Paged"),
            value: Float(settings.sidePaddingPaged),
            range: 0...40,
            resetTitle: YKRText("Reset Paged side padding"),
            identifier: "reader.sidePadding.paged",
            commitsContinuously: store.scope == .allSeries
        )
        paged.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.sidePaddingPaged)
        }
        stack.addArrangedSubview(paged)

        let refresh: @MainActor @Sendable () -> Void = {
            let settings = store.settings
            webtoon.setValue(Float(settings.webtoonSidePadding))
            paged.setValue(Float(settings.sidePaddingPaged))
        }
        return YKReaderSection(
            view: stack,
            message: YKRText("0 to 40 percent of the screen width, on each side."),
            refresh: refresh
        )
    }

    // MARK: Advanced

    static func advanced(_ store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.xs
        let settings = store.settings

        // MARK: Gestures

        stack.addArrangedSubview(header(YKRText("Gestures")))
        stack.addArrangedSubview(toggle(
            title: YKRText("Swipe right to go back"), symbol: "arrow.uturn.left",
            key: YKReaderKey.swipeBack, fallback: true, store: store, identifier: "reader.advanced.swipeBack"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Double tap to zoom in"), symbol: "plus.magnifyingglass",
            key: YKReaderKey.webtoonDoubleTapZoom, fallback: true, store: store, identifier: "reader.advanced.doubleTap"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Press and hold to scroll"), symbol: "hand.point.up",
            key: YKReaderKey.holdToScroll, fallback: false, store: store, identifier: "reader.advanced.hold"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Long press action menu"), symbol: "hand.point.up.left",
            key: YKReaderKey.longTap, fallback: true, store: store, identifier: "reader.advanced.longPress"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Limit zoom range"), symbol: "arrow.up.left.and.arrow.down.right",
            key: YKReaderKey.limitZoom, fallback: false, store: store, identifier: "reader.advanced.limitZoom"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Pinch to zoom"), symbol: "arrow.up.left.and.down.right.magnifyingglass",
            key: YKReaderKey.pinchZoom, fallback: true, store: store, identifier: "reader.advanced.pinch"))
        // Mihon's "Double tap animation speed", stored in milliseconds like its key.
        let doubleTapSpeed = YKReaderSliderRow(
            title: YKRText("Double tap animation speed"),
            value: Float(settings.doubleTapAnimationSeconds * 1000),
            range: 0...1000,
            resetTitle: YKRText("Reset double tap animation speed"),
            identifier: "reader.advanced.doubleTapSpeed",
            commitsContinuously: false,
            resetValue: 500,
            step: 50,
            valueText: { String(format: "%.2f s", $0 / 1000) }
        )
        doubleTapSpeed.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.doubleTapAnimationSpeed)
        }
        stack.addArrangedSubview(doubleTapSpeed)

        // MARK: Display

        stack.addArrangedSubview(header(YKRText("Display")))
        stack.addArrangedSubview(toggle(
            title: YKRText("Keep screen on"), symbol: "sun.max",
            key: YKReaderKey.keepScreenOn, fallback: false, store: store, identifier: "reader.advanced.keepOn"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Show status bar"), symbol: "statusbar",
            key: YKReaderKey.showStatusBar, fallback: false, store: store, identifier: "reader.advanced.statusBar"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Show page progress"), symbol: "number",
            key: YKReaderKey.showPageNumber, fallback: true, store: store, identifier: "reader.advanced.pageProgress"))
        // Mihon's "Show reading mode": the brief mode card when the reader opens.
        stack.addArrangedSubview(toggle(
            title: YKRText("Show reading mode"), symbol: "rectangle.split.3x1",
            key: YKReaderKey.showReadingMode, fallback: true, store: store,
            identifier: "reader.advanced.showReadingMode"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Fullscreen"), symbol: "rectangle.expand.vertical",
            key: YKReaderKey.fullscreen, fallback: true, store: store, identifier: "reader.advanced.fullscreen"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Auto-hide home indicator"), symbol: "house",
            key: YKReaderKey.homeIndicatorAutoHide, fallback: true, store: store,
            identifier: "reader.advanced.homeIndicator"))

        stack.addArrangedSubview(toggle(
            title: YKRText("Flash on page change"), symbol: "bolt",
            key: YKReaderKey.flash, fallback: false, store: store, identifier: "reader.advanced.flash"))
        let flashDuration = YKReaderSliderRow(
            title: YKRText("Flash duration"),
            value: Float(settings.flashDurationMilliseconds),
            range: 100...1500,
            resetTitle: YKRText("Reset flash duration"),
            identifier: "reader.advanced.flashDuration",
            commitsContinuously: false,
            resetValue: 100,
            step: 100,
            valueText: { "\(Int($0.rounded())) ms" }
        )
        flashDuration.onChange = { value in
            store.set(Int(value), YKReaderKey.flashDuration)
        }
        stack.addArrangedSubview(flashDuration)
        let flashInterval = YKReaderSliderRow(
            title: YKRText("Flash page interval"),
            value: Float(settings.flashInterval),
            range: 1...10,
            resetTitle: YKRText("Reset flash page interval"),
            identifier: "reader.advanced.flashInterval",
            commitsContinuously: false,
            resetValue: 1,
            step: 1,
            valueText: { "\(Int($0.rounded()))" }
        )
        flashInterval.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.flashInterval)
        }
        stack.addArrangedSubview(flashInterval)
        let flashColours = YKFlashColor.allCases
        let flashColourRow = choiceRow(
            title: YKRText("Flash colour"),
            symbol: "paintpalette",
            identifier: "reader.advanced.flashMode",
            detail: { store.settings.flashColor.displayName },
            options: flashColours.map(\.displayName),
            currentIndex: { flashColours.firstIndex(of: store.settings.flashColor) ?? 0 },
            onSelect: { index in store.set(flashColours[index].rawValue, YKReaderKey.flashMode) },
            store: store
        )
        stack.addArrangedSubview(flashColourRow)

        // MARK: Image

        stack.addArrangedSubview(header(YKRText("Image")))
        let scales = YKImageScaleType.allCases
        let imageScaleRow = choiceRow(
            title: YKRText("Image scale"),
            symbol: "aspectratio",
            identifier: "reader.advanced.imageScale",
            detail: { store.settings.imageScaleType.displayName },
            options: scales.map(\.displayName),
            currentIndex: { scales.firstIndex(of: store.settings.imageScaleType) ?? 0 },
            onSelect: { index in store.set(scales[index].rawValue, YKReaderKey.imageScaleType) },
            store: store
        )
        stack.addArrangedSubview(imageScaleRow)
        let zoomStarts = YKZoomStart.allCases
        let zoomStartRow = choiceRow(
            title: YKRText("Zoom start position"),
            symbol: "magnifyingglass",
            identifier: "reader.advanced.zoomStart",
            detail: { store.settings.zoomStart.displayName },
            options: zoomStarts.map(\.displayName),
            currentIndex: { zoomStarts.firstIndex(of: store.settings.zoomStart) ?? 0 },
            onSelect: { index in store.set(zoomStarts[index].rawValue, YKReaderKey.zoomStart) },
            store: store
        )
        stack.addArrangedSubview(zoomStartRow)
        stack.addArrangedSubview(toggle(
            title: YKRText("Landscape zoom"), symbol: "rectangle",
            key: YKReaderKey.landscapeZoom, fallback: true, store: store, identifier: "reader.advanced.landscapeZoom"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Tap edge pans before turning"), symbol: "hand.draw",
            key: YKReaderKey.navigateToPan, fallback: true, store: store, identifier: "reader.advanced.navigatePan"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Disable zoom out"), symbol: "minus.magnifyingglass",
            key: YKReaderKey.webtoonDisableZoomOut, fallback: false, store: store,
            identifier: "reader.advanced.disableZoomOut"))

        // MARK: Filters

        stack.addArrangedSubview(header(YKRText("Filters")))
        stack.addArrangedSubview(toggle(
            title: YKRText("Custom brightness"), symbol: "sun.min",
            key: YKReaderKey.customBrightness, fallback: false, store: store,
            identifier: "reader.advanced.customBrightness"))
        let brightness = YKReaderSliderRow(
            title: YKRText("Brightness"),
            value: Float(settings.customBrightnessValue),
            range: -75...100,
            resetTitle: YKRText("Reset brightness"),
            identifier: "reader.advanced.brightness",
            commitsContinuously: false,
            resetValue: 0,
            step: 1,
            valueText: { "\(Int($0.rounded()))" }
        )
        brightness.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.customBrightnessValue)
        }
        stack.addArrangedSubview(brightness)
        stack.addArrangedSubview(toggle(
            title: YKRText("Colour filter"), symbol: "camera.filters",
            key: YKReaderKey.colorFilter, fallback: false, store: store,
            identifier: "reader.advanced.colorFilter"))
        let filterComponents: [(shift: Int, title: String)] = [
            (16, YKRText("Red", key: "color_filter_r_value")),
            (8, YKRText("Green", key: "color_filter_g_value")),
            (0, YKRText("Blue", key: "color_filter_b_value")),
            (24, YKRText("Alpha", key: "color_filter_a_value")),
        ]
        var collectedFilterSliders: [(row: YKReaderSliderRow, shift: Int)] = []
        for component in filterComponents {
            let slider = YKReaderSliderRow(
                title: component.title,
                value: Float((settings.colorFilterValue >> component.shift) & 0xff),
                range: 0...255,
                resetTitle: YKRText("Reset") + " " + component.title,
                identifier: "reader.advanced.filter.\(component.shift)",
                commitsContinuously: false,
                resetValue: 0,
                step: 1,
                valueText: { "\(Int($0.rounded()))" }
            )
            slider.onChange = { value in
                let mask = 0xff << component.shift
                let updated = (Int(value.rounded()) << component.shift)
                    | (store.settings.colorFilterValue & ~mask)
                store.set(updated, YKReaderKey.colorFilterValue)
            }
            collectedFilterSliders.append((slider, component.shift))
            stack.addArrangedSubview(slider)
        }
        let filterSliders = collectedFilterSliders
        let filterModes = YKColorFilterMode.allCases
        let filterModeRow = choiceRow(
            title: YKRText("Blend mode"),
            symbol: "circle.lefthalf.filled",
            identifier: "reader.advanced.filterMode",
            detail: { store.settings.colorFilterMode.displayName },
            options: filterModes.map(\.displayName),
            currentIndex: { filterModes.firstIndex(of: store.settings.colorFilterMode) ?? 0 },
            onSelect: { index in store.set(filterModes[index].rawValue, YKReaderKey.colorFilterMode) },
            store: store
        )
        stack.addArrangedSubview(filterModeRow)
        stack.addArrangedSubview(toggle(
            title: YKRText("Grayscale"), symbol: "circle.righthalf.filled",
            key: YKReaderKey.grayscale, fallback: false, store: store, identifier: "reader.advanced.grayscale"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Inverted colours"), symbol: "circle.lefthalf.filled",
            key: YKReaderKey.invertedColors, fallback: false, store: store,
            identifier: "reader.advanced.inverted"))

        // MARK: Navigation

        stack.addArrangedSubview(header(YKRText("Navigation")))
        let navigatorModes: [YKReadingMode] = [
            .leftToRight, .rightToLeft, .vertical, .webtoon, .continuousVertical,
        ]
        var collectedNavigatorRows: [(mode: YKReadingMode, row: YKChoiceRow)] = []
        for mode in navigatorModes {
            let row = YKChoiceRow(kind: .check, title: mode.displayName)
            row.isSelected = settings.verticalNavigatorModes.contains(mode.rawValue)
            row.addAction(UIAction { _ in
                var modes = store.settings.verticalNavigatorModes
                if row.isSelected { modes.insert(mode.rawValue) } else { modes.remove(mode.rawValue) }
                store.set(modes.map(String.init).sorted(), YKReaderKey.verticalNavigator)
            }, for: .valueChanged)
            collectedNavigatorRows.append((mode, row))
            stack.addArrangedSubview(row)
        }
        let navigatorRows = collectedNavigatorRows
        let navigatorLeft = toggle(
            title: YKRText("Vertical navigator on the left"), symbol: "arrow.left.to.line",
            key: YKReaderKey.verticalNavigatorOnLeft, fallback: false, store: store,
            identifier: "reader.advanced.navigatorLeft")
        stack.addArrangedSubview(navigatorLeft)
        let navigatorHeight = YKReaderSliderRow(
            title: YKRText("Navigator height"),
            value: Float(settings.verticalNavigatorHeight),
            range: 65...100,
            resetTitle: YKRText("Reset navigator height"),
            identifier: "reader.advanced.navigatorHeight",
            commitsContinuously: false,
            resetValue: 65,
            step: 5,
            valueText: { "\(Int($0.rounded())) %" }
        )
        navigatorHeight.onChange = { value in
            store.set(Int(value), YKReaderKey.verticalNavigatorHeight)
        }
        stack.addArrangedSubview(navigatorHeight)
        stack.addArrangedSubview(toggle(
            title: YKRText("Show tap-zone hint on first use"),
            subtitle: YKRText("The reader turns this off after it shows the hint once."),
            symbol: "hand.tap",
            key: YKReaderKey.navigationOverlayNewUser, fallback: true, store: store,
            identifier: "reader.advanced.overlayNewUser"))

        // MARK: General

        stack.addArrangedSubview(header(YKRText("General")))
        stack.addArrangedSubview(toggle(
            title: YKRText("Animate page transitions"), symbol: "rectangle.on.rectangle",
            key: YKReaderKey.pageTransitions, fallback: true, store: store, identifier: "reader.advanced.transitions"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Always show chapter transition"), symbol: "arrow.triangle.swap",
            key: YKReaderKey.alwaysShowChapterTransition, fallback: true, store: store,
            identifier: "reader.advanced.chapterTransition"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Auto webtoon mode"),
            subtitle: YKRText("Use Webtoon when the tags name a long strip"),
            symbol: "wand.and.stars",
            key: YKReaderKey.autoWebtoonMode, fallback: false, store: store, identifier: "reader.advanced.autoWebtoon"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Auto scroll"), symbol: "arrow.down.to.line",
            key: YKReaderKey.autoScroll, fallback: false, store: store, identifier: "reader.advanced.autoScroll"))
        stack.addArrangedSubview(toggle(
            title: YKRText("Status-bar tap returns to top"), symbol: "arrow.up.to.line",
            key: YKReaderKey.statusBarTapTop, fallback: true, store: store,
            identifier: "reader.advanced.statusBarTap"))

        let speed = YKReaderSliderRow(
            title: YKRText("Auto scroll speed"),
            value: Float(settings.autoScrollSpeed),
            range: 1...10,
            resetTitle: YKRText("Reset auto scroll speed"),
            identifier: "reader.advanced.speed",
            commitsContinuously: store.scope == .allSeries,
            resetValue: 5
        )
        speed.onChange = { value in
            store.set(Int(value.rounded()), YKReaderKey.autoScrollSpeed)
        }
        stack.addArrangedSubview(speed)

        let stop = YKReaderSliderRow(
            title: YKRText("Stop auto scroll after"),
            value: Float(settings.autoScrollStopMinutes),
            range: 0...60,
            resetTitle: YKRText("Reset auto scroll stop"),
            identifier: "reader.advanced.stop",
            commitsContinuously: false,
            resetValue: 30,
            step: 5,
            valueText: { minutes in
                minutes < 1 ? YKRText("Never") : "\(Int(minutes.rounded())) \(YKRText("min"))"
            }
        )
        stop.onChange = { value in
            store.set(Int(value), YKReaderKey.autoScrollStopMinutes)
        }
        stack.addArrangedSubview(stop)

        let reset = YKSettingsButton(title: YKRText("Reset"), emphasis: .destructive)
        reset.layer.cornerRadius = 24
        reset.accessibilityLabel = YKRText("Reset advanced settings")
        reset.accessibilityHint = YKRText("Asks once, then sets these settings back to their defaults.")
        reset.addAction(UIAction { _ in
            confirmReset(store: store, from: reset)
        }, for: .touchUpInside)
        let resetRow = UIStackView(arrangedSubviews: [reset])
        resetRow.axis = .horizontal
        resetRow.alignment = .leading
        stack.addArrangedSubview(resetRow)

        let refresh: @MainActor @Sendable () -> Void = {
            let settings = store.settings
            imageScaleRow.setDetail(settings.imageScaleType.displayName)
            zoomStartRow.setDetail(settings.zoomStart.displayName)
            flashColourRow.setDetail(settings.flashColor.displayName)
            flashDuration.setValue(Float(settings.flashDurationMilliseconds))
            flashInterval.setValue(Float(settings.flashInterval))
            // A flash length, a colour and an interval only act while the flash is on.
            flashDuration.setUnavailable(!settings.flashOnPageChange)
            flashInterval.setUnavailable(!settings.flashOnPageChange)
            flashColourRow.setUnavailable(!settings.flashOnPageChange)
            brightness.setValue(Float(settings.customBrightnessValue))
            brightness.setUnavailable(!settings.customBrightness)
            for entry in filterSliders {
                entry.row.setValue(Float((settings.colorFilterValue >> entry.shift) & 0xff))
                entry.row.setUnavailable(!settings.colorFilter)
            }
            filterModeRow.setDetail(settings.colorFilterMode.displayName)
            filterModeRow.setUnavailable(!settings.colorFilter)
            let navigatorOn = !settings.verticalNavigatorModes.isEmpty
            for entry in navigatorRows {
                entry.row.isSelected = settings.verticalNavigatorModes.contains(entry.mode.rawValue)
            }
            navigatorLeft.setUnavailable(!navigatorOn)
            navigatorHeight.setUnavailable(!navigatorOn)
            navigatorHeight.setValue(Float(settings.verticalNavigatorHeight))
            speed.setValue(Float(settings.autoScrollSpeed))
            stop.setValue(Float(settings.autoScrollStopMinutes))
            // A pace and a stop time only act while auto scroll runs.
            speed.setUnavailable(!settings.autoScroll)
            stop.setUnavailable(!settings.autoScroll)
        }
        refresh()
        return YKReaderSection(view: stack, message: nil, refresh: refresh)
    }

    /// Keys the Advanced reset overwrites, with the shipped default of each.
    static let advancedDefaults: [String: YKValue] = [
        YKReaderKey.swipeBack: .bool(true),
        YKReaderKey.webtoonDoubleTapZoom: .bool(true),
        YKReaderKey.holdToScroll: .bool(false),
        YKReaderKey.longTap: .bool(true),
        YKReaderKey.limitZoom: .bool(false),
        YKReaderKey.pinchZoom: .bool(true),
        YKReaderKey.keepScreenOn: .bool(false),
        YKReaderKey.showStatusBar: .bool(false),
        YKReaderKey.showPageNumber: .bool(true),
        YKReaderKey.fullscreen: .bool(true),
        YKReaderKey.homeIndicatorAutoHide: .bool(true),
        YKReaderKey.flash: .bool(false),
        YKReaderKey.flashDuration: .int(100),
        YKReaderKey.flashInterval: .int(1),
        YKReaderKey.flashMode: .string(YKFlashColor.black.rawValue),
        YKReaderKey.imageScaleType: .int(YKImageScaleType.fitScreen.rawValue),
        YKReaderKey.zoomStart: .int(YKZoomStart.automatic.rawValue),
        YKReaderKey.landscapeZoom: .bool(true),
        YKReaderKey.navigateToPan: .bool(true),
        YKReaderKey.webtoonDisableZoomOut: .bool(false),
        YKReaderKey.customBrightness: .bool(false),
        YKReaderKey.customBrightnessValue: .int(0),
        YKReaderKey.colorFilter: .bool(false),
        YKReaderKey.colorFilterValue: .int(0),
        YKReaderKey.colorFilterMode: .int(YKColorFilterMode.sourceOver.rawValue),
        YKReaderKey.grayscale: .bool(false),
        YKReaderKey.invertedColors: .bool(false),
        YKReaderKey.verticalNavigator: .array([]),
        YKReaderKey.verticalNavigatorOnLeft: .bool(false),
        YKReaderKey.verticalNavigatorHeight: .int(65),
        YKReaderKey.navigationOverlayNewUser: .bool(true),
        YKReaderKey.pageTransitions: .bool(true),
        YKReaderKey.alwaysShowChapterTransition: .bool(true),
        YKReaderKey.autoWebtoonMode: .bool(false),
        YKReaderKey.autoScroll: .bool(false),
        YKReaderKey.autoScrollSpeed: .int(5),
        YKReaderKey.autoScrollStopMinutes: .int(30),
        YKReaderKey.statusBarTapTop: .bool(true),
    ]

    /// One ask, then the write. The message names the six groups, the count and the scope.
    private static func confirmReset(store: YKReaderSettingsStore, from view: UIView) {
        let keys = advancedDefaults
        let scopeLine = store.scope == .thisSeries
            ? YKRText("This series goes back to the global values.")
            : YKRText("All series use the shipped values again.")
        YKAlert.present(
            title: YKRText("Reset advanced settings?"),
            message: YKRText("This overwrites \(keys.count) settings in Gestures, Display, Image, Filters, Navigation and General. \(scopeLine) Reading mode, page layout, tap zones, background color, side padding and the toolbar do not change."),
            actions: [
                YKAlertAction(YKRText("Cancel"), style: .cancel),
                YKAlertAction(YKRText("Reset"), style: .destructive) {
                    store.reset(Array(keys.keys), defaults: keys)
                },
            ],
            from: view
        )
    }
}

// MARK: - Row builders

@MainActor
extension YKReaderSection {
    static func header(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = YKFont.preferredFont(forTextStyle: .caption1)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.faint
        label.accessibilityTraits = .header
        return label
    }

    static func info(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        return label
    }

    static func toggle(
        title: String,
        subtitle: String? = nil,
        symbol: String,
        key: String,
        fallback: Bool,
        store: YKReaderSettingsStore,
        identifier: String
    ) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol,
            title: title,
            subtitle: subtitle,
            accessory: .toggle,
            identifier: identifier
        )
        row.setOn(store.overrides.bool(key, default: fallback))
        row.onActivate = { [weak row] in
            guard let row else { return }
            store.set(row.isOn, key)
        }
        return row
    }

    static func value(title: String, symbol: String, detail: String?, identifier: String) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol,
            title: title,
            subtitle: nil,
            accessory: .value,
            identifier: identifier
        )
        row.setDetail(detail)
        return row
    }

    /// A card of radio rows. The caller maps the chosen index to its key.
    static func choice(
        options: [String],
        selectedIndex: Int,
        onSelect: @escaping @MainActor (Int) -> Void
    ) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        var rows: [YKChoiceRow] = []
        for (index, title) in options.enumerated() {
            let row = YKChoiceRow(kind: .radio, title: title)
            row.isSelected = index == selectedIndex
            row.addAction(UIAction { _ in
                for other in rows where other !== row { other.isSelected = false }
                row.isSelected = true
                onSelect(index)
            }, for: .valueChanged)
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        return YKReaderSection(view: stack, message: nil, refresh: {})
    }

    /// A value row that opens a choice card. The card reads the current value when it opens, so a
    /// second visit never shows a stale selection.
    static func choiceRow(
        title: String,
        symbol: String,
        identifier: String,
        detail: @escaping @MainActor () -> String,
        options: [String],
        currentIndex: @escaping @MainActor () -> Int,
        onSelect: @escaping @MainActor (Int) -> Void,
        store: YKReaderSettingsStore
    ) -> YKSettingRow {
        let row = value(title: title, symbol: symbol, detail: detail(), identifier: identifier)
        row.onActivate = {
            YKReaderSettingsCards.show(
                choice(options: options, selectedIndex: currentIndex(), onSelect: onSelect),
                title: title,
                store: store
            )
        }
        return row
    }
}

// MARK: - Tap zone card

/// One tap zone card: a diagram of the real zones plus its name. The diagram of Default draws the
/// layout the current reading mode resolves to, so the picture never contradicts the reader.
@MainActor
final class YKTapZoneCard: UIControl {
    let layout: YKTapZoneLayout
    private let nameLabel = UILabel()
    private let detailLabel = UILabel()

    override var isSelected: Bool {
        didSet { applySelection() }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.72 : 1 }
    }

    init(layout: YKTapZoneLayout, mode: YKReadingMode) {
        self.layout = layout
        let resolved = YKReaderTapZones.resolvedLayout(layout, mode: mode)
        super.init(frame: .zero)

        let plate = UIStackView()
        plate.axis = .vertical
        plate.spacing = YKSpace.xs
        plate.isUserInteractionEnabled = false
        plate.translatesAutoresizingMaskIntoConstraints = false
        addSubview(plate)

        let diagram = YKTapZoneDiagramView(layout: resolved)
        plate.addArrangedSubview(diagram)

        nameLabel.text = layout.displayName
        nameLabel.font = YKFont.caption(13, .medium)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0
        nameLabel.textAlignment = .center
        plate.addArrangedSubview(nameLabel)

        detailLabel.text = layout == .standard ? resolved.displayName : nil
        detailLabel.font = YKFont.caption(11)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary
        detailLabel.numberOfLines = 1
        detailLabel.textAlignment = .center
        detailLabel.isHidden = layout != .standard
        plate.addArrangedSubview(detailLabel)

        layer.cornerRadius = YKRadius.card
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        NSLayoutConstraint.activate([
            plate.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            plate.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.sm),
            plate.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.sm),
            plate.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            widthAnchor.constraint(equalToConstant: 104),
            diagram.heightAnchor.constraint(equalToConstant: 92),
        ])

        isAccessibilityElement = true
        accessibilityLabel = layout.displayName
        accessibilityValue = layout == .standard ? resolved.displayName : nil
        accessibilityTraits = .button
        applySelection()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self]) { (card: YKTapZoneCard, _) in
            card.applySelection()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applySelection() {
        layer.borderColor = (isSelected ? YKTokens.accent : YKTokens.separator)
            .resolvedColor(with: traitCollection).cgColor
        layer.borderWidth = isSelected ? 2 : 1
        layer.backgroundColor = (isSelected ? YKTokens.accentSoft : YKTokens.surface)
            .resolvedColor(with: traitCollection).cgColor
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}

// MARK: - Tap zone diagram

/// Draws the zones of one layout from `YKReaderTapZones`, so the picture is the hit map.
@MainActor
final class YKTapZoneDiagramView: UIView {
    private var regions: [(rect: CGRect, glyph: String)] = []

    init(layout: YKTapZoneLayout) {
        super.init(frame: .zero)
        regions = YKReaderTapZones.regions(for: layout).map { region in
            (region.rect, Self.glyph(for: region.region))
        }
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        backgroundColor = YKTokens.surfaceRaised
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        if regions.isEmpty {
            // Disabled: no zone turns a page, one tap shows the controls.
            let hint = UIImageView(
                image: UIImage(
                    systemName: "hand.tap",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular))
            )
            hint.tag = 2
            hint.tintColor = YKTokens.textSecondary
            hint.contentMode = .center
            addSubview(hint)
        } else {
            for item in regions {
                let zone = UIView()
                zone.tag = 1
                zone.backgroundColor = YKTokens.accent.withAlphaComponent(0.22)
                zone.layer.cornerRadius = 4
                zone.isUserInteractionEnabled = false
                addSubview(zone)
                let arrow = UIImageView(
                    image: UIImage(
                        systemName: item.glyph,
                        withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold))
                )
                arrow.tag = 2
                arrow.tintColor = YKTokens.accent
                arrow.contentMode = .center
                zone.addSubview(arrow)
            }
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self]) { (view: YKTapZoneDiagramView, _) in
            view.updateColors()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = bounds.insetBy(dx: 6, dy: 6)
        var index = 0
        for zone in subviews where zone.tag == 1 {
            guard index < regions.count else { break }
            let rect = regions[index].rect
            zone.frame = CGRect(
                x: area.minX + rect.minX * area.width,
                y: area.minY + rect.minY * area.height,
                width: max(0, rect.width * area.width),
                height: max(0, rect.height * area.height)
            ).insetBy(dx: 1, dy: 1)
            zone.subviews.first?.frame = zone.bounds
            index += 1
        }
        subviews.first { $0.tag == 2 && $0.subviews.isEmpty }?.frame = bounds
    }

    private func updateColors() {
        backgroundColor = YKTokens.surfaceRaised
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        for view in subviews {
            switch view.tag {
            case 1: view.backgroundColor = YKTokens.accent.withAlphaComponent(0.22)
            case 2: (view as? UIImageView)?.tintColor = view.superview === self
                ? YKTokens.textSecondary
                : YKTokens.accent
            default: break
            }
        }
    }

    private static func glyph(for region: YKReaderNavRegion) -> String {
        switch region {
        case .prev, .left: "arrow.left"
        case .next, .right: "arrow.right"
        case .menu: "ellipsis"
        }
    }
}

// MARK: - Toolbar preview

/// A preview of the reader bottom toolbar. It draws the real buttons of `YKReaderChromeView` on the
/// app surface. It is decoration: no control, and no node in the accessibility tree.
@MainActor
final class YKReaderToolbarPreview: UIView {
    private let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.mantle
        layer.cornerRadius = YKRadius.card
        layer.cornerCurve = .continuous
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
        ])
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        isUserInteractionEnabled = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self]) { (view: YKReaderToolbarPreview, _) in
            view.backgroundColor = YKTokens.mantle
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(layout: YKReaderBottomToolbar, buttons: [YKReaderToolbarButton]) {
        for row in stack.arrangedSubviews {
            stack.removeArrangedSubview(row)
            row.removeFromSuperview()
        }
        let rows: [[YKReaderToolbarButton]]
        switch layout {
        case .classic: rows = YKReaderToolbarButton.classicRows
        case .compact: rows = YKReaderToolbarButton.compactRows
        case .custom: rows = [buttons]
        }
        for items in rows where !items.isEmpty {
            stack.addArrangedSubview(makeRow(items))
        }
    }

    private func makeRow(_ buttons: [YKReaderToolbarButton]) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        row.spacing = YKSpace.sm
        for button in buttons {
            if button == .slider {
                let track = UIView()
                track.backgroundColor = YKTokens.border
                track.layer.cornerRadius = 2
                track.translatesAutoresizingMaskIntoConstraints = false
                let capsule = UIView()
                capsule.addSubview(track)
                NSLayoutConstraint.activate([
                    track.leadingAnchor.constraint(equalTo: capsule.leadingAnchor),
                    track.trailingAnchor.constraint(equalTo: capsule.trailingAnchor),
                    track.centerYAnchor.constraint(equalTo: capsule.centerYAnchor),
                    track.heightAnchor.constraint(equalToConstant: 4),
                    track.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
                    capsule.heightAnchor.constraint(equalToConstant: 28),
                ])
                row.addArrangedSubview(capsule)
                continue
            }
            let disc = UIView()
            disc.backgroundColor = YKTokens.surfaceRaised
            disc.layer.cornerRadius = 18
            disc.translatesAutoresizingMaskIntoConstraints = false
            let icon = UIImageView(
                image: UIImage(
                    systemName: button.symbol,
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
            )
            icon.tintColor = YKTokens.textSecondary
            icon.contentMode = .center
            icon.translatesAutoresizingMaskIntoConstraints = false
            disc.addSubview(icon)
            NSLayoutConstraint.activate([
                disc.widthAnchor.constraint(equalToConstant: 36),
                disc.heightAnchor.constraint(equalToConstant: 36),
                icon.centerXAnchor.constraint(equalTo: disc.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: disc.centerYAnchor),
            ])
            row.addArrangedSubview(disc)
        }
        return row
    }
}

// MARK: - Slider row

/// One labelled slider with a live value and its own reset. The name, the value and the adjustable
/// action all reach VoiceOver.
@MainActor
final class YKReaderSliderRow: UIView {
    var onChange: ((Float) -> Void)?

    private let valueLabel = UILabel()
    private let slider = UISlider()
    private let resetButton = UIButton(type: .system)
    private let top = UIStackView()
    private let valueText: (Float) -> String

    init(
        title: String,
        value: Float,
        range: ClosedRange<Float>,
        resetTitle: String,
        identifier: String,
        commitsContinuously: Bool = true,
        resetValue: Float? = nil,
        step: Float = 0,
        valueText: @escaping (Float) -> String = { "\(Int($0.rounded())) %" }
    ) {
        self.valueText = valueText
        let target = resetValue ?? range.lowerBound
        super.init(frame: .zero)

        let nameLabel = UILabel()
        nameLabel.text = title
        nameLabel.font = YKFont.body(16, .medium)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0

        valueLabel.font = YKFont.caption(13)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)

        top.addArrangedSubview(nameLabel)
        top.addArrangedSubview(valueLabel)
        top.axis = .horizontal
        top.alignment = .firstBaseline
        top.spacing = YKSpace.sm
        updateLayout()

        slider.minimumValue = range.lowerBound
        slider.maximumValue = range.upperBound
        slider.value = value
        // A stepped slider snaps once at release. A series write saves reading.json, so one save
        // at the end of the drag is enough there.
        slider.isContinuous = commitsContinuously
        slider.heightAnchor.constraint(greaterThanOrEqualToConstant: YoushikiPolicy.minimumHitTarget).isActive = true
        slider.accessibilityIdentifier = identifier
        slider.accessibilityLabel = title
        slider.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if step > 0 { self.slider.value = (self.slider.value / step).rounded() * step }
            self.renderValue()
            self.onChange?(self.slider.value)
        }, for: .valueChanged)

        resetButton.setImage(UIImage(systemName: "arrow.counterclockwise"), for: .normal)
        resetButton.tintColor = YKTokens.textSecondary
        resetButton.accessibilityLabel = resetTitle
        // The reset states the value it returns to, never a silent zero.
        resetButton.accessibilityValue = valueText(target)
        resetButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        resetButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        resetButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.slider.value = target
            self.renderValue()
            self.onChange?(target)
        }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [slider, resetButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm

        let stack = UIStackView(arrangedSubviews: [top, row])
        stack.axis = .vertical
        stack.spacing = YKSpace.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = false
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKReaderSliderRow, _) in
            row.updateLayout()
        }
        renderValue()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A large text size stacks the value under its name, so neither one is squeezed.
    private func updateLayout() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        top.axis = large ? .vertical : .horizontal
        top.alignment = large ? .leading : .firstBaseline
        valueLabel.textAlignment = large ? .left : .right
    }

    func setValue(_ value: Float) {
        guard abs(slider.value - value) > 0.01 else { return }
        slider.value = value
        renderValue()
    }

    /// Shows an honest dependency: readable, not adjustable.
    func setUnavailable(_ unavailable: Bool) {
        slider.isEnabled = !unavailable
        resetButton.isEnabled = !unavailable
        alpha = unavailable ? 0.45 : 1
    }

    private func renderValue() {
        let text = valueText(slider.value)
        valueLabel.text = text
        slider.accessibilityValue = text
    }
}

// MARK: - Pill row

/// A title and one trailing pill action. The Custom toolbar list uses it for Add and Remove.
@MainActor
final class YKReaderPillRow: UIView {
    var onActivate: (() -> Void)?
    /// The toolbar button this row adds or removes. nil on a row without one.
    var toolbarButton: YKReaderToolbarButton?

    var pillTitle: String = "" {
        didSet { button.configuration?.title = pillTitle }
    }

    private let button = UIButton(type: .system)

    init(title: String, pillTitle: String, identifier: String) {
        super.init(frame: .zero)
        let nameLabel = UILabel()
        nameLabel.text = title
        nameLabel.font = YKFont.body(16, .medium)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0

        var config = UIButton.Configuration.plain()
        config.title = pillTitle
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        config.baseForegroundColor = YKTokens.textPrimary
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = YKFont.caption(13, .semibold)
            return outgoing
        }
        button.configuration = config
        button.backgroundColor = YKTokens.surfaceRaised
        button.layer.cornerRadius = 14
        button.layer.cornerCurve = .continuous
        button.accessibilityIdentifier = identifier
        button.accessibilityLabel = "\(pillTitle) \(title)"
        button.addAction(UIAction { [weak self] _ in self?.onActivate?() }, for: .touchUpInside)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true

        let stack = UIStackView(arrangedSubviews: [nameLabel, button])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = YKSpace.md
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        self.pillTitle = pillTitle
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

// MARK: - Card sheet

/// One card of reader controls: a title, one help line and a section, with one dismiss button.
/// Every control inside applies live, so the button names the dismiss and never an Apply.
@MainActor
final class YKReaderCardSheet: YKSheetController {
    private let sheetTitle: String
    private let message: String?
    private let section: YKReaderSection
    private let store: YKReaderSettingsStore
    private var previousOnChange: (@MainActor () -> Void)?
    private var onSelect: (() -> Void)?

    init(title: String, message: String?, section: YKReaderSection, store: YKReaderSettingsStore, onSelect: (() -> Void)? = nil) {
        self.onSelect = onSelect
        sheetTitle = title
        self.message = message
        self.section = section
        self.store = store
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let titleLabel = UILabel()
        titleLabel.text = sheetTitle
        titleLabel.font = YKFont.title(20, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        stack.addArrangedSubview(titleLabel)
        if let message {
            stack.addArrangedSubview(YKReaderSection.info(message))
        }
        stack.addArrangedSubview(section.view)

        // A choice applies and the card closes in the same move, as the reading-mode selection
        // should. Every change is already saved, so no Cancel button is left to press.
        previousOnChange = store.onChange
        store.onChange = { [weak self] in
            guard let self else { return }
            self.section.refresh()
            self.previousOnChange?()
            self.onSelect?()
            self.dismissSheet()
        }
        section.refresh()
        contentDidChange()
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        store.onChange = previousOnChange
    }
}

// MARK: - Extra card

@MainActor
enum YKReaderSettingsCards {
    /// Presents `section` as a card over the top-most screen, which is the reader sheet when the
    /// reader opened it, or the pushed screen in the Settings tab.
    static func show(_ section: YKReaderSection, title: String, store: YKReaderSettingsStore, onSelect: (() -> Void)? = nil) {
        let card = YKReaderCardSheet(
            title: title,
            message: section.message,
            section: section,
            store: store,
            onSelect: onSelect
        )
        YKSheetController.present(card)
    }

    /// Invert tap zones has 4 states, so a switch would drop three of them. It keeps the enum.
    static func invert(store: YKReaderSettingsStore) -> YKReaderSection {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        var rows: [YKChoiceRow] = []
        let key = store.settings.isWebtoonMode ? YKReaderKey.tappingInvertedWebtoon : YKReaderKey.tappingInverted
        let current = store.settings.activeTapInvert
        for mode in YKTapInvert.allCases {
            let row = YKChoiceRow(kind: .radio, title: mode.displayName)
            row.isSelected = mode == current
            row.addAction(UIAction { _ in
                store.set(mode.rawValue, key)
                for other in rows where other !== row { other.isSelected = false }
                row.isSelected = true
            }, for: .valueChanged)
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        return YKReaderSection(view: stack, message: nil, refresh: {})
    }
}

// MARK: - Push screen

/// A Settings → Reader screen. It hosts one section under a pushed top bar with a back button and
/// one title, so a group row opens the same controls the reader sheet shows.
@MainActor
final class YKReaderSettingsScreenController: YKViewController {
    private let screenTitle: String
    private let section: YKReaderSection
    private let store: YKReaderSettingsStore

    init(title: String, section: YKReaderSection, store: YKReaderSettingsStore) {
        screenTitle = title
        self.section = section
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let scroll = UIScrollView()
        scroll.disableOverscroll()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: YKSpace.base, leading: YKSpace.screen, bottom: YKSpace.xxl, trailing: YKSpace.screen)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
        if let message = section.message {
            stack.addArrangedSubview(YKReaderSection.info(message))
        }
        stack.addArrangedSubview(section.view)
        primaryScrollView = scroll

        let bar = YKTopBar(style: .pushed, title: screenTitle)
        bar.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        installTopBar(bar)

        store.onChange = { [weak self] in self?.section.refresh() }
        section.refresh()
    }
}

// MARK: - Factory

/// The one entry point for Settings → Reader. Each screen writes global reader preferences.
@MainActor
enum YKReaderSettingsScreens {
    static func make(_ screen: YKReaderSettingsScreen, context: YKAppContext) -> UIViewController {
        let store = YKReaderSettingsStore(preferences: context.preferences)
        let section = YKReaderSection.make(screen, store: store)
        return YKReaderSettingsScreenController(title: screen.title, section: section, store: store)
    }
}
