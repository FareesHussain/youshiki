import UIKit

// MARK: - Migration state

enum YKMigrationMatch: Equatable, Sendable {
    case pending
    case searching
    case matched(YKManga, similarity: Double, chapterCount: Int, latestChapter: Double)
    case notFound

    var manga: YKManga? {
        if case .matched(let manga, _, _, _) = self { return manga }
        return nil
    }
}

struct YKMigrationTitle: Equatable, Sendable, Identifiable {
    var manga: YKManga
    var isSelected = true
    var state: YKMigrationMatch = .pending
    var candidates: [YKManga] = []

    var id: String { manga.id }
}

// MARK: - Migration screen

/// P50–P64 migration: pick the old source, the titles, the target sources and the data
/// to copy, search the target sources for real, preview the match, then confirm.
/// Nothing is written before the confirmation; a failed title leaves the old entry alone.
@MainActor
final class YKMigrationViewController: YKViewController {
    private let context: YKAppContext
    private let preselected: [YKManga]

    private var sourceOptions: [YKMigrationSourceOption] = []
    private var libraryMangas: [YKManga] = []
    private var latestByManga: [String: Double] = [:]
    private var fromSourceID: String?
    private var targetIDs: [String] = []
    private var titles: [YKMigrationTitle] = []

    private var flags: YKMigrationFlags = .defaults
    private var extraQuery = ""
    private var deepSearch = false
    private var prioritizeByChapters = false
    private var hideUnmatched = false
    private var hideWithoutUpdates = false
    private var sortMode: YKMigrationSort = .alphabetical
    private var direction: YKMigrationDirection = .ascending

    private enum Stage { case configure, searching, results }
    private var stage: Stage = .configure
    private var isMigrating = false
    private var progressText = ""
    private let tableView = UITableView(frame: .zero, style: .plain)

    private enum Section: Int, CaseIterable {
        case from, titles, to, options, action
    }

    private let showsTopBar: Bool

    init(context: YKAppContext, mangas: [YKManga], showsTopBar: Bool = true) {
        self.context = context
        self.showsTopBar = showsTopBar
        preselected = mangas
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        if showsTopBar {
            installTopBar(YKTopBar(
                style: .pushed,
                title: YKText("Migration", key: "migrationListScreenTitle"),
                actions: [
                    YKTopBar.Action(id: "migration.guide", symbol: "questionmark.circle",
                                    label: YKText("Source migration guide", key: "source_migration_guide")) { [weak self] in
                        self?.showMigrationGuide()
                    },
                ]
            ))
        }
        tableView.backgroundColor = .clear
        tableView.separatorColor = YKTokens.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: YKSpace.screen, bottom: 0, right: 0)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.disableOverscroll()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        primaryScrollView = tableView
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        load()
    }

    // MARK: Load

    private func load() {
        Task {
            do {
                let sources = try await YKEngineAPI.sources(paths: context.paths)
                let disabled = YKExtensionSettings.disabledSourceIDs(context.preferences)
                let pinned = YKExtensionSettings.pinnedSourceIDs(context.preferences)
                sourceOptions = sources.map {
                    YKMigrationSourceOption(source: $0, isEnabled: !disabled.contains($0.id),
                                            isPinned: pinned.contains($0.id))
                }
                let entries = try await context.library.entries()
                let snapshot = try await context.reading.snapshot()
                libraryMangas = entries.map { snapshot.mangas[$0.id] ?? YKManga(entry: $0) }
                for (mangaID, chapters) in snapshot.chapters {
                    latestByManga[mangaID] = YKMigrationTransfer.latestChapter(chapters)
                }
                readPreferences()
                chooseDefaultSource()
                rebuildTitles()
                tableView.reloadData()
            } catch {
                YKAlert.present(title: YKText("Cannot load the library"),
                                message: error.localizedDescription,
                                actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            }
        }
    }

    private func readPreferences() {
        let preferences = context.preferences
        flags = YKMigrationFlags.from(rawValue: preferences.int(
            "migration_flags", default: YKMigrationFlags.defaults.rawValue))
        targetIDs = preferences.strings("migration_sources", default: [])
        extraQuery = preferences.string("migration_extra_query", default: "")
        deepSearch = preferences.bool("migration_deep_search", default: false)
        prioritizeByChapters = preferences.bool("migration_prioritize_by_chapters", default: false)
        hideUnmatched = preferences.bool("migration_hide_unmatched", default: false)
        hideWithoutUpdates = preferences.bool("migration_hide_without_updates", default: false)
        sortMode = YKMigrationSort(rawValue: preferences.string("pref_migration_sorting",
                                                               default: "ALPHABETICAL")) ?? .alphabetical
        direction = YKMigrationDirection(rawValue: preferences.string("pref_migration_direction",
                                                                     default: "ASCENDING")) ?? .ascending
    }

    private func savePreferences() {
        let preferences = context.preferences
        preferences.set(flags.rawValue, for: "migration_flags")
        preferences.set(targetIDs, for: "migration_sources")
        preferences.set(extraQuery, for: "migration_extra_query")
        preferences.set(deepSearch, for: "migration_deep_search")
        preferences.set(prioritizeByChapters, for: "migration_prioritize_by_chapters")
        preferences.set(hideUnmatched, for: "migration_hide_unmatched")
        preferences.set(hideWithoutUpdates, for: "migration_hide_without_updates")
        preferences.set(sortMode.rawValue, for: "pref_migration_sorting")
        preferences.set(direction.rawValue, for: "pref_migration_direction")
        NotificationCenter.default.post(name: .ykPreferencesChanged, object: nil)
    }

    private func chooseDefaultSource() {
        if !preselected.isEmpty {
            let ids = Set(preselected.map(\.sourceID))
            if ids.count == 1, let id = ids.first,
               sourceOptions.contains(where: { $0.id == id }) {
                fromSourceID = id
                return
            }
        }
        if let saved = libraryMangas.first(where: { manga in
            sourceOptions.contains { $0.id == manga.sourceID }
        })?.sourceID {
            fromSourceID = saved
        }
    }

    private func libraryMangas(for sourceID: String?) -> [YKManga] {
        guard let sourceID else { return [] }
        let all = libraryMangas.filter { $0.sourceID == sourceID }
        guard !preselected.isEmpty else {
            return all.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
        let ids = Set(preselected.map(\.id))
        return all.filter { ids.contains($0.id) }
    }

    private func rebuildTitles() {
        titles = libraryMangas(for: fromSourceID).map { YKMigrationTitle(manga: $0) }
        stage = .configure
        progressText = ""
    }

    private var selectedTitles: [YKMigrationTitle] {
        titles.filter(\.isSelected)
    }

    private var targetOptions: [YKMigrationSourceOption] {
        YKMigrationSources.ordered(sourceOptions, selectedIDs: targetIDs)
    }

    private func sourceName(_ id: String?) -> String {
        guard let id, let option = sourceOptions.first(where: { $0.id == id }) else { return YKText("None") }
        return option.source.name
    }

    // MARK: Search

    private func startSearch() {
        guard !targetOptions.isEmpty else {
            YKAlert.present(title: YKText("Target sources"),
                            message: YKText("Migration needs the target source installed."),
                            actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            return
        }
        let selected = selectedTitles
        guard !selected.isEmpty else {
            YKAlert.present(title: YKText("Choose at least one title"),
                            actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            return
        }
        stage = .searching
        progressText = YKText("Searching…") + " 0/\(selected.count)"
        tableView.reloadData()
        for title in selected {
            guard let index = titles.firstIndex(where: { $0.id == title.id }) else { continue }
            titles[index].state = .searching
            Task { await search(mangaID: title.id) }
        }
    }

    private func search(mangaID: String) async {
        guard let current = titles.first(where: { $0.id == mangaID })?.manga else { return }
        let queries = YKMigrationMatcher.searchQueries(
            title: current.title, deepSearch: deepSearch, extra: extraQuery)
        var ranked: [YKManga] = []
        var best: (manga: YKManga, similarity: Double)?
        var bestChapterInfo: (count: Int, latest: Double)?
        var bestLatest: Double = -1

        for sourceID in targetIDs {
            var bestForSource: (manga: YKManga, similarity: Double)?
            for query in queries {
                guard let catalogue = try? await YKEngineAPI.search(
                    sourceID: sourceID, query: query, page: 1) else { continue }
                let matches = YKMigrationMatcher.rank(
                    catalogue.mangas, title: current.title,
                    queryCount: queries.count, deepSearch: deepSearch)
                for match in matches {
                    if !ranked.contains(where: { $0.id == match.manga.id }) {
                        ranked.append(match.manga)
                    }
                    if bestForSource == nil || match.similarity > bestForSource!.similarity {
                        bestForSource = match
                    }
                }
            }
            guard let sourceBest = bestForSource else { continue }
            if !prioritizeByChapters {
                best = sourceBest
                break
            }
            // Prioritize by chapters: keep the candidate with the newest real chapter.
            guard let chapters = try? await YKEngineAPI.chapters(
                sourceID: sourceBest.manga.sourceID, mangaURL: sourceBest.manga.url) else { continue }
            let latest = YKMigrationTransfer.latestChapter(chapters) ?? -1
            if latest > bestLatest {
                bestLatest = latest
                best = sourceBest
                bestChapterInfo = (chapters.count, latest)
            }
        }

        guard let index = titles.firstIndex(where: { $0.id == current.id }) else { return }
        titles[index].candidates = ranked
        if let best {
            var info = bestChapterInfo
            if info == nil,
               let chapters = try? await YKEngineAPI.chapters(
                   sourceID: best.manga.sourceID, mangaURL: best.manga.url) {
                info = (chapters.count, YKMigrationTransfer.latestChapter(chapters) ?? -1)
            }
            titles[index].state = .matched(
                best.manga,
                similarity: best.similarity,
                chapterCount: info?.count ?? 0,
                latestChapter: info?.latest ?? -1)
        } else {
            titles[index].state = .notFound
        }
        applyHideRules(mangaID: current.id)
        updateProgress()
        tableView.reloadData()
    }

    private func applyHideRules(mangaID: String) {
        guard let index = titles.firstIndex(where: { $0.id == mangaID }) else { return }
        let title = titles[index]
        switch title.state {
        case .notFound where hideUnmatched:
            titles.remove(at: index)
        case .matched(_, _, _, let latest) where hideWithoutUpdates:
            let currentLatest = latestByManga[mangaID]
            if YKMigrationTransfer.isWithoutUpdates(currentLatest: currentLatest, targetLatest: latest) {
                titles.remove(at: index)
            }
        default:
            break
        }
    }

    private func updateProgress() {
        let searched = titles.filter {
            switch $0.state {
            case .matched, .notFound: true
            case .pending, .searching: false
            }
        }.count
        progressText = searched >= titles.count ? ""
            : YKText("Searching…") + " \(searched)/\(titles.count)"
        if searched >= titles.count {
            stage = .results
        }
    }

    // MARK: Transfer

    private func confirmMigration() {
        let matched = titles.filter {
            $0.isSelected && $0.state.manga != nil
        }
        guard !matched.isEmpty else {
            YKAlert.present(title: YKText("No alternatives found", key: "migrationListScreen.noMatchFoundText"),
                            message: YKText("Pick a result for a title before you migrate."),
                            actions: [YKAlertAction(YKText("OK", key: "action_ok"))], from: view)
            return
        }
        YKAlert.present(
            title: YKPlural("migrationListScreen.migrateDialog.migrateTitle", count: matched.count),
            message: YKText("The old entry is replaced after each title is copied. "
                + "A failed title keeps its old entry."),
            actions: [
                YKAlertAction(YKText("Migrate", key: "migrationListScreen.migrateDialog.migrateLabel")) { [weak self] in
                    self?.migrateAll(matched)
                },
                YKAlertAction(YKText("Cancel", key: "migrationListScreen.migrateDialog.cancelLabel"),
                              style: .cancel),
            ],
            from: view)
    }

    private func migrateAll(_ mangas: [YKMigrationTitle]) {
        guard !isMigrating else { return }
        isMigrating = true
        progressText = YKText("Migrating") + " 0/\(mangas.count)"
        tableView.reloadData()
        Task { [self] in
            var failures: [String] = []
            for (offset, title) in mangas.enumerated() {
                progressText = YKText("Migrating") + " \(offset + 1)/\(mangas.count)"
                tableView.reloadData()
                do {
                    try await migrate(title)
                } catch {
                    failures.append("\(title.manga.title): \(error.localizedDescription)")
                }
            }
            isMigrating = false
            progressText = ""
            tableView.reloadData()
            if failures.isEmpty {
                YKAlert.present(
                    title: YKText("Migration complete"),
                    message: YKText("Migrated entries:") + " \(mangas.count)",
                    actions: [YKAlertAction(YKText("OK", key: "action_ok")) { [weak self] in
                        self?.navigationController?.popViewController(animated: true)
                    }],
                    from: view)
            } else {
                let message = failures.prefix(4).joined(separator: "\n")
                YKAlert.present(
                    title: YKText("Failed entries:") + " \(failures.count)",
                    message: message,
                    actions: [YKAlertAction("OK")],
                    from: view)
            }
        }
    }

    private func migrate(_ title: YKMigrationTitle) async throws {
        guard case .matched(let match, _, _, _) = title.state else { return }
        let current = title.manga
        let snapshot = try await context.reading.snapshot()
        let currentChapters = snapshot.chapters[current.id] ?? []
        let currentItems = currentChapters.enumerated().map { index, chapter in
            YKChapterItem(chapter: chapter, sourceIndex: index,
                          progress: snapshot.progress[chapter.id] ?? YKChapterProgress())
        }

        // Every remote read happens before any write. A failure here changes nothing.
        let details = try await YKEngineAPI.details(sourceID: match.sourceID, mangaURL: match.url)
        let targetChapters = try await YKEngineAPI.chapters(sourceID: match.sourceID, mangaURL: match.url)
        let migrations = YKMigrationTransfer.chapterMigrations(
            current: currentItems, target: targetChapters, flags: flags)

        // The details URL can be normalized by the source, so the real identity is the
        // fetched manga. A mismatch would otherwise write under the wrong key.
        let targetID = details.id
        var copiedCover = false
        if flags.contains(.customCover), let coverURL = context.images.customCoverURL(mangaID: current.id) {
            try await context.images.setCustomCover(mangaID: targetID, sourceURL: coverURL)
            copiedCover = true
        }
        let currentID = current.id
        let categories = (snapshot.categoryIDs[currentID] ?? []).filter { id in
            snapshot.categories.contains { $0.id == id }
        }
        let currentNotes = snapshot.notes[currentID] ?? ""
        let copiedFlags = flags
        var optionsToCopy = snapshot.mangaOptions[currentID] ?? [:]
        optionsToCopy.removeValue(forKey: "metadata.override")
        optionsToCopy.removeValue(forKey: "excludedScanlators")
        let copiedOptions = optionsToCopy
        do {
            try await context.reading.update { state in
                state.mangas[targetID] = details
                state.chapters[targetID] = targetChapters
                state.fetchedAt[targetID] = Date()
                for migration in migrations {
                    var progress = state.progress[migration.chapter.id] ?? YKChapterProgress()
                    if migration.isRead { progress.isRead = true }
                    if migration.isBookmarked { progress.isBookmarked = true }
                    state.progress[migration.chapter.id] = progress
                }
                if copiedFlags.contains(.category) {
                    state.categoryIDs[targetID] = categories
                }
                if copiedFlags.contains(.notes), !currentNotes.isEmpty {
                    state.notes[targetID] = currentNotes
                }
                if !copiedOptions.isEmpty {
                    state.mangaOptions[targetID] = copiedOptions
                }
            }
        } catch {
            if copiedCover { try? await context.images.removeCustomCover(mangaID: targetID) }
            throw error
        }

        // The library is a second file, so it follows the reading write. A failure here
        // leaves the old entry in the library and never erases it.
        if let oldEntry = try? await context.library.entry(id: currentID) {
            let readCount = migrations.filter(\.isRead).count
            let entry = LibraryEntry(
                sourceID: details.sourceID,
                mangaURL: details.url,
                title: details.title,
                author: details.author,
                thumbnailURL: details.thumbnailURL,
                status: oldEntry.status,
                lastReadChapterURL: nil,
                lastReadAt: oldEntry.lastReadAt,
                unreadCount: max(0, targetChapters.count - readCount),
                addedAt: oldEntry.addedAt)
            try await context.library.upsert(entry)
            try await context.library.remove(id: currentID)
        }

        if flags.contains(.removeDownload) {
            let oldJobs = (try? await context.downloads.jobs())?.filter { $0.manga.id == currentID } ?? []
            if !oldJobs.isEmpty {
                try? await context.downloads.remove(chapterIDs: oldJobs.map(\.chapter.id))
            }
        }
        NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
        NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
        NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
    }

    // MARK: Sheets

    /// The guide action of the Migrate screen: what the flow does and what it never touches.
    private func showMigrationGuide() {
        YKAlert.present(
            title: YKText("Source migration guide", key: "source_migration_guide"),
            message: YKText(
                "Pick the source you are leaving, then the titles. "
                    + "Choose the target sources and the data to copy. "
                    + "Nothing changes until you confirm, and a failed title keeps its old entry."),
            actions: [YKAlertAction(YKText("OK", key: "action_ok"), style: .cancel)],
            from: view
        )
    }

    private func showFromSheet() {
        let rows = YKMigrationFromList.make(installed: sourceOptions.map(\.source), mangas: libraryMangas)
        let sheet = YKMigrationFromSheet(
            rows: rows,
            selectedID: fromSourceID,
            sort: sortMode,
            direction: direction,
            onSortChange: { [weak self] sort in
                guard let self else { return }
                sortMode = sort
                savePreferences()
            },
            onDirectionChange: { [weak self] direction in
                guard let self else { return }
                self.direction = direction
                savePreferences()
            },
            onSelect: { [weak self] id in
                guard let self else { return }
                fromSourceID = id
                rebuildTitles()
                tableView.reloadData()
            }
        )
        YKSheetController.present(sheet, from: self)
    }

    private func favoriteCounts() -> [String: Int] {
        var counts: [String: Int] = [:]
        for manga in libraryMangas { counts[manga.sourceID, default: 0] += 1 }
        return counts
    }

    private func showTargetsSheet() {
        let sheet = YKMigrationSourcesSheet(
            options: sourceOptions,
            selected: targetIDs,
            sort: sortMode,
            direction: direction,
            counts: favoriteCounts()) { [weak self] ids in
            guard let self else { return }
            self.targetIDs = ids
            self.savePreferences()
            self.tableView.reloadData()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func showOptionsSheet() {
        let sheet = YKMigrationOptionsSheet(
            flags: flags,
            extraQuery: extraQuery,
            deepSearch: deepSearch,
            prioritizeByChapters: prioritizeByChapters,
            hideUnmatched: hideUnmatched,
            hideWithoutUpdates: hideWithoutUpdates) { [weak self] values in
            guard let self else { return }
            self.flags = values.flags
            self.extraQuery = values.extraQuery
            self.deepSearch = values.deepSearch
            self.prioritizeByChapters = values.prioritizeByChapters
            self.hideUnmatched = values.hideUnmatched
            self.hideWithoutUpdates = values.hideWithoutUpdates
            self.savePreferences()
            self.tableView.reloadData()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func showCandidates(for title: YKMigrationTitle, from view: UIView) {
        var items = title.candidates.prefix(8).map { candidate in
            YKMenuItem(candidate.title, icon: UIImage(systemName: "text.magnifyingglass")) { [weak self] in
                guard let self, let index = self.titles.firstIndex(where: { $0.id == title.id }) else { return }
                self.titles[index].state = .matched(
                    candidate, similarity: 1, chapterCount: 0, latestChapter: -1)
                self.tableView.reloadRows(at: [IndexPath(row: index, section: Section.titles.rawValue)],
                                          with: .none)
            }
        }
        if items.isEmpty {
            items = [YKMenuItem(YKText("Search again"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                self?.searchAgain(mangaID: title.id)
            }]
        } else {
            items.append(YKMenuItem(YKText("Search again"), icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                self?.searchAgain(mangaID: title.id)
            })
        }
        items.append(YKMenuItem(
            YKText("Search with another query", key: "action_search"),
            icon: UIImage(systemName: "magnifyingglass")) { [weak self] in
            self?.openSearchSheet(for: title)
        })
        YKMenu.present(items, from: view)
    }

    /// Mihon `MigrateSourceSearchScreen`: the user types a query, then picks the target manga.
    private func openSearchSheet(for title: YKMigrationTitle) {
        let sheet = YKMigrationSearchSheet(title: title.manga.title, sourceIDs: targetIDs)
        sheet.onResult = { [weak self] manga in
            guard let self, let manga,
                  let index = self.titles.firstIndex(where: { $0.id == title.id }) else { return }
            self.titles[index].state = .matched(
                manga, similarity: 1, chapterCount: 0, latestChapter: -1)
            if !self.titles[index].candidates.contains(where: { $0.id == manga.id }) {
                self.titles[index].candidates.insert(manga, at: 0)
            }
            self.tableView.reloadRows(
                at: [IndexPath(row: index, section: Section.titles.rawValue)], with: .none)
            self.updateProgress()
        }
        YKSheetController.present(sheet, from: self)
    }

    private func searchAgain(mangaID: String) {
        guard let index = titles.firstIndex(where: { $0.id == mangaID }) else { return }
        titles[index].state = .searching
        Task { await search(mangaID: mangaID) }
    }

    private func subtitle(for title: YKMigrationTitle) -> String? {
        switch title.state {
        case .pending:
            return nil
        case .searching:
            return YKText("Searching…")
        case .notFound:
            return YKText("Not found")
        case .matched(let manga, _, let chapters, let latest):
            let source = sourceOptions.first(where: { $0.id == manga.sourceID })?.source.name ?? manga.sourceID
            let chapterText = latest >= 0
                ? " · " + YKPlural("manga_num_chapters", count: chapters)
                    + ", " + YKText("Latest:") + " " + YKChapterItem.numberText(latest)
                : ""
            return manga.title + " · " + source + chapterText
        }
    }

    private func selectedTargetSummary() -> String {
        let names = targetOptions.prefix(2).map(\.source.name)
        if targetOptions.isEmpty { return YKText("None") }
        return targetOptions.count > 2 ? names.joined(separator: ", ") + " +\(targetOptions.count - 2)"
            : names.joined(separator: ", ")
    }
}

// MARK: - Table

extension YKMigrationViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .from: 1
        case .titles: titles.count
        case .to, .options, .action: 1
        case nil: 0
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section) {
        case .from: YKText("From")
        case .titles: titles.isEmpty ? nil : YKText("Titles")
        case .to: YKText("To")
        case .options: YKText("Options")
        case .action: nil
        case nil: nil
        }
    }

    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        guard let header = view as? UITableViewHeaderFooterView else { return }
        header.textLabel?.font = YKFont.caption(12, .semibold)
        header.textLabel?.textColor = YKTokens.faint
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch Section(rawValue: indexPath.section) {
        case .from:
            let cell = YKMigrationSimpleCell()
            let count = libraryMangas(for: fromSourceID).count
            cell.configure(
                title: sourceName(fromSourceID),
                subtitle: "\(count) " + YKText("entries in the library"),
                symbol: "externaldrive",
                value: nil)
            return cell
        case .titles:
            let title = titles[indexPath.row]
            let cell = YKMigrationTitleCell()
            let id = title.id
            cell.configure(
                title: title,
                subtitle: subtitle(for: title),
                onChange: { [weak self] in
                    guard let self, let cell = self.tableView.cellForRow(at: indexPath) else { return }
                    self.showCandidates(for: title, from: cell)
                },
                onToggle: { [weak self] selected in
                    guard let self, let index = self.titles.firstIndex(where: { $0.id == id }) else { return }
                    self.titles[index].isSelected = selected
                })
            return cell
        case .to:
            let cell = YKMigrationSimpleCell()
            cell.configure(title: YKText("Target sources"), subtitle: YKText("Already installed"),
                           symbol: "arrow.right", value: selectedTargetSummary())
            return cell
        case .options:
            let cell = YKMigrationSimpleCell()
            let selectedFlags = YKMigrationFlags.selectable.filter { flags.contains($0.flag) }.count
            cell.configure(title: YKText("Migration options"),
                           subtitle: "\(selectedFlags)/5 " + YKText("data types")
                               + (deepSearch ? " · " + YKText("Advanced search mode") : "")
                               + (extraQuery.isEmpty ? "" : " · " + YKText("keywords")),
                           symbol: "slider.horizontal.3", value: nil)
            return cell
        case .action:
            let cell = YKMigrationActionCell()
            cell.configure(
                title: stage == .results
                    ? YKText("Migrate now", key: "migrationListScreen.migrateNowActionLabel")
                    : YKText("Migrate", key: "migrationListScreen.migrateActionLabel"),
                detail: progressText,
                enabled: !isMigrating && !titles.isEmpty)
            return cell
        case nil:
            return UITableViewCell()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch Section(rawValue: indexPath.section) {
        case .from:
            showFromSheet()
        case .titles:
            guard stage != .configure else { return }
            showCandidates(for: titles[indexPath.row], from: tableView.cellForRow(at: indexPath) ?? view)
        case .to:
            showTargetsSheet()
        case .options:
            showOptionsSheet()
        case .action:
            if stage == .results {
                confirmMigration()
            } else {
                startSearch()
            }
        case nil:
            break
        }
    }
}

// MARK: - Cells

@MainActor
private final class YKMigrationSimpleCell: UITableViewCell {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let valueLabel = UILabel()
    private let chevron = UIImageView()

    init() {
        super.init(style: .default, reuseIdentifier: nil)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        selectionStyle = .default
        let selected = UIView()
        selected.backgroundColor = YKTokens.accentSoft
        selectedBackgroundView = selected
        iconView.tintColor = YKTokens.accent
        iconView.contentMode = .center
        titleLabel.font = YKFont.body(15, .medium)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.font = YKFont.caption(12)
        subtitleLabel.textColor = YKTokens.textTertiary
        subtitleLabel.numberOfLines = 2
        valueLabel.font = YKFont.caption(13)
        valueLabel.textColor = YKTokens.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        chevron.image = UIImage(systemName: "chevron.right")
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center
        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 2
        let row = UIStackView(arrangedSubviews: [iconView, texts, UIView(), valueLabel, chevron])
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.alignment = .center
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        for view in [iconView, chevron] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.md),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.md),
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 16),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, subtitle: String?, symbol: String, value: String?) {
        iconView.image = UIImage(systemName: symbol)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = (subtitle ?? "").isEmpty
        valueLabel.text = value
        accessibilityLabel = [title, subtitle, value].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityHint = YKText("Opens this setting")
    }
}

@MainActor
private final class YKMigrationTitleCell: UITableViewCell {
    private let choiceHost = UIView()
    private let changeButton = YKIconButton(
        symbol: "arrow.triangle.2.circlepath",
        label: YKText("Search manually", key: "migrationListScreen.searchManuallyActionLabel"),
        identifier: "migration.change") {}
    private var choice: YKChoiceRow?
    private var key = ""
    private var onToggle: ((Bool) -> Void)?
    private var onChange: (() -> Void)?

    init() {
        super.init(style: .default, reuseIdentifier: nil)
        backgroundColor = .clear
        selectionStyle = .none
        choiceHost.translatesAutoresizingMaskIntoConstraints = false
        changeButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(choiceHost)
        contentView.addSubview(changeButton)
        NSLayoutConstraint.activate([
            choiceHost.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            choiceHost.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            choiceHost.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2),
            changeButton.leadingAnchor.constraint(equalTo: choiceHost.trailingAnchor, constant: YKSpace.xs),
            changeButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            changeButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            changeButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            changeButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: YKMigrationTitle, subtitle: String?,
                   onChange: @escaping () -> Void, onToggle: @escaping (Bool) -> Void) {
        self.onToggle = onToggle
        self.onChange = onChange
        let newKey = title.manga.title + "\u{1F}" + (subtitle ?? "")
        if newKey != key || choice == nil {
            choice?.removeFromSuperview()
            let row = YKChoiceRow(kind: .check, title: title.manga.title, description: subtitle)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.addAction(UIAction { [weak self] _ in
                guard let self, let row = self.choice else { return }
                self.onToggle?(row.isSelected)
            }, for: .valueChanged)
            choiceHost.addSubview(row)
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: choiceHost.leadingAnchor),
                row.trailingAnchor.constraint(equalTo: choiceHost.trailingAnchor),
                row.topAnchor.constraint(equalTo: choiceHost.topAnchor),
                row.bottomAnchor.constraint(equalTo: choiceHost.bottomAnchor),
            ])
            choice = row
            key = newKey
        }
        choice?.isSelected = title.isSelected
        changeButton.isHidden = title.state.manga == nil
        changeButton.accessibilityLabel = YKText("Search manually", key: "migrationListScreen.searchManuallyActionLabel")
            + ": " + title.manga.title
        changeButton.removeTarget(nil, action: nil, for: .touchUpInside)
        changeButton.addAction(UIAction { [weak self] _ in self?.onChange?() }, for: .touchUpInside)
    }
}

@MainActor
private final class YKMigrationActionCell: UITableViewCell {
    private let button = YKDetailSheet.filledButton(YKText("Migrate", key: "migrationListScreen.migrateActionLabel"))
    private let detail = UILabel()

    init() {
        super.init(style: .default, reuseIdentifier: nil)
        backgroundColor = .clear
        selectionStyle = .none
        detail.font = YKFont.caption(12)
        detail.textColor = YKTokens.textSecondary
        detail.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [button, detail])
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, detail text: String, enabled: Bool) {
        button.configuration?.title = title
        button.isEnabled = enabled
        button.alpha = enabled ? 1 : 0.5
        detail.text = text
        detail.isHidden = text.isEmpty
    }
}

// MARK: - From sheet

@MainActor
final class YKMigrationFromSheet: YKDetailSheet {
    private let rows: [YKMigrationFromSource]
    private let selectedID: String?
    private var sort: YKMigrationSort
    private var direction: YKMigrationDirection
    private let onSortChange: (YKMigrationSort) -> Void
    private let onDirectionChange: (YKMigrationDirection) -> Void
    private let onSelect: (String) -> Void
    private let sortButton = YKMiniPill()
    private let directionButton = YKMiniPill()
    private let listStack = UIStackView()

    init(rows: [YKMigrationFromSource], selectedID: String?, sort: YKMigrationSort,
         direction: YKMigrationDirection,
         onSortChange: @escaping (YKMigrationSort) -> Void,
         onDirectionChange: @escaping (YKMigrationDirection) -> Void,
         onSelect: @escaping (String) -> Void) {
        self.rows = rows
        self.selectedID = selectedID
        self.sort = sort
        self.direction = direction
        self.onSortChange = onSortChange
        self.onDirectionChange = onDirectionChange
        self.onSelect = onSelect
        super.init(title: YKText("Select a source to migrate from", key: "migration_selection_prompt"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        guard !rows.isEmpty else {
            let note = UILabel()
            note.text = YKText("The library has no titles from an installed source.")
            note.font = YKFont.body(14)
            note.textColor = YKTokens.textSecondary
            note.numberOfLines = 0
            add(note)
            return
        }
        sortButton.addTarget(self, action: #selector(showSortMenu), for: .touchUpInside)
        directionButton.addTarget(self, action: #selector(showDirectionMenu), for: .touchUpInside)
        let controls = UIStackView(arrangedSubviews: [sortButton, directionButton, UIView()])
        controls.axis = .horizontal
        controls.spacing = YKSpace.sm
        add(controls)
        listStack.axis = .vertical
        listStack.spacing = YKSpace.sm
        add(listStack)
        rebuild()
    }

    @objc private func showSortMenu() {
        let items = YKMigrationSort.allCases.map { option in
            YKMenuItem(option.title, isChecked: sort == option) { [weak self] in
                guard let self else { return }
                guard sort != option else { return }
                sort = option
                onSortChange(option)
                rebuild()
            }
        }
        YKMenu.present(items, from: sortButton)
    }

    @objc private func showDirectionMenu() {
        let items = [YKMigrationDirection.ascending, .descending].map { option in
            YKMenuItem(option.title, isChecked: direction == option) { [weak self] in
                guard let self else { return }
                guard direction != option else { return }
                direction = option
                onDirectionChange(option)
                rebuild()
            }
        }
        YKMenu.present(items, from: directionButton)
    }

    private func rebuild() {
        sortButton.setTitle(sort.title)
        directionButton.setTitle(direction.title)
        for view in listStack.arrangedSubviews { view.removeFromSuperview() }
        let entriesText = YKText("entries in the library")
        for row in YKMigrationFromList.sorted(rows, sort: sort, direction: direction) {
            var description = "\(row.count) \(entriesText)"
            if !row.installed {
                description += " · " + YKText("Not installed", key: "not_installed")
            }
            let choice = YKChoiceRow(kind: .radio, title: row.name, description: description)
            choice.isSelected = row.id == selectedID
            choice.isEnabled = row.installed
            choice.alpha = row.installed ? 1 : 0.5
            let id = row.id
            choice.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                onSelect(id)
                dismissSheet()
            }, for: .valueChanged)
            listStack.addArrangedSubview(choice)
        }
    }
}

// MARK: - Target sources sheet

@MainActor
final class YKMigrationSourcesSheet: YKDetailSheet {
    private let options: [YKMigrationSourceOption]
    private var selected: [String]
    private let sort: YKMigrationSort
    private let direction: YKMigrationDirection
    private let counts: [String: Int]
    private let onSave: ([String]) -> Void
    private let selectedStack = UIStackView()
    private let availableStack = UIStackView()

    init(options: [YKMigrationSourceOption], selected: [String], sort: YKMigrationSort,
         direction: YKMigrationDirection, counts: [String: Int], onSave: @escaping ([String]) -> Void) {
        self.options = options
        self.selected = selected
        self.sort = sort
        self.direction = direction
        self.counts = counts
        self.onSave = onSave
        super.init(title: YKText("Target sources"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        selectedStack.axis = .vertical
        selectedStack.spacing = YKSpace.sm
        availableStack.axis = .vertical
        availableStack.spacing = YKSpace.sm
        addSectionLabel(YKText("Selected", key: "migrationConfigScreen.selectedHeader"))
        add(selectedStack)
        let bulk = UIStackView()
        bulk.axis = .horizontal
        bulk.spacing = YKSpace.sm
        bulk.distribution = .fillEqually
        for (title, mode) in [(YKText("Select all", key: "migrationConfigScreen.selectAllLabel"), YKMigrationSelection.all),
                              (YKText("Select none", key: "migrationConfigScreen.selectNoneLabel"), .none),
                              (YKText("Select enabled sources", key: "migrationConfigScreen.selectEnabledLabel"), .enabled),
                              (YKText("Select pinned sources", key: "migrationConfigScreen.selectPinnedLabel"), .pinned)] {
            let button = Self.plainButton(title)
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.selected = YKMigrationSources.select(mode, from: self.options)
                self.rebuild()
            }, for: .touchUpInside)
            bulk.addArrangedSubview(button)
        }
        add(bulk)
        addSectionLabel(YKText("Available", key: "migrationConfigScreen.availableHeader"))
        add(availableStack)
        let save = Self.filledButton(YKText("Save"))
        save.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let installed = Set(self.options.map(\.id))
            self.onSave(self.selected.filter(installed.contains))
            self.dismissSheet()
        }, for: .touchUpInside)
        setFooter([save])
        rebuild()
    }

    private var available: [YKMigrationSourceOption] {
        YKMigrationSources.sorted(options, sort: sort, direction: direction, favoriteCounts: counts)
    }

    private func rebuild() {
        for view in selectedStack.arrangedSubviews { view.removeFromSuperview() }
        for view in availableStack.arrangedSubviews { view.removeFromSuperview() }
        let byID = Dictionary(options.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (index, id) in selected.enumerated() {
            guard let option = byID[id] else { continue }
            let row = UIView()
            row.backgroundColor = YKTokens.surface
            row.layer.cornerRadius = YKRadius.control
            let label = UILabel()
            label.text = "\(index + 1). \(option.source.name)"
            label.font = YKFont.body(14)
            label.textColor = YKTokens.textPrimary
            let remove = YKIconButton(symbol: "xmark", label: YKText("Remove") + " \(option.source.name)",
                                      identifier: "migration.remove") { [weak self] in
                guard let self else { return }
                self.selected.removeAll { $0 == id }
                self.rebuild()
            }
            let moveUp = YKIconButton(symbol: "chevron.up",
                                      label: YKText("Move up") + " \(option.source.name)",
                                      identifier: "migration.up") { [weak self] in
                guard let self, index > 0 else { return }
                self.selected.swapAt(index, index - 1)
                self.rebuild()
            }
            moveUp.isEnabled = index > 0
            moveUp.alpha = index > 0 ? 1 : 0.35
            for view in [label, moveUp, remove] {
                view.translatesAutoresizingMaskIntoConstraints = false
                row.addSubview(view)
            }
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: YKSpace.md),
                label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                label.trailingAnchor.constraint(lessThanOrEqualTo: moveUp.leadingAnchor, constant: -YKSpace.xs),
                moveUp.trailingAnchor.constraint(equalTo: remove.leadingAnchor, constant: -YKSpace.xs),
                moveUp.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                remove.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -2),
                remove.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                row.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            ])
            selectedStack.addArrangedSubview(row)
        }
        for option in available where !selected.contains(option.id) {
            let row = YKChoiceRow(kind: .check, title: option.source.name,
                                  description: option.isPinned ? YKText("Pinned") : (option.isEnabled ? nil : YKText("Disabled")))
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.selected.append(option.id)
                self.rebuild()
            }, for: .valueChanged)
            availableStack.addArrangedSubview(row)
        }
        contentDidChange()
    }
}

// MARK: - Options sheet

@MainActor
final class YKMigrationOptionsSheet: YKDetailSheet {
    struct Values {
        var flags: YKMigrationFlags
        var extraQuery: String
        var deepSearch: Bool
        var prioritizeByChapters: Bool
        var hideUnmatched: Bool
        var hideWithoutUpdates: Bool
    }

    private var values: Values
    private let onApply: (Values) -> Void
    private let queryField = UITextField()

    init(flags: YKMigrationFlags, extraQuery: String, deepSearch: Bool, prioritizeByChapters: Bool,
         hideUnmatched: Bool, hideWithoutUpdates: Bool, onApply: @escaping (Values) -> Void) {
        values = Values(flags: flags, extraQuery: extraQuery, deepSearch: deepSearch,
                        prioritizeByChapters: prioritizeByChapters, hideUnmatched: hideUnmatched,
                        hideWithoutUpdates: hideWithoutUpdates)
        self.onApply = onApply
        super.init(title: YKText("Migration options"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full
        addSectionLabel(YKText("Data to migrate", key: "migrationConfigScreen.dataToMigrateHeader"))
        for (flag, _, _) in YKMigrationFlags.selectable {
            let row = YKChoiceRow(kind: .check, title: localizedFlagTitle(flag), description: localizedFlagDetail(flag))
            row.isSelected = values.flags.contains(flag)
            row.addAction(UIAction { [weak self, weak row] _ in
                guard let self, let row else { return }
                if row.isSelected {
                    self.values.flags.insert(flag)
                } else {
                    self.values.flags.remove(flag)
                }
            }, for: .valueChanged)
            add(row)
        }

        addSectionLabel(YKText("Search"))
        queryField.placeholder = YKText("Additional keywords (optional)",
                                        key: "migrationConfigScreen.additionalSearchQueryLabel")
        queryField.font = YKFont.body(15)
        queryField.textColor = YKTokens.textPrimary
        queryField.backgroundColor = YKTokens.surface
        queryField.layer.cornerRadius = YKRadius.control
        queryField.text = values.extraQuery
        queryField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.md, height: 1))
        queryField.leftViewMode = .always
        queryField.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        queryField.addAction(UIAction { [weak self] _ in
            self?.values.extraQuery = self?.queryField.text ?? ""
        }, for: .editingChanged)
        add(queryField)
        addToggle(YKText("Advanced search mode", key: "migrationConfigScreen.deepSearchModeTitle"),
                  isOn: values.deepSearch) { [weak self] on in
            self?.values.deepSearch = on
        }
        addToggle(YKText("Match based on chapter number", key: "migrationConfigScreen.prioritizeByChaptersTitle"),
                  isOn: values.prioritizeByChapters) { [weak self] on in
            self?.values.prioritizeByChapters = on
        }
        addToggle(YKText("Hide entries without a match", key: "migrationConfigScreen.hideUnmatchedTitle"),
                  isOn: values.hideUnmatched) { [weak self] on in
            self?.values.hideUnmatched = on
        }
        addToggle(YKText("Hide entries without newer chapters", key: "migrationConfigScreen.hideWithoutUpdatesTitle"),
                  isOn: values.hideWithoutUpdates) { [weak self] on in
            self?.values.hideWithoutUpdates = on
        }
        addPrimaryButton(YKText("Apply")) { [weak self] in
            guard let self else { return }
            self.values.extraQuery = self.queryField.text ?? ""
            self.onApply(self.values)
            self.dismissSheet()
        }
    }

    private func localizedFlagTitle(_ flag: YKMigrationFlags) -> String {
        if flag == .removeDownload {
            return YKText("Delete downloads of current entry after migration",
                          key: "migrationConfigScreen.removeDownloadsTitle")
        }
        switch flag {
        case .chapter: return YKText("Chapters")
        case .category: return YKText("Categories")
        case .customCover: return YKText("Custom cover")
        case .notes: return YKText("Notes", key: "action_notes")
        default: return ""
        }
    }

    private func localizedFlagDetail(_ flag: YKMigrationFlags) -> String? {
        switch flag {
        case .chapter: return YKText("Copy read and bookmark state by chapter number")
        case .category: return YKText("Keep the same categories")
        case .customCover: return YKText("Copy the cover you set")
        case .notes: return YKText("Copy your notes")
        case .removeDownload: return nil
        default: return nil
        }
    }

    private func addToggle(_ title: String, isOn: Bool, onChange: @escaping (Bool) -> Void) {
        let row = UIView()
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        let label = UILabel()
        label.text = title
        label.font = YKFont.body(15)
        label.textColor = YKTokens.textPrimary
        label.numberOfLines = 0
        let toggle = YKToggle()
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        toggle.addAction(UIAction { _ in onChange(toggle.isOn) }, for: .valueChanged)
        for view in [label, toggle] {
            view.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -YKSpace.md),
            label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        add(row)
    }
}
