import UIKit

/// Search every eligible source at once. Each source shows its own loading, error or results
/// state, and one failing source never blocks the others. Results are deduplicated per source.
@MainActor
final class YKGlobalSearchViewController: YKViewController, UITableViewDataSource, UITableViewDelegate,
    UITextFieldDelegate {
    private enum SourceFilter: Equatable {
        case pinnedOnly
        case all
    }

    private enum SourceResult {
        case loading
        case success([YKManga])
        case failure(String)
    }

    private struct Section {
        let source: YKSource
        var result: SourceResult
    }

    private enum Outcome: Sendable {
        case success([YKManga])
        case failure(String)
        case cancelled
    }

    private let context: YKAppContext
    private let extensionFilter: String?
    private let initialQuery: String

    private let backButton: YKIconButton
    private let field = UITextField()
    private let clearButton = UIButton(type: .system)
    private let filterScroll = UIScrollView()
    private let filterStack = UIStackView()
    private let pinnedPill = YKPillToggle(title: YKText("Only include pinned sources",
                                                        key: "only_include_pinned_sources"))
    private let hasResultsPill = YKPillToggle(title: YKText("Has results", key: "has_results"))
    private let statusLabel = UILabel()
    private let table = UITableView(frame: .zero, style: .plain)
    private let stateHost = UIView()
    private let quickOverlay = UIView()
    private let quickSpinner = UIActivityIndicatorView(style: .medium)
    private let quickLabel = UILabel()

    private var allSources: [YKSource] = []
    private var loadFailures: [YKSourceFailure] = []
    private var pinnedIDs: Set<String> = []
    private var sections: [Section] = []
    private var sourceFilter: SourceFilter
    private var onlyShowHasResults: Bool
    private var stateView: YKEmptyStateView?
    private var searchTask: Task<Void, Never>?
    private var generation = 0
    private var lastQuery: String?
    private var lastFilter: SourceFilter?
    private var didFocus = false
    private var quickPathSource: YKSource?
    private var retryTask: Task<Void, Never>?

    init(context: YKAppContext, query: String = "", extensionFilter: String? = nil) {
        self.context = context
        self.initialQuery = query
        self.extensionFilter = extensionFilter
        onlyShowHasResults = context.preferences.bool("has_filters_toggle_state", default: false)
        sourceFilter = context.preferences.bool("global_search_pinned_only", default: false)
            ? .pinnedOnly : .all
        backButton = YKIconButton(symbol: "chevron.left", label: YKText("Back"),
                                  identifier: "globalSearch.back", handler: {})
        super.init(nibName: nil, bundle: nil)
        backButton.addAction(UIAction { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configureHeader()
        configureTable()
        configureQuickOverlay()
        configureFilterRow()
        hasResultsPill.isSelected = onlyShowHasResults
        hasResultsPill.addTarget(self, action: #selector(toggleHasResults), for: .valueChanged)
        pinnedPill.isSelected = sourceFilter == .pinnedOnly
        pinnedPill.addTarget(self, action: #selector(togglePinnedOnly), for: .valueChanged)
        field.text = initialQuery
        updateClearButton()
        loadSources()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didFocus, initialQuery.isEmpty, sections.isEmpty else { return }
        didFocus = true
        field.becomeFirstResponder()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutFooter()
        field.layer.cornerRadius = field.bounds.height / 2
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isMovingFromParent else { return }
        searchTask?.cancel()
        retryTask?.cancel()
    }

    // MARK: Header

    private func configureHeader() {
        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = 22
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = YKTokens.separator.cgColor
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.font = YKFont.body(17)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: YKText("Search all sources"),
            attributes: [.foregroundColor: YKTokens.faint]
        )
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.delegate = self
        field.accessibilityLabel = YKText("Search manga in all sources")

        let icon = UIImageView(image: UIImage(
            systemName: "magnifyingglass",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        ))
        icon.tintColor = YKTokens.faint
        icon.contentMode = .center
        icon.frame = CGRect(x: 0, y: 0, width: 40, height: 24)
        field.leftView = icon
        field.leftViewMode = .always

        clearButton.setImage(UIImage(
            systemName: "xmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        ), for: .normal)
        clearButton.tintColor = YKTokens.faint
        clearButton.accessibilityLabel = YKText("Clear search")
        clearButton.addTarget(self, action: #selector(clearQuery), for: .touchUpInside)
        field.installTrailingControl(clearButton)
        field.addTarget(self, action: #selector(queryEdited), for: .editingChanged)
        field.addTarget(self, action: #selector(globalFieldFocusChanged(_:)), for: [.editingDidBegin, .editingDidEnd])

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        for view in [backButton, field, filterScroll, statusLabel, table, stateHost] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(view)
        }
        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            field.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            field.topAnchor.constraint(equalTo: backButton.topAnchor),
            field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            filterScroll.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 4),
            filterScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            filterScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            statusLabel.topAnchor.constraint(equalTo: filterScroll.bottomAnchor, constant: 2),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            table.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 4),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stateHost.topAnchor.constraint(equalTo: statusLabel.bottomAnchor),
            stateHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// The two search filters scroll as one row, so a long label never clips at large text.
    private func configureFilterRow() {
        filterScroll.disableOverscroll()
        filterScroll.contentInsetAdjustmentBehavior = .never
        filterStack.axis = .horizontal
        filterStack.spacing = YKSpace.sm
        filterStack.translatesAutoresizingMaskIntoConstraints = false
        filterScroll.addSubview(filterStack)
        filterStack.addArrangedSubview(pinnedPill)
        filterStack.addArrangedSubview(hasResultsPill)
        NSLayoutConstraint.activate([
            filterScroll.heightAnchor.constraint(equalTo: filterStack.heightAnchor),
            filterStack.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            filterStack.topAnchor.constraint(equalTo: filterScroll.contentLayoutGuide.topAnchor),
            filterStack.bottomAnchor.constraint(equalTo: filterScroll.contentLayoutGuide.bottomAnchor),
            filterStack.leadingAnchor.constraint(equalTo: filterScroll.contentLayoutGuide.leadingAnchor,
                                                 constant: YKSpace.screen),
            filterStack.trailingAnchor.constraint(equalTo: filterScroll.contentLayoutGuide.trailingAnchor,
                                                  constant: -YKSpace.screen),
        ])
    }

    private func configureTable() {
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.disableOverscroll()
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = YKSpace.hitTarget
        table.keyboardDismissMode = .interactive
        table.sectionHeaderTopPadding = 0
        table.register(YKGlobalCarouselCell.self, forCellReuseIdentifier: YKGlobalCarouselCell.reuseIdentifier)
        table.register(YKGlobalLoadingCell.self, forCellReuseIdentifier: YKGlobalLoadingCell.reuseIdentifier)
        table.register(YKGlobalErrorCell.self, forCellReuseIdentifier: YKGlobalErrorCell.reuseIdentifier)
        table.register(YKGlobalEmptyCell.self, forCellReuseIdentifier: YKGlobalEmptyCell.reuseIdentifier)
        table.register(YKGlobalSourceHeader.self, forHeaderFooterViewReuseIdentifier: YKGlobalSourceHeader.reuseIdentifier)
        primaryScrollView = table
        table.isHidden = true
    }

    private func configureQuickOverlay() {
        quickOverlay.backgroundColor = YKTokens.background
        quickOverlay.isHidden = true
        quickSpinner.color = YKTokens.muted
        quickLabel.font = YKFont.body(15)
        quickLabel.adjustsFontForContentSizeCategory = true
        quickLabel.textColor = YKTokens.textSecondary
        quickLabel.textAlignment = .center
        quickLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [quickSpinner, quickLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        quickOverlay.addSubview(stack)
        quickOverlay.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(quickOverlay)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: quickOverlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: quickOverlay.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: quickOverlay.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: quickOverlay.trailingAnchor, constant: -32),
            quickOverlay.topAnchor.constraint(equalTo: statusLabel.bottomAnchor),
            quickOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            quickOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            quickOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: Loading

    private func loadSources() {
        showState(symbol: "magnifyingglass", title: YKText("Search sources"),
                  body: YKText("Reading the installed sources…"))
        Task { [weak self] in
            guard let self else { return }
            do {
                let listing = try await YKEngineAPI.sourceListing(paths: context.paths)
                allSources = listing.sources
                loadFailures = listing.failures
                pinnedIDs = YKExtensionSettings.pinnedSourceIDs(context.preferences)
                clearState()
                if allSources.isEmpty, let failure = listing.failures.first {
                    showFailureState(failure.message, retry: { [weak self] in self?.loadSources() })
                    return
                }
                if !initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    startSearch(force: true)
                } else {
                    updateStatus()
                    showIdle()
                }
            } catch {
                showFailureState(error.localizedDescription, retry: { [weak self] in self?.loadSources() })
            }
        }
    }

    private func eligibleSources() -> [YKSource] {
        let disabled = YKExtensionSettings.disabledSourceIDs(context.preferences)
        let languages = YKExtensionSettings.enabledLanguages(context.preferences)
        var list = allSources.filter { source in
            guard !disabled.contains(source.id) else { return false }
            return languages.contains(source.language) || source.language == "other"
        }
        if let extensionFilter, !extensionFilter.isEmpty {
            list = list.filter { $0.packageName == extensionFilter }
        }
        if sourceFilter == .pinnedOnly {
            list = list.filter { pinnedIDs.contains($0.id) }
        }
        return list.sorted { left, right in
            let leftPinned = pinnedIDs.contains(left.id)
            let rightPinned = pinnedIDs.contains(right.id)
            if leftPinned != rightPinned { return leftPinned }
            return "\(left.name.lowercased()) (\(left.language))" < "\(right.name.lowercased()) (\(right.language))"
        }
    }

    // MARK: Search

    @objc private func clearQuery() {
        field.text = ""
        updateClearButton()
        field.becomeFirstResponder()
    }

    @objc private func queryEdited() {
        updateClearButton()
    }

    private func updateClearButton() {
        let show = !(field.text ?? "").isEmpty
        let wasHidden = clearButton.isHidden
        clearButton.isHidden = !show
        guard show, wasHidden, clearButton.window != nil else {
            if !show { clearButton.transform = .identity }
            return
        }
        if YKMotion.reduceMotion {
            clearButton.alpha = 1; clearButton.transform = .identity; return
        }
        clearButton.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            self.clearButton.transform = .identity
        }, completion: { _ in self.clearButton.transform = .identity })
    }

    @objc private func globalFieldFocusChanged(_ sender: UITextField) {
        let color = sender.isFirstResponder ? YKTokens.accent.withAlphaComponent(0.5) : YKTokens.separator
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
            sender.layer.borderColor = color.cgColor
        })
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard (textField.text ?? "").contains(where: { !$0.isWhitespace }) else { return false }
        textField.resignFirstResponder()
        startSearch(force: false)
        return true
    }

    private func startSearch(force: Bool) {
        let query = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            updateStatus()
            return
        }
        if !force, query == lastQuery, sourceFilter == lastFilter, !sections.isEmpty { return }

        let sources = eligibleSources()
        let sameQuery = query == lastQuery
        let previousIDs = sameQuery ? visibleSections.map(\.source.id) : []
        let previous = sameQuery
            ? Dictionary(sections.lazy.map { ($0.source.id, $0.result) }, uniquingKeysWith: { first, _ in first })
            : [:]
        lastQuery = query
        lastFilter = sourceFilter
        quickPathSource = nil
        searchTask?.cancel()
        retryTask?.cancel()
        generation += 1
        let generation = self.generation

        guard !sources.isEmpty else {
            sections = []
            table.reloadData()
            table.isHidden = true
            quickOverlay.isHidden = true
            showState(
                symbol: "line.3.horizontal.decrease",
                title: YKText("No sources searched"),
                body: sourceFilter == .pinnedOnly
                    ? YKText("No pinned source is enabled. Pin a source or turn the filter off.")
                    : YKText("No source is enabled. Enable a source language in Sources."),
                actionTitle: sourceFilter == .pinnedOnly ? YKText("Search all sources") : nil,
                action: sourceFilter == .pinnedOnly ? { [weak self] in
                    guard let self else { return }
                    sourceFilter = .all
                    pinnedPill.isSelected = false
                    context.preferences.set(false, for: "global_search_pinned_only")
                    startSearch(force: true)
                } : nil
            )
            return
        }

        sections = sources.map { Section(source: $0, result: previous[$0.id] ?? .loading) }
        let pending = sources.lazy.filter { source in
            if case .loading = previous[source.id] ?? .loading { return true }
            return false
        }
        sortSections()
        clearState()
        table.isHidden = false
        if sameQuery {
            let changes = visibleSections.map(\.source.id).difference(from: previousIDs)
            table.performBatchUpdates {
                for change in changes {
                    switch change {
                    case .remove(let index, _, _):
                        table.deleteSections(IndexSet(integer: index), with: .none)
                    case .insert(let index, _, _):
                        table.insertSections(IndexSet(integer: index), with: .none)
                    }
                }
            }
        } else {
            table.reloadData()
        }
        updateStatus()

        if let extensionFilter, !extensionFilter.isEmpty, sources.count == 1, !query.isEmpty,
           let sole = pending.first {
            quickPathSource = sole
            quickLabel.text = YKText("Searching \(sole.name)…")
            quickSpinner.startAnimating()
            quickOverlay.isHidden = false
        } else {
            quickOverlay.isHidden = true
        }
        guard !pending.isEmpty else { return }

        let parallelism = GlobalSearchPolicy.parallelism
        searchTask = Task { [weak self] in
            guard let self else { return }
            await withTaskGroup(of: (String, Outcome).self) { group in
                func enqueue(_ group: inout TaskGroup<(String, Outcome)>, _ source: YKSource) {
                    group.addTask {
                        await Self.search(source: source, query: query)
                    }
                }
                var iterator = pending.makeIterator()
                for _ in 0..<parallelism {
                    guard let source = iterator.next() else { break }
                    enqueue(&group, source)
                }
                while let (sourceID, outcome) = await group.next() {
                    guard generation == self.generation, !Task.isCancelled else { return }
                    if case .cancelled = outcome { return }
                    self.apply(outcome, for: sourceID)
                    if let source = iterator.next() {
                        enqueue(&group, source)
                    }
                }
            }
        }
    }

    private nonisolated static func search(source: YKSource, query: String) async -> (String, Outcome) {
        do {
            let page = try await YKEngineAPI.search(sourceID: source.id, query: query, page: 1, filters: [])
            try Task.checkCancellation()
            var seen = Set<String>()
            let mangas = page.mangas.filter { seen.insert($0.url).inserted }
            return (source.id, .success(mangas))
        } catch {
            if error is CancellationError || Task.isCancelled {
                return (source.id, .cancelled)
            }
            return (source.id, .failure(error.localizedDescription))
        }
    }

    private func apply(_ outcome: Outcome, for sourceID: String) {
        guard let index = sections.firstIndex(where: { $0.source.id == sourceID }) else { return }
        let before = visibleSections.map(\.source.id)
        switch outcome {
        case .success(let mangas):
            sections[index].result = .success(mangas)
        case .failure(let message):
            sections[index].result = .failure(message)
        case .cancelled:
            return
        }

        sortSections()
        let after = visibleSections.map(\.source.id)
        updateStatus()
        table.isHidden = false
        if before == after, let newIndex = visibleSections.firstIndex(where: { $0.source.id == sourceID }) {
            table.reloadSections(IndexSet(integer: newIndex), with: .none)
        } else {
            table.reloadData()
        }
        updateFooter()

        if quickPathSource?.id == sourceID {
            quickPathSource = nil
            quickOverlay.isHidden = true
            quickSpinner.stopAnimating()
            if case .success(let mangas) = outcome, mangas.count == 1, let manga = mangas.first {
                replaceWithDetail(manga)
                return
            }
            if case .failure(let message) = outcome {
                showAlert(title: YKText("Search failed"), message: message)
            }
        }
    }

    private func sortSections() {
        sections.sort { left, right in
            let leftHasResults: Bool
            if case .success(let items) = left.result { leftHasResults = !items.isEmpty } else { leftHasResults = false }
            let rightHasResults: Bool
            if case .success(let items) = right.result { rightHasResults = !items.isEmpty } else { rightHasResults = false }
            if leftHasResults != rightHasResults { return leftHasResults }
            let leftPinned = pinnedIDs.contains(left.source.id)
            let rightPinned = pinnedIDs.contains(right.source.id)
            if leftPinned != rightPinned { return leftPinned }
            return "\(left.source.name.lowercased()) (\(left.source.language))"
                < "\(right.source.name.lowercased()) (\(right.source.language))"
        }
    }

    private func replaceWithDetail(_ manga: YKManga) {
        guard let navigationController else { return }
        let detail = YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                                 seed: manga)
        var stack = navigationController.viewControllers
        if stack.last === self { stack.removeLast() }
        stack.append(detail)
        navigationController.setViewControllers(stack, animated: false)
    }

    private func updateStatus() {
        guard !sections.isEmpty else {
            statusLabel.text = nil
            statusLabel.isHidden = true
            return
        }
        statusLabel.isHidden = false
        let done = sections.filter {
            switch $0.result {
            case .loading: false
            case .success, .failure: true
            }
        }.count
        let failed = sections.filter {
            if case .failure = $0.result { return true }
            return false
        }.count
        if done < sections.count {
            statusLabel.text = YKText("Searching \(done) of \(sections.count) sources")
        } else {
            let withResults = sections.filter {
                if case .success(let items) = $0.result { return !items.isEmpty }
                return false
            }.count
            var text = withResults == 1
                ? YKText("Results from 1 installed source")
                : YKText("Results from \(withResults) installed sources")
            if failed > 0 {
                text += failed == 1
                    ? YKText(" · 1 failed")
                    : YKText(" · \(failed) failed")
            }
            if !loadFailures.isEmpty {
                text += loadFailures.count == 1
                    ? YKText(" · 1 source unavailable")
                    : YKText(" · \(loadFailures.count) sources unavailable")
            }
            statusLabel.text = text
        }
        updateFooter()
    }

    private var visibleSections: [Section] {
        guard onlyShowHasResults else { return sections }
        return sections.filter { section in
            if case .success(let items) = section.result { return !items.isEmpty }
            return true
        }
    }

    private var hiddenEmptyCount: Int {
        guard onlyShowHasResults else { return 0 }
        return sections.filter {
            if case .success(let items) = $0.result { return items.isEmpty }
            return false
        }.count
    }

    private func updateFooter() {
        let count = hiddenEmptyCount
        guard count > 0 else {
            table.tableFooterView = nil
            return
        }
        let label = UILabel()
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        label.text = count == 1
            ? YKText("No results in 1 other source")
            : YKText("No results in \(count) other sources")
        let host = UIView()
        host.addSubview(label)
        table.tableFooterView = host
        layoutFooter()
    }

    /// Sizes the footer from the width that exists now. The width comes from the safe area per edge, so a rail
    /// or a fold never pushes the text under it.
    private func layoutFooter() {
        guard let host = table.tableFooterView, let label = host.subviews.first as? UILabel else { return }
        let safe = view.safeAreaInsets
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let safeLeading = rightToLeft ? safe.right : safe.left
        let safeTrailing = rightToLeft ? safe.left : safe.right
        let width = max(0, view.bounds.width - safeLeading - safeTrailing - 2 * YKSpace.screen)
        let height = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        // The footer sits in the table content space, which the safe-area content inset can shift.
        label.frame = CGRect(x: safeLeading + YKSpace.screen, y: 8, width: width, height: height)
        host.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: height + 16)
    }

    @objc private func togglePinnedOnly() {
        sourceFilter = pinnedPill.isSelected ? .pinnedOnly : .all
        context.preferences.set(sourceFilter == .pinnedOnly, for: "global_search_pinned_only")
        startSearch(force: true)
    }

    @objc private func toggleHasResults() {
        onlyShowHasResults = hasResultsPill.isSelected
        context.preferences.set(onlyShowHasResults, for: "has_filters_toggle_state")
        table.reloadData()
        updateFooter()
    }

    private func retry(sourceID: String) {
        guard let index = sections.firstIndex(where: { $0.source.id == sourceID }),
              let query = lastQuery else { return }
        let source = sections[index].source
        sections[index].result = .loading
        if let visibleIndex = visibleSections.firstIndex(where: { $0.source.id == sourceID }) {
            table.reloadSections(IndexSet(integer: visibleIndex), with: .none)
        }
        retryTask?.cancel()
        let generation = self.generation
        retryTask = Task { [weak self] in
            guard let self else { return }
            let (_, outcome) = await Self.search(source: source, query: query)
            guard generation == self.generation else { return }
            self.apply(outcome, for: sourceID)
        }
    }

    // MARK: States

    private func showIdle() {
        guard sections.isEmpty else { return }
        table.isHidden = true
        showState(
            symbol: "magnifyingglass",
            title: YKText("Search sources"),
            body: YKText("Type a title. Every enabled source answers on its own.")
        )
    }

    private func showFailureState(_ message: String, retry: @escaping () -> Void) {
        table.isHidden = true
        showState(
            symbol: "exclamationmark.triangle",
            title: YKText("Couldn't read the sources"),
            body: message,
            actionTitle: YKText("Try again"),
            action: retry
        )
    }

    private func showState(symbol: String, title: String, body: String,
                          actionTitle: String? = nil, action: (() -> Void)? = nil) {
        clearState()
        stateHost.isHidden = false
        let state = YKEmptyStateView(symbol: symbol, title: title, body: body,
                                    actionTitle: actionTitle, action: action)
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = state
    }

    private func clearState() {
        stateHost.isHidden = true
        stateView?.removeFromSuperview()
        stateView = nil
    }

    private func showAlert(title: String, message: String) {
        YKAlert.present(title: title, message: message,
                        actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
                        from: view)
    }

    // MARK: Table

    func numberOfSections(in tableView: UITableView) -> Int {
        visibleSections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        // One row per source: a spinner, an error, an empty note or the results carousel.
        visibleSections.indices.contains(section) ? 1 : 0
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard visibleSections.indices.contains(section) else { return nil }
        let item = visibleSections[section]
        let header = tableView.dequeueReusableHeaderFooterView(
            withIdentifier: YKGlobalSourceHeader.reuseIdentifier) as? YKGlobalSourceHeader
        header?.configure(
            source: item.source,
            openLabel: YKText("Open \(item.source.name)")
        ) { [weak self] in
            self?.openSource(item.source)
        }
        return header
    }


    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard visibleSections.indices.contains(indexPath.section) else {
            return UITableViewCell()
        }
        let item = visibleSections[indexPath.section]
        switch item.result {
        case .loading:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalLoadingCell.reuseIdentifier, for: indexPath)
            (cell as? YKGlobalLoadingCell)?.start()
            return cell
        case .failure(let message):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalErrorCell.reuseIdentifier, for: indexPath) as? YKGlobalErrorCell
            cell?.configure(message: message, sourceName: item.source.name) { [weak self] in
                self?.retry(sourceID: item.source.id)
            }
            return cell ?? UITableViewCell()
        case .success(let mangas):
            guard !mangas.isEmpty else {
                let cell = tableView.dequeueReusableCell(
                    withIdentifier: YKGlobalEmptyCell.reuseIdentifier, for: indexPath)
                (cell as? YKGlobalEmptyCell)?.configure(text: YKText("No results found", key: "no_results_found"))
                return cell
            }
            let cell = tableView.dequeueReusableCell(
                withIdentifier: YKGlobalCarouselCell.reuseIdentifier, for: indexPath) as? YKGlobalCarouselCell
            cell?.configure(mangas: mangas, imageLoader: context.images) { [weak self] manga in
                self?.openDetail(manga)
            }
            return cell ?? UITableViewCell()
        }
    }

    private func openDetail(_ manga: YKManga) {
        navigationController?.pushViewController(
            YKMangaDetailViewController(context: context, sourceID: manga.sourceID, mangaURL: manga.url,
                                        seed: manga),
            animated: true
        )
    }

    private func openSource(_ source: YKSource) {
        let query = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        navigationController?.pushViewController(
            YKSourceSearchViewController(context: context, source: source, initialQuery: query),
            animated: true
        )
    }
}

// MARK: - Global search policy

/// Mihon uses one request per source on a pool of 5 threads. The Java facade serializes its own
/// calls, so this limit controls how many searches are in flight, not CPU work.
private enum GlobalSearchPolicy {
    static let parallelism = 5
}

// MARK: - Table pieces

@MainActor
final class YKGlobalSourceHeader: UITableViewHeaderFooterView {
    static let reuseIdentifier = "YKGlobalSourceHeader"

    private let titleLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private var onOpen: (() -> Void)?

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        titleLabel.font = YKFont.caption(12, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.faint
        titleLabel.text = ""
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        openButton.setImage(UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        ), for: .normal)
        openButton.tintColor = YKTokens.faint
        openButton.accessibilityLabel = YKText("Open source")
        openButton.addTarget(self, action: #selector(runOpen), for: .touchUpInside)
        openButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(openButton)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            titleLabel.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor),
            titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: openButton.leadingAnchor, constant: -8),
            openButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen + 14),
            openButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            openButton.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor),
            openButton.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
            openButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            openButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }


    func configure(source: YKSource, openLabel: String, onOpen: @escaping () -> Void) {
        titleLabel.text = source.name.uppercased()
        openButton.accessibilityLabel = openLabel
        self.onOpen = onOpen
    }

    @objc private func runOpen() {
        onOpen?()
    }
}

@MainActor
final class YKGlobalLoadingCell: UITableViewCell {
    static let reuseIdentifier = "YKGlobalLoadingCell"
    private let spinner = UIActivityIndicatorView(style: .medium)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(spinner)
        isAccessibilityElement = true
        accessibilityLabel = YKText("Loading…")
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            spinner.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func start() {
        spinner.startAnimating()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        spinner.stopAnimating()
    }
}

@MainActor
final class YKGlobalErrorCell: UITableViewCell {
    static let reuseIdentifier = "YKGlobalErrorCell"

    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private var onRetry: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        messageLabel.font = YKFont.caption(13)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = YKTokens.textSecondary
        messageLabel.numberOfLines = 3

        retryButton.setTitle(YKText("Retry", key: "action_retry"), for: .normal)
        retryButton.setTitleColor(YKTokens.accent, for: .normal)
        retryButton.titleLabel?.font = YKFont.caption(13, .semibold)
        retryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        retryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        retryButton.addTarget(self, action: #selector(runRetry), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [messageLabel, retryButton])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(message: String, sourceName: String, onRetry: @escaping () -> Void) {
        messageLabel.text = message
        retryButton.accessibilityLabel = YKText("Retry \(sourceName)")
        self.onRetry = onRetry
    }

    @objc private func runRetry() {
        onRetry?()
    }
}

@MainActor
final class YKGlobalEmptyCell: UITableViewCell {
    static let reuseIdentifier = "YKGlobalEmptyCell"
    private let label = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.faint
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            label.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(text: String) {
        label.text = text
    }
}

/// One source's results as a horizontal carousel. The cover keeps the compact catalogue shape,
/// and a horizontal swipe scrolls this source only.
@MainActor
final class YKGlobalCarouselCell: UITableViewCell, UICollectionViewDataSource,
    UICollectionViewDelegate {
    static let reuseIdentifier = "YKGlobalCarouselCell"

    private static let itemWidth: CGFloat = 104
    private static let inset: CGFloat = 4
    /// Two caption lines plus the 6 pt gap under the cover.
    private static let titleHeight: CGFloat = 34

    private let collectionView: UICollectionView
    private var heightConstraint: NSLayoutConstraint?
    private var mangas: [YKManga] = []
    private var imageLoader: YKImageLoader?
    private var onSelect: ((YKManga) -> Void)?
    private var onLongPress: ((YKManga) -> Void)?
    private var selectedIDs: Set<String> = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = YKSpace.base
        layout.sectionInset = UIEdgeInsets(top: 0, left: YKSpace.screen, bottom: 0, right: YKSpace.screen)
        // Komikku's card row prints the title under the cover, two lines.
        layout.itemSize = CGSize(width: Self.itemWidth,
                                height: Self.itemWidth * YoushikiPolicy.coverAspectRatio
                                    + Self.titleHeight)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        backgroundColor = .clear
        selectionStyle = .none
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.disableOverscroll()
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.register(YKCoverCell.self, forCellWithReuseIdentifier: YKCoverCell.reuseIdentifier)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        press.minimumPressDuration = 0.4
        collectionView.addGestureRecognizer(press)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(collectionView)
        let height = Self.itemWidth * YoushikiPolicy.coverAspectRatio + Self.titleHeight
            + 2 * Self.inset
        heightConstraint = collectionView.heightAnchor.constraint(equalToConstant: height)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: contentView.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            heightConstraint!,
        ])
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKGlobalCarouselCell, _) in
            cell.applyMetrics()
        }
        applyMetrics()
    }

    /// Tile size follows the text size: at accessibility sizes two wider tiles fill the row and
    /// the title band grows with the caption font instead of clipping at a fixed 34 pt.
    private func applyMetrics() {
        let category = traitCollection.preferredContentSizeCategory
        let titleHeight = max(Self.titleHeight, UIFontMetrics(forTextStyle: .caption1)
            .scaledValue(for: Self.titleHeight, compatibleWith: traitCollection))
        let width: CGFloat
        if category.isAccessibilityCategory {
            let rowWidth = max(contentView.bounds.width, UIScreen.main.bounds.width)
            width = max(Self.itemWidth, (rowWidth - 2 * YKSpace.screen - YKSpace.base) / 2)
        } else {
            width = Self.itemWidth
        }
        let itemHeight = width * YoushikiPolicy.coverAspectRatio + titleHeight
        if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            layout.itemSize = CGSize(width: width, height: itemHeight)
            layout.invalidateLayout()
        }
        heightConstraint?.constant = itemHeight + 2 * Self.inset
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(mangas: [YKManga], imageLoader: YKImageLoader,
                   onSelect: @escaping (YKManga) -> Void,
                   selected: Set<String> = [], onLongPress: ((YKManga) -> Void)? = nil) {
        self.mangas = mangas
        self.imageLoader = imageLoader
        self.onSelect = onSelect
        self.onLongPress = onLongPress
        self.selectedIDs = selected
        collectionView.reloadData()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        mangas = []
        onSelect = nil
        onLongPress = nil
        selectedIDs = []
        collectionView.reloadData()
    }

    /// Komikku starts bulk selection from a long press on a card.
    @objc private func handleLongPress(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began, let onLongPress else { return }
        let point = press.location(in: collectionView)
        guard let index = collectionView.indexPathForItem(at: point),
              mangas.indices.contains(index.item) else { return }
        onLongPress(mangas[index.item])
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        mangas.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
        -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: YKCoverCell.reuseIdentifier, for: indexPath)
        guard let loader = imageLoader, mangas.indices.contains(indexPath.item) else { return cell }
        let manga = mangas[indexPath.item]
        (cell as? YKCoverCell)?.configure(
            manga: manga, imageLoader: loader, style: .comfortable,
            badges: .none, isInLibrary: false, isSelected: selectedIDs.contains(manga.id))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        guard mangas.indices.contains(indexPath.item) else { return }
        onSelect?(mangas[indexPath.item])
    }
}
