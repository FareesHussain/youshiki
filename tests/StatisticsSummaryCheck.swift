import Foundation

/// Runnable check for the Statistics tracker numbers: tracked titles, mean score and the titles a
/// global library update includes. No framework, no network.
/// The YKTrack stand-in at the bottom replaces the product tracking file.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/JSONFile.swift Youshiki/Store/LibraryStore.swift \
///     Youshiki/Store/YKReadingStore.swift Youshiki/Store/YKUpdateRules.swift \
///     Youshiki/Product/Statistics/YKStatisticsSummary.swift \
///     tests/StatisticsSummaryCheck.swift -o /tmp/stats-summary-check && /tmp/stats-summary-check
@main
struct StatisticsSummaryCheck {
    static func main() {
        var failures = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if condition() { return }
            failures += 1
            print("FAIL: \(message)")
        }

        func entry(_ id: String, title: String = "T") -> LibraryEntry {
            LibraryEntry(sourceID: "pkg#0", mangaURL: "/" + id, title: title, author: "",
                         thumbnailURL: "", status: .reading, lastReadChapterURL: nil,
                         lastReadAt: nil, unreadCount: 0, addedAt: Date(timeIntervalSince1970: 0))
        }

        // An empty library gives zeros and no mean.
        var empty = YKStatisticsSummary.make(tracks: [], library: [], categoryIDs: [:],
                                             included: [], excluded: [])
        expect(empty.trackedTitles == 0 && empty.titlesInGlobalUpdate == 0, "empty library is zero")
        expect(empty.meanScore == nil, "no score gives no mean")

        let library = [entry("a"), entry("b"), entry("c")]

        // A title with two trackers counts once; a tracker for a title outside the library does not count.
        let tracks = [
            YKTrack(mangaID: library[0].id, score: 8),
            YKTrack(mangaID: library[0].id, trackerID: 2, score: 6),
            YKTrack(mangaID: "outside", score: 10),
        ]
        var summary = YKStatisticsSummary.make(tracks: tracks, library: library, categoryIDs: [:],
                                               included: [], excluded: [])
        expect(summary.trackedTitles == 1, "a tracked title counts once, and only in the library")
        expect(summary.meanScore == 8, "the mean covers every set score, inside and outside the library")

        // A score of zero is "not set" and stays out of the mean.
        let zeroed = [YKTrack(mangaID: library[0].id, score: 0), YKTrack(mangaID: library[1].id, score: 4)]
        summary = YKStatisticsSummary.make(tracks: zeroed, library: library, categoryIDs: [:],
                                           included: [], excluded: [])
        expect(summary.meanScore == 4, "a zero score does not drag the mean")
        expect(summary.trackedTitles == 2, "a zero score still counts as tracked")

        // Global update: an excluded category leaves the count, an included one restricts it.
        let categories = [library[0].id: ["c1"], library[1].id: ["c2"]]
        summary = YKStatisticsSummary.make(tracks: [], library: library, categoryIDs: categories,
                                           included: [], excluded: [])
        expect(summary.titlesInGlobalUpdate == 3, "no rule includes every title")
        summary = YKStatisticsSummary.make(tracks: [], library: library, categoryIDs: categories,
                                           included: [], excluded: ["c2"])
        expect(summary.titlesInGlobalUpdate == 2, "an excluded category leaves the count")
        summary = YKStatisticsSummary.make(tracks: [], library: library, categoryIDs: categories,
                                           included: ["c1"], excluded: [])
        expect(summary.titlesInGlobalUpdate == 1, "an included category keeps that title only")

        // An uncategorised title lives in the system category "0".
        summary = YKStatisticsSummary.make(tracks: [], library: library, categoryIDs: [:],
                                           included: [YKUpdateRules.systemCategoryID], excluded: [])
        expect(summary.titlesInGlobalUpdate == 3, "an uncategorised title is in the system category")

        if failures == 0 {
            print("Statistics summary check passed")
        } else {
            print("\(failures) failure(s)")
            exit(1)
        }
    }
}

/// Stand-in for the product tracking model, the same shape `ReadingStateCheck` uses.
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

    init(mangaID: String, trackerID: Int = 1, score: Double = 0) {
        self.id = mangaID + "\u{1F}" + String(trackerID)
        self.mangaID = mangaID
        self.trackerID = trackerID
        self.remoteID = 0
        self.libraryID = nil
        self.title = ""
        self.lastChapterRead = 0
        self.totalChapters = 0
        self.status = 0
        self.score = score
        self.remoteURL = ""
        self.startDate = nil
        self.finishDate = nil
        self.isPrivate = false
        self.updatedAt = Date(timeIntervalSince1970: 0)
    }
}
