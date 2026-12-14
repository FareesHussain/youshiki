import Foundation

/// Runnable reading-state check. No test framework.
/// Build with Policy, AppPaths, JSONFile, LibraryStore and YKReadingStore.
/// The YKTrack stand-in at the bottom replaces the product tracking file.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift \
///     tests/ReadingStateCheck.swift -o /tmp/reading-state-check && /tmp/reading-state-check
@main
struct ReadingStateCheck {
    static func main() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("youshiki-reading-\(UUID())", isDirectory: true)
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let paths = AppPaths(root: root, caches: caches)
        let store = YKReadingStore(paths: paths)
        let manga = YKManga(sourceID: "pkg#0", url: "/one-piece", title: "One Piece",
                            author: "Oda", artist: nil, thumbnailURL: "/cover.jpg",
                            description: "A pirate story", genres: ["Adventure"], status: 1,
                            sourceName: "Weeb Central", stableSourceID: "12345")
        let chapter1 = YKChapter(sourceID: "pkg#0", mangaURL: "/one-piece", url: "/ch/1",
                                 name: "Chapter 1", number: 1, uploadedAt: nil, scanlator: "Team")
        let chapter2 = YKChapter(sourceID: "pkg#0", mangaURL: "/one-piece", url: "/ch/2",
                                 name: "Chapter 2", number: 2)

        // Library and reading records share one identity and keep the status mapping.
        expect(manga.libraryEntry.status == .reading, "library status mapping")
        let roundTrip = YKManga(entry: manga.libraryEntry)
        expect(roundTrip.id == manga.id && roundTrip.title == "One Piece", "library entry round trip")
        expect(YKChapter(sourceID: "pkg#0", mangaURL: "/one-piece", url: "/ch/3", name: "").number == -1,
               "chapter number defaults to -1")

        // An empty store never creates a seed file.
        let empty = try await store.snapshot()
        expect(empty.mangas.isEmpty && empty.history.isEmpty && empty.tracks.isEmpty, "empty state")
        expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("reading.json").path),
               "snapshot must not seed reading.json")

        // Metadata and chapter list save; progress survives a chapter-list replace.
        try await store.save(manga: manga, chapters: [chapter1])
        try await store.update { state in
            state.progress[chapter1.id] = YKChapterProgress(page: 3, pageCount: 10, isRead: false,
                                                            isBookmarked: false, lastReadAt: nil,
                                                            secondsRead: 1)
        }
        try await store.save(manga: manga, chapters: [chapter1, chapter2])
        let saved = try await store.snapshot()
        expect(saved.mangas[manga.id]?.title == "One Piece", "manga metadata")
        expect(saved.chapters[manga.id]?.count == 2, "chapter list replaced")
        expect(saved.progress[chapter1.id]?.page == 3, "save preserves progress")

        // record: clamp page, mark read only on the last page, accumulate time, one history row.
        try await store.record(manga: manga, chapter: chapter1, page: 99, pageCount: 10,
                               seconds: 5, incognito: false)
        var progress = try await store.snapshot().progress[chapter1.id]
        expect(progress?.page == 9 && progress?.pageCount == 10, "page clamps to the last page")
        expect(progress?.isRead == true, "last displayed page marks read")
        expect(progress?.secondsRead == 6, "read time accumulates")
        let historyAfterFirst = try await store.snapshot().history
        expect(historyAfterFirst.count == 1 && historyAfterFirst[0].page == 9, "one history row")

        // A lower page is a real backward move and does not clear read or bookmarks.
        try await store.record(manga: manga, chapter: chapter1, page: -3, pageCount: 10,
                               seconds: -2, incognito: false)
        progress = try await store.snapshot().progress[chapter1.id]
        expect(progress?.page == 0, "negative page clamps to zero")
        expect(progress?.isRead == true, "read flag is preserved")
        expect(progress?.secondsRead == 6, "negative time is ignored")
        expect(try await store.snapshot().history.count == 1, "history upserts, not duplicates")

        // Incognito follows Mihon ReaderViewModel: no durable progress or history.
        let beforeIncognito = try await store.snapshot()
        try await store.record(manga: manga, chapter: chapter1, page: 6, pageCount: 10,
                               seconds: 30, incognito: true)
        let afterIncognito = try await store.snapshot()
        expect(afterIncognito.progress[chapter1.id] == beforeIncognito.progress[chapter1.id],
               "incognito keeps progress")
        expect(afterIncognito.history == beforeIncognito.history, "incognito keeps history")

        // A page count of zero is an error, not an invented page.
        var zeroPagesThrew = false
        do {
            try await store.record(manga: manga, chapter: chapter1, page: 0, pageCount: 0,
                                   seconds: 1, incognito: false)
        } catch {
            zeroPagesThrew = true
        }
        expect(zeroPagesThrew, "pageCount zero throws")

        // Mark unread clears the page and keeps a bookmark and read time.
        try await store.setBookmarked(chapters: [chapter1], isBookmarked: true)
        try await store.markRead(chapters: [chapter1], isRead: false)
        progress = try await store.snapshot().progress[chapter1.id]
        expect(progress?.isRead == false && progress?.page == 0, "mark unread clears page")
        expect(progress?.isBookmarked == true, "mark unread keeps bookmark")
        expect(progress?.secondsRead == 6, "mark unread keeps read time")

        // A failed write keeps the exact prior bytes.
        let readingURL = root.appendingPathComponent("reading.json")
        let beforeFailure = try Data(contentsOf: readingURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
        var writeFailed = false
        do {
            try await store.update { state in state.notes[manga.id] = "must not land" }
        } catch {
            writeFailed = true
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        expect(writeFailed, "a read-only folder must fail the write")
        expect(try Data(contentsOf: readingURL) == beforeFailure, "failed write keeps the file")
        expect(try await store.snapshot().notes[manga.id] == nil, "failed write keeps the state")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)

        // One actor serializes many callers: no get/edit/replace race.
        let counterRoot = root.appendingPathComponent("counter", isDirectory: true)
        let counterStore = YKReadingStore(paths: AppPaths(root: counterRoot, caches: caches))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<20 {
                group.addTask {
                    try await counterStore.update { state in
                        let count = Int(state.notes[manga.id] ?? "0") ?? 0
                        state.notes[manga.id] = String(count + 1)
                    }
                }
            }
            try await group.waitForAll()
        }
        expect(try await counterStore.snapshot().notes[manga.id] == "20", "20 atomic transactions")

        // Merge unions state and keeps current owner data.
        let catA = YKCategory(id: "A", name: "Local", order: 0, sort: nil, ascending: nil)
        let catB = YKCategory(id: "B", name: "Backup", order: 1, sort: nil, ascending: nil)
        let catAIncoming = YKCategory(id: "A", name: "Backup name", order: 0, sort: "ALPHABETICAL", ascending: true)
        let other = YKManga(sourceID: "pkg#0", url: "/other", title: "Other", status: 1)
        let trackID = manga.id + "\u{1F}" + "1"
        let localTrack = YKTrack(id: trackID, mangaID: manga.id, trackerID: 1, remoteID: 55,
                                 title: "Local title", lastChapterRead: 3, status: 1,
                                 remoteURL: "https://tracker/55", updatedAt: Date(timeIntervalSince1970: 100))
        let older = Date(timeIntervalSince1970: 50)
        let newer = Date(timeIntervalSince1970: 200)
        try await store.update { state in
            state.mangas[other.id] = other
            state.categories = [catA]
            state.categoryIDs[manga.id] = ["A"]
            state.notes[manga.id] = "local note"
            state.mangaOptions[manga.id] = ["mode": .string("local")]
            state.fetchedAt[manga.id] = older
            state.tracks[trackID] = localTrack
            state.history = [YKHistoryEntry(manga: manga, chapter: chapter1, lastReadAt: older,
                                            page: 1, pageCount: 10)]
            state.progress[chapter1.id] = YKChapterProgress(page: 2, pageCount: 5, isRead: false,
                                                            isBookmarked: true, lastReadAt: older,
                                                            secondsRead: 5)
        }

        var incoming = YKReadingState()
        incoming.mangas[manga.id] = YKManga(sourceID: manga.sourceID, url: manga.url, title: "",
                                            artist: "Artist", genres: ["Action"], status: 2,
                                            sourceName: "Weeb Central", stableSourceID: "12345")
        incoming.chapters[manga.id] = [YKChapter(sourceID: manga.sourceID, mangaURL: manga.url,
                                                 url: chapter1.url, name: "", number: -1),
                                       chapter2]
        incoming.progress[chapter1.id] = YKChapterProgress(page: 7, pageCount: 10, isRead: true,
                                                           isBookmarked: false, lastReadAt: newer,
                                                           secondsRead: 9)
        incoming.progress[chapter2.id] = YKChapterProgress(page: 0, pageCount: 20)
        incoming.history = [
            YKHistoryEntry(manga: incoming.mangas[manga.id]!, chapter: incoming.chapters[manga.id]![0],
                           lastReadAt: newer, page: 6, pageCount: 10),
            YKHistoryEntry(manga: incoming.mangas[manga.id]!, chapter: chapter2,
                           lastReadAt: older, page: 0, pageCount: 1),
        ]
        incoming.categories = [catAIncoming, catB]
        incoming.categoryIDs[manga.id] = ["A", "B"]
        incoming.notes[manga.id] = "backup note"
        incoming.mangaOptions[manga.id] = ["mode": .string("backup"), "extra": .int(7)]
        incoming.fetchedAt[manga.id] = newer
        incoming.tracks[trackID] = YKTrack(id: trackID, mangaID: manga.id, trackerID: 1, remoteID: 55,
                                           title: "", lastChapterRead: 5, status: 2,
                                           remoteURL: "", updatedAt: newer)

        try await store.merge(incoming)
        let merged = try await store.snapshot()
        expect(merged.mangas[manga.id]?.title == "One Piece", "merge keeps the current title")
        expect(merged.mangas[manga.id]?.author == "Oda", "merge keeps the current author")
        expect(merged.mangas[manga.id]?.artist == "Artist", "merge fills a missing artist")
        expect(merged.mangas[manga.id]?.genres == ["Adventure", "Action"], "merge unions genres")
        expect(merged.mangas[other.id] != nil, "merge never drops a current manga")
        expect(merged.categories.first { $0.id == "A" }?.name == "Local", "merge keeps category name")
        expect(merged.categories.first { $0.id == "A" }?.sort == "ALPHABETICAL", "merge fills category sort")
        expect(merged.categories.contains { $0.id == "B" }, "merge adds a category")
        expect(merged.categoryIDs[manga.id] == ["A", "B"], "merge unions category assignments")
        expect(merged.notes[manga.id] == "local note", "merge keeps the current note")
        expect(merged.mangaOptions[manga.id]?["mode"] == .string("local"), "merge keeps current options")
        expect(merged.mangaOptions[manga.id]?["extra"] == .int(7), "merge adds a new option")
        expect(merged.fetchedAt[manga.id] == newer, "merge keeps the latest fetch date")
        expect(merged.progress[chapter1.id]?.page == 7, "merge keeps the greater page")
        expect(merged.progress[chapter1.id]?.pageCount == 10, "merge keeps the greater page count")
        expect(merged.progress[chapter1.id]?.isRead == true, "merge unions read")
        expect(merged.progress[chapter1.id]?.isBookmarked == true, "merge unions bookmark")
        expect(merged.progress[chapter1.id]?.secondsRead == 9, "merge keeps the greater read time")
        expect(merged.progress[chapter1.id]?.lastReadAt == newer, "merge keeps the latest read time")
        expect(merged.chapters[manga.id]?.first?.name == "Chapter 1", "merge keeps current chapter name")
        expect(merged.history.count == 2, "merge unions history")
        expect(merged.history.first?.lastReadAt == newer, "merge sorts history by time")
        expect(merged.history.first?.page == 6, "merge keeps the greater history page")
        expect(merged.tracks[trackID]?.title == "Local title", "merge fills a newer empty track title")
        expect(merged.tracks[trackID]?.lastChapterRead == 5, "merge keeps the greater tracked chapter")
        expect(merged.tracks[trackID]?.updatedAt == newer, "merge keeps the newer track time")

        // Bounded history: an oversized incoming history trims to the policy limit,
        // oldest first, and does not reject the whole backup.
        let boundRoot = root.appendingPathComponent("bound", isDirectory: true)
        let boundStore = YKReadingStore(paths: AppPaths(root: boundRoot, caches: caches))
        var oversized = YKReadingState()
        let boundManga = YKManga(sourceID: "pkg#1", url: "/many", title: "Many", status: 1)
        oversized.mangas[boundManga.id] = boundManga
        for index in 0...YoushikiPolicy.historyEntryLimit {
            let chapter = YKChapter(sourceID: boundManga.sourceID, mangaURL: boundManga.url,
                                    url: "/ch/\(index)", name: "\(index)", number: Double(index))
            oversized.history.append(
                YKHistoryEntry(manga: boundManga, chapter: chapter,
                               lastReadAt: Date(timeIntervalSince1970: Double(index)),
                               page: 0, pageCount: 1)
            )
        }
        try await boundStore.merge(oversized)
        let bounded = try await boundStore.snapshot()
        expect(bounded.history.count == YoushikiPolicy.historyEntryLimit, "history is capped")
        expect(!bounded.history.contains { $0.chapter.url == "/ch/0" }, "oldest history is dropped")

        // A schema-1 file without tracks loads with an empty track map.
        let legacyRoot = root.appendingPathComponent("legacy", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyRoot, withIntermediateDirectories: true)
        let legacy = #"{"schemaVersion":1,"payload":{"mangas":{},"chapters":{},"progress":{},"history":[],"updates":[],"categories":[],"categoryIDs":{},"mangaOptions":{},"notes":{},"fetchedAt":{}}}"#
        try Data(legacy.utf8).write(to: legacyRoot.appendingPathComponent("reading.json"))
        let legacyState = try await YKReadingStore(paths: AppPaths(root: legacyRoot, caches: caches)).snapshot()
        expect(legacyState.tracks.isEmpty, "old file loads without tracks")

        // A corrupt main file recovers from .bak and repairs both copies.
        let recoveryRoot = root.appendingPathComponent("recovery", isDirectory: true)
        let recoveryPaths = AppPaths(root: recoveryRoot, caches: caches)
        let recoveryStore = YKReadingStore(paths: recoveryPaths)
        try await recoveryStore.update { state in
            state.mangas[manga.id] = manga
            state.notes[manga.id] = "survives"
        }
        let recoveredFile = recoveryRoot.appendingPathComponent("reading.json")
        try FileManager.default.copyItem(at: recoveredFile,
                                         to: recoveredFile.appendingPathExtension("bak"))
        try Data("not json".utf8).write(to: recoveredFile)
        let recovered = try await recoveryStore.snapshot()
        expect(recovered.notes[manga.id] == "survives", "backup recovery keeps state")
        try await recoveryStore.update { state in state.notes[manga.id] = "after recovery" }
        let repaired = try await YKReadingStore(paths: recoveryPaths).snapshot()
        expect(repaired.notes[manga.id] == "after recovery", "repaired file accepts a new write")

        // A read error is not an empty document. A directory at a file path is deterministic.
        let unreadableFile = root.appendingPathComponent("not-a-file", isDirectory: true)
        try FileManager.default.createDirectory(at: unreadableFile, withIntermediateDirectories: true)
        var readError = false
        do { _ = try JSONFile<[String]>(url: unreadableFile, schemaVersion: 1).load() }
        catch { readError = true }
        expect(readError, "an existing unreadable document never becomes nil")

        // If the recovery copy cannot publish, keep the original good backup and bad main unchanged.
        let blockedRoot = root.appendingPathComponent("blocked-recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: blockedRoot, withIntermediateDirectories: true)
        let blockedMain = blockedRoot.appendingPathComponent("reading.json")
        let blockedBackup = blockedMain.appendingPathExtension("bak")
        let blockedRecovery = blockedMain.appendingPathExtension("recovered")
        let goodBytes = try Data(contentsOf: recoveredFile)
        try Data("broken".utf8).write(to: blockedMain)
        try goodBytes.write(to: blockedBackup)
        try FileManager.default.createDirectory(at: blockedRecovery, withIntermediateDirectories: true)
        let marker = blockedRecovery.appendingPathComponent("keep")
        try Data("keep".utf8).write(to: marker)
        var repairError = false
        do { _ = try await YKReadingStore(paths: AppPaths(root: blockedRoot, caches: caches)).snapshot() }
        catch { repairError = true }
        expect(repairError, "failed recovery publication reports its error")
        expect(try Data(contentsOf: blockedBackup) == goodBytes, "failed recovery preserves the good backup")
        expect(try Data(contentsOf: blockedMain) == Data("broken".utf8), "failed recovery leaves the main unchanged")
        expect(FileManager.default.fileExists(atPath: marker.path), "failed recovery preserves existing recovery files")

        // A newer alternate schema must not become an empty state or be overwritten by an old app.
        let futureRoot = root.appendingPathComponent("future-backup", isDirectory: true)
        try FileManager.default.createDirectory(at: futureRoot, withIntermediateDirectories: true)
        let futureBackup = futureRoot.appendingPathComponent("reading.json.bak")
        let futureBytes = Data(#"{"schemaVersion":2,"payload":{}}"#.utf8)
        try futureBytes.write(to: futureBackup)
        var futureRefused = false
        do { _ = try await YKReadingStore(paths: AppPaths(root: futureRoot, caches: caches)).snapshot() }
        catch JSONFileError.newerSchema { futureRefused = true }
        expect(futureRefused, "a newer backup schema stops recovery")
        expect(try Data(contentsOf: futureBackup) == futureBytes, "a newer backup stays byte-identical")

        // Library data is a different file and stays byte-identical.
        let libraryURL = root.appendingPathComponent("library.json")
        let library = LibraryStore(url: libraryURL)
        let entry = LibraryEntry(sourceID: "pkg#0", mangaURL: "/one-piece", title: "One Piece",
                                 author: "Oda", thumbnailURL: "/cover.jpg", status: .reading,
                                 lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 3,
                                 addedAt: Date(timeIntervalSince1970: 10))
        try await library.upsert(entry)
        let libraryBefore = try Data(contentsOf: libraryURL)
        try await store.merge(incoming)
        expect(try Data(contentsOf: libraryURL) == libraryBefore, "reading writes never touch library.json")
        expect(try await LibraryStore(url: libraryURL).entries().first?.title == "One Piece",
               "existing library survives")

        // Clear database: the library stays whole, every other manga goes with its progress.
        var keep = YKReadingState()
        var gone = YKManga(sourceID: "pkg#0", url: "/kept", title: "Kept")
        keep.mangas[gone.id] = gone
        keep.chapters[gone.id] = []
        let goneLater = YKManga(sourceID: "pkg#0", url: "/gone", title: "Gone")
        keep.mangas[goneLater.id] = goneLater
        keep.chapters[goneLater.id] = []
        keep.notes[gone.id] = "keep"
        keep.notes[goneLater.id] = "drop"
        keep.tags[gone.id] = ["keep"]
        keep.tags[goneLater.id] = ["drop"]
        keep.categoryIDs[gone.id] = ["c1"]
        keep.categoryIDs[goneLater.id] = ["c1"]
        keep.mangaOptions[gone.id] = ["mode": .int(1)]
        keep.mangaOptions[goneLater.id] = ["mode": .int(2)]
        keep.fetchedAt[gone.id] = Date(timeIntervalSince1970: 1)
        keep.fetchedAt[goneLater.id] = Date(timeIntervalSince1970: 2)
        keep.dropNonLibrary(keeping: [gone.id])
        expect(keep.mangas.keys.sorted() == [gone.id], "only the library manga stays")
        expect(keep.chapters.keys.sorted() == [gone.id], "the dropped manga loses its chapters")
        expect(keep.notes[goneLater.id] == nil && keep.notes[gone.id] == "keep", "notes follow the rule")
        expect(keep.tags[goneLater.id] == nil && keep.tags[gone.id] == ["keep"], "tags follow the rule")
        expect(keep.categoryIDs[goneLater.id] == nil, "categories follow the rule")
        expect(keep.mangaOptions[goneLater.id] == nil, "options follow the rule")
        expect(keep.fetchedAt[goneLater.id] == nil, "fetch dates follow the rule")

        // An id that lives only in history or progress still goes, and the library manga keeps its own.
        var stale = YKReadingState()
        let inLibrary = YKManga(sourceID: "pkg#0", url: "/in", title: "In")
        let onlyHistory = YKManga(sourceID: "pkg#0", url: "/hist", title: "Hist")
        let keptChapter = YKChapter(sourceID: "pkg#0", mangaURL: "/in", url: "/in/1", name: "1")
        let staleChapter = YKChapter(sourceID: "pkg#0", mangaURL: "/hist", url: "/hist/1", name: "1")
        stale.history = [
            YKHistoryEntry(manga: inLibrary, chapter: keptChapter, lastReadAt: Date(), page: 1, pageCount: 2),
            YKHistoryEntry(manga: onlyHistory, chapter: staleChapter, lastReadAt: Date(), page: 1, pageCount: 2),
        ]
        stale.progress[keptChapter.id] = YKChapterProgress()
        stale.progress[staleChapter.id] = YKChapterProgress()
        stale.dropNonLibrary(keeping: [inLibrary.id])
        expect(stale.history.count == 1 && stale.history[0].manga.id == inLibrary.id,
               "history keeps the library row only")
        expect(stale.progress[keptChapter.id] != nil, "library progress stays")
        expect(stale.progress[staleChapter.id] == nil, "a dropped chapter loses its progress")

        // Nothing to drop changes nothing.
        var untouched = keep
        untouched.dropNonLibrary(keeping: [gone.id])
        expect(untouched == keep, "a clear with nothing to drop is a no-op")

        // Per-source clear with `clear_db_exclude_read`: the source filter picks the rows, and the
        // read flag protects a manga with a read chapter or a history row.
        let alpha = YKManga(sourceID: "pkgA#0", url: "/a1", title: "A1")
        let alphaRead = YKManga(sourceID: "pkgA#0", url: "/a2", title: "A2")
        let beta = YKManga(sourceID: "pkgB#0", url: "/b1", title: "B1")
        let readChapter = YKChapter(sourceID: "pkgA#0", mangaURL: "/a2", url: "/a2/1", name: "1")
        var readProgress = YKChapterProgress()
        readProgress.isRead = true
        let readHistory = YKHistoryEntry(manga: alphaRead, chapter: readChapter,
                                         lastReadAt: Date(), page: 1, pageCount: 1)

        var scoped = YKReadingState()
        for manga in [alpha, alphaRead, beta] {
            scoped.mangas[manga.id] = manga
            scoped.chapters[manga.id] = []
        }
        scoped.chapters[alphaRead.id] = [readChapter]
        scoped.progress[readChapter.id] = readProgress
        scoped.history = [readHistory]
        scoped.dropNonLibrary(sources: ["pkgA#0"], keeping: [], keepRead: true)
        expect(scoped.mangas.keys.sorted() == [alphaRead.id, beta.id].sorted(),
               "the source filter drops its unread manga only and keepRead protects the read one")
        expect(scoped.history.count == 1 && scoped.history[0].manga.id == alphaRead.id,
               "the kept manga keeps its history row")

        var hard = YKReadingState()
        for manga in [alpha, alphaRead, beta] {
            hard.mangas[manga.id] = manga
            hard.chapters[manga.id] = []
        }
        hard.chapters[alphaRead.id] = [readChapter]
        hard.progress[readChapter.id] = readProgress
        hard.history = [readHistory]
        hard.dropNonLibrary(sources: ["pkgA#0"], keeping: [], keepRead: false)
        expect(hard.mangas.keys.sorted() == [beta.id],
               "keepRead off drops the read manga of the selected source")
        expect(hard.history.isEmpty, "keepRead off drops its history row")

        var historyOnly = YKReadingState()
        historyOnly.mangas[alpha.id] = alpha
        historyOnly.chapters[alpha.id] = []
        historyOnly.history = [YKHistoryEntry(manga: alpha, chapter: readChapter,
                                             lastReadAt: Date(), page: 1, pageCount: 1)]
        historyOnly.dropNonLibrary(sources: ["pkgA#0"], keeping: [], keepRead: true)
        expect(historyOnly.mangas[alpha.id] != nil,
               "a history row alone keeps the manga when keepRead is on")

        print("PASS reading: record bounds, incognito, atomic updates, merge union, history cap, backup recovery, library isolation, clear database")
    }
}

// Standalone check stand-in for the tracking model. The app target does not compile
// tests/, so this does not conflict with Product/Tracking/YKTrackingModels.swift.
// Keep the fields and defaults identical to YKTrack.
struct YKTrack: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var mangaID: String
    var trackerID: Int
    var remoteID: Int64
    var libraryID: Int64?
    var title: String
    var lastChapterRead: Double
    var totalChapters: Int
    var status: Int
    var score: Double
    var remoteURL: String
    var startDate: Date?
    var finishDate: Date?
    var isPrivate: Bool
    var updatedAt: Date

    init(id: String, mangaID: String, trackerID: Int, remoteID: Int64, libraryID: Int64? = nil,
         title: String, lastChapterRead: Double = 0, totalChapters: Int = 0, status: Int,
         score: Double = 0, remoteURL: String = "", startDate: Date? = nil, finishDate: Date? = nil,
         isPrivate: Bool = false, updatedAt: Date = Date()) {
        self.id = id
        self.mangaID = mangaID
        self.trackerID = trackerID
        self.remoteID = remoteID
        self.libraryID = libraryID
        self.title = title
        self.lastChapterRead = lastChapterRead
        self.totalChapters = totalChapters
        self.status = status
        self.score = score
        self.remoteURL = remoteURL
        self.startDate = startDate
        self.finishDate = finishDate
        self.isPrivate = isPrivate
        self.updatedAt = updatedAt
    }
}
