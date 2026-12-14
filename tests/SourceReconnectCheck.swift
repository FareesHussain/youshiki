import Foundation

/// Runnable source-reconnect check. No test framework.
/// Build with Policy, AppPaths, JSONFile, LibraryStore, YKReadingStore and YKSourceReconnect.
/// The YKTrack stand-in at the bottom replaces the product tracking file.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift Youshiki/Store/YKSourceReconnect.swift \
///     tests/SourceReconnectCheck.swift -o /tmp/source-reconnect-check && /tmp/source-reconnect-check
@main
struct SourceReconnectCheck {
    static func main() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("youshiki-reconnect-\(UUID())", isDirectory: true)
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = AppPaths(root: root, caches: caches)
        let reading = YKReadingStore(paths: paths)
        let library = LibraryStore(url: root.appendingPathComponent("library.json"))

        let stable = "7541045796029140694"
        let stub = "stub#\(stable)"
        let engine = "eu.kanade.tachiyomi.extension.all.mitaku#0"
        let source = YKSource(id: engine, stableID: stable, packageName: "eu.kanade.tachiyomi.extension.all.mitaku",
                              name: "Mitaku", language: "all", baseURL: "https://mitaku.net",
                              supportsLatest: false)
        let mangaURL = "/manga/1"
        let manga = YKManga(sourceID: stub, url: mangaURL, title: "Moved",
                            author: "A", artist: nil, thumbnailURL: "/c.jpg",
                            description: "D", genres: ["E"], status: 1,
                            sourceName: "Mitaku", stableSourceID: stable)
        let chapter1 = YKChapter(sourceID: stub, mangaURL: mangaURL, url: "/ch/1", name: "1", number: 1)
        let chapter2 = YKChapter(sourceID: stub, mangaURL: mangaURL, url: "/ch/2", name: "2", number: 2)
        let readAt = Date(timeIntervalSince1970: 1_700_000_000)

        try await reading.update { state in
            state.categories = [YKCategory(id: "cat", name: "Cat", order: 0, sort: nil, ascending: nil)]
            state.mangas[manga.id] = manga
            state.chapters[manga.id] = [chapter1, chapter2]
            state.progress[chapter1.id] = YKChapterProgress(page: 3, pageCount: 10, isRead: true,
                                                           isBookmarked: true, lastReadAt: readAt, secondsRead: 30)
            state.progress[chapter2.id] = YKChapterProgress(page: 1, pageCount: 10, isRead: false,
                                                           isBookmarked: false, lastReadAt: nil, secondsRead: 5)
            state.history = [YKHistoryEntry(manga: manga, chapter: chapter1, lastReadAt: readAt,
                                            page: 3, pageCount: 10)]
            state.updates = [YKUpdateEntry(manga: manga, chapter: chapter2, fetchedAt: readAt)]
            state.categoryIDs[manga.id] = ["cat"]
            state.mangaOptions[manga.id] = ["key": .string("value")]
            state.notes[manga.id] = "note"
            state.tags[manga.id] = ["action", "drama"]
            state.fetchedAt[manga.id] = readAt
            let trackID = manga.id + "\u{1F}" + "1"
            state.tracks[trackID] = YKTrack(id: trackID, mangaID: manga.id, trackerID: 1, remoteID: 2,
                                            title: "Moved", status: 1)
        }
        _ = try await library.upsert(manga.libraryEntry)

        let result = try await YKSourceReconnect.run(library: library, reading: reading, sources: [source])
        expect(result.libraryRows == 1, "library row")
        expect(result.mangas == 1 && result.chapters == 2, "manga and chapters")
        expect(result.progress == 2 && result.history == 1 && result.updates == 1 && result.tracks == 1,
               "reading rows")

        let after = try await reading.snapshot()
        let newMangaID = engine + "\u{1F}" + mangaURL
        expect(after.mangas[newMangaID]?.sourceID == engine, "manga key and source")
        expect(after.mangas[manga.id] == nil, "old manga key removed")
        expect(after.mangas[newMangaID]?.title == manga.title, "manga fields")
        expect(after.chapters[newMangaID]?.count == 2, "chapter list")
        expect(after.chapters[newMangaID]?.allSatisfy { $0.sourceID == engine } == true, "chapter sources")
        let newChapter1 = engine + "\u{1F}/ch/1"
        let newChapter2 = engine + "\u{1F}/ch/2"
        expect(after.progress[newChapter1]?.page == 3 && after.progress[newChapter1]?.isRead == true,
               "progress key and value")
        expect(after.progress[newChapter2] != nil, "second progress")
        expect(after.history.first?.manga.sourceID == engine, "history manga")
        expect(after.history.first?.chapter.sourceID == engine, "history chapter")
        expect(after.updates.first?.chapter.sourceID == engine, "update chapter")
        expect(after.categoryIDs[newMangaID] == ["cat"], "category key")
        expect(after.mangaOptions[newMangaID]?["key"] == .string("value"), "options key")
        expect(after.notes[newMangaID] == "note", "note key")
        expect(after.tags[newMangaID] == ["action", "drama"], "tag key")
        expect(after.fetchedAt[newMangaID] == readAt, "fetch stamp key")
        let newTrackID = newMangaID + "\u{1F}" + "1"
        expect(after.tracks[newTrackID]?.mangaID == newMangaID, "track manga")
        expect(after.tracks[newTrackID]?.id == newTrackID, "track id follows the manga")

        let entries = try await library.entries()
        expect(entries.count == 1, "one library row after move")
        expect(entries.first?.sourceID == engine, "library row source")
        expect(entries.first?.mangaURL == mangaURL, "library row url")

        let again = try await YKSourceReconnect.run(library: library, reading: reading, sources: [source])
        expect(again == YKSourceReconnect.Result(), "second run is a no-op")
        let afterSecond = try await reading.snapshot()
        expect(afterSecond == after, "second run leaves the reading state")

        // Collision: the real target already exists and holds newer progress.
        let collisionRoot = root.appendingPathComponent("collision", isDirectory: true)
        try FileManager.default.createDirectory(at: collisionRoot, withIntermediateDirectories: true)
        let collisionPaths = AppPaths(root: collisionRoot, caches: caches)
        let collisionReading = YKReadingStore(paths: collisionPaths)
        let collisionLibrary = LibraryStore(url: collisionRoot.appendingPathComponent("library.json"))
        let target = YKManga(sourceID: engine, url: mangaURL, title: "Target", status: 1,
                             sourceName: "Mitaku", stableSourceID: stable)
        let newer = readAt.addingTimeInterval(600)
        try await collisionReading.update { state in
            state.categories = [
                YKCategory(id: "old", name: "Old", order: 0, sort: nil, ascending: nil),
                YKCategory(id: "new", name: "New", order: 1, sort: nil, ascending: nil),
            ]
            state.mangas[target.id] = target
            state.chapters[target.id] = [YKChapter(sourceID: engine, mangaURL: mangaURL,
                                                   url: "/ch/1", name: "1", number: 1)]
            state.progress[engine + "\u{1F}/ch/1"] = YKChapterProgress(
                page: 9, pageCount: 10, isRead: true, isBookmarked: false,
                lastReadAt: newer, secondsRead: 90)
            state.mangas[manga.id] = manga
            state.chapters[manga.id] = [chapter1]
            state.progress[chapter1.id] = YKChapterProgress(
                page: 3, pageCount: 10, isRead: true, isBookmarked: true,
                lastReadAt: readAt, secondsRead: 30)
            state.categoryIDs[manga.id] = ["old"]
            state.categoryIDs[target.id] = ["new"]
            state.notes[manga.id] = "old note"
            state.notes[target.id] = "target note"
            state.tags[manga.id] = ["old"]
            state.tags[target.id] = ["new", "old"]
        }
        _ = try await collisionLibrary.upsert(target.libraryEntry)
        _ = try await collisionLibrary.upsert(manga.libraryEntry)

        let collision = try await YKSourceReconnect.run(
            library: collisionLibrary, reading: collisionReading, sources: [source])
        expect(collision.libraryRows == 1 && collision.mangas == 1, "collision moved the stub")
        let merged = try await collisionReading.snapshot()
        expect(merged.mangas.count == 1, "collision keeps one manga")
        expect(merged.mangas[target.id]?.title == "Target", "collision keeps the target")
        let progress = merged.progress[engine + "\u{1F}/ch/1"]
        expect(progress?.page == 9 && progress?.isBookmarked == true && progress?.lastReadAt == newer,
               "collision merges newer progress")
        expect(merged.categoryIDs[target.id]?.sorted() == ["new", "old"], "collision unions categories")
        expect(merged.notes[target.id] == "target note", "collision keeps the target note")
        expect(merged.tags[target.id]?.sorted() == ["new", "old"], "collision unions tags")
        let collisionEntries = try await collisionLibrary.entries()
        expect(collisionEntries.count == 1, "collision keeps one library row")
        expect(collisionEntries.first?.title == "Target", "collision keeps the target library row")
        expect(collisionEntries.contains { $0.sourceID.hasPrefix("stub#") } == false,
               "no stub row survives")

        print("SOURCE RECONNECT CHECK PASS")
    }
}

// Stand-in for the product YKTrack, test-only. Keep the fields and defaults identical.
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
