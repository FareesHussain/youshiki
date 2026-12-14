import Foundation

/// Reconnects rows restored from a backup before their source extension was installed.
///
/// A backup row for a missing source keeps `stub#<stable>`, where `<stable>` is the
/// source's decimal `getId()`. Once a source with that stable id is installed, the
/// engine id (`package#index`) is the identity every engine call accepts. This pass
/// moves the library row, the manga, its chapters, progress, history, updates, categories,
/// options, notes, fetch stamps and track mangas to the installed source id.
///
/// It writes only when a stub id matches an installed source, runs once per file write
/// (the reading state first, then the library), and is idempotent: a second run finds no
/// stub id and writes nothing. It never deletes a row that has no matching source.
enum YKSourceReconnect {
    struct Result: Equatable, Sendable {
        var libraryRows = 0
        var mangas = 0
        var chapters = 0
        var progress = 0
        var history = 0
        var updates = 0
        var tracks = 0

        var moved: Bool { libraryRows + mangas + chapters + progress + history + updates + tracks > 0 }
    }

    /// One reconnect pass. Pass the sources the engine currently lists.
    @discardableResult
    static func run(library: LibraryStore, reading: YKReadingStore,
                    sources: [YKSource]) async throws -> Result {
        var byStable: [String: YKSource] = [:]
        for source in sources where !source.stableID.isEmpty {
            byStable[source.stableID] = source
        }
        guard !byStable.isEmpty else { return Result() }

        var result = Result()
        let snapshot = try await reading.snapshot()
        let (migrated, readingResult) = migrate(snapshot, byStable: byStable)
        result.mangas = readingResult.mangas
        result.chapters = readingResult.chapters
        result.progress = readingResult.progress
        result.history = readingResult.history
        result.updates = readingResult.updates
        result.tracks = readingResult.tracks
        if migrated != snapshot {
            try await reading.update { state in state = migrated }
        }

        let entries = try await library.entries()
        for entry in entries {
            guard let source = source(for: entry.sourceID, in: byStable) else { continue }
            let replacement = LibraryEntry(
                sourceID: source.id, mangaURL: entry.mangaURL, title: entry.title,
                author: entry.author, thumbnailURL: entry.thumbnailURL, status: entry.status,
                lastReadChapterURL: entry.lastReadChapterURL, lastReadAt: entry.lastReadAt,
                unreadCount: entry.unreadCount, addedAt: entry.addedAt)
            if try await library.entry(id: replacement.id) == nil {
                try await library.upsert(replacement)
            }
            try await library.remove(id: entry.id)
            result.libraryRows += 1
        }
        return result
    }

    // MARK: Reading state

    private static func migrate(_ state: YKReadingState,
                                byStable: [String: YKSource]) -> (YKReadingState, Result) {
        var state = state
        var result = Result()

        // Manga ids and their keys.
        var movedMangas: [String: YKManga] = [:]
        var mangaMap: [String: String] = [:]
        for (oldID, manga) in state.mangas {
            guard let source = source(for: manga.sourceID, in: byStable) else { continue }
            var moved = manga
            moved.sourceID = source.id
            if !source.name.isEmpty { moved.sourceName = source.name }
            movedMangas[oldID] = moved
            mangaMap[oldID] = moved.id
            result.mangas += 1
        }
        for (oldID, moved) in movedMangas {
            let newID = moved.id
            if newID != oldID, let existing = state.mangas[newID] {
                state.mangas[newID] = filled(primary: existing, fallback: moved)
            } else {
                state.mangas[newID] = moved
            }
            if newID != oldID { state.mangas.removeValue(forKey: oldID) }
        }

        // Chapters, keyed by manga id.
        var chapterMap: [String: YKChapter] = [:]
        var movedLists: [String: [YKChapter]] = [:]
        for (mangaID, list) in state.chapters {
            let newMangaID = mangaMap[mangaID] ?? mangaID
            var movedList: [YKChapter] = []
            for chapter in list {
                if let source = source(for: chapter.sourceID, in: byStable) {
                    let moved = YKChapter(sourceID: source.id, mangaURL: chapter.mangaURL,
                                          url: chapter.url, name: chapter.name, number: chapter.number,
                                          uploadedAt: chapter.uploadedAt, scanlator: chapter.scanlator)
                    chapterMap[chapter.id] = moved
                    movedList.append(moved)
                    result.chapters += 1
                } else {
                    movedList.append(chapter)
                }
            }
            if let existing = movedLists[newMangaID] {
                var seen = Set(existing.map(\.id))
                movedLists[newMangaID] = existing + movedList.filter { seen.insert($0.id).inserted }
            } else {
                movedLists[newMangaID] = movedList
            }
        }
        state.chapters = movedLists

        // Progress, keyed by chapter id.
        var newProgress: [String: YKChapterProgress] = [:]
        for (chapterID, progress) in state.progress {
            let newID = chapterMap[chapterID]?.id ?? chapterID
            if let existing = newProgress[newID] {
                newProgress[newID] = mergeProgress(existing, progress)
            } else {
                newProgress[newID] = progress
            }
            if chapterMap[chapterID] != nil { result.progress += 1 }
        }
        state.progress = newProgress

        // History rows embed both records.
        var historyIndex: [String: Int] = [:]
        var newHistory: [YKHistoryEntry] = []
        for var entry in state.history {
            var changed = false
            if let source = source(for: entry.manga.sourceID, in: byStable) {
                entry.manga.sourceID = source.id
                if !source.name.isEmpty { entry.manga.sourceName = source.name }
                changed = true
            }
            if let source = source(for: entry.chapter.sourceID, in: byStable) {
                entry.chapter.sourceID = source.id
                changed = true
            }
            if let index = historyIndex[entry.id] {
                if entry.lastReadAt > newHistory[index].lastReadAt { newHistory[index] = entry }
            } else {
                historyIndex[entry.id] = newHistory.count
                newHistory.append(entry)
            }
            if changed { result.history += 1 }
        }
        state.history = newHistory

        // Update rows embed both records.
        var updateIndex: [String: Int] = [:]
        var newUpdates: [YKUpdateEntry] = []
        for var entry in state.updates {
            var changed = false
            if let source = source(for: entry.manga.sourceID, in: byStable) {
                entry.manga.sourceID = source.id
                if !source.name.isEmpty { entry.manga.sourceName = source.name }
                changed = true
            }
            if let source = source(for: entry.chapter.sourceID, in: byStable) {
                entry.chapter.sourceID = source.id
                changed = true
            }
            if let index = updateIndex[entry.id] {
                if entry.fetchedAt > newUpdates[index].fetchedAt { newUpdates[index] = entry }
            } else {
                updateIndex[entry.id] = newUpdates.count
                newUpdates.append(entry)
            }
            if changed { result.updates += 1 }
        }
        state.updates = newUpdates

        // Manga-keyed side tables.
        var newCategories: [String: [String]] = [:]
        for (mangaID, ids) in state.categoryIDs {
            let newID = mangaMap[mangaID] ?? mangaID
            var merged = newCategories[newID] ?? []
            for id in ids where !merged.contains(id) { merged.append(id) }
            newCategories[newID] = merged
        }
        state.categoryIDs = newCategories

        var newOptions: [String: [String: YKValue]] = [:]
        for (mangaID, options) in state.mangaOptions where mangaMap[mangaID] == nil {
            newOptions[mangaID] = options
        }
        for (mangaID, options) in state.mangaOptions {
            guard let newID = mangaMap[mangaID] else { continue }
            if newOptions[newID] == nil { newOptions[newID] = options }
        }
        state.mangaOptions = newOptions

        var newNotes: [String: String] = [:]
        for (mangaID, note) in state.notes where mangaMap[mangaID] == nil {
            newNotes[mangaID] = note
        }
        for (mangaID, note) in state.notes {
            guard let newID = mangaMap[mangaID] else { continue }
            if newNotes[newID] == nil { newNotes[newID] = note }
        }
        state.notes = newNotes

        var newTags: [String: [String]] = [:]
        for (mangaID, tags) in state.tags where mangaMap[mangaID] == nil {
            newTags[mangaID] = tags
        }
        for (mangaID, tags) in state.tags {
            guard let newID = mangaMap[mangaID] else { continue }
            var merged = newTags[newID] ?? []
            for tag in tags where !merged.contains(tag) { merged.append(tag) }
            newTags[newID] = merged
        }
        state.tags = newTags

        var newFetchedAt: [String: Date] = [:]
        for (mangaID, date) in state.fetchedAt {
            let newID = mangaMap[mangaID] ?? mangaID
            if let existing = newFetchedAt[newID] {
                newFetchedAt[newID] = max(existing, date)
            } else {
                newFetchedAt[newID] = date
            }
        }
        state.fetchedAt = newFetchedAt

        // A track names its manga, and its id is mangaID + unit separator + trackerID.
        var trackRemovals: [String] = []
        var trackInsertions: [(String, YKTrack)] = []
        for (key, track) in state.tracks {
            guard let newMangaID = mangaMap[track.mangaID] else { continue }
            let newKey = newMangaID + "\u{1F}" + String(track.trackerID)
            if state.tracks[newKey] == nil {
                var moved = track
                moved.mangaID = newMangaID
                moved.id = newKey
                trackInsertions.append((newKey, moved))
            }
            trackRemovals.append(key)
            result.tracks += 1
        }
        for key in trackRemovals { state.tracks.removeValue(forKey: key) }
        for (key, track) in trackInsertions { state.tracks[key] = track }

        return (state, result)
    }

    // MARK: Helpers

    private static func source(for id: String, in byStable: [String: YKSource]) -> YKSource? {
        guard id.hasPrefix("stub#") else { return nil }
        return byStable[String(id.dropFirst(5))]
    }

    private static func filled(primary: YKManga, fallback: YKManga) -> YKManga {
        var result = primary
        if result.title.isEmpty { result.title = fallback.title }
        if result.author == nil { result.author = fallback.author }
        if result.artist == nil { result.artist = fallback.artist }
        if result.thumbnailURL == nil { result.thumbnailURL = fallback.thumbnailURL }
        if result.description == nil { result.description = fallback.description }
        if result.genres.isEmpty { result.genres = fallback.genres }
        if result.status == 0 { result.status = fallback.status }
        if result.sourceName == nil || result.sourceName?.isEmpty == true {
            result.sourceName = fallback.sourceName
        }
        if result.stableSourceID == nil || result.stableSourceID?.isEmpty == true {
            result.stableSourceID = fallback.stableSourceID
        }
        return result
    }

    private static func mergeProgress(_ left: YKChapterProgress,
                                      _ right: YKChapterProgress) -> YKChapterProgress {
        var merged = left
        merged.page = max(left.page, right.page)
        merged.pageCount = max(left.pageCount, right.pageCount)
        merged.isRead = left.isRead || right.isRead
        merged.isBookmarked = left.isBookmarked || right.isBookmarked
        merged.secondsRead = max(left.secondsRead, right.secondsRead)
        switch (left.lastReadAt, right.lastReadAt) {
        case let (.some(a), .some(b)):
            merged.lastReadAt = max(a, b)
        case let (.some(a), .none):
            merged.lastReadAt = a
        case let (.none, .some(b)):
            merged.lastReadAt = b
        case (.none, .none):
            merged.lastReadAt = nil
        }
        return merged
    }
}
