import UIKit

/// Category management: create, rename, delete and drag reorder. The implicit
/// Default category stays visible and cannot be renamed or deleted.
@MainActor
final class YKCategoriesViewController: YKViewController {
    /// Replaces the back action. Set it when the manager is the root of a presented flow.
    var onClose: (() -> Void)?

    private let context: YKAppContext
    private let collectionView: UICollectionView
    private var dataSource: UICollectionViewDiffableDataSource<String, String>!
    private let emptyLabel = UILabel()
    private let emptyWrap = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let addButton = UIButton(type: .system)

    private var categories: [YKCategory] = []
    private var loadFailed = false
    private var loadMessage: String?
    private var isReordering = false


    init(context: YKAppContext) {
        self.context = context
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = YKSpace.sm
        layout.sectionInset = UIEdgeInsets(top: YKSpace.sm, left: YKSpace.screen,
                                           bottom: YKSpace.xxl, right: YKSpace.screen)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildViews()
        buildDataSource()
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    private func buildViews() {
        // Mihon's Edit categories screen: back and title only, and a floating Add button.
        let bar = YKTopBar(style: .pushed,
                           title: YKText("Edit categories", key: "action_edit_categories"),
                           actions: [])
        bar.onBack = onClose
        installTopBar(bar)

        collectionView.backgroundColor = .clear
        collectionView.disableOverscroll()
        collectionView.contentInsetAdjustmentBehavior = .always
        collectionView.delegate = self
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.dragInteractionEnabled = true
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(YKCategoryCell.self, forCellWithReuseIdentifier: YKCategoryCell.reuseIdentifier)
        primaryScrollView = collectionView

        emptyLabel.font = YKFont.caption(13)
        emptyLabel.textColor = YKTokens.textSecondary
        emptyLabel.numberOfLines = 0
        emptyLabel.text = YKText("You have no categories. Tap the plus button to create one for organizing your library.",
                                 key: "information_empty_category")
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false

        emptyWrap.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            emptyLabel.topAnchor.constraint(equalTo: emptyWrap.topAnchor),
            emptyLabel.bottomAnchor.constraint(equalTo: emptyWrap.bottomAnchor),
            emptyLabel.leadingAnchor.constraint(equalTo: emptyWrap.leadingAnchor, constant: YKSpace.screen),
            emptyLabel.trailingAnchor.constraint(equalTo: emptyWrap.trailingAnchor, constant: -YKSpace.screen),
        ])
        let content = UIStackView(arrangedSubviews: [emptyWrap, collectionView])
        content.axis = .vertical
        content.spacing = YKSpace.sm
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.md),
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        emptyLabel.setContentHuggingPriority(.required, for: .vertical)

        // A configuration carries the padding and the fill. The old inset properties are ignored
        // on iOS 15 and later.
        var config = UIButton.Configuration.plain()
        config.title = YKText("Add", key: "action_add_category")
        config.image = UIImage(systemName: "plus")
        config.imagePadding = 8
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 20, bottom: 12, trailing: 20)
        config.baseForegroundColor = YKTokens.background
        config.background.backgroundColor = YKTokens.textPrimary
        config.background.cornerRadius = 22
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = YKFont.body(16, .semibold)
            return out
        }
        addButton.configuration = config
        addButton.accessibilityLabel = YKText("Add category", key: "action_add_category")
        addButton.addAction(UIAction { [weak self] _ in self?.presentCreate() }, for: .touchUpInside)
        addButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(addButton)
        NSLayoutConstraint.activate([
            addButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                                                constant: -YKSpace.screen),
            addButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                                              constant: -YKSpace.lg),
            addButton.heightAnchor.constraint(equalToConstant: 48),
        ])
    }

    private func buildDataSource() {
        dataSource = UICollectionViewDiffableDataSource<String, String>(collectionView: collectionView) {
            [weak self] collectionView, indexPath, id in
            guard let self else { return nil }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: YKCategoryCell.reuseIdentifier, for: indexPath) as! YKCategoryCell
            guard let category = self.categories.first(where: { $0.id == id }) else { return cell }
            let index = self.categories.firstIndex(where: { $0.id == id }) ?? 0
            // Mihon's Edit categories row: drag handle, name, a pencil and a trash can. No counts.
            cell.configure(name: category.name)
            // Mihon's CategoryListItem is clickable and opens the rename dialog.
            cell.onTap = { [weak self] in self?.presentRename(category) }
            cell.onRename = { [weak self] in self?.presentRename(category) }
            cell.onDelete = { [weak self] in self?.confirmDelete(category) }
            cell.onMoveUp = index > 0 ? { [weak self] in self?.move(category.id, by: -1) } : nil
            cell.onMoveDown = index < self.categories.count - 1
                ? { [weak self] in self?.move(category.id, by: 1) } : nil
            return cell
        }
        collectionView.dataSource = dataSource
    }

    private func reload() {
        spinner.startAnimating()
        Task { [weak self] in
            guard let self else { return }
            do {
                // Mihon's Edit categories shows names only, so the counts are not read.
                let state = try await self.context.reading.snapshot()
                self.categories = state.categories.sorted { $0.order < $1.order }
                self.loadFailed = false
                self.spinner.stopAnimating()
                self.clearEmpty()
                self.emptyWrap.isHidden = !self.categories.isEmpty
                self.applySnapshot()
            } catch {
                self.loadFailed = true
                self.loadMessage = error.localizedDescription
                self.spinner.stopAnimating()
                self.showError()
            }
        }
    }

    private func showError() {
        clearEmpty()
        let state = YKEmptyStateView(
            symbol: "exclamationmark.triangle",
            title: YKText("Categories cannot be read"),
            body: loadMessage ?? YKText("The reading data file cannot be read. The app keeps it for recovery."),
            actionTitle: YKText("Retry", key: "action_retry")) { [weak self] in self?.reload() }
        state.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(state)
        NSLayoutConstraint.activate([
            state.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            state.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            state.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            // Keep a tall state inside the content area. It scrolls inside these bounds.
            state.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor),
            state.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        state.tag = 9001
    }

    private func clearEmpty() {
        view.viewWithTag(9001)?.removeFromSuperview()
    }

    private func applySnapshot() {
        var snapshot = NSDiffableDataSourceSnapshot<String, String>()
        snapshot.appendSections(["categories"])
        // Mihon lists the created categories only; Default is implicit and Add is a floating button.
        snapshot.appendItems(categories.map(\.id))
        snapshot.reconfigureItems(categories.map(\.id))
        dataSource.apply(snapshot, animatingDifferences: !isReordering)
    }

    // MARK: Create, rename and delete

    private func presentCreate() {
        let sheet = YKLibraryCategoryNameSheet(
            title: YKText("Add category", key: "action_add_category"),
            initial: nil, existing: categories.map(\.name),
            submitTitle: YKText("Add", key: "action_add"))
        sheet.onSubmit = { [weak self] name in self?.create(name) }
        YKSheetController.present(sheet, from: self)
    }

    private func create(_ name: String) {
        let sortString = context.preferences.string(YKLibraryKey.sortingMode,
                                                    default: YKLibraryKey.defaultSort)
        let sort = YKLibrarySort(serialized: sortString)
        let order = (categories.map(\.order).max() ?? -1) + 1
        let category = YKCategory(id: UUID().uuidString, name: name, order: order,
                                  sort: sort.type.rawValue, ascending: sort.ascending)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    guard !state.categories.contains(where: { $0.name == name }) else {
                        throw YKReadingStoreError.invalid("A category with this name already exists.")
                    }
                    state.categories.append(category)
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.reload()
            } catch {
                self.showAlert(YKText("Category cannot be added"), message: error.localizedDescription)
            }
        }
    }

    private func presentRename(_ category: YKCategory) {
        let sheet = YKLibraryCategoryNameSheet(
            title: YKText("Rename category", key: "action_rename_category"),
            initial: category.name, existing: categories.map(\.name),
            submitTitle: YKText("OK", key: "action_ok"))
        sheet.onSubmit = { [weak self] name in self?.rename(category, to: name) }
        YKSheetController.present(sheet, from: self)
    }

    private func rename(_ category: YKCategory, to name: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    guard !state.categories.contains(where: { $0.name == name && $0.id != category.id }) else {
                        throw YKReadingStoreError.invalid("A category with this name already exists.")
                    }
                    guard let index = state.categories.firstIndex(where: { $0.id == category.id }) else { return }
                    state.categories[index].name = name
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.reload()
            } catch {
                self.showAlert(YKText("Category cannot be renamed"), message: error.localizedDescription)
            }
        }
    }

    private func confirmDelete(_ category: YKCategory) {
        YKAlert.present(
            title: YKText("Delete category", key: "delete_category"),
            message: "\(YKText("Do you wish to delete this category?", key: "delete_category")) \(category.name)",
            actions: [
                YKAlertAction(YKText("Cancel", key: "action_cancel"), style: .cancel),
                YKAlertAction(YKText("Delete", key: "action_delete"), style: .destructive) { [weak self] in
                    self?.delete(category)
                },
            ], from: view)
    }

    private func delete(_ category: YKCategory) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    state.categories.removeAll { $0.id == category.id }
                    for id in Array(state.categoryIDs.keys) {
                        let next = (state.categoryIDs[id] ?? []).filter { $0 != category.id }
                        state.categoryIDs[id] = next.isEmpty ? nil : next
                    }
                    for index in state.categories.indices {
                        state.categories[index].order = index
                    }
                }
                self.removeCategoryPreferences(category.id)
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
                self.reload()
            } catch {
                self.showAlert(YKText("Category cannot be deleted"), message: error.localizedDescription)
            }
        }
    }

    private func removeCategoryPreferences(_ id: String) {
        let preferences = context.preferences
        if preferences.string("default_category", default: "-1") == id {
            preferences.set("-1", for: "default_category")
        }
        let keys = [
            "library_update_categories", "library_update_categories_exclude",
            "remove_exclude_categories", "download_new_categories",
            "download_new_categories_exclude",
        ]
        for key in keys {
            var values = preferences.strings(key, default: [])
            if values.contains(id) {
                values.removeAll { $0 == id }
                preferences.set(values, for: key)
            }
        }
    }

    // MARK: Reorder

    private func move(_ id: String, by delta: Int) {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return }
        let target = index + delta
        guard categories.indices.contains(target) else { return }
        let previous = categories
        var updated = categories
        updated.swapAt(index, target)
        categories = updated
        applySnapshot()
        commitOrder(previous: previous)
    }

    private func commitOrder(previous: [YKCategory]) {
        let ordered = categories.map(\.id)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.context.reading.update { state in
                    for (index, id) in ordered.enumerated() {
                        if let position = state.categories.firstIndex(where: { $0.id == id }) {
                            state.categories[position].order = index
                        }
                    }
                }
                NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
            } catch {
                self.categories = previous
                self.applySnapshot()
                self.showAlert(YKText("Category order cannot be saved"), message: error.localizedDescription)
            }
        }
    }

    // MARK: Alerts

    private func showAlert(_ title: String, message: String? = nil) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
    }
}

// MARK: - Layout

extension YKCategoriesViewController: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = max(0, view.bounds.width - 2 * YKSpace.screen)
        return CGSize(width: width, height: 64)
    }
}

// MARK: - Drag reorder

extension YKCategoriesViewController: UICollectionViewDragDelegate {
    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession,
                        at indexPath: IndexPath) -> [UIDragItem] {
        guard let id = dataSource.itemIdentifier(for: indexPath),
              categories.contains(where: { $0.id == id }) else { return [] }
        return [UIDragItem(itemProvider: NSItemProvider(object: id as NSString))]
    }
}

extension YKCategoriesViewController: UICollectionViewDropDelegate {
    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession,
                        withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        guard session.localDragSession != nil else { return UICollectionViewDropProposal(operation: .cancel) }
        return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
        guard let item = coordinator.items.first,
              let source = item.sourceIndexPath,
              let sourceID = dataSource.itemIdentifier(for: source),
              let sourceIndex = categories.firstIndex(where: { $0.id == sourceID }) else { return }
        let destinationRow: Int
        if let destination = coordinator.destinationIndexPath {
            destinationRow = destination.item
        } else {
            destinationRow = categories.count
        }
        // Row 0 is Default, so a user category's index is row - 1.
        let target = min(max(0, destinationRow - 1), max(0, categories.count - 1))
        guard target != sourceIndex else { return }
        let previous = categories
        var updated = categories
        let moved = updated.remove(at: sourceIndex)
        updated.insert(moved, at: min(target, updated.count))
        categories = updated
        isReordering = true
        applySnapshot()
        isReordering = false
        commitOrder(previous: previous)
        if let destination = coordinator.destinationIndexPath {
            coordinator.drop(item.dragItem, toItemAt: destination)
        } else {
            coordinator.drop(item.dragItem, toItemAt: source)
        }
    }
}

// MARK: - Cell

@MainActor
final class YKCategoryCell: UICollectionViewCell {
    static let reuseIdentifier = "YKCategoryCell"

    var onTap: (() -> Void)?
    var onRename: (() -> Void)?
    var onDelete: (() -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?

    private let dragIcon = UIImageView()
    private let nameLabel = UILabel()
    private let renameButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Mihon's CategoryListItem wraps each row in an elevated card.
        contentView.backgroundColor = YKTokens.surface
        contentView.layer.cornerRadius = YKRadius.card
        contentView.layer.masksToBounds = true

        dragIcon.image = UIImage(systemName: "line.3.horizontal")
        dragIcon.tintColor = YKTokens.textTertiary
        dragIcon.contentMode = .center
        dragIcon.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = YKFont.body(16)
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 1
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        renameButton.setImage(UIImage(systemName: "pencil"), for: .normal)
        renameButton.tintColor = YKTokens.textPrimary
        renameButton.accessibilityLabel = YKText("Rename category", key: "action_rename_category")
        renameButton.addAction(UIAction { [weak self] _ in self?.onRename?() }, for: .touchUpInside)
        renameButton.translatesAutoresizingMaskIntoConstraints = false

        deleteButton.setImage(UIImage(systemName: "trash"), for: .normal)
        deleteButton.tintColor = YKTokens.textPrimary
        deleteButton.accessibilityLabel = YKText("Delete category", key: "delete_category")
        deleteButton.addAction(UIAction { [weak self] _ in self?.onDelete?() }, for: .touchUpInside)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(dragIcon)
        contentView.addSubview(nameLabel)
        contentView.addSubview(renameButton)
        contentView.addSubview(deleteButton)
        NSLayoutConstraint.activate([
            dragIcon.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.sm),
            dragIcon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            dragIcon.widthAnchor.constraint(equalToConstant: 24),
            dragIcon.heightAnchor.constraint(equalToConstant: 24),
            nameLabel.leadingAnchor.constraint(equalTo: dragIcon.trailingAnchor, constant: YKSpace.lg),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: renameButton.leadingAnchor,
                                                constant: -YKSpace.sm),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            deleteButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            deleteButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            renameButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -YKSpace.sm),
            renameButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            renameButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            renameButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])
        // The cell speaks its name; the three buttons stay reachable as its children. An explicit
        // child list on the content view stops UIKit from synthesising a container whose label is
        // the first button, which read as "Row, Hide in library" for the whole row.
        isAccessibilityElement = true
        accessibilityTraits = .button
        contentView.accessibilityElements = [renameButton, deleteButton]
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        contentView.addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func tapped() { onTap?() }

    /// Mihon's row: drag handle, name, a pencil and a trash can. A category has no hidden state.
    func configure(name: String) {
        nameLabel.attributedText = nil
        nameLabel.text = name
        nameLabel.alpha = 1
        alpha = 1
        renameButton.accessibilityLabel = "\(name), \(YKText("Rename category", key: "action_rename_category"))"
        deleteButton.accessibilityLabel = "\(name), \(YKText("Delete category", key: "delete_category"))"
        accessibilityLabel = name
        accessibilityValue = nil
        accessibilityCustomActions = [
            onMoveUp.map { action in UIAccessibilityCustomAction(name: YKText("Move up")) { _ in action(); return true } },
            onMoveDown.map { action in UIAccessibilityCustomAction(name: YKText("Move down")) { _ in action(); return true } },
        ].compactMap { $0 }
        if accessibilityCustomActions?.isEmpty == true { accessibilityCustomActions = nil }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onTap = nil
        onRename = nil
        onDelete = nil
        onMoveUp = nil
        onMoveDown = nil
    }
}

extension YKCategoryCell: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        // A tap on the pencil, the trash or the handle is not a row tap.
        !(touch.view is UIControl) && touch.view !== dragIcon
    }
}
