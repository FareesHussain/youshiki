import Foundation

// MARK: - Shared records

/// A manga as a source reports it. `sourceID` keeps the engine's `package#index` shape.
struct YKManga: Codable, Hashable, Sendable, Identifiable {
    var sourceID: String
    /// Source-relative manga URL. The engine turns it into a full URL when it calls the source.
    var url: String
    var title: String
    var author: String?
    var artist: String?
    var thumbnailURL: String?
    var description: String?
    var genres: [String]
    /// SManga status constant: 0 unknown, 1 ongoing, 2 completed, 3 licensed,
    /// 4 publishing finished, 5 cancelled, 6 on hiatus.
    var status: Int
    var sourceName: String?
    /// Decimal source `getId()` from the extension. It is metadata for backup mapping,
    /// not part of `id`, so two rows with the same name keep different identities.
    var stableSourceID: String?

    var id: String { sourceID + "\u{1F}" + url }

    init(sourceID: String, url: String, title: String, author: String? = nil, artist: String? = nil,
         thumbnailURL: String? = nil, description: String? = nil, genres: [String] = [], status: Int = 0,
         sourceName: String? = nil, stableSourceID: String? = nil) {
        self.sourceID = sourceID
        self.url = url
        self.title = title
        self.author = author
        self.artist = artist
        self.thumbnailURL = thumbnailURL
        self.description = description
        self.genres = genres
        self.status = status
        self.sourceName = sourceName
        self.stableSourceID = stableSourceID
    }

    init(entry: LibraryEntry) {
        self.init(sourceID: entry.sourceID, url: entry.mangaURL, title: entry.title,
                  author: entry.author, artist: nil, thumbnailURL: entry.thumbnailURL,
                  description: nil, genres: [], status: Self.mangaStatus(entry.status),
                  sourceName: nil, stableSourceID: nil)
    }

    /// A library row that keeps this metadata. `addedAt` is "now" for a new row; an
    /// existing row keeps its own `addedAt` at the call site.
    var libraryEntry: LibraryEntry {
        LibraryEntry(sourceID: sourceID, mangaURL: url, title: title, author: author,
                     thumbnailURL: thumbnailURL, status: Self.libraryStatus(status),
                     lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 0, addedAt: Date())
    }

    private static func libraryStatus(_ status: Int) -> LibraryEntry.Status {
        switch status {
        case 2: .completed
        case 6: .onHold
        case 5: .dropped
        case 0: .planToRead
        default: .reading
        }
    }

    private static func mangaStatus(_ status: LibraryEntry.Status) -> Int {
        switch status {
        case .reading: 1
        case .completed: 2
        case .onHold: 6
        case .dropped: 5
        case .planToRead: 0
        }
    }
}

struct YKChapter: Codable, Hashable, Sendable, Identifiable {
    var sourceID: String
    var mangaURL: String
    var url: String
    var name: String
    var number: Double
    var uploadedAt: Date?
    var scanlator: String?

    var id: String { sourceID + "\u{1F}" + url }

    init(sourceID: String, mangaURL: String, url: String, name: String, number: Double = -1,
         uploadedAt: Date? = nil, scanlator: String? = nil) {
        self.sourceID = sourceID
        self.mangaURL = mangaURL
        self.url = url
        self.name = name
        self.number = number
        self.uploadedAt = uploadedAt
        self.scanlator = scanlator
    }
}

struct YKPage: Codable, Hashable, Sendable {
    var index: Int
    /// Opaque Java page reference. It can contain a newline between the page URL and image URL.
    var pageURL: String
}

struct YKSource: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var stableID: String
    var packageName: String
    var name: String
    var language: String
    var baseURL: String
    var supportsLatest: Bool
}

struct YKCatalogue: Codable, Hashable, Sendable {
    var mangas: [YKManga]
    var hasNextPage: Bool
}

/// One JSON value. It carries filters, options and backup values without `Any`.
enum YKValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([YKValue])
    case object([String: YKValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([YKValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: YKValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

struct YKFilter: Codable, Hashable, Sendable {
    var index: Int
    var type: String
    var name: String
    var state: YKValue
    var values: [String]
    var children: [YKFilter]
}

struct YKChapterProgress: Codable, Hashable, Sendable {
    /// Zero-based index of the last page that displayed.
    var page: Int = 0
    var pageCount: Int = 0
    var isRead: Bool = false
    var isBookmarked: Bool = false
    var lastReadAt: Date?
    var secondsRead: Double = 0
}

struct YKHistoryEntry: Codable, Hashable, Sendable, Identifiable {
    var manga: YKManga
    var chapter: YKChapter
    var lastReadAt: Date
    var page: Int
    var pageCount: Int

    var id: String { chapter.id }
}

struct YKUpdateEntry: Codable, Hashable, Sendable, Identifiable {
    var manga: YKManga
    var chapter: YKChapter
    var fetchedAt: Date

    var id: String { chapter.id }
}

struct YKCategory: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var order: Int
    var sort: String?
    var ascending: Bool?
    /// The reader mode this category gives its entries, as a `YKReadingMode` raw value. Nil means
    /// the category sets none. Additive: an older file decodes with nil.
    var readingMode: Int?
}

/// The one durable reading document, `reading.json` schema 1.
struct YKReadingState: Codable, Hashable, Sendable {
    var mangas: [String: YKManga] = [:]
    /// Keyed by manga ID; the array keeps source order.
    var chapters: [String: [YKChapter]] = [:]
    /// Keyed by chapter ID.
    var progress: [String: YKChapterProgress] = [:]
    var history: [YKHistoryEntry] = []
    var updates: [YKUpdateEntry] = []
    var categories: [YKCategory] = []
    /// Keyed by manga ID.
    var categoryIDs: [String: [String]] = [:]
    /// Keyed by manga ID, then option key.
    var mangaOptions: [String: [String: YKValue]] = [:]
    /// Keyed by manga ID.
    var notes: [String: String] = [:]
    /// Keyed by manga ID.
    var fetchedAt: [String: Date] = [:]
    /// Keyed by track ID. Tracking owns `YKTrack`; reading state owns its durability.
    var tracks: [String: YKTrack] = [:]
    /// Komikku sort tags, keyed by manga ID. The array keeps the owner's order.
    var tags: [String: [String]] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case mangas, chapters, progress, history, updates, categories
        case categoryIDs, mangaOptions, notes, fetchedAt, tracks, tags
    }

    /// Older schema-1 files have no `tracks` key. Every field uses `decodeIfPresent`
    /// so a missing collection becomes empty, never a decode failure.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mangas = try container.decodeIfPresent([String: YKManga].self, forKey: .mangas) ?? [:]
        chapters = try container.decodeIfPresent([String: [YKChapter]].self, forKey: .chapters) ?? [:]
        progress = try container.decodeIfPresent([String: YKChapterProgress].self, forKey: .progress) ?? [:]
        history = try container.decodeIfPresent([YKHistoryEntry].self, forKey: .history) ?? []
        updates = try container.decodeIfPresent([YKUpdateEntry].self, forKey: .updates) ?? []
        categories = try container.decodeIfPresent([YKCategory].self, forKey: .categories) ?? []
        categoryIDs = try container.decodeIfPresent([String: [String]].self, forKey: .categoryIDs) ?? [:]
        mangaOptions = try container.decodeIfPresent([String: [String: YKValue]].self, forKey: .mangaOptions) ?? [:]
        notes = try container.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
        fetchedAt = try container.decodeIfPresent([String: Date].self, forKey: .fetchedAt) ?? [:]
        tracks = try container.decodeIfPresent([String: YKTrack].self, forKey: .tracks) ?? [:]
        tags = try container.decodeIfPresent([String: [String]].self, forKey: .tags) ?? [:]
    }

    /// Mihon "Clear database": drops every manga that is not in the library, with its chapters,
    /// progress, history, update rows, metadata and tracks. Library entries stay whole.
    /// The set of touched keys comes from every field, so a stale id in one field still goes.
    mutating func dropNonLibrary(keeping libraryIDs: Set<String>) {
        remove(nonLibraryIDs(keeping: libraryIDs, sources: nil, keepRead: false))
    }

    /// Mihon `ClearDatabaseViewModel.removeMangaBySourceId`: drops the non-library manga whose source
    /// sits in `sources`. `keepRead` honours `clear_db_exclude_read`: a manga with a read chapter or
    /// a history row stays, so its reading record survives.
    mutating func dropNonLibrary(sources: Set<String>, keeping libraryIDs: Set<String>, keepRead: Bool) {
        remove(nonLibraryIDs(keeping: libraryIDs, sources: sources, keepRead: keepRead))
    }

    /// The touched ids minus the protected ones. A row with no manga has no source, so a source
    /// filter never drops it; the all-source clear still does.
    private func nonLibraryIDs(keeping libraryIDs: Set<String>, sources: Set<String>?,
                               keepRead: Bool) -> Set<String> {
        var touched = Set(mangas.keys)
        touched.formUnion(chapters.keys)
        touched.formUnion(categoryIDs.keys)
        touched.formUnion(mangaOptions.keys)
        touched.formUnion(notes.keys)
        touched.formUnion(fetchedAt.keys)
        touched.formUnion(tags.keys)
        touched.formUnion(history.map(\.manga.id))
        touched.formUnion(updates.map(\.manga.id))
        touched.formUnion(tracks.values.map(\.mangaID))
        var keep = libraryIDs
        if keepRead {
            for (mangaID, list) in chapters
            where list.contains(where: { progress[$0.id]?.isRead == true }) {
                keep.insert(mangaID)
            }
            keep.formUnion(history.map(\.manga.id))
        }
        return touched.filter { id in
            guard !keep.contains(id) else { return false }
            guard let sources else { return true }
            guard let manga = mangas[id] else { return false }
            return sources.contains(manga.sourceID)
        }
    }

    private mutating func remove(_ dropped: Set<String>) {
        guard !dropped.isEmpty else { return }

        // Chapter ids come from the chapter list, and from a history or update row that survived
        // after the list went. Progress is keyed by chapter id alone.
        var droppedChapters = Set(chapters.filter { dropped.contains($0.key) }
            .values.flatMap { $0.map(\.id) })
        droppedChapters.formUnion(history.filter { dropped.contains($0.manga.id) }.map(\.chapter.id))
        droppedChapters.formUnion(updates.filter { dropped.contains($0.manga.id) }.map(\.chapter.id))
        mangas = mangas.filter { !dropped.contains($0.key) }
        chapters = chapters.filter { !dropped.contains($0.key) }
        progress = progress.filter { !droppedChapters.contains($0.key) }
        history.removeAll { dropped.contains($0.manga.id) }
        updates.removeAll { dropped.contains($0.manga.id) }
        categoryIDs = categoryIDs.filter { !dropped.contains($0.key) }
        mangaOptions = mangaOptions.filter { !dropped.contains($0.key) }
        notes = notes.filter { !dropped.contains($0.key) }
        fetchedAt = fetchedAt.filter { !dropped.contains($0.key) }
        tags = tags.filter { !dropped.contains($0.key) }
        tracks = tracks.filter { !dropped.contains($0.value.mangaID) }
    }
}

// MARK: - Store

enum YKReadingStoreError: LocalizedError {
    case invalid(String)
    case invalidProgress(page: Int, pageCount: Int)
    case unreadable

    var errorDescription: String? {
        switch self {
        case .invalid(let detail): "The reading data is not valid. \(detail)"
        case .invalidProgress(let page, let pageCount):
            "Invalid page \(page) for a chapter with \(pageCount) pages."
        case .unreadable: "The reading data file cannot be read. The app keeps the file for recovery."
        }
    }
}

/// Owner of `reading.json`. Every change is one synchronous actor transaction:
/// load, mutate, validate, write. A failure leaves the previous file in place.
/// The document decodes once per process, then lives in `cachedState`.
actor YKReadingStore {
    private let file: JSONFile<YKReadingState>
    private let backupURL: URL
    private let recoveryURL: URL
    /// `reading.json` is at least 9 MB on the owner device. One decode per process is
    /// enough: this actor is the only writer, so the cache is the current document.
    private var cachedState: YKReadingState?

    init(paths: AppPaths) {
        let url = paths.root.appendingPathComponent("reading.json")
        file = JSONFile(url: url, schemaVersion: 1)
        backupURL = url.appendingPathExtension("bak")
        // A second copy of the recovered document. JSONFile rotates the damaged main
        // file into `.bak` on the repair write, so the good backup needs its own copy.
        recoveryURL = url.appendingPathExtension("recovered")
    }

    func snapshot() throws -> YKReadingState {
        try loadState()
    }

    /// One actor transaction. Other feature owners change only their fields, so two
    /// screens cannot overwrite each other with a whole-state replacement.
    func update(_ change: @Sendable (inout YKReadingState) throws -> Void) throws {
        var state = try loadState()
        try change(&state)
        try validate(state)
        try persist(state)
    }

    /// Saves manga metadata and, when given, replaces that manga's chapter list.
    /// Progress, history, notes and options stay untouched.
    func save(manga: YKManga, chapters: [YKChapter]? = nil) throws {
        guard !manga.sourceID.isEmpty, !manga.url.isEmpty else {
            throw YKReadingStoreError.invalid("A manga needs a source ID and a URL.")
        }
        var state = try loadState()
        state.mangas[manga.id] = manga
        if let chapters {
            for chapter in chapters where chapter.sourceID != manga.sourceID || chapter.mangaURL != manga.url {
                throw YKReadingStoreError.invalid("Chapter \(chapter.url) belongs to a different manga.")
            }
            state.chapters[manga.id] = chapters
        }
        try validate(state)
        try persist(state)
    }

    /// Records the page that actually displayed. Mihon v0.21.2
    /// `ReaderViewModel.updateChapterProgress` moves its in-memory page first and then
    /// returns without a database write in incognito mode, so this method writes nothing
    /// durable when `incognito` is true. Tracking is a separate caller and is skipped too.
    func record(manga: YKManga, chapter: YKChapter, page: Int, pageCount: Int,
                seconds: Double, incognito: Bool) throws {
        guard chapter.sourceID == manga.sourceID, chapter.mangaURL == manga.url else {
            throw YKReadingStoreError.invalid("Chapter \(chapter.url) belongs to a different manga.")
        }
        guard pageCount >= 1 else {
            throw YKReadingStoreError.invalidProgress(page: page, pageCount: pageCount)
        }
        if incognito { return }

        let clampedPage = min(max(page, 0), pageCount - 1)
        let addedSeconds = seconds.isFinite && seconds > 0 ? seconds : 0
        let now = Date()

        var state = try loadState()
        var progress = state.progress[chapter.id] ?? YKChapterProgress()
        progress.page = clampedPage
        progress.pageCount = max(progress.pageCount, pageCount)
        progress.lastReadAt = now
        progress.secondsRead += addedSeconds
        if clampedPage == pageCount - 1 { progress.isRead = true }
        state.progress[chapter.id] = progress

        let history = YKHistoryEntry(manga: manga, chapter: chapter, lastReadAt: now,
                                     page: clampedPage, pageCount: progress.pageCount)
        state.history.removeAll { $0.id == history.id }
        state.history.append(history)
        state.history.sort { lhs, rhs in
            if lhs.lastReadAt != rhs.lastReadAt { return lhs.lastReadAt > rhs.lastReadAt }
            return lhs.id < rhs.id
        }
        if state.history.count > YoushikiPolicy.historyEntryLimit {
            state.history.removeLast(state.history.count - YoushikiPolicy.historyEntryLimit)
        }

        try validate(state)
        try persist(state)
    }

    /// Marks the chapters read or unread. Unread also clears the saved page, as
    /// Mihon `SetReadStatus` does. Bookmarks and seconds stay.
    func markRead(chapters: [YKChapter], isRead: Bool) throws {
        guard !chapters.isEmpty else { return }
        var state = try loadState()
        for chapter in chapters {
            var progress = state.progress[chapter.id] ?? YKChapterProgress()
            progress.isRead = isRead
            if !isRead { progress.page = 0 }
            state.progress[chapter.id] = progress
        }
        try validate(state)
        try persist(state)
    }

    func setBookmarked(chapters: [YKChapter], isBookmarked: Bool) throws {
        guard !chapters.isEmpty else { return }
        var state = try loadState()
        for chapter in chapters {
            var progress = state.progress[chapter.id] ?? YKChapterProgress()
            progress.isBookmarked = isBookmarked
            state.progress[chapter.id] = progress
        }
        try validate(state)
        try persist(state)
    }

    /// Backup restore. It adds and upgrades only: existing owner data wins, read and
    /// bookmark flags union, the greater page wins, and current categories/notes/options
    /// are never erased.
    func merge(_ incoming: YKReadingState) throws {
        // An owner backup may hold more history than the app keeps. The merge trims
        // the oldest rows after the union; the final state still obeys the limit.
        try validate(incoming, enforceHistoryLimit: false, enforceUnique: false)
        var state = try loadState()

        for (id, manga) in incoming.mangas {
            if let current = state.mangas[id] {
                state.mangas[id] = Self.merge(current: current, incoming: manga)
            } else {
                state.mangas[id] = manga
            }
        }

        for (mangaID, chapters) in incoming.chapters {
            var list = state.chapters[mangaID] ?? []
            var index: [String: Int] = [:]
            for (offset, chapter) in list.enumerated() { index[chapter.id] = offset }
            for chapter in chapters {
                if let offset = index[chapter.id] {
                    list[offset] = Self.merge(current: list[offset], incoming: chapter)
                } else {
                    index[chapter.id] = list.count
                    list.append(chapter)
                }
            }
            state.chapters[mangaID] = list
        }

        for (id, incomingProgress) in incoming.progress {
            if let current = state.progress[id] {
                var merged = current
                merged.page = max(current.page, incomingProgress.page)
                merged.pageCount = max(current.pageCount, incomingProgress.pageCount)
                merged.isRead = current.isRead || incomingProgress.isRead
                merged.isBookmarked = current.isBookmarked || incomingProgress.isBookmarked
                merged.lastReadAt = Self.latest(current.lastReadAt, incomingProgress.lastReadAt)
                merged.secondsRead = max(current.secondsRead, incomingProgress.secondsRead)
                state.progress[id] = merged
            } else {
                state.progress[id] = incomingProgress
            }
        }

        var history: [String: YKHistoryEntry] = [:]
        for entry in state.history { history[entry.id] = entry }
        for entry in incoming.history {
            guard let current = history[entry.id] else {
                var added = entry
                if let manga = state.mangas[entry.manga.id] {
                    added.manga = Self.merge(current: manga, incoming: entry.manga)
                }
                if let chapter = state.chapters[entry.manga.id]?.first(where: { $0.id == entry.chapter.id }) {
                    added.chapter = Self.merge(current: chapter, incoming: entry.chapter)
                }
                history[entry.id] = added
                continue
            }
            let incomingIsLater = entry.lastReadAt > current.lastReadAt
            let winner = incomingIsLater ? entry : current
            let fallback = incomingIsLater ? current : entry
            var merged = winner
            merged.page = max(current.page, entry.page)
            merged.pageCount = max(current.pageCount, entry.pageCount)
            merged.manga = Self.fill(primary: winner.manga, fallback: fallback.manga)
            merged.chapter = Self.fill(primary: winner.chapter, fallback: fallback.chapter)
            history[entry.id] = merged
        }
        state.history = history.values.sorted { lhs, rhs in
            if lhs.lastReadAt != rhs.lastReadAt { return lhs.lastReadAt > rhs.lastReadAt }
            return lhs.id < rhs.id
        }
        if state.history.count > YoushikiPolicy.historyEntryLimit {
            state.history.removeLast(state.history.count - YoushikiPolicy.historyEntryLimit)
        }

        var updates: [String: YKUpdateEntry] = [:]
        for entry in state.updates { updates[entry.id] = entry }
        for entry in incoming.updates {
            if let current = updates[entry.id] {
                updates[entry.id] = entry.fetchedAt > current.fetchedAt ? entry : current
            } else {
                var added = entry
                if let manga = state.mangas[entry.manga.id] {
                    added.manga = Self.merge(current: manga, incoming: entry.manga)
                }
                if let chapter = state.chapters[entry.manga.id]?.first(where: { $0.id == entry.chapter.id }) {
                    added.chapter = Self.merge(current: chapter, incoming: entry.chapter)
                }
                updates[entry.id] = added
            }
        }
        state.updates = updates.values.sorted { lhs, rhs in
            if lhs.fetchedAt != rhs.fetchedAt { return lhs.fetchedAt > rhs.fetchedAt }
            return lhs.id < rhs.id
        }

        var categories = state.categories
        var categoryIndex: [String: Int] = [:]
        for (offset, category) in categories.enumerated() { categoryIndex[category.id] = offset }
        for category in incoming.categories {
            if let offset = categoryIndex[category.id] {
                if categories[offset].sort == nil { categories[offset].sort = category.sort }
                if categories[offset].ascending == nil { categories[offset].ascending = category.ascending }
            } else {
                categoryIndex[category.id] = categories.count
                categories.append(category)
            }
        }
        state.categories = categories

        for (mangaID, ids) in incoming.categoryIDs {
            var merged = Set(state.categoryIDs[mangaID] ?? [])
            merged.formUnion(ids)
            state.categoryIDs[mangaID] = merged.sorted()
        }

        for (mangaID, options) in incoming.mangaOptions {
            var merged = state.mangaOptions[mangaID] ?? [:]
            for (key, value) in options {
                if merged[key] == nil || merged[key] == .null { merged[key] = value }
            }
            state.mangaOptions[mangaID] = merged
        }

        for (mangaID, note) in incoming.notes where !note.isEmpty {
            if (state.notes[mangaID] ?? "").isEmpty { state.notes[mangaID] = note }
        }

        for (mangaID, date) in incoming.fetchedAt {
            state.fetchedAt[mangaID] = Self.latest(state.fetchedAt[mangaID], date) ?? date
        }

        for (id, track) in incoming.tracks {
            guard let current = state.tracks[id] else {
                state.tracks[id] = track
                continue
            }
            let newer = track.updatedAt > current.updatedAt ? track : current
            let older = track.updatedAt > current.updatedAt ? current : track
            var merged = newer
            merged.lastChapterRead = max(current.lastChapterRead, track.lastChapterRead)
            if merged.title.isEmpty { merged.title = older.title }
            if merged.remoteURL.isEmpty { merged.remoteURL = older.remoteURL }
            if merged.startDate == nil { merged.startDate = older.startDate }
            if merged.finishDate == nil { merged.finishDate = older.finishDate }
            state.tracks[id] = merged
        }

        try validate(state)
        try persist(state)
    }

    // MARK: File

    private func loadState() throws -> YKReadingState {
        if let cachedState { return cachedState }
        let state = try loadStateFromStorage()
        cachedState = state
        return state
    }

    private func loadStateFromStorage() throws -> YKReadingState {
        if FileManager.default.fileExists(atPath: file.url.path),
           !FileManager.default.isReadableFile(atPath: file.url.path) {
            return try recover(from: YKReadingStoreError.unreadable)
        }
        if !FileManager.default.fileExists(atPath: file.url.path) {
            if let backup = try alternateState(at: backupURL) {
                return try adopt(backup, preserveBackup: true)
            }
            if let existing = try alternateState(at: recoveryURL) {
                return try adopt(existing, preserveBackup: false)
            }
            guard !FileManager.default.fileExists(atPath: backupURL.path),
                  !FileManager.default.fileExists(atPath: recoveryURL.path) else {
                throw YKReadingStoreError.unreadable
            }
            return YKReadingState()
        }
        do {
            return try file.load() ?? YKReadingState()
        } catch let error as JSONFileError {
            // A newer schema is a decision for the owner, not damaged data.
            if case .newerSchema = error { throw error }
            return try recover(from: error)
        } catch {
            return try recover(from: error)
        }
    }

    /// Uses `.bak`, and the retained `.recovered` copy after an interrupted repair.
    /// It never returns an empty state after a read error.
    private func recover(from primary: Error) throws -> YKReadingState {
        if let backup = try alternateState(at: backupURL) {
            return try adopt(backup, preserveBackup: true)
        }
        if let existing = try alternateState(at: recoveryURL) {
            // Never replace a good recovery copy with a damaged backup.
            return try adopt(existing, preserveBackup: false)
        }
        throw primary
    }

    /// Keeps a durable recovery copy before a repair can replace the old backup.
    private func adopt(_ state: YKReadingState, preserveBackup: Bool) throws -> YKReadingState {
        if preserveBackup {
            let data = try Data(contentsOf: backupURL)
            try data.write(to: recoveryURL, options: .atomic)
        }
        do {
            try file.save(state)
            if FileManager.default.fileExists(atPath: backupURL.path) {
                try FileManager.default.removeItem(at: backupURL)
            }
            try FileManager.default.copyItem(at: file.url, to: backupURL)
            try? FileManager.default.removeItem(at: recoveryURL)
        } catch {
            // The recovery copy stays on disk until both published copies are safe.
        }
        return state
    }

    private func alternateState(at url: URL) throws -> YKReadingState? {
        do {
            return try JSONFile<YKReadingState>(url: url, schemaVersion: 1).load()
        } catch let error as JSONFileError {
            if case .newerSchema = error { throw error }
            return nil
        } catch {
            return nil
        }
    }

    private func persist(_ state: YKReadingState) throws {
        do {
            try file.save(state)
        } catch {
            // The file is still the previous document. Drop the cache so the next read
            // takes the disk copy, never the failed value.
            cachedState = nil
            throw error
        }
        cachedState = state
        try? FileManager.default.removeItem(at: recoveryURL)
    }

    // MARK: Validation

    private func validate(_ state: YKReadingState, enforceHistoryLimit: Bool = true,
                          enforceUnique: Bool = true) throws {
        if enforceHistoryLimit, state.history.count > YoushikiPolicy.historyEntryLimit {
            throw YKReadingStoreError.invalid("History has more than \(YoushikiPolicy.historyEntryLimit) entries.")
        }

        for (id, manga) in state.mangas where id != manga.id {
            throw YKReadingStoreError.invalid("Manga key \(id) does not match its identity.")
        }
        for (mangaID, chapters) in state.chapters {
            guard Self.split(mangaID) != nil else {
                throw YKReadingStoreError.invalid("Chapter list key \(mangaID) is not a manga identity.")
            }
            var chapterIDs = Set<String>()
            for chapter in chapters {
                let inserted = chapterIDs.insert(chapter.id).inserted
                if enforceUnique, !inserted {
                    throw YKReadingStoreError.invalid("Chapter list for \(mangaID) has a duplicate.")
                }
                guard Self.split(chapter.id) != nil,
                      chapter.sourceID == Self.split(mangaID)?.0,
                      chapter.mangaURL == Self.split(mangaID)?.1 else {
                    throw YKReadingStoreError.invalid("Chapter \(chapter.url) does not belong to \(mangaID).")
                }
                guard chapter.number.isFinite, chapter.number >= -1 else {
                    throw YKReadingStoreError.invalid("Chapter \(chapter.url) has an invalid number.")
                }
                if let uploadedAt = chapter.uploadedAt, !Self.isFinite(uploadedAt) {
                    throw YKReadingStoreError.invalid("Chapter \(chapter.url) has an invalid date.")
                }
            }
        }
        for (chapterID, progress) in state.progress {
            guard Self.split(chapterID) != nil else {
                throw YKReadingStoreError.invalid("Progress key \(chapterID) is not a chapter identity.")
            }
            guard progress.page >= 0, progress.pageCount >= 0,
                  progress.secondsRead.isFinite, progress.secondsRead >= 0 else {
                throw YKReadingStoreError.invalid("Progress for \(chapterID) is out of range.")
            }
            guard progress.pageCount == 0 ? progress.page == 0 : progress.page < progress.pageCount else {
                throw YKReadingStoreError.invalid("Progress for \(chapterID) is past the last page.")
            }
            if let lastReadAt = progress.lastReadAt, !Self.isFinite(lastReadAt) {
                throw YKReadingStoreError.invalid("Progress for \(chapterID) has an invalid date.")
            }
        }

        var historyIDs = Set<String>()
        for entry in state.history {
            guard Self.split(entry.manga.id) != nil, Self.split(entry.chapter.id) != nil,
                  entry.chapter.sourceID == entry.manga.sourceID,
                  entry.chapter.mangaURL == entry.manga.url else {
                throw YKReadingStoreError.invalid("A history entry has mixed identities.")
            }
            guard !enforceUnique || historyIDs.insert(entry.id).inserted else {
                throw YKReadingStoreError.invalid("History has a duplicate chapter.")
            }
            guard entry.page >= 0, entry.pageCount >= 0,
                  entry.pageCount == 0 ? entry.page == 0 : entry.page < entry.pageCount,
                  Self.isFinite(entry.lastReadAt) else {
                throw YKReadingStoreError.invalid("A history entry is out of range.")
            }
        }

        var updateIDs = Set<String>()
        for entry in state.updates {
            guard Self.split(entry.manga.id) != nil, Self.split(entry.chapter.id) != nil,
                  entry.chapter.sourceID == entry.manga.sourceID,
                  entry.chapter.mangaURL == entry.manga.url else {
                throw YKReadingStoreError.invalid("An update entry has mixed identities.")
            }
            guard !enforceUnique || updateIDs.insert(entry.id).inserted else {
                throw YKReadingStoreError.invalid("Updates have a duplicate chapter.")
            }
            guard Self.isFinite(entry.fetchedAt) else {
                throw YKReadingStoreError.invalid("An update entry has an invalid date.")
            }
        }

        var categoryIDs = Set<String>()
        for category in state.categories {
            guard !category.id.isEmpty, !category.name.isEmpty else {
                throw YKReadingStoreError.invalid("A category needs an ID and a name.")
            }
            guard categoryIDs.insert(category.id).inserted else {
                throw YKReadingStoreError.invalid("Categories have a duplicate ID.")
            }
            guard category.order >= 0 else {
                throw YKReadingStoreError.invalid("A category has a negative order.")
            }
        }
        for (mangaID, ids) in state.categoryIDs {
            guard Self.split(mangaID) != nil else {
                throw YKReadingStoreError.invalid("Category assignment key \(mangaID) is not a manga identity.")
            }
            guard Set(ids).count == ids.count, ids.allSatisfy(categoryIDs.contains) else {
                throw YKReadingStoreError.invalid("Category assignment for \(mangaID) has an unknown or duplicate category.")
            }
        }
        for key in state.mangaOptions.keys where Self.split(key) == nil {
            throw YKReadingStoreError.invalid("Option key \(key) is not a manga identity.")
        }
        for key in state.notes.keys where Self.split(key) == nil {
            throw YKReadingStoreError.invalid("Note key \(key) is not a manga identity.")
        }
        for (key, date) in state.fetchedAt {
            guard Self.split(key) != nil, Self.isFinite(date) else {
                throw YKReadingStoreError.invalid("Fetch date for \(key) is invalid.")
            }
        }
        for (id, track) in state.tracks {
            guard id == track.id,
                  id == track.mangaID + "\u{1F}" + String(track.trackerID),
                  Self.split(track.mangaID) != nil, track.trackerID >= 0,
                  track.lastChapterRead.isFinite, track.lastChapterRead >= 0,
                  track.score.isFinite, track.score >= 0,
                  track.totalChapters >= 0, Self.isFinite(track.updatedAt) else {
                throw YKReadingStoreError.invalid("Track \(id) is invalid.")
            }
        }
    }

    // MARK: Merge helpers

    private static func merge(current: YKManga, incoming: YKManga) -> YKManga {
        var merged = current
        if merged.title.isEmpty { merged.title = incoming.title }
        if merged.author == nil { merged.author = incoming.author }
        if merged.artist == nil { merged.artist = incoming.artist }
        if merged.thumbnailURL == nil { merged.thumbnailURL = incoming.thumbnailURL }
        if merged.description == nil { merged.description = incoming.description }
        if merged.sourceName == nil { merged.sourceName = incoming.sourceName }
        if merged.stableSourceID == nil { merged.stableSourceID = incoming.stableSourceID }
        if merged.status == 0 { merged.status = incoming.status }
        for genre in incoming.genres where !merged.genres.contains(genre) { merged.genres.append(genre) }
        return merged
    }

    private static func merge(current: YKChapter, incoming: YKChapter) -> YKChapter {
        var merged = current
        if merged.name.isEmpty { merged.name = incoming.name }
        if merged.number < 0 { merged.number = incoming.number }
        if merged.scanlator == nil { merged.scanlator = incoming.scanlator }
        if merged.uploadedAt == nil { merged.uploadedAt = incoming.uploadedAt }
        return merged
    }

    private static func fill(primary: YKManga, fallback: YKManga) -> YKManga {
        merge(current: primary, incoming: fallback)
    }

    private static func fill(primary: YKChapter, fallback: YKChapter) -> YKChapter {
        merge(current: primary, incoming: fallback)
    }

    private static func latest(_ left: Date?, _ right: Date?) -> Date? {
        switch (left, right) {
        case let (left?, right?): max(left, right)
        case let (left?, nil): left
        case let (nil, right?): right
        case (nil, nil): nil
        }
    }

    private static func isFinite(_ date: Date) -> Bool {
        date.timeIntervalSinceReferenceDate.isFinite
    }

    private static func split(_ identity: String) -> (String, String)? {
        guard let separator = identity.range(of: "\u{1F}") else { return nil }
        let sourceID = String(identity[..<separator.lowerBound])
        let url = String(identity[separator.upperBound...])
        guard !sourceID.isEmpty, !url.isEmpty else { return nil }
        return (sourceID, url)
    }
}
// MARK: - YKValue helpers

extension Dictionary where Key == String, Value == YKValue {
    func int(_ key: String) -> Int? {
        switch self[key] {
        case .int(let value): value
        case .double(let value): Int(exactly: value.rounded(.towardZero))
        default: nil
        }
    }

    func bool(_ key: String) -> Bool? {
        guard case let .bool(value)? = self[key] else { return nil }
        return value
    }

    func string(_ key: String) -> String? {
        guard case let .string(value)? = self[key] else { return nil }
        return value
    }

    func stringArray(_ key: String) -> [String] {
        guard case let .array(values)? = self[key] else { return [] }
        return values.compactMap { value in
            if case let .string(text) = value { return text }
            return nil
        }
    }
}
