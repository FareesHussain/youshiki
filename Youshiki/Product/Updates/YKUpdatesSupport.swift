import UIKit

// MARK: - Filter model

enum YKUpdatesTriState: Int, CaseIterable, Sendable {
    case disabled = 0
    case include = 1
    case exclude = 2

    var next: YKUpdatesTriState {
        switch self {
        case .disabled: .include
        case .include: .exclude
        case .exclude: .disabled
        }
    }
}

struct YKUpdateFilterContext: Sendable, Equatable {
    var isRead: Bool
    var page: Int
    var isBookmarked: Bool
    var isDownloaded: Bool
    var categories: Set<String>
    var excludedScanlators: Set<String>
    var scanlator: String?
}

struct YKUpdatesFilter: Sendable, Equatable {
    var downloaded: YKUpdatesTriState = .disabled
    var unread: YKUpdatesTriState = .disabled
    var started: YKUpdatesTriState = .disabled
    var bookmarked: YKUpdatesTriState = .disabled
    var hideExcludedScanlators = false
    var includedCategories: Set<String> = []
    var excludedCategories: Set<String> = []

    var isActive: Bool {
        downloaded != .disabled || unread != .disabled || started != .disabled || bookmarked != .disabled
            || hideExcludedScanlators || !includedCategories.isEmpty || !excludedCategories.isEmpty
    }

    @MainActor
    init(preferences: YKPreferences) {
        downloaded = YKUpdatesTriState(rawValue: preferences.int("pref_filter_updates_downloaded", default: 0)) ?? .disabled
        unread = YKUpdatesTriState(rawValue: preferences.int("pref_filter_updates_unread", default: 0)) ?? .disabled
        started = YKUpdatesTriState(rawValue: preferences.int("pref_filter_updates_started", default: 0)) ?? .disabled
        bookmarked = YKUpdatesTriState(rawValue: preferences.int("pref_filter_updates_bookmarked", default: 0)) ?? .disabled
        hideExcludedScanlators = preferences.bool("pref_filter_updates_hide_excluded_scanlators", default: false)
        includedCategories = Set(preferences.strings("pref_filter_updates_included_categories", default: []))
        excludedCategories = Set(preferences.strings("pref_filter_updates_excluded_categories", default: []))
    }

    init() {}

    @MainActor
    func save(to preferences: YKPreferences) {
        preferences.set(downloaded.rawValue, for: "pref_filter_updates_downloaded")
        preferences.set(unread.rawValue, for: "pref_filter_updates_unread")
        preferences.set(started.rawValue, for: "pref_filter_updates_started")
        preferences.set(bookmarked.rawValue, for: "pref_filter_updates_bookmarked")
        preferences.set(hideExcludedScanlators, for: "pref_filter_updates_hide_excluded_scanlators")
        preferences.set(includedCategories.sorted(), for: "pref_filter_updates_included_categories")
        preferences.set(excludedCategories.sorted(), for: "pref_filter_updates_excluded_categories")
    }

    nonisolated func matches(_ item: YKUpdateFilterContext) -> Bool {
        if hideExcludedScanlators, let scanlator = item.scanlator,
           item.excludedScanlators.contains(scanlator) { return false }
        switch downloaded {
        case .disabled: break
        case .include: guard item.isDownloaded else { return false }
        case .exclude: guard !item.isDownloaded else { return false }
        }
        switch unread {
        case .disabled: break
        case .include: guard !item.isRead else { return false }
        case .exclude: guard item.isRead else { return false }
        }
        switch started {
        case .disabled: break
        case .include: guard item.page > 0, !item.isRead else { return false }
        case .exclude: guard !(item.page > 0 && !item.isRead) else { return false }
        }
        switch bookmarked {
        case .disabled: break
        case .include: guard item.isBookmarked else { return false }
        case .exclude: guard !item.isBookmarked else { return false }
        }
        return YKUpdateRules.categoryMatches(
            categoryIDs: item.categories,
            included: includedCategories,
            excluded: excludedCategories)
    }
}

// MARK: - Category selection

struct YKCategorySelection: Sendable, Equatable {
    var included: Set<String>
    var excluded: Set<String>
}

@MainActor
private enum YKSheetButton {
    static func make(
        title: String, primary: Bool, handler: @escaping @MainActor () -> Void
    ) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = YKFont.body(16, .semibold)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.setTitleColor(primary ? YKTokens.onAccent : YKTokens.textPrimary, for: .normal)
        button.backgroundColor = primary ? YKTokens.accent : YKTokens.surface
        button.layer.cornerRadius = YKRadius.control
        button.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addAction(UIAction { _ in MainActor.assumeIsolated { handler() } }, for: .touchUpInside)
        return button
    }
}

/// Three-state category filter. It returns include and exclude sets to the caller.
final class YKCategoryFilterSheetController: YKResultSheetController<YKCategorySelection> {
    private let categories: [YKCategory]
    private var states: [String: YKUpdatesTriState] = [:]

    init(categories: [YKCategory], selection: YKCategorySelection) {
        self.categories = categories
        super.init(nibName: nil, bundle: nil)
        for id in selection.included { states[id] = .include }
        for id in selection.excluded { states[id] = .exclude }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        let rows = ([YKCategory(id: YKUpdateRules.systemCategoryID, name: YKText("Default"),
                                 order: -1, sort: nil, ascending: nil)]
            + categories.sorted { $0.order == $1.order ? $0.name < $1.name : $0.order < $1.order })
        let header = UILabel()
        header.text = YKText("Filter categories")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        let body = UILabel()
        body.text = YKText("Include or exclude the categories that updates and Upcoming use.")
        body.font = YKFont.body(14)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        stack.addArrangedSubview(body)

        for category in rows {
            let name = UILabel()
            name.text = category.name
            name.font = YKFont.body(15, .medium)
            name.adjustsFontForContentSizeCategory = true
            name.textColor = YKTokens.textPrimary
            let state = states[category.id] ?? .disabled
            let pills = YKPills(titles: [YKText("Off"), YKText("Include"), YKText("Exclude")],
                                selectedIndex: state.rawValue, inset: 0)
            pills.onSelect = { [weak self] index in
                self?.states[category.id] = YKUpdatesTriState(rawValue: index) ?? .disabled
            }
            let group = UIStackView(arrangedSubviews: [name, pills])
            group.axis = .vertical
            group.spacing = YKSpace.xs
            stack.addArrangedSubview(group)
        }

        setFooter([
            YKSheetButton.make(title: YKText("Clear"), primary: false) { [weak self] in
                self?.finish(YKCategorySelection(included: [], excluded: []))
            },
            YKSheetButton.make(title: YKText("Apply", key: "action_apply"), primary: true) { [weak self] in
                guard let self else { return }
                var included: Set<String> = []
                var excluded: Set<String> = []
                for (id, state) in self.states {
                    switch state {
                    case .disabled: break
                    case .include: included.insert(id)
                    case .exclude: excluded.insert(id)
                    }
                }
                self.finish(YKCategorySelection(included: included, excluded: excluded))
            },
        ])
    }
}

// MARK: - Updates filter sheet

/// The four tri-state filters, excluded scanlators and categories. It edits a draft
/// and applies only on the footer buttons, so the screen behind the sheet never reloads mid-edit.
final class YKUpdatesFilterSheetController: YKSheetController {
    private let categories: [YKCategory]
    private var draft: YKUpdatesFilter
    private let onApply: @MainActor (YKUpdatesFilter) -> Void
    private var excludedToggle: YKToggle?
    private var categoriesButton: YKDropdownButton?
    private var applied = false

    init(categories: [YKCategory], filter: YKUpdatesFilter, onApply: @escaping @MainActor (YKUpdatesFilter) -> Void) {
        self.categories = categories
        draft = filter
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = UILabel()
        header.text = YKText("Filter updates")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        let keys: [(String, String, YKUpdatesTriState)] = [
            ("downloaded", YKText("Downloaded", key: "label_downloaded"), draft.downloaded),
            ("unread", YKText("Unread", key: "action_filter_unread"), draft.unread),
            ("started", YKText("Started", key: "label_started"), draft.started),
            ("bookmarked", YKText("Bookmarked", key: "action_filter_bookmarked"), draft.bookmarked),
        ]
        for (key, title, value) in keys {
            let label = UILabel()
            label.text = title
            label.font = YKFont.body(15, .medium)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = YKTokens.textPrimary
            let pills = YKPills(titles: [YKText("Any"), YKText("Include"), YKText("Exclude")],
                                selectedIndex: value.rawValue, inset: 0)
            pills.onSelect = { [weak self] index in
                guard let self else { return }
                let state = YKUpdatesTriState(rawValue: index) ?? .disabled
                switch key {
                case "downloaded": self.draft.downloaded = state
                case "unread": self.draft.unread = state
                case "started": self.draft.started = state
                default: self.draft.bookmarked = state
                }
            }
            let group = UIStackView(arrangedSubviews: [label, pills])
            group.axis = .vertical
            group.spacing = YKSpace.xs
            stack.addArrangedSubview(group)
        }

        let toggleRow = UIView()
        let toggleLabel = UILabel()
        toggleLabel.text = YKText("Filter excluded scanlators", key: "action_filter_excluded_scanlators")
        toggleLabel.font = YKFont.body(15)
        toggleLabel.adjustsFontForContentSizeCategory = true
        toggleLabel.textColor = YKTokens.textPrimary
        toggleLabel.numberOfLines = 0
        let toggle = YKToggle()
        toggle.isOn = draft.hideExcludedScanlators
        toggle.accessibilityLabel = YKText("Filter excluded scanlators", key: "action_filter_excluded_scanlators")
        toggle.addTarget(self, action: #selector(toggleExcluded), for: .valueChanged)
        excludedToggle = toggle
        toggleLabel.translatesAutoresizingMaskIntoConstraints = false
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggleRow.addSubview(toggleLabel)
        toggleRow.addSubview(toggle)
        NSLayoutConstraint.activate([
            toggleLabel.leadingAnchor.constraint(equalTo: toggleRow.leadingAnchor),
            toggleLabel.topAnchor.constraint(equalTo: toggleRow.topAnchor),
            toggleLabel.bottomAnchor.constraint(equalTo: toggleRow.bottomAnchor),
            toggleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -YKSpace.md),
            toggle.trailingAnchor.constraint(equalTo: toggleRow.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: toggleRow.centerYAnchor),
            toggleRow.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        stack.addArrangedSubview(toggleRow)

        let categoriesTitle = UILabel()
        categoriesTitle.text = YKText("Categories", key: "categories")
        categoriesTitle.font = YKFont.body(15, .medium)
        categoriesTitle.adjustsFontForContentSizeCategory = true
        categoriesTitle.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(categoriesTitle)
        let dropdown = YKDropdownButton()
        dropdown.accessibilityLabel = YKText("Categories", key: "categories")
        dropdown.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.openCategories() }
        }, for: .touchUpInside)
        categoriesButton = dropdown
        updateCategoriesButton()
        stack.addArrangedSubview(dropdown)

        setFooter([
            YKSheetButton.make(title: YKText("Clear filters"), primary: false) { [weak self] in
                guard let self else { return }
                self.draft = YKUpdatesFilter()
                self.applied = true
                self.dismissSheet()
            },
            YKSheetButton.make(title: YKText("Apply", key: "action_apply"), primary: true) { [weak self] in
                guard let self else { return }
                self.applied = true
                self.dismissSheet()
            },
        ])
    }

    override func sheetDidDismiss() {
        super.sheetDidDismiss()
        guard applied else { return }
        onApply(draft)
    }

    @objc private func toggleExcluded() {
        draft.hideExcludedScanlators = excludedToggle?.isOn ?? false
    }

    private func openCategories() {
        let sheet = YKCategoryFilterSheetController(
            categories: categories,
            selection: YKCategorySelection(included: draft.includedCategories,
                                           excluded: draft.excludedCategories))
        sheet.onResult = { [weak self] result in
            guard let self, let result else { return }
            self.draft.includedCategories = result.included
            self.draft.excludedCategories = result.excluded
            self.updateCategoriesButton()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func updateCategoriesButton() {
        let count = draft.includedCategories.count + draft.excludedCategories.count
        if count == 0 {
            categoriesButton?.placeholder = YKText("All categories")
        } else {
            categoriesButton?.placeholder = "\(count) category rule\(count == 1 ? "" : "s")"
        }
    }
}

// MARK: - Status header

final class YKUpdateStatusHeader: UIControl {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    var onTap: (() -> Void)?
    /// Mihon shows the update line in italic, so it reads as information and not as a row.
    var isTitleItalic = false {
        didSet { applyTitleFont() }
    }

    private func applyTitleFont() {
        let base = YKFont.body(15, .semibold)
        titleLabel.font = isTitleItalic ? YKFont.italic(base) : base
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyTitleFont()
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        subtitleLabel.font = YKFont.caption(12)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0
        chevron.tintColor = YKTokens.textTertiary
        chevron.contentMode = .center
        chevron.isAccessibilityElement = false

        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 2
        labels.isUserInteractionEnabled = false
        labels.translatesAutoresizingMaskIntoConstraints = false
        chevron.translatesAutoresizingMaskIntoConstraints = false
        addSubview(labels)
        addSubview(chevron)
        NSLayoutConstraint.activate([
            labels.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            labels.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            labels.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            labels.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -YKSpace.sm),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.screen),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 16),
        ])
        addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onTap?() }
        }, for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setText(title: String, subtitle: String, showsDisclosure: Bool) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle.isEmpty
        chevron.isHidden = !showsDisclosure
        isUserInteractionEnabled = showsDisclosure
        accessibilityTraits = showsDisclosure ? .button : .staticText
        accessibilityLabel = title
        accessibilityValue = subtitle.isEmpty ? nil : subtitle
    }
}

// MARK: - Selection bar

final class YKUpdateSelectionBar: UIView {
    let bookmarkButton = YKUpdateSelectionBar.button(symbol: "bookmark", label: "Bookmark")
    let readButton = YKUpdateSelectionBar.button(symbol: "checkmark.circle", label: "Mark read")
    let downloadButton = YKUpdateSelectionBar.button(symbol: "arrow.down.circle", label: "Download")
    let deleteButton = YKUpdateSelectionBar.button(symbol: "trash", label: "Delete")

    override init(frame: CGRect) {
        super.init(frame: frame)
        bookmarkButton.accessibilityLabel = YKText("Bookmark chapter", key: "action_bookmark")
        readButton.accessibilityLabel = YKText("Mark as read", key: "action_mark_as_read")
        downloadButton.accessibilityLabel = YKText("Download", key: "action_download")
        deleteButton.accessibilityLabel = YKText("Delete", key: "action_delete")
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        let stack = UIStackView(arrangedSubviews: [bookmarkButton, readButton, downloadButton, deleteButton])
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
        ]) { (bar: YKUpdateSelectionBar, _) in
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
        button.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        button.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        return button
    }
}

// MARK: - Report sheet

final class YKUpdateReportSheetController: YKSheetController {
    private let report: YKLibraryUpdateReport?
    private let errorText: String?

    init(report: YKLibraryUpdateReport?, errorText: String?) {
        self.report = report
        self.errorText = errorText
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        let header = UILabel()
        header.text = YKText("Last update")
        header.font = YKFont.title(20, .semibold)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(header)

        guard let report else {
            let body = UILabel()
            body.text = errorText ?? YKText("No library update has run yet.")
            body.font = YKFont.body(14)
            body.adjustsFontForContentSizeCategory = true
            body.textColor = YKTokens.textSecondary
            body.numberOfLines = 0
            stack.addArrangedSubview(body)
            setFooter([YKSheetButton.make(title: YKText("Done"), primary: true) { [weak self] in self?.dismissSheet() }])
            return
        }

        let finished = DateFormatter.localizedString(from: report.finishedAt, dateStyle: .medium, timeStyle: .short)
        addSection(YKText("Result"), rows: [
            YKText("Finished")
                + " " + finished,
            "\(report.newChapterCount) " + YKText("new"),
            "\(report.outcomes.count) " + YKText("checked"),
            report.cancelled ? YKText("Stopped before every title finished") : nil,
        ].compactMap { $0 })
        if !report.outcomes.isEmpty {
            addSection(YKText("Updated titles"), rows: report.outcomes.map { outcome in
                "\(outcome.title) · +\(outcome.added)"
                    + (outcome.removed > 0 ? " · \(outcome.removed) " + YKText("removed") : "")
            })
        }
        if !report.skipped.isEmpty {
            let grouped = Dictionary(grouping: report.skipped, by: \.reason)
            let rows = grouped.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { reason -> [String] in
                let titles = grouped[reason, default: []].map(\.title).sorted()
                return [reasonText(reason) + ": " + titles.joined(separator: ", ")]
            }
            addSection(YKText("Skipped"), rows: rows)
        }
        if !report.failures.isEmpty {
            let grouped = Dictionary(grouping: report.failures, by: \.sourceID)
            let rows = grouped.keys.sorted().flatMap { source -> [String] in
                grouped[source, default: []].map { "\($0.title): \($0.message)" }
            }
            addSection(YKText("Failed"), rows: rows)
        }
        if !report.warnings.isEmpty {
            addSection(YKText("Warnings"), rows: report.warnings.map(\.message))
        }
        setFooter([YKSheetButton.make(title: YKText("Done"), primary: true) { [weak self] in self?.dismissSheet() }])
    }

    private func reasonText(_ reason: YKUpdateSkipReason) -> String {
        switch reason {
        case .completed: YKText("Skipped because series is complete", key: "skipped_reason_completed")
        case .hasUnread: YKText("Skipped because there are unread chapters", key: "skipped_reason_not_caught_up")
        case .notStarted: YKText("Skipped because no chapters are read", key: "skipped_reason_not_started")
        case .notAlwaysUpdate: YKText("Skipped because series does not require updates", key: "skipped_reason_not_always_update")
        case .outsideReleasePeriod: YKText("Skipped because no release was expected today", key: "skipped_reason_not_in_release_period")
        case .notInLibrary: YKText("No longer in the library")
        case .categoryExcluded: YKText("Excluded by the update categories")
        case .automaticOff: YKText("Automatic updates are off")
        case .deviceRestricted: YKText("Device restrictions are not met")
        }
    }

    private func addSection(_ title: String, rows: [String]) {
        guard !rows.isEmpty else { return }
        let label = UILabel()
        label.text = title.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textTertiary
        stack.addArrangedSubview(label)
        for row in rows {
            let label = UILabel()
            label.text = row
            label.font = YKFont.body(14)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = YKTokens.textSecondary
            label.numberOfLines = 0
            stack.addArrangedSubview(label)
        }
    }
}
