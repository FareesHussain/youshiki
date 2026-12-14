import UIKit
import WebKit

/// One generic screen for every settings group that the app owns.
/// Rows come from `YKSettingsCatalog`; toggles and pickers write straight to `YKPreferences`,
/// then apply the matching effect and refresh only the rows that changed.
@MainActor
final class YKSettingsDetailViewController: YKViewController {
    private struct Record {
        let item: YKSettingItem
        let view: UIView
        let row: YKSettingRow?
    }

    private let context: YKAppContext
    private let group: YKSettingsGroup
    private let listView = YKSettingsListView()
    private let banner = YKSettingInfoView("")
    private let bannerSection = YKSettingsSectionView(title: nil)
    private var records: [Record] = []
    private var cacheBytes: Int64?
    private var storage: YKStorageSummary?
    private var categoriesCache: [YKCategory] = []
    private let backupService: YKBackupService

    init(context: YKAppContext, group: YKSettingsGroup) {
        self.context = context
        self.group = group
        backupService = YKBackupService(context: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        listView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listView)
        NSLayoutConstraint.activate([
            listView.topAnchor.constraint(equalTo: view.topAnchor),
            listView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = listView.scrollView

        installTopBar(YKTopBar(
            style: .pushed,
            title: YKText(group.title),
            actions: group == .dataStorage ? [
                .init(id: "backup", symbol: "arrow.up.arrow.down.circle", label: YKText("Backups")) { [weak self] in
                    guard let self else { return }
                    YKSettingsNavigation.push(.backup, from: self, context: self.context)
                },
            ] : []
        ))

        banner.isHidden = true
        bannerSection.add(banner)
        listView.addSection(bannerSection)

        for section in YKSettingsCatalog.sections(for: group) {
            let view = YKSettingsSectionView(title: YKOptionalText(section.title))
            for item in section.items {
                let rowView = makeView(for: item)
                records.append(Record(item: item, view: rowView, row: rowView as? YKSettingRow))
                view.add(rowView)
            }
            listView.addSection(view)
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: .ykReadingChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: .ykLibraryChanged, object: nil)
        refreshAll()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAll()
        reloadMetrics()
    }

    // MARK: Build

    private func makeView(for item: YKSettingItem) -> UIView {
        // zgOe2: theme mode is a pill row and theme colour is a preview grid, not text sheets.
        if item.id == "appearance.mode" {
            let selected = context.preferences.string(YKPref.themeMode, default: "DARK")
            let view = YKAppearanceModePillsView(selectedID: selected)
            view.onSelect = { [weak self] id in
                guard let self else { return }
                self.context.preferences.set(id, for: YKPref.themeMode)
                self.refreshAll()
            }
            return view
        }
        if item.id == "appearance.theme" {
            let selected = context.preferences.string(YKPref.appTheme, default: "CATPPUCCIN")
            let dark = traitCollection.userInterfaceStyle != .light
            let view = YKThemeColorGridView(selectedID: selected, dark: dark)
            view.onSelect = { [weak self] id in
                guard let self else { return }
                self.context.preferences.set(id, for: YKPref.appTheme)
                self.refreshAll()
            }
            return view
        }
        switch item.kind {
        case .info(let text):
            let info = YKSettingInfoView(YKText(text))
            info.accessibilityIdentifier = "settings.info.\(item.id)"
            return info
        case .stepper(let axes):
            let row = YKStepperRow(
                symbol: item.symbol,
                title: YKText(item.title),
                axes: axes.map { YKStepperRow.Axis(name: YKOptionalText($0.name), range: $0.range,
                                                  zeroTitle: YKOptionalText($0.zeroTitle)) },
                values: axes.map { context.preferences.int($0.key, default: $0.value) },
                identifier: "settings.\(item.id)"
            )
            row.onChange = { [weak self] axis, value in
                guard let self, axes.indices.contains(axis) else { return }
                self.context.preferences.set(value, for: axes[axis].key)
                self.refreshAll()
            }
            return row
        case .toggle, .choice, .multi, .navigation, .action:
            break
        }
        let accessory: YKSettingRow.Accessory
        switch item.kind {
        case .toggle:
            accessory = .toggle
        case .choice, .multi, .navigation, .action:
            accessory = .value
        case .info, .stepper:
            accessory = .none
        }
        let row = YKSettingRow(
            symbol: item.symbol,
            title: YKText(item.title),
            subtitle: YKOptionalText(item.subtitle),
            accessory: accessory,
            identifier: "settings.\(item.id)"
        )
        row.onActivate = { [weak self, weak row] in
            guard let self, let row else { return }
            self.activate(item, row: row)
        }
        return row
    }

    @objc private func preferencesChanged() {
        refreshAll()
    }

    // MARK: Refresh

    private func refreshAll() {
        let anchor = topAnchor()
        for record in records {
            let visible = YKSettingsCatalog.isVisible(record.item, context: context)
            record.view.isHidden = !visible
            guard visible else { continue }
            if case .stepper(let axes) = record.item.kind {
                (record.view as? YKStepperRow)?.setValues(
                    axes.map { context.preferences.int($0.key, default: $0.value) })
                continue
            }
            if let themed = record.view as? YKThemeColorGridView {
                themed.refresh(
                    selectedID: context.preferences.string(YKPref.appTheme, default: "CATPPUCCIN"),
                    dark: themed.traitCollection.userInterfaceStyle != .light)
                continue
            }
            if let pills = record.view as? YKAppearanceModePillsView {
                pills.refresh(selectedID: context.preferences.string(YKPref.themeMode, default: "DARK"))
                continue
            }
            guard let row = record.row else { continue }
            switch record.item.kind {
            case .toggle(let key, let value):
                row.setOn(context.preferences.bool(key, default: value))
            case .choice:
                row.setDetail(choiceDetail(record.item))
            case .multi:
                row.setDetail(multiDetail(record.item))
            case .navigation, .action:
                row.setDetail(record.item.detail?(context))
            case .info, .stepper:
                break
            }
        }
        let names = Dictionary(uniqueKeysWithValues: categoriesCache.map { ($0.id, $0.name) })
        for record in records {
            guard let row = record.row else { continue }
            switch record.item.id {
            case "library.editCategories":
                row.setDetail(YKPlural("num_categories", count: categoriesCache.count))
            case "library.defaultCategory":
                row.setDetail(defaultCategoryLabel(
                    context.preferences.string(YKPref.defaultCategory, default: "-1"), names: names))
            case "library.updateCategories":
                row.setDetail(categorySelectionLabel(
                    included: context.preferences.strings(YKPref.updateCategories),
                    excluded: context.preferences.strings(YKPref.updateCategoriesExclude),
                    names: names))
            case "downloads.newCategories":
                row.setDetail(categorySelectionLabel(
                    included: context.preferences.strings(YKPref.downloadNewCategories),
                    excluded: context.preferences.strings(YKPref.downloadNewCategoriesExclude),
                    names: names))
            case "downloads.removeExcluded":
                row.setDetail(categorySelectionLabel(
                    included: [],
                    excluded: context.preferences.strings(YKPref.removeExcludeCategories),
                    names: names))
            default:
                break
            }
        }
        if let record = records.first(where: { $0.item.id == "data.clearCache" }), let row = record.row {
            row.setDetail(cacheBytes.map { YKSettingDisplay.bytes($0) } ?? "Measuring…")
        }
        if let record = records.first(where: { $0.item.id == "data.storage" }), let row = record.row {
            if let storage {
                row.setDetail("\(YKSettingDisplay.bytes(storage.freeBytes)) free")
            } else {
                row.setDetail("Measuring…")
            }
        }
        listView.refreshVisibility()
        listView.layoutIfNeeded()
        restore(anchor)
    }

    // MARK: Scroll anchor

    /// The top visible row and its distance from the top edge.
    /// A row that appears or hides must not move it, so a card close never jumps the list.
    private func topAnchor() -> (view: UIView, delta: CGFloat)? {
        let scroll = listView.scrollView
        let top = scroll.contentOffset.y + scroll.adjustedContentInset.top
        for record in records where !record.view.isHidden {
            let frame = record.view.convert(record.view.bounds, to: scroll)
            if frame.maxY > top { return (record.view, frame.minY - top) }
        }
        return nil
    }

    private func restore(_ anchor: (view: UIView, delta: CGFloat)?) {
        guard let anchor else { return }
        let scroll = listView.scrollView
        let frame = anchor.view.convert(anchor.view.bounds, to: scroll)
        let inset = scroll.adjustedContentInset
        let minimum = -inset.top
        let maximum = max(minimum, scroll.contentSize.height + inset.bottom - scroll.bounds.height)
        let target = min(max(frame.minY - anchor.delta - inset.top, minimum), maximum)
        guard abs(scroll.contentOffset.y - target) > 0.5 else { return }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: false)
    }

    private func categorySelectionLabel(included: [String], excluded: [String],
                                        names: [String: String]) -> String {
        if included.isEmpty && excluded.isEmpty { return YKText("All categories") }
        func list(_ ids: [String]) -> String {
            ids.map { names[$0] ?? $0 }.sorted().joined(separator: ", ")
        }
        var parts: [String] = []
        if !included.isEmpty { parts.append(YKText("Only") + " " + list(included)) }
        if !excluded.isEmpty { parts.append(YKText("Except") + " " + list(excluded)) }
        return parts.joined(separator: " · ")
    }

    private func defaultCategoryLabel(_ id: String, names: [String: String]) -> String {
        id == "-1" || id.isEmpty ? YKText("Default category") : (names[id] ?? YKText("Missing category"))
    }

    private func reloadMetrics() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.cacheBytes = try? await self.context.images.cacheBytes(kind: .page)
            self.storage = try? await self.backupService.storageSummary()
            self.categoriesCache = (try? await self.context.reading.snapshot())?.categories ?? []
            self.refreshAll()
        }
    }

    // MARK: Activate

    private func activate(_ item: YKSettingItem, row: YKSettingRow) {
        clearBanner()
        switch item.kind {
        case .toggle(let key, let value):
            let desired = row.isOn
            guard desired != context.preferences.bool(key, default: value) else { return }
            if item.id == "browse.applyWarnings", !desired {
                authenticate(reason: YKText("Turn off content warning filtering")) { [weak self] in
                    self?.writeToggle(item, key: key, desired: desired)
                }
                return
            }
            writeToggle(item, key: key, desired: desired)
        case .choice(let key, let value, let options):
            presentChoice(item: item, key: key, value: value, options: options)
        case .multi(let key, let value, let options):
            presentMulti(item: item, key: key, value: value, options: options)
        case .action(let action):
            perform(action)
        case .navigation(let destination):
            YKSettingsNavigation.push(destination, from: self, context: context)
        case .info, .stepper:
            break
        }
    }

    private func writeToggle(_ item: YKSettingItem, key: String, desired: Bool) {
        if item.effect == .contentWarnings {
            do {
                try YKExtensionSettings.saveContentWarningPolicy(
                    preferences: context.preferences, paths: context.paths, applyToInstalled: desired)
            } catch {
                showBanner(error.localizedDescription, isError: true)
                refreshAll()
                return
            }
        }
        context.preferences.set(desired, for: key)
        if let group = item.exclusiveGroup, desired {
            for other in records where other.item.exclusiveGroup == group && other.item.id != item.id {
                if case .toggle(let otherKey, _) = other.item.kind {
                    context.preferences.set(false, for: otherKey)
                }
            }
        }
        apply(item.effect)
        refreshAll()
    }

    private func presentChoice(item: YKSettingItem, key: String, value: YKDefaultValue, options: [YKSettingOption]) {
        var shown = options.map { option in
            var option = option
            option.title = YKText(option.title)
            if key != YKPref.dateFormat, let detail = option.detail {
                option.detail = YKText(detail)
            }
            return option
        }
        if key == YKPref.dateFormat {
            shown = shown.map { option in
                var option = option
                option.detail = YKSettingDisplay.dateSample(option.id)
                return option
            }
        }
        let selected = storedChoiceID(key: key, value: value)
        let sheet = YKChoiceSheet(
            title: YKText(item.title),
            message: YKOptionalText(item.subtitle),
            options: shown,
            selectedID: selected
        ) { [weak self] id in
            guard let self else { return }
            self.writeChoice(item: item, key: key, value: value, id: id)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func writeChoice(item: YKSettingItem, key: String, value: YKDefaultValue, id: String) {
        switch value {
        case .int(let fallback):
            context.preferences.set(Int(id) ?? fallback, for: key)
        case .string:
            context.preferences.set(id, for: key)
        default:
            break
        }
        apply(item.effect)
        refreshAll()
    }

    private func presentMulti(item: YKSettingItem, key: String, value: [String], options: [YKSettingOption]) {
        let sheet = YKMultiChoiceSheet(
            title: YKText(item.title),
            message: YKOptionalText(item.subtitle),
            options: options.map { option in
                var option = option
                option.title = YKText(option.title)
                return option
            },
            selected: Set(context.preferences.strings(key, default: value))
        ) { [weak self] selected in
            guard let self else { return }
            if item.effect == .contentWarnings,
               self.requiresAuthentication(old: self.context.preferences.strings(key, default: value), new: Array(selected)) {
                self.authenticate(reason: YKText("Change allowed content warnings")) { [weak self] in
                    self?.writeMulti(item: item, key: key, value: value, options: options, selected: selected)
                }
            } else {
                self.writeMulti(item: item, key: key, value: value, options: options, selected: selected)
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func writeMulti(item: YKSettingItem, key: String, value: [String],
                            options: [YKSettingOption], selected: Set<String>) {
        let ordered = options.map(\.id).filter { selected.contains($0) }
        if item.effect == .contentWarnings {
            do {
                try YKExtensionSettings.saveContentWarningPolicy(
                    preferences: context.preferences, paths: context.paths, allowed: ordered)
            } catch {
                showBanner(error.localizedDescription, isError: true)
                refreshAll()
                return
            }
        }
        context.preferences.set(ordered, for: key)
        apply(item.effect)
        refreshAll()
    }

    private func requiresAuthentication(old: [String], new: [String]) -> Bool {
        let added = Set(new).subtracting(old)
        return added.contains("MIXED") || added.contains("NSFW")
    }

    private func authenticate(reason: String, then action: @escaping @MainActor () -> Void) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let passed = await YKAppLockController.shared.authenticateOwner(reason: reason)
            guard passed else {
                self.showBanner(YKText("Not changed. Owner authentication did not pass."), isError: true)
                self.refreshAll()
                return
            }
            action()
        }
    }

    private func apply(_ effect: YKSettingsEffect) {
        switch effect {
        case .librarySchedule, .backupSchedule:
            YKBackgroundTasks.schedule(context: context)
        case .contentWarnings:
            NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
        case .none, .appearance, .layout, .language:
            break
        }
    }

    // MARK: Details

    private func storedChoiceID(key: String, value: YKDefaultValue) -> String {
        switch value {
        case .int(let fallback):
            return String(context.preferences.int(key, default: fallback))
        case .string(let fallback):
            return context.preferences.string(key, default: fallback)
        default:
            return ""
        }
    }

    private func choiceDetail(_ item: YKSettingItem) -> String? {
        guard case .choice(let key, let value, let options) = item.kind else { return nil }
        let id = storedChoiceID(key: key, value: value)
        let title = YKText(YKSettingOptions.title(options, for: id))
        if key == YKPref.dateFormat {
            return "\(title) (\(YKSettingDisplay.dateSample(id)))"
        }
        return title
    }

    private func multiDetail(_ item: YKSettingItem) -> String? {
        guard case .multi(let key, let value, let options) = item.kind else { return nil }
        let selected = context.preferences.strings(key, default: value)
        guard !selected.isEmpty else { return YKText("None") }
        return selected.map { YKText(YKSettingOptions.title(options, for: $0)) }.joined(separator: ", ")
    }

    // MARK: Banner

    private func showBanner(_ text: String, isError: Bool) {
        banner.setText(text)
        if isError { banner.setError(text) }
        banner.setBanner(isError: isError)
        banner.onDismiss = { [weak self] in self?.clearBanner() }
        let wasHidden = banner.isHidden
        banner.isHidden = false
        bannerSection.refreshVisibility()
        // Slide/fade in (audit #11); Reduce Motion appears without translation.
        if wasHidden, !YKMotion.reduceMotion {
            banner.alpha = 0
            banner.transform = CGAffineTransform(translationX: 0, y: -YKSpace.sm)
            UIView.animate(
                withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                self.banner.alpha = 1
                self.banner.transform = .identity
            }
        } else {
            banner.alpha = 1
            banner.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: text)
        if isError { YKHaptics.warning() }
    }

    private func showMessage(_ text: String) {
        showBanner(text, isError: false)
    }

    /// Brings the banner (first section) into view. `showBanner` already announces it to
    /// VoiceOver; this covers sighted users after `refreshAll()` restores the previous anchor.
    private func scrollBannerIntoView() {
        listView.layoutIfNeeded()
        let scroll = listView.scrollView
        let rect = bannerSection.convert(bannerSection.bounds, to: scroll)
        scroll.scrollRectToVisible(rect, animated: !YKMotion.reduceMotion)
    }

    private func clearBanner() {
        banner.hideBannerIcon()
        banner.isHidden = true
        banner.alpha = 1
        banner.transform = .identity
        bannerSection.refreshVisibility()
    }

    // MARK: Actions

    private func perform(_ action: YKSettingsAction) {
        switch action {
        case .pickDefaultCategory:
            pickDefaultCategory()
        case .pickUpdateCategories:
            pickCategories(includeKey: YKPref.updateCategories, excludeKey: YKPref.updateCategoriesExclude)
        case .pickDownloadNewCategories:
            pickCategories(includeKey: YKPref.downloadNewCategories, excludeKey: YKPref.downloadNewCategoriesExclude)
        case .pickRemoveExcludeCategories:
            pickExcludedCategories()
        case .filterColor:
            let current = context.preferences.int(YKPref.colorFilterValue, default: 0)
            YKSheetController.present(YKColorChoiceSheet(selected: current) { [weak self] value in
                guard let self else { return }
                self.context.preferences.set(value, for: YKPref.colorFilterValue)
                self.refreshAll()
            }, from: self)
        case .editBrightness:
            let current = context.preferences.int(YKPref.customBrightnessValue, default: 0)
            YKSheetController.present(YKBrightnessSheet(initial: current) { [weak self] value in
                guard let self, YKSettingValidation.brightness(value) else { return }
                self.context.preferences.set(value, for: YKPref.customBrightnessValue)
                self.refreshAll()
            }, from: self)
        case .storageDetails:
            showStorage()
        case .clearChapterCache:
            clearChapterCache()
        case .exportCSV:
            exportCSV()
        case .exportDiagnostics:
            exportDiagnostics()
        case .lastBackupDetails:
            showLastBackup()
        case .refreshMetadata:
            run(YKText("Library metadata refreshed.")) { [context] in
                try await context.updater.refreshMetadata()
            }
        case .refreshCovers:
            run(YKText("Library covers refreshed.")) { [context] in
                try await context.updater.refreshCovers()
            }
        case .updateLibraryNow:
            run(YKText("Library update finished.")) { [context] in
                try await context.updater.update(mangaIDs: nil, manual: true)
            }
        case .resetViewerFlags:
            resetViewerFlags()
        case .clearHistory:
            clearHistory()
        case .clearDatabase:
            clearDatabase()
        case .reindexDownloads:
            reindexDownloads()
        case .clearCookies:
            clearCookies()
        case .clearWebViewData:
            clearWebViewData()
        case .resetSettings:
            resetSettings()
        case .openAppSettings:
            openAppSettings()
        case .chooseAppIcon:
            chooseAppIcon()
        case .openHelp:
            open("https://mihon.app/docs/guides/troubleshooting/")
        case .appUpdateInfo:
            showUpdateInfo()
        case .revokeExtensionTrust:
            revokeTrust()
        case .editDoH:
            presentDoH()
        case .editUserAgent:
            presentUserAgent()
        case .resetUserAgent:
            configureUserAgent("")
        }
    }

    // MARK: Categories

    private func categories() async -> [YKCategory] {
        (try? await context.reading.snapshot())?.categories ?? []
    }

    private func pickDefaultCategory() {
        let stored = context.preferences.string(YKPref.defaultCategory, default: "-1")
        Task { @MainActor [weak self] in
            guard let self else { return }
            let categories = await self.categories()
            let options = [YKSettingOption(id: "-1", title: YKText("Default category"))]
                + categories.map { YKSettingOption(id: $0.id, title: $0.name) }
            let sheet = YKChoiceSheet(
                title: YKText("Default category"),
                options: options,
                selectedID: stored
            ) { [weak self] id in
                guard let self else { return }
                self.context.preferences.set(id, for: YKPref.defaultCategory)
                self.refreshAll()
            }
            YKSheetController.present(sheet, from: self)
        }
    }

    private func pickCategories(includeKey: String, excludeKey: String) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let categories = await self.categories()
            let sheet = YKCategorySelectionSheet(
                title: YKText("Categories"),
                message: YKText("Choose categories to include or exclude. A category cannot be in both lists."),
                categories: categories,
                included: Set(self.context.preferences.strings(includeKey)),
                excluded: Set(self.context.preferences.strings(excludeKey))
            ) { [weak self] included, excluded in
                guard let self,
                      YKSettingValidation.categorySelection(included: Array(included), excluded: Array(excluded)) else { return }
                self.context.preferences.set(Array(included), for: includeKey)
                self.context.preferences.set(Array(excluded), for: excludeKey)
                YKBackgroundTasks.schedule(context: self.context)
                self.refreshAll()
            }
            YKSheetController.present(sheet, from: self)
        }
    }

    private func pickExcludedCategories() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let categories = await self.categories()
            let options = categories.map { YKSettingOption(id: $0.id, title: $0.name) }
            let sheet = YKMultiChoiceSheet(
                title: YKText("Excluded categories"),
                message: YKText("Read chapters in these categories stay downloaded."),
                options: options,
                selected: Set(self.context.preferences.strings(YKPref.removeExcludeCategories))
            ) { [weak self] selected in
                guard let self else { return }
                let ordered = options.map(\.id).filter { selected.contains($0) }
                self.context.preferences.set(ordered, for: YKPref.removeExcludeCategories)
                self.refreshAll()
            }
            YKSheetController.present(sheet, from: self)
        }
    }

    // MARK: Storage

    private func showStorage() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let summary = try await self.backupService.storageSummary()
                self.storage = summary
                let capacity = Self.volumeCapacity(for: self.context.paths.root)
                var details: [(String, String)] = [
                    (YKText("Library"), YKSettingDisplay.bytes(summary.libraryBytes)),
                    (YKText("Local source"), YKSettingDisplay.bytes(summary.localSourceBytes)),
                    (YKText("Downloads"), YKSettingDisplay.bytes(summary.downloadBytes)),
                    (YKText("Backups"), YKSettingDisplay.bytes(summary.backupBytes)),
                    (YKText("Cache"), YKSettingDisplay.bytes(summary.cacheBytes)),
                    (YKText("Free"), YKSettingDisplay.bytes(summary.freeBytes)),
                ]
                if let capacity {
                    details.append((YKText("Volume capacity"), YKSettingDisplay.bytes(capacity)))
                }
                details.append((YKText("Location"), self.context.paths.root.path))
                let sheet = YKInfoSheet(
                    title: YKText("Storage usage"),
                    message: YKText("Real bytes in the app container. Cache is excluded from backup."),
                    details: details
                )
                YKSheetController.present(sheet, from: self)
                self.refreshAll()
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
            }
        }
    }

    private static func volumeCapacity(for url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey]),
              let capacity = values.volumeTotalCapacity else { return nil }
        return Int64(capacity)
    }

    private func clearChapterCache() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let bytes = (try? await self.context.images.cacheBytes(kind: .page)) ?? 0
            guard bytes > 0 else {
                self.showMessage(YKText("The chapter cache is empty."))
                return
            }
            confirm(
                title: YKText("Clear chapter cache?"),
                message: YKText("This removes \(YKSettingDisplay.bytes(bytes)) of cached pages. Downloaded chapters stay."),
                actionTitle: YKText("Clear")
            ) { [weak self] in
                guard let self else { return }
                Task { @MainActor in
                    do {
                        try await self.context.images.clearCache(kind: .page)
                        YKReaderPageSource.clearPageListCache(paths: self.context.paths)
                        self.cacheBytes = 0
                        self.showMessage(YKText("Chapter cache cleared."))
                        self.refreshAll()
                    } catch {
                        self.showBanner(error.localizedDescription, isError: true)
                    }
                }
            }
        }
    }

    private func clearWebViewData() {
        confirm(
            title: YKText("Clear WebView data?"),
            message: YKText("This removes the source browser's cookies and cache. System sign-in data stays in iOS."),
            actionTitle: YKText("Clear")
        ) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await WKWebsiteDataStore.default().removeData(
                    ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
                self.showMessage(YKText("WebView data cleared."))
            }
        }
    }

    // MARK: CSV

    private func exportCSV() {
        let sheet = YKCSVSheet { [weak self] choice in
            guard let self else { return }
            let resolved = choice.resolved
            Task { @MainActor in
                do {
                    let options = YKCSVOptions(
                        includeTitle: resolved.title,
                        includeAuthor: resolved.author,
                        includeArtist: resolved.artist
                    )
                    let result = try await self.backupService.exportCSV(options: options)
                    self.share(result.url)
                } catch {
                    self.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func share(_ url: URL) {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = view
        controller.popoverPresentationController?.sourceRect = CGRect(
            x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(controller, animated: true)
    }

    // MARK: Diagnostics

    private func exportDiagnostics() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let text = await YKDiagnosticsReport.make(context: self.context)
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "yyyy-MM-dd-HH-mm"
                let name = "youshiki-diagnostics-\(formatter.string(from: Date())).txt"
                let url = self.context.paths.caches.appendingPathComponent(name)
                try text.write(to: url, atomically: true, encoding: .utf8)
                self.share(url)
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: Backup

    private func showLastBackup() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let milliseconds = self.context.preferences.int(YKPref.lastAutoBackup, default: 0)
            let last = milliseconds > 0
                ? YKSettingDisplay.formattedDate(Date(timeIntervalSince1970: Double(milliseconds) / 1_000), pattern: "")
                : YKText("Never")
            let files = (try? self.backupService.backupFiles()) ?? []
            let automatic = files.filter(\.automatic).count
            let sheet = YKInfoSheet(
                title: YKText("Last automatic backup"),
                message: last,
                details: [
                    (YKText("Backup files"), "\(files.count)"),
                    (YKText("Automatic files"), "\(automatic)"),
                    (YKText("Interval"), YKText(YKSettingOptions.title(YKSettingOptions.backupIntervals,
                        for: String(self.context.preferences.int(YKPref.backupInterval, default: 12))))),
                ]
            )
            YKSheetController.present(sheet, from: self)
        }
    }

    // MARK: Reset and clear

    private func resetViewerFlags() {
        confirm(
            title: YKText("Reset viewer flags?"),
            message: YKText("Clears the per-series reading mode and orientation. Chapter filters, notes and progress stay."),
            actionTitle: YKText("Reset")
        ) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                do {
                    try await self.context.reading.update { state in
                        for id in Array(state.mangaOptions.keys) {
                            state.mangaOptions[id]?["reader.mode"] = nil
                            state.mangaOptions[id]?["reader.orientation"] = nil
                        }
                    }
                    NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                    self.showMessage(YKText("Viewer flags reset."))
                } catch {
                    self.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    private func clearHistory() {
        confirm(
            title: YKText("Clear reading history?"),
            message: YKText("Removes the history list. Library entries, chapter progress and bookmarks stay."),
            actionTitle: YKText("Clear")
        ) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                do {
                    try await self.context.reading.update { state in state.history.removeAll() }
                    NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                    self.showMessage(YKText("Reading history cleared."))
                } catch {
                    self.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    /// Mihon `pref_clear_database`: the screen picks the sources and carries `clear_db_exclude_read`.
    private func clearDatabase() {
        navigationController?.pushViewController(
            YKClearDatabaseViewController(context: context), animated: true)
    }

    /// Mihon `pref_invalidate_download_cache`: reads the download folder again and adds any file
    /// the job list missed. Idempotent, so a second run adds nothing.
    private func reindexDownloads() {
        Task { @MainActor in
            do {
                let result = try await YKDownloadReconcile.rebuild(context: self.context)
                NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
                self.showMessage(YKText("Reindexed \(result.added) downloads."))
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
            }
        }
    }

    private func clearCookies() {
        confirm(
            title: YKText("Clear all cookies?"),
            message: YKText("Every source loses its cookie session. You may have to sign in again."),
            actionTitle: YKText("Clear")
        ) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                do {
                    let cleared = try await YKEngineAPI.clearCookies(sourceID: "")
                    self.showMessage(YKText("Cleared \(cleared) cookies."))
                } catch {
                    self.showBanner(error.localizedDescription, isError: true)
                }
            }
        }
    }

    private func resetSettings() {
        confirm(
            title: YKText("Reset all settings?"),
            message: YKText("This overwrites \(YKSettingsDefaults.resettable.count) stored preferences with the app defaults, including the theme, the library display and the reader values. Library entries, reading history, downloads, backups, source preferences and credentials stay."),
            actionTitle: YKText("Reset")
        ) { [weak self] in
            guard let self else { return }
            for entry in YKSettingsDefaults.resettable {
                switch entry.value {
                case .bool(let value): self.context.preferences.set(value, for: entry.key)
                case .int(let value): self.context.preferences.set(value, for: entry.key)
                case .double(let value): self.context.preferences.set(value, for: entry.key)
                case .string(let value): self.context.preferences.set(value, for: entry.key)
                case .strings(let value): self.context.preferences.set(value, for: entry.key)
                }
            }
            YKBackgroundTasks.schedule(context: self.context)
            self.refreshAll()
            self.showMessage(YKText("Settings reset to the app defaults."))
        }
    }

    private func revokeTrust() {
        confirm(
            title: YKText("Revoke extension trust?"),
            message: YKText("Every installed extension stops loading until you trust its signer again."),
            actionTitle: YKText("Revoke")
        ) { [weak self] in
            guard let self else { return }
            do {
                try YKExtensionTrust.revokeAll(paths: self.context.paths)
                self.showMessage(YKText("Extension trust revoked."))
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: Network

    private func presentDoH() {
        let current = context.preferences.int(YKPref.dohProvider, default: -1)
        let options = YKSettingOptions.dohProviders.map { option in
            var option = option
            option.title = YKText(option.title)
            return option
        }
        let sheet = YKChoiceSheet(
            title: YKText("DNS over HTTPS"),
            message: YKText("The engine writes this on the next JVM start. Only a successful reply changes the stored value."),
            options: options,
            selectedID: String(current)
        ) { [weak self] id in
            guard let self else { return }
            let provider = Int(id) ?? -1
            let userAgent = self.context.preferences.string(YKPref.userAgent)
            Task { @MainActor in
                do {
                    let reply = try await self.configureNetwork(userAgent: userAgent, doh: provider)
                    self.context.preferences.set(reply.userAgent, for: YKPref.userAgent)
                    self.context.preferences.set(reply.doh, for: YKPref.dohProvider)
                    self.showNetworkResult(restart: reply.restart)
                } catch {
                    self.showBanner(error.localizedDescription, isError: true)
                    self.refreshAll()
                }
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentUserAgent() {
        let current = context.preferences.string(YKPref.userAgent)
        let sheet = YKTextInputSheet(
            title: YKText("User agent"),
            message: YKText("Leave it empty for the pinned engine default. Only visible ASCII and tab are accepted."),
            initial: current,
            placeholder: YKText("App default"),
            validate: { value in
                YKSettingValidation.userAgent(value)
                    ? nil
                    : YKText("Use visible ASCII characters only. A line break is not allowed.")
            }
        ) { [weak self] value in
            self?.configureUserAgent(value)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func configureUserAgent(_ value: String) {
        let provider = context.preferences.int(YKPref.dohProvider, default: -1)
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let reply = try await self.configureNetwork(userAgent: value, doh: provider)
                self.context.preferences.set(reply.userAgent, for: YKPref.userAgent)
                self.context.preferences.set(reply.doh, for: YKPref.dohProvider)
                self.showNetworkResult(restart: reply.restart)
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
                self.refreshAll()
            }
        }
    }

    private func configureNetwork(userAgent: String, doh: Int) async throws
        -> (userAgent: String, doh: Int, restart: Bool) {
        let payload: [String: Any] = ["userAgent": userAgent, "dohProvider": doh]
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let json = String(data: data, encoding: .utf8) else {
            throw YKNetworkConfigurationError.rejected(YKText("The network configuration is not valid JSON."))
        }
        let reply = try await EngineClient.call(
            "configureNetwork", [context.paths.root.path, json])
        guard reply["ok"] as? Bool == true else {
            let message = reply["error"] as? String ?? YKText("The engine rejected the network configuration.")
            throw YKNetworkConfigurationError.rejected(message)
        }
        return (
            reply["userAgent"] as? String ?? userAgent,
            reply["dohProvider"] as? Int ?? doh,
            reply["restartRequired"] as? Bool ?? true
        )
    }

    private func showNetworkResult(restart: Bool) {
        refreshAll()
        if restart {
            YKAlert.present(
                title: YKText("Restart required"),
                message: YKText("The engine applies the network configuration on the next JVM start. Close and open Youshiki. No current request is changed."),
                actions: [YKAlertAction(YKText("OK"))],
                from: view
            )
        } else {
            showMessage(YKText("Network configuration updated."))
        }
    }

    // MARK: About and links

    private func showUpdateInfo() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        let bundleID = Bundle.main.bundleIdentifier ?? "—"
        let date = Bundle.main.executableURL.flatMap { url -> Date? in
            (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }.map { YKSettingDisplay.formattedDate($0, pattern: "yyyy-MM-dd HH:mm") } ?? "—"
        let sheet = YKInfoSheet(
            title: YKText("Update information"),
            message: YKText("This is a private iOS build. Xcode or TestFlight installs updates. The Mihon release feed ships Android APKs and cannot install on iOS."),
            details: [
                (YKText("Version"), version),
                (YKText("Build"), build),
                (YKText("Build date"), date),
                (YKText("Bundle"), bundleID),
            ]
        )
        YKSheetController.present(sheet, from: self)
    }

    private func chooseAppIcon() {
        let sheet = YKAppIconSheet(selected: YKAppIcon.current) { [weak self] icon in
            YKAppIcon.apply(icon) { message in
                guard let self else { return }
                if let message {
                    self.showBanner(message, isError: true)
                    self.refreshAll()
                    self.scrollBannerIntoView()
                } else {
                    self.clearBanner()
                    self.refreshAll()
                }
            }
        }
        YKSheetController.present(sheet, from: self)
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor in
                self?.showBanner(YKText("iOS did not open the app settings."), isError: true)
            }
        }
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor in
                self?.showBanner(YKText("The link did not open."), isError: true)
            }
        }
    }

    // MARK: Helpers

    private func confirm(
        title: String, message: String, actionTitle: String,
        then action: @escaping @MainActor () -> Void
    ) {
        YKAlert.present(
            title: title,
            message: message,
            actions: [
                YKAlertAction(YKText("Cancel"), style: .cancel),
                YKAlertAction(actionTitle, style: .destructive) { action() },
            ],
            from: view
        )
    }

    private func run(_ success: String, _ operation: @escaping @MainActor () async throws -> Void) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await operation()
                self.showMessage(success)
            } catch {
                self.showBanner(error.localizedDescription, isError: true)
            }
        }
    }
}



// MARK: - Appearance previews (zgOe2)

/// Theme-mode pills (INDEX: 34 pt, selected = accent-soft + accent stroke). Selecting
/// applies at once and stays on screen, so modes can be compared without reopening a sheet.
@MainActor
private final class YKAppearanceModePillsView: UIView {
    var onSelect: (@MainActor (String) -> Void)?
    private let pills: YKPills
    private static let ids = ["SYSTEM", "LIGHT", "DARK"]

    init(selectedID: String) {
        let titles = YKSettingOptions.themeModes.map { YKText($0.title) }
        let index = Self.ids.firstIndex(of: selectedID.uppercased()) ?? 2
        pills = YKPills(titles: titles, selectedIndex: index, inset: 0, style: .pill)
        super.init(frame: .zero)
        pills.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pills)
        NSLayoutConstraint.activate([
            pills.topAnchor.constraint(equalTo: topAnchor),
            pills.bottomAnchor.constraint(equalTo: bottomAnchor),
            pills.leadingAnchor.constraint(equalTo: leadingAnchor),
            pills.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        pills.onSelect = { [weak self] index in
            guard let self, Self.ids.indices.contains(index) else { return }
            self.onSelect?(Self.ids[index])
        }
        accessibilityIdentifier = "settings.appearance.modePills"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func refresh(selectedID: String) {
        guard let index = Self.ids.firstIndex(of: selectedID.uppercased()) else { return }
        if pills.selectedIndex != index { pills.selectedIndex = index }
    }
}

/// One theme-colour preview cell: candidate mantle/surface/accent chips (zgOe2).
@MainActor
private final class YKThemeColorCell: UIControl {
    let theme: YKTheme
    private let preview = UIView()
    private let inner = UIView()
    private let bar = UIView()
    private let dot = UIView()
    private let check = UIImageView()
    private let nameLabel = UILabel()

    init(theme: YKTheme, title: String) {
        self.theme = theme
        super.init(frame: .zero)
        preview.layer.cornerRadius = YKRadius.control
        preview.layer.cornerCurve = .continuous
        preview.layer.borderWidth = 1
        preview.translatesAutoresizingMaskIntoConstraints = false
        addSubview(preview)
        inner.layer.cornerRadius = 8
        inner.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(inner)
        bar.layer.cornerRadius = 2
        bar.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(bar)
        dot.layer.cornerRadius = 5
        dot.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(dot)
        check.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        check.contentMode = .center
        check.backgroundColor = YKTokens.accent
        check.tintColor = YKTokens.onAccent
        check.layer.cornerRadius = 9
        check.clipsToBounds = true
        check.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(check)
        nameLabel.text = title
        nameLabel.font = YKFont.caption(13)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 1
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.7
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(nameLabel)
        NSLayoutConstraint.activate([
            preview.topAnchor.constraint(equalTo: topAnchor),
            preview.leadingAnchor.constraint(equalTo: leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: trailingAnchor),
            preview.heightAnchor.constraint(equalToConstant: 84),
            bar.topAnchor.constraint(equalTo: preview.topAnchor, constant: YKSpace.md),
            bar.leadingAnchor.constraint(equalTo: preview.leadingAnchor, constant: YKSpace.md),
            bar.widthAnchor.constraint(equalToConstant: 36),
            bar.heightAnchor.constraint(equalToConstant: 6),
            inner.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: YKSpace.md),
            inner.leadingAnchor.constraint(equalTo: preview.leadingAnchor, constant: YKSpace.md),
            inner.widthAnchor.constraint(equalToConstant: 52),
            inner.heightAnchor.constraint(equalToConstant: 32),
            dot.trailingAnchor.constraint(equalTo: preview.trailingAnchor, constant: -YKSpace.md),
            dot.bottomAnchor.constraint(equalTo: preview.bottomAnchor, constant: -YKSpace.md),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            check.trailingAnchor.constraint(equalTo: preview.trailingAnchor, constant: -YKSpace.sm),
            check.bottomAnchor.constraint(equalTo: preview.bottomAnchor, constant: -YKSpace.sm),
            check.widthAnchor.constraint(equalToConstant: 18),
            check.heightAnchor.constraint(equalToConstant: 18),
            nameLabel.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: YKSpace.xs),
            nameLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            nameLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            nameLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func refresh(selected: Bool, dark: Bool) {
        let traits = traitCollection.modifyingTraits { traits in
            traits.userInterfaceStyle = dark ? .dark : .light
        }
        let palette = theme == .monet
            ? YKTokens.palette(for: traits)
            : YKPalette.base(theme, dark ? .dark : .light)
        preview.backgroundColor = palette.mantle
        preview.layer.borderWidth = selected ? 2 : 1
        preview.layer.borderColor = (selected ? palette.accent : palette.border)
            .resolvedColor(with: traits).cgColor
        inner.backgroundColor = palette.surface
        bar.backgroundColor = palette.text.withAlphaComponent(0.35)
        dot.backgroundColor = palette.accent
        dot.isHidden = selected
        check.isHidden = !selected
        check.backgroundColor = palette.accent
        check.tintColor = palette.accentInk
        nameLabel.textColor = selected ? YKTokens.accent : YKTokens.textSecondary
        accessibilityTraits = selected ? [.button, .selected] : .button
    }
}

/// The theme-colour grid (zgOe2). A tap previews live and the grid stays open.
@MainActor
private final class YKThemeColorGridView: UIView {
    var onSelect: (@MainActor (String) -> Void)?
    private var cells: [YKThemeColorCell] = []
    private var selectedID: String

    init(selectedID: String, dark: Bool) {
        self.selectedID = selectedID.uppercased()
        super.init(frame: .zero)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = YKSpace.md
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        let themes = YKTheme.allCases
        for start in stride(from: 0, to: themes.count, by: 3) {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = YKSpace.md
            row.distribution = .fillEqually
            for theme in themes[start..<min(start + 3, themes.count)] {
                let cell = YKThemeColorCell(theme: theme, title: theme.label)
                cell.addAction(UIAction { [weak self, weak cell] _ in
                    guard let self, let cell else { return }
                    self.onSelect?(cell.theme.rawValue)
                }, for: .touchUpInside)
                cells.append(cell)
                row.addArrangedSubview(cell)
            }
            stack.addArrangedSubview(row)
        }
        for cell in cells {
            cell.refresh(selected: cell.theme.rawValue == self.selectedID, dark: dark)
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (grid: YKThemeColorGridView, _) in
            grid.refresh(selectedID: grid.selectedID, dark: grid.traitCollection.userInterfaceStyle != .light)
        }
        accessibilityIdentifier = "settings.appearance.themeGrid"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func refresh(selectedID: String, dark: Bool) {
        self.selectedID = selectedID.uppercased()
        for cell in cells {
            cell.refresh(selected: cell.theme.rawValue == self.selectedID, dark: dark)
        }
    }
}

/// A rejected network configuration. The engine wrote nothing.
private enum YKNetworkConfigurationError: LocalizedError {
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .rejected(let message): message
        }
    }
}
