import UIKit

/// Komikku source categories: owner-made groups of sources, kept outside the extension data.
/// The list lives in two preference arrays, so it travels in the normal preference backup.
@MainActor
enum YKSourceCategoryStore {
    static let namesKey = "browse.source_categories"
    static let linksKey = "browse.source_category_links"
    private static let separator = "\u{1F}"

    static func names(_ preferences: YKPreferences) -> [String] {
        preferences.strings(namesKey)
    }

    static func categories(of sourceID: String, _ preferences: YKPreferences) -> [String] {
        let owners = Set(links(preferences).compactMap { link -> String? in
            let parts = link.components(separatedBy: separator)
            guard parts.count == 2, parts[1] == sourceID else { return nil }
            return parts[0]
        })
        return names(preferences).filter { owners.contains($0) }
    }

    static func sourceIDs(in category: String, _ preferences: YKPreferences) -> Set<String> {
        Set(links(preferences).compactMap { link -> String? in
            let parts = link.components(separatedBy: separator)
            guard parts.count == 2, parts[0] == category else { return nil }
            return parts[1]
        })
    }

    static func count(in category: String, _ preferences: YKPreferences) -> Int {
        sourceIDs(in: category, preferences).count
    }

    static func add(name: String, _ preferences: YKPreferences) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return YKText("The name is empty.") }
        var names = self.names(preferences)
        guard !names.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            return YKText("A category with this name already exists.")
        }
        names.append(trimmed)
        preferences.set(names, for: namesKey)
        return nil
    }

    static func rename(_ name: String, to newName: String, _ preferences: YKPreferences) -> String? {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return YKText("The name is empty.") }
        var names = self.names(preferences)
        guard let index = names.firstIndex(of: name) else { return YKText("The category is gone.") }
        guard !names.contains(where: { $0 != name && $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            return YKText("A category with this name already exists.")
        }
        names[index] = trimmed
        preferences.set(names, for: namesKey)
        let moved = links(preferences).map { link -> String in
            let parts = link.components(separatedBy: separator)
            guard parts.count == 2, parts[0] == name else { return link }
            return [trimmed, parts[1]].joined(separator: separator)
        }
        preferences.set(moved, for: linksKey)
        return nil
    }

    static func remove(_ name: String, _ preferences: YKPreferences) {
        preferences.set(names(preferences).filter { $0 != name }, for: namesKey)
        preferences.set(links(preferences).filter { $0.hasPrefix(name + separator) == false }, for: linksKey)
    }

    /// Replaces the membership of one source with `categories`.
    static func set(_ categories: [String], for sourceID: String, _ preferences: YKPreferences) {
        let kept = links(preferences).filter { link -> Bool in
            let parts = link.components(separatedBy: separator)
            return parts.count != 2 || parts[1] != sourceID
        }
        let added = names(preferences)
            .filter { categories.contains($0) }
            .map { [$0, sourceID].joined(separator: separator) }
        preferences.set(kept + added, for: linksKey)
    }

    private static func links(_ preferences: YKPreferences) -> [String] {
        preferences.strings(linksKey)
    }
}

// MARK: - Management screen

/// Komikku source category screen: create, rename and delete groups; a tap opens its members.
@MainActor
final class YKSourceCategoriesViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let table = UITableView(frame: .zero, style: .plain)
    private var names: [String] = []
    private var emptyState: YKEmptyStateView?

    init(context: YKAppContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bar = YKTopBar(style: .pushed, title: YKText("Source categories"),
                           actions: [.init(id: "add", symbol: "plus", label: YKText("Add category"),
                                           handler: { [weak self] in self?.presentCreate() })])
        installTopBar(bar)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 64
        table.dataSource = self
        table.delegate = self
        table.register(YKSourceCategoryCell.self, forCellReuseIdentifier: YKSourceCategoryCell.reuseIdentifier)
        table.disableOverscroll()
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        // No adjusted inset: the bar anchor already places row one, so a second inset would hide it.
        table.contentInsetAdjustmentBehavior = .never
        // Pinned under the bar: these lists are short, so a safe-area race must not hide row one.
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: topBar?.bottomAnchor ?? view.safeAreaLayoutGuide.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    private func reload() {
        names = YKSourceCategoryStore.names(context.preferences)
        table.reloadData()
        emptyState?.removeFromSuperview()
        emptyState = nil
        guard names.isEmpty else { return }
        let state = YKEmptyStateView(
            symbol: "folder", title: YKText("No categories"),
            body: YKText("Group your sources and they replace the language sections on Browse."),
            actionTitle: nil, action: nil)
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            state.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
        ])
        emptyState = state
    }

    private func presentCreate() {
        let sheet = YKLibraryCategoryNameSheet(
            title: YKText("Add category"), initial: nil, existing: names,
            submitTitle: YKText("Add", key: "action_add"))
        sheet.onSubmit = { [weak self] name in
            guard let self else { return }
            if let problem = YKSourceCategoryStore.add(name: name, self.context.preferences) {
                self.showAlert(YKText("Category cannot be added"), message: problem)
                return
            }
            self.reload()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentRename(_ name: String) {
        let sheet = YKLibraryCategoryNameSheet(
            title: YKText("Rename category", key: "action_rename_category"),
            initial: name, existing: names.filter { $0 != name },
            submitTitle: YKText("OK", key: "action_ok"))
        sheet.onSubmit = { [weak self] newName in
            guard let self else { return }
            if let problem = YKSourceCategoryStore.rename(name, to: newName, self.context.preferences) {
                self.showAlert(YKText("Category cannot be renamed"), message: problem)
                return
            }
            self.reload()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func presentMenu(for name: String) {
        guard let cell = table.cellForRow(at: IndexPath(row: names.firstIndex(of: name) ?? 0, section: 0))
                as? YKSourceCategoryCell else {
            return
        }
        YKMenu.present([
            YKMenuItem(YKText("Rename category", key: "action_rename_category"),
                       icon: UIImage(systemName: "pencil")) { [weak self] in self?.presentRename(name) },
            YKMenuItem(YKText("Delete category", key: "delete_category"),
                       icon: UIImage(systemName: "trash"), isDestructive: true) { [weak self] in
                guard let self else { return }
                YKSourceCategoryStore.remove(name, self.context.preferences)
                self.reload()
            },
        ], from: cell.menuButtonAnchor)
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        names.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKSourceCategoryCell.reuseIdentifier, for: indexPath)
        guard let cell = cell as? YKSourceCategoryCell, names.indices.contains(indexPath.row) else { return cell }
        let name = names[indexPath.row]
        let count = YKSourceCategoryStore.count(in: name, context.preferences)
        cell.configure(title: name, detail: count == 1 ? YKText("1 source") : YKText("\(count) sources"))
        cell.onMenu = { [weak self] in self?.presentMenu(for: name) }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard names.indices.contains(indexPath.row) else { return }
        let name = names[indexPath.row]
        navigationController?.pushViewController(
            YKSourceCategoryMembersViewController(context: context, category: name), animated: true)
    }
}

// MARK: - Members screen

/// Komikku source select dialog: every source with a checkmark for this category.
@MainActor
final class YKSourceCategoryMembersViewController: YKViewController, UITableViewDataSource, UITableViewDelegate {
    private let context: YKAppContext
    private let category: String
    private let table = UITableView(frame: .zero, style: .plain)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var stateView: YKEmptyStateView?
    private var sources: [YKSource] = []
    private var selected: Set<String> = []

    init(context: YKAppContext, category: String) {
        self.context = context
        self.category = category
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: category))
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 56
        table.dataSource = self
        table.delegate = self
        table.register(YKSourceMemberCell.self, forCellReuseIdentifier: YKSourceMemberCell.reuseIdentifier)
        table.disableOverscroll()
        table.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(table)
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.accessibilityLabel = YKText("Loading sources")
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        // No adjusted inset: the bar anchor already places row one, so a second inset would hide it.
        table.contentInsetAdjustmentBehavior = .never
        // Pinned under the bar: these lists are short, so a safe-area race must not hide row one.
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: topBar?.bottomAnchor ?? view.safeAreaLayoutGuide.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: topBar?.bottomAnchor ?? view.safeAreaLayoutGuide.topAnchor,
                                         constant: YKSpace.xl),
        ])
        selected = YKSourceCategoryStore.sourceIDs(in: category, context.preferences)
        load()
    }

    private func load() {
        spinner.startAnimating()
        clearState()
        Task { [weak self] in
            guard let self else { return }
            do {
                let listing = try await YKEngineAPI.sourceListing(paths: self.context.paths)
                self.spinner.stopAnimating()
                self.sources = listing.sources.sorted {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
                self.table.reloadData()
                if self.sources.isEmpty {
                    self.showState(symbol: "globe", title: YKText("No sources"),
                                   body: YKText("Install an extension first, then add its sources here."),
                                   actionTitle: YKText("Retry", key: "action_retry"))
                }
            } catch {
                self.spinner.stopAnimating()
                self.sources = []
                self.table.reloadData()
                self.showState(symbol: "exclamationmark.triangle",
                               title: YKText("Couldn't read the sources"),
                               body: error.localizedDescription,
                               actionTitle: YKText("Retry", key: "action_retry"))
            }
        }
    }

    private func showState(symbol: String, title: String, body: String, actionTitle: String?) {
        clearState()
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                     actionTitle: actionTitle, action: { [weak self] in self?.load() })
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            state.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
        ])
        stateView = state
    }

    private func clearState() {
        stateView?.removeFromSuperview()
        stateView = nil
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sources.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: YKSourceMemberCell.reuseIdentifier, for: indexPath)
        guard let cell = cell as? YKSourceMemberCell, sources.indices.contains(indexPath.row) else { return cell }
        let source = sources[indexPath.row]
        cell.configure(source: source, isSelected: selected.contains(source.id))
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard sources.indices.contains(indexPath.row) else { return }
        let source = sources[indexPath.row]
        if selected.contains(source.id) {
            selected.remove(source.id)
        } else {
            selected.insert(source.id)
        }
        YKSourceCategoryStore.set(selected.contains(source.id) ? [category] : [],
                                  for: source.id, context.preferences)
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}

extension YKSourceCategoriesViewController {
    private func showAlert(_ title: String, message: String? = nil) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
    }
}

// MARK: - Cell

/// One source in a category's member list: name, language, and a house check mark.
final class YKSourceMemberCell: UITableViewCell {
    static let reuseIdentifier = "YKSourceMemberCell"

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let checkView = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(16)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0
        checkView.tintColor = YKTokens.accent
        checkView.contentMode = .center
        checkView.isAccessibilityElement = false

        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)
        checkView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkView)
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: checkView.leadingAnchor, constant: -YKSpace.sm),
            checkView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            checkView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkView.widthAnchor.constraint(equalToConstant: 44),
            checkView.heightAnchor.constraint(equalToConstant: 44),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(source: YKSource, isSelected: Bool) {
        // Sources share a name across languages, so the language is the second line (as on Browse).
        titleLabel.text = source.name
        subtitleLabel.text = YKSourceLanguage.displayName(source.language)
        checkView.image = UIImage(
            systemName: isSelected ? "checkmark.circle.fill" : "circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular))
        accessibilityLabel = source.name + " · " + YKSourceLanguage.displayName(source.language)
        accessibilityValue = isSelected ? YKText("In category") : YKText("Not in category")
    }
}

final class YKSourceCategoryCell: UITableViewCell {
    static let reuseIdentifier = "YKSourceCategoryCell"

    var onMenu: (() -> Void)?

    /// The ellipsis a menu should anchor to, not the full-width row.
    var menuButtonAnchor: UIView { menuButton }

    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let menuButton = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary

        let texts = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(texts)

        menuButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        menuButton.tintColor = YKTokens.textSecondary
        menuButton.accessibilityLabel = YKText("More")
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        menuButton.addAction(UIAction { [weak self] _ in self?.onMenu?() }, for: .touchUpInside)
        contentView.addSubview(menuButton)

        NSLayoutConstraint.activate([
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: menuButton.leadingAnchor, constant: -YKSpace.sm),
            menuButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            menuButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            menuButton.widthAnchor.constraint(equalToConstant: 44),
            menuButton.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, detail: String) {
        titleLabel.text = title
        detailLabel.text = detail
        isAccessibilityElement = false
        accessibilityLabel = nil
    }
}
