import UIKit

/// Komikku's `BatchAddScreen`, made source-agnostic. Komikku's version pastes E-Hentai gallery
/// links; this one takes any installed source: a line that is a URL goes to the source that owns
/// its host, and any other line is a search whose first result is added.
final class YKBatchAddViewController: YKViewController, UITextViewDelegate {
    private let context: YKAppContext
    private let scrollView = UIScrollView()
    private let textView = UITextView()
    private let sourceRow: YKSettingRow
    private let addButton = YKSettingsButton(title: YKText("Add to library", key: "add_to_library"),
                                             emphasis: .filled)
    private let statusLabel = UILabel()
    private let spinner = YKLoadingIndicator()
    private var sources: [YKSource] = []
    private var chosenSource: YKSource?
    private var runTask: Task<Void, Never>?

    init(context: YKAppContext) {
        self.context = context
        sourceRow = YKSettingRow(
            symbol: "globe", title: YKText("Source", key: "label_source"),
            subtitle: nil, accessory: .value, identifier: "batchAdd.source")
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Batch Add", key: "batch_add")))

        let heading = UILabel()
        heading.text = YKText("Add many titles at once", key: "batch_add_title")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0

        let hint = UILabel()
        hint.text = YKText("One line per title. A link goes to the source that owns it. Any other line is a search and its first result is added.",
                           key: "batch_add_description")
        hint.font = YKFont.caption(13)
        hint.adjustsFontForContentSizeCategory = true
        hint.textColor = YKTokens.textSecondary
        hint.numberOfLines = 0

        textView.backgroundColor = YKTokens.surfaceRaised
        textView.layer.cornerRadius = YKRadius.control
        textView.layer.cornerCurve = .continuous
        textView.textColor = YKTokens.textPrimary
        textView.tintColor = YKTokens.accent
        textView.font = YKFont.body(15)
        textView.adjustsFontForContentSizeCategory = true
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.keyboardType = .URL
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        textView.disableOverscroll()
        textView.accessibilityLabel = YKText("Titles or links", key: "batch_add_field")
        textView.accessibilityIdentifier = "batchAdd.field"

        sourceRow.onActivate = { [weak self] in self?.presentSourcePicker() }

        addButton.addAction(UIAction { [weak self] _ in self?.run() }, for: .touchUpInside)

        statusLabel.font = YKFont.caption(13)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true

        scrollView.disableOverscroll()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let stack = UIStackView(arrangedSubviews: [heading, hint, textView, sourceRow, addButton, statusLabel])
        stack.axis = .vertical
        stack.spacing = YKSpace.base
        stack.setCustomSpacing(YKSpace.sm, after: heading)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        view.addSubview(spinner)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        let content = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: YKSpace.base),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -YKSpace.screen),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -YKSpace.xxl),
            textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 220),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        primaryScrollView = scrollView
        loadSources()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        runTask?.cancel()
    }

    // MARK: Data

    private func loadSources() {
        Task { [weak self] in
            guard let self else { return }
            guard let listing = try? await YKEngineAPI.sourceListing(paths: self.context.paths) else { return }
            self.sources = listing.sources.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            let lastUsed = self.context.preferences.string("last_used_source", default: "")
            self.chosenSource = self.sources.first { $0.id == lastUsed } ?? self.sources.first
            self.refreshSourceRow()
        }
    }

    private func refreshSourceRow() {
        sourceRow.setDetail(chosenSource?.name ?? YKText("None"))
        sourceRow.isEnabled = !sources.isEmpty
    }

    private func presentSourcePicker() {
        guard !sources.isEmpty else { return }
        let sheet = YKBatchSourceSheet(sources: sources, selectedID: chosenSource?.id)
        sheet.onResult = { [weak self] source in
            guard let self, let source else { return }
            self.chosenSource = source
            self.refreshSourceRow()
        }
        YKSheetController.present(sheet, from: self)
    }

    // MARK: Run

    /// A link belongs to the source with the same host, so a pasted URL never depends on the picker.
    private func source(for line: String) -> YKSource? {
        guard let url = URL(string: line), let host = url.host, line.hasPrefix("http") else { return nil }
        return sources.first { source in
            guard let base = URL(string: source.baseURL), let baseHost = base.host else { return false }
            return host == baseHost || host.hasSuffix("." + baseHost) || baseHost.hasSuffix("." + host)
        }
    }

    private func run() {
        guard runTask == nil else { return }
        let lines = (textView.text ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else {
            showStatus(YKText("Add at least one line.", key: "batch_add_empty"), isError: true)
            return
        }
        guard let fallback = chosenSource else {
            showStatus(YKText("Choose a source first.", key: "batch_add_no_source"), isError: true)
            return
        }
        view.endEditing(true)
        addButton.isEnabled = false
        spinner.startAnimating()
        runTask = Task { [weak self] in
            guard let self else { return }
            var added = 0
            var failed: [String] = []
            for (index, line) in lines.enumerated() {
                if Task.isCancelled { break }
                self.showStatus(YKText("Adding \(index + 1) of \(lines.count)"),
                                isError: false)
                let source = self.source(for: line) ?? fallback
                do {
                    let manga: YKManga
                    if line.hasPrefix("http") {
                        manga = try await YKEngineAPI.details(sourceID: source.id, mangaURL: line)
                    } else {
                        let catalogue = try await YKEngineAPI.search(
                            sourceID: source.id, query: line, page: 1)
                        guard let first = catalogue.mangas.first else {
                            failed.append(line)
                            continue
                        }
                        manga = first
                    }
                    if try await self.addToLibrary(manga) {
                        added += 1
                    }
                } catch {
                    failed.append(line)
                }
            }
            self.finish(added: added, failed: failed)
        }
    }

    /// True when the entry is new. A title the library already holds is left alone, as Komikku does.
    private func addToLibrary(_ manga: YKManga) async throws -> Bool {
        let existing = try await context.library.entries()
        guard !existing.contains(where: { $0.id == manga.id }) else { return false }
        let state = try await context.reading.snapshot()
        let rawCategory = context.preferences.string("default_category", default: "-1")
        let category = state.categories.contains(where: { $0.id == rawCategory }) ? rawCategory : ""
        if !category.isEmpty {
            let id = manga.id
            try await context.reading.update { state in
                state.categoryIDs[id] = [category]
            }
        }
        let entry = LibraryEntry(
            sourceID: manga.sourceID, mangaURL: manga.url, title: manga.title,
            author: manga.author, thumbnailURL: manga.thumbnailURL, status: .reading,
            lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 0, addedAt: Date())
        try await context.library.upsert(entry)
        try? await context.tracking.bindEnhancedIfPossible(manga: manga)
        return true
    }

    private func finish(added: Int, failed: [String]) {
        runTask = nil
        spinner.stopAnimating()
        addButton.isEnabled = true
        NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
        let base = "\(added) " + YKText("added to library")
        let message = failed.isEmpty
            ? base
            : base + ". " + "\(failed.count) " + YKText("not found") + ": "
                + failed.prefix(3).joined(separator: ", ")
        showStatus(message, isError: added == 0)
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func showStatus(_ text: String, isError: Bool) {
        statusLabel.text = text
        statusLabel.textColor = isError ? YKTokens.destructive : YKTokens.textSecondary
        statusLabel.isHidden = false
    }
}

/// The source radio list for Batch Add. It is the same row the Feed add sheet uses.
private final class YKBatchSourceSheet: YKResultSheetController<YKSource> {
    private let sources: [YKSource]
    private let selectedID: String?
    private var rows: [YKChoiceRow] = []
    private var selection = 0

    init(sources: [YKSource], selectedID: String?) {
        self.sources = sources
        self.selectedID = selectedID
        self.selection = sources.firstIndex { $0.id == selectedID } ?? 0
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full

        let heading = UILabel()
        heading.text = YKText("Source", key: "label_source")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(heading)

        for (index, source) in sources.enumerated() {
            let row = YKChoiceRow(kind: .radio, title: source.name,
                                  description: YKSourceLanguage.displayName(source.language))
            row.isSelected = index == selection
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.selection = index
                self.rows.enumerated().forEach { $0.element.isSelected = $0.offset == index }
            }, for: .touchUpInside)
            stack.addArrangedSubview(row)
            rows.append(row)
        }

        let done = YKSettingsButton(title: YKText("OK", key: "action_ok"), emphasis: .filled)
        done.addAction(UIAction { [weak self] _ in
            guard let self, self.sources.indices.contains(self.selection) else { return }
            self.finish(self.sources[self.selection])
        }, for: .touchUpInside)
        let cancel = YKSettingsButton(title: YKText("Cancel", key: "action_cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([done, cancel])
    }
}
