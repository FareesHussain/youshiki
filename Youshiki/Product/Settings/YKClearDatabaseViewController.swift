import UIKit

/// Mihon `ClearDatabaseScreen`: one row per source with the count of the manga that are not in the
/// library. The Delete action asks first, with `clear_db_exclude_read` on by default and the history
/// warning when it turns off. Only the selected sources are cleared.
@MainActor
final class YKClearDatabaseViewController: YKViewController {
    private struct SourceGroup {
        var sourceID: String
        var name: String
        var count: Int
    }

    private let context: YKAppContext
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let spinner = YKLoadingIndicator()
    private let deleteButton = YKSettingsButton(
        title: YKText("Delete", key: "action_delete"), emphasis: .destructive)
    private var groups: [SourceGroup] = []
    private var selected: Set<String> = []
    private var libraryIDs: Set<String> = []
    private var rows: [String: YKSettingRow] = [:]
    private var emptyState: YKEmptyStateView?
    private var isBusy = false {
        didSet { updateDelete() }
    }

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed,
                               title: YKText("Clear database", key: "pref_clear_database")))

        scrollView.disableOverscroll()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        primaryScrollView = scrollView

        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        let footer = UIView()
        footer.backgroundColor = YKTokens.background
        footer.translatesAutoresizingMaskIntoConstraints = false
        let divider = UIView()
        divider.backgroundColor = YKTokens.separator
        divider.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(divider)
        footer.addSubview(deleteButton)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.addAction(UIAction { [weak self] _ in self?.askToClear() }, for: .touchUpInside)
        view.addSubview(footer)

        let content = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: YKSpace.sm),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -YKSpace.screen),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -YKSpace.xxl),
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            divider.topAnchor.constraint(equalTo: footer.topAnchor),
            divider.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            divider.hairlineHeight(),
            deleteButton.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: YKSpace.md),
            deleteButton.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: YKSpace.screen),
            deleteButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -YKSpace.screen),
            deleteButton.bottomAnchor.constraint(equalTo: footer.safeAreaLayoutGuide.bottomAnchor,
                                                 constant: -YKSpace.md),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        load()
    }

    // MARK: - Load

    private func load() {
        spinner.startAnimating()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let state = (try? await self.context.reading.snapshot()) ?? YKReadingState()
            let library = (try? await self.context.library.entries()) ?? []
            self.libraryIDs = Set(library.map(\.id))
            var counts: [String: SourceGroup] = [:]
            for manga in state.mangas.values where !self.libraryIDs.contains(manga.id) {
                let name = Self.sourceName(for: manga)
                var group = counts[manga.sourceID] ?? SourceGroup(
                    sourceID: manga.sourceID, name: name, count: 0)
                group.count += 1
                if group.name.isEmpty { group.name = name }
                counts[manga.sourceID] = group
            }
            self.groups = counts.values.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            self.selected.formIntersection(Set(self.groups.map(\.sourceID)))
            self.spinner.stopAnimating()
            self.render()
        }
    }

    private static func sourceName(for manga: YKManga) -> String {
        if let name = manga.sourceName, !name.isEmpty { return name }
        let parts = manga.sourceID.split(separator: ".")
        return parts.last.map(String.init) ?? manga.sourceID
    }

    // MARK: - Render

    private func render() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rows = [:]
        emptyState?.removeFromSuperview()
        emptyState = nil

        guard !groups.isEmpty else {
            let empty = YKEmptyStateView(
                symbol: "checkmark.circle",
                title: YKText("Database clean", key: "database_clean"),
                body: YKText("No manga outside the library is stored."))
            stack.addArrangedSubview(empty)
            emptyState = empty
            updateDelete()
            return
        }

        let intro = UILabel()
        intro.font = YKFont.body(14)
        intro.textColor = YKTokens.textSecondary
        intro.numberOfLines = 0
        intro.text = YKText("Pick a source, then delete its manga that are not in the library.",
                            key: "clear_database_text")
        stack.addArrangedSubview(intro)
        stack.addArrangedSubview(selectionRow())

        for group in groups {
            let row = YKSettingRow(
                symbol: "tray.full",
                title: group.name,
                subtitle: group.count == 1
                    ? YKText("1 entry")
                    : "\(group.count) " + YKText("entries"),
                accessory: .toggle,
                identifier: "clear.source.\(group.sourceID)")
            row.setOn(selected.contains(group.sourceID))
            row.onActivate = { [weak self, weak row] in
                guard let self, let row else { return }
                if row.isOn { self.selected.insert(group.sourceID) }
                else { self.selected.remove(group.sourceID) }
                self.updateDelete()
            }
            rows[group.sourceID] = row
            stack.addArrangedSubview(row)
        }
        updateDelete()
    }

    private func selectionRow() -> UIView {
        let wrap = UIStackView()
        wrap.axis = .horizontal
        wrap.spacing = YKSpace.md
        let all = UIButton(type: .system)
        all.setTitle(YKText("Select all", key: "action_select_all"), for: .normal)
        all.titleLabel?.font = YKFont.body(14, .semibold)
        all.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        all.addAction(UIAction { [weak self] _ in self?.applySelection(all: true) }, for: .touchUpInside)
        let inverse = UIButton(type: .system)
        inverse.setTitle(YKText("Select inverse", key: "action_select_inverse"), for: .normal)
        inverse.titleLabel?.font = YKFont.body(14, .semibold)
        inverse.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        inverse.addAction(UIAction { [weak self] _ in self?.invertSelection() }, for: .touchUpInside)
        wrap.addArrangedSubview(all)
        wrap.addArrangedSubview(inverse)
        wrap.addArrangedSubview(UIView())
        return wrap
    }

    private func applySelection(all: Bool) {
        selected = all ? Set(groups.map(\.sourceID)) : []
        for (sourceID, row) in rows { row.setOn(selected.contains(sourceID)) }
        updateDelete()
    }

    private func invertSelection() {
        let all = Set(groups.map(\.sourceID))
        selected = all.subtracting(selected)
        for (sourceID, row) in rows { row.setOn(selected.contains(sourceID)) }
        updateDelete()
    }

    private func updateDelete() {
        let count = selected.count
        let title = count == 0
            ? YKText("Delete", key: "action_delete")
            : YKText("Delete", key: "action_delete") + " (\(count))"
        deleteButton.setTitle(title, for: .normal)
        deleteButton.isEnabled = count > 0 && !isBusy
        deleteButton.alpha = deleteButton.isEnabled ? 1 : 0.4
    }

    // MARK: - Clear

    private func askToClear() {
        guard !selected.isEmpty else { return }
        let sheet = YKClearDatabaseConfirmSheet(count: selected.count) { [weak self] keepRead in
            self?.clear(keepRead: keepRead)
        }
        YKSheetController.present(sheet, from: self)
    }

    private func clear(keepRead: Bool) {
        guard !isBusy else { return }
        let sources = selected
        let library = libraryIDs
        isBusy = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    state.dropNonLibrary(sources: sources, keeping: library, keepRead: keepRead)
                }
                NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                self.isBusy = false
                self.selected = []
                self.load()
                UIAccessibility.post(
                    notification: .announcement,
                    argument: YKText("Database cleared.", key: "clear_database_completed"))
            } catch {
                self.isBusy = false
                UIAccessibility.post(
                    notification: .announcement, argument: error.localizedDescription)
            }
        }
    }
}

/// The confirm step of the clear: the Mihon dialog as a sheet, with the keep-read switch.
@MainActor
private final class YKClearDatabaseConfirmSheet: YKSheetController {
    private let count: Int
    private let onConfirm: @MainActor (Bool) -> Void
    private var keepRead = true
    private var toggleRow: YKSettingRow?
    private let warning = UILabel()

    init(count: Int, onConfirm: @escaping @MainActor (Bool) -> Void) {
        self.count = count
        self.onConfirm = onConfirm
        super.init(nibName: nil, bundle: nil)
        detent = .fit
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()

        let title = UILabel()
        title.font = YKFont.title(22)
        title.textColor = YKTokens.textPrimary
        title.text = YKText("Are you sure?", key: "are_you_sure")
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        let body = UILabel()
        body.font = YKFont.body(14)
        body.textColor = YKTokens.textSecondary
        body.numberOfLines = 0
        body.text = YKText("Clear database", key: "clear_database_text")
            + " (" + "\(count) " + YKText("sources") + ")"
        stack.addArrangedSubview(body)

        let row = YKSettingRow(
            symbol: "book",
            title: YKText("Clear DB: exclude read entries", key: "clear_db_exclude_read"),
            subtitle: nil,
            accessory: .toggle,
            identifier: "clear.keepRead")
        row.setOn(keepRead)
        row.onActivate = { [weak self, weak row] in
            guard let self, let row else { return }
            self.keepRead = row.isOn
            self.updateWarning()
        }
        toggleRow = row
        stack.addArrangedSubview(row)

        warning.font = YKFont.body(13)
        warning.textColor = YKTokens.destructive
        warning.numberOfLines = 0
        warning.text = YKText("History entries for those manga are deleted too.",
                              key: "clear_database_history_warning")
        warning.isHidden = keepRead
        stack.addArrangedSubview(warning)

        let cancel = YKSettingsButton(title: YKText("Cancel", key: "action_cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        let clear = YKSettingsButton(title: YKText("Delete", key: "action_delete"),
                                     emphasis: .destructive)
        clear.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onConfirm(self.keepRead)
            self.dismissSheet()
        }, for: .touchUpInside)
        setFooter([cancel, clear])
        contentDidChange()
    }

    private func updateWarning() {
        warning.isHidden = keepRead
        contentDidChange()
    }
}
