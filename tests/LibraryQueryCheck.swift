import Foundation

/// Runnable library query and behavior check. No test framework.
/// Run on the Mac:
///   xcrun swiftc -D DEBUG \
///     Youshiki/Store/YKLocalization.swift \
///     Youshiki/Product/Library/YKLibraryModel.swift \
///     Youshiki/Product/Library/YKLibraryQuery.swift \
///     tests/LibraryQueryCheck.swift -o /tmp/library-check && /tmp/library-check
@main
struct LibraryQueryCheck {
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return Calendar.current.date(from: components)!
    }

    private static func item(
        _ title: String, url: String? = nil, author: String? = nil, genres: [String] = [],
        notes: String = "", sourceName: String = "Weeb Central",
        language: String = "en", stableSourceID: String = "1234",
        isLocal: Bool = false, unread: Int = 0, read: Int = 0, total: Int = 0,
        added: Date = day(2024, 1, 1), fetchInterval: Int = 0,
        nextUpdate: Date? = nil, lastRead: Date? = nil,
        lastUpdate: Date? = nil, latestUpload: Date? = nil,
        trackerScore: Double? = nil, categories: [String] = []
    ) -> YKLibraryItem {
        YKLibraryItem(
            id: "source\u{1F}/\(url ?? title)", sourceID: "source", mangaURL: "/\(url ?? title)", title: title,
            author: author, genres: genres, notes: notes, sourceName: sourceName,
            sourceLanguage: language, stableSourceID: stableSourceID, isLocal: isLocal,
            status: 1, addedAt: added, lastReadAt: lastRead, lastUpdateAt: lastUpdate,
            latestUploadAt: latestUpload, chapterFetchedAt: lastUpdate, nextUpdateAt: nextUpdate,
            fetchInterval: fetchInterval, trackerScore: trackerScore,
            totalChapters: total, readCount: read, downloadCount: 0, categoryIDs: categories)
    }

    static func main() {
        var failures = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if condition() { return }
            failures += 1
            print("FAIL \(message)")
        }
        let day = Self.day
        func titles(_ items: [YKLibraryItem]) -> [String] { items.map { $0.title } }
        func ids(_ items: [YKLibraryItem]) -> [String] { items.map { $0.id } }

        // MARK: Grammar

        expect(YKLibraryQuery.node(for: "") == .and([]), "empty query is And([])")
        expect(YKLibraryQuery.node(for: "   ") == .and([]), "blank query has no tokens")

        if case .and(let children) = YKLibraryQuery.node(for: "one two") {
            expect(children.count == 2, "implicit AND children")
        } else {
            expect(false, "implicit AND is AndNode")
        }

        if case .or(let children) = YKLibraryQuery.node(for: "a b || c") {
            expect(children.count == 2, "OR children")
            if case .and(let pair) = children[0] { expect(pair.count == 2, "AND before OR") }
            else { expect(false, "left OR child is AND") }
        } else {
            expect(false, "OR node")
        }

        expect(YKLibraryQuery.node(for: "-(a)") == .not(.general(value: "a", negated: false)), "negated paren")
        expect(YKLibraryQuery.node(for: "--a") == .general(value: "a", negated: false), "double negation")
        expect(YKLibraryQuery.node(for: "(a || b) c").negatedDescription == nil, "paren group")

        expect(YKLibraryQuery.node(for: #"author:"one piece""#)
            == .field(.author, value: "one piece", negated: false), "quoted field")
        expect(YKLibraryQuery.node(for: "title:'a,b'")
            == .field(.title, value: "a,b", negated: false), "single quoted comma")
        if case .and(let comma) = YKLibraryQuery.node(for: "a,b") {
            expect(comma.count == 2, "comma separates")
        } else {
            expect(false, "comma AND")
        }

        expect(YKLibraryQuery.node(for: "unread>=3")
            == .comparison(.unread, value: "3", comparator: .greaterOrEqual, negated: false),
            "comparison parses")
        expect(YKLibraryQuery.node(for: "foo=bar") == .general(value: "foo=bar", negated: false), "unknown comparison")
        expect(YKLibraryQuery.node(for: "bogus:value") == .general(value: "bogus:value", negated: false),
               "unknown field")
        expect(YKLibraryQuery.node(for: "unread >= 3") == .and([
            .general(value: "unread", negated: false),
            .general(value: ">=", negated: false),
            .general(value: "3", negated: false),
        ]), "spaced comparison stays generals")

        // MARK: Evaluation

        let onePiece = Self.item("One Piece", author: "Oda", genres: ["Action", "Adventure"],
                            notes: "favourite", unread: 12, read: 3, total: 15,
                            added: day(2024, 1, 2), fetchInterval: -7,
                            nextUpdate: day(2024, 2, 1))
        let blue = Self.item("Blue Hour", author: "Mika", genres: ["Romance"], unread: 0, read: 5, total: 5,
                        added: day(2024, 1, 3))
        let local = Self.item("Local Book", sourceName: "Local source", language: "", stableSourceID: "0",
                         isLocal: true, unread: 1, total: 1)

        expect(YKLibraryQuery.matches(onePiece, query: "one"), "title match")
        expect(YKLibraryQuery.matches(onePiece, query: "ONE"), "case-insensitive")
        expect(YKLibraryQuery.matches(onePiece, query: "author:oda"), "author field")
        expect(!YKLibraryQuery.matches(blue, query: "author:oda"), "author miss")
        expect(YKLibraryQuery.matches(onePiece, query: "tag:adventure"), "genre alias")
        expect(YKLibraryQuery.matches(local, query: "source:local"), "local source")
        expect(!YKLibraryQuery.matches(onePiece, query: "source:local"), "not local")
        expect(YKLibraryQuery.matches(local, query: "sourceid:0"), "source_id field")
        expect(YKLibraryQuery.matches(onePiece, query: "notes:fav"), "notes field")
        expect(YKLibraryQuery.matches(onePiece, query: "lang:en"), "language field")
        expect(!YKLibraryQuery.matches(local, query: "lang:en"), "empty language")
        expect(YKLibraryQuery.matches(blue, query: "unread=0"), "zero unread compare")
        expect(YKLibraryQuery.matches(onePiece, query: "unread>=12"), "unread compare")
        expect(!YKLibraryQuery.matches(onePiece, query: "unread<12"), "unread less")
        expect(YKLibraryQuery.matches(onePiece, query: "read=3"), "read compare")
        expect(YKLibraryQuery.matches(blue, query: "total<=5"), "total compare")
        expect(YKLibraryQuery.matches(onePiece, query: "added=2024-01-02"), "added date")
        expect(!YKLibraryQuery.matches(onePiece, query: "added=2024-01-03"), "added date miss")
        expect(YKLibraryQuery.matches(onePiece, query: "fi>=7"), "fetch interval abs")
        expect(YKLibraryQuery.matches(onePiece, query: "nextupdate<=2024-02-01"), "next update")
        expect(!YKLibraryQuery.matches(onePiece, query: "nextupdate>2024-02-01"), "next update miss")
        expect(YKLibraryQuery.matches(onePiece, query: "id=\(onePiece.queryID)"), "id comparison")
        expect(!YKLibraryQuery.matches(onePiece, query: "unread=nope"), "bad number false")
        expect(YKLibraryQuery.matches(onePiece, query: "-unread=nope"), "negated bad number true")
        expect(YKLibraryQuery.matches(onePiece, query: "title:one || title:blue"), "OR eval")
        expect(!YKLibraryQuery.matches(onePiece, query: "title:one -title:piece"), "AND negation")
        expect(YKLibraryQuery.matches(onePiece, query: #"title:"one piece""#), "quoted eval")
        expect(YKLibraryQuery.matches(onePiece, query: #"description:"""#), "empty description matches nil")
        expect(!YKLibraryQuery.matches(onePiece, query: #"author:"""#), "empty author does not match Oda")
        expect(YKLibraryDate.isoDay("2024-02-30") == nil, "invalid date")
        expect(YKLibraryDate.isoDay("2024-02-29") != nil, "leap day")

        // MARK: Filters

        var filter = YKLibraryFilterState()
        expect(!filter.hasActiveFilters, "filters off")
        let all = [onePiece, blue, local]
        expect(filter.apply(to: all).count == 3, "disabled filters pass")

        filter.unread = .included
        expect(titles(filter.apply(to: all)) == ["One Piece", "Local Book"], "unread include")
        filter.unread = .excluded
        expect(titles(filter.apply(to: all)) == ["Blue Hour"], "unread exclude")

        filter = YKLibraryFilterState(unread: .included, started: .included)
        expect(titles(filter.apply(to: all)) == ["One Piece"], "AND filters")

        filter = YKLibraryFilterState(downloadedOnly: true)
        expect(titles(filter.apply(to: all)) == ["Local Book"], "downloaded-only uses local")
        let downloaded = YKLibraryItem(
            id: blue.id, sourceID: blue.sourceID, mangaURL: blue.mangaURL, title: blue.title,
            addedAt: blue.addedAt, totalChapters: blue.totalChapters, readCount: blue.readCount,
            downloadCount: 2)
        expect(filter.apply(to: [downloaded, onePiece]).count == 1, "downloaded-only uses count")

        filter = YKLibraryFilterState(intervalCustom: .included)
        expect(filter.apply(to: all).count == 3, "interval filter gated by restriction")
        filter.skipOutsideReleasePeriod = true
        expect(titles(filter.apply(to: all)) == ["One Piece"], "interval filter active")

        let trackerFilter = YKLibraryFilterState()
        expect(trackerFilter.apply(to: all, trackerStates: [1: .included], trackerIDs: [:]).isEmpty,
               "tracker include with no bounds")
        expect(titles(trackerFilter.apply(to: all, trackerStates: [1: .included],
                                          trackerIDs: [onePiece.id: [1]])) == ["One Piece"],
               "tracker include bound")
        expect(titles(trackerFilter.apply(to: all, trackerStates: [1: .excluded],
                                          trackerIDs: [onePiece.id: [1]])) == ["Blue Hour", "Local Book"],
               "tracker exclude bound")

        // MARK: Sorting

        let alphabetical = YKLibrarySorter.sorted(
            all, using: YKLibrarySort(.alphabetical, ascending: true), randomSeed: 0)
        expect(titles(alphabetical) == ["Blue Hour", "Local Book", "One Piece"], "alphabetical")

        let addedDescending = YKLibrarySorter.sorted(
            all, using: YKLibrarySort(.dateAdded, ascending: false), randomSeed: 0)
        expect(titles(addedDescending) == ["Blue Hour", "One Piece", "Local Book"], "date added desc")

        let unreadAscending = YKLibrarySorter.sorted(
            all, using: YKLibrarySort(.unreadCount, ascending: true), randomSeed: 0)
        expect(unreadAscending.last?.title == "Blue Hour", "zero unread last ascending")
        let unreadDescending = YKLibrarySorter.sorted(
            all, using: YKLibrarySort(.unreadCount, ascending: false), randomSeed: 0)
        expect(unreadDescending.last?.title == "Blue Hour", "zero unread last descending")

        let sameA = Self.item("Same", url: "same-a", added: day(2024, 2, 1))
        let sameB = Self.item("Same", url: "same-b", added: day(2024, 3, 1))
        let tied = YKLibrarySorter.sorted(
            [sameB, sameA], using: YKLibrarySort(.dateAdded, ascending: true), randomSeed: 0)
        expect(ids(tied) == ids([sameB, sameA]).sorted(), "alphabetical tie uses id")

        let randomA = YKLibrarySorter.sorted(all, using: YKLibrarySort(.random, ascending: true), randomSeed: 42)
        let randomB = YKLibrarySorter.sorted(all, using: YKLibrarySort(.random, ascending: true), randomSeed: 42)
        expect(ids(randomA) == ids(randomB), "random same seed stable")
        expect(Set(ids(randomA)) == Set(ids(all)), "random keeps all items")

        let tracker = YKLibrarySorter.sorted(
            [Self.item("No Score"), Self.item("Scored", trackerScore: 9)],
            using: YKLibrarySort(.trackerMean, ascending: true), randomSeed: 0)
        expect(tracker.first?.title == "No Score", "missing tracker score sorts as -1")

        let current = YKLibrarySort(.alphabetical, ascending: false)
        expect(current.clicking(.dateAdded) == YKLibrarySort(.dateAdded, ascending: false), "new type keeps desc")
        expect(current.clicking(.alphabetical).ascending, "same type flips")
        expect(current.clicking(.random).type == .random, "random selected")

        // MARK: Categories and columns

        let categories = [
            YKLibraryCategoryInfo(id: "r", name: "Reading", order: 0,
                                  sort: YKLibrarySort(.alphabetical, ascending: false)),
            YKLibraryCategoryInfo(id: "a", name: "Archive", order: 1),
            YKLibraryCategoryInfo(id: "empty", name: "Empty", order: 2),
        ]
        let grouped = [
            Self.item("One Piece", categories: ["r"]),
            Self.item("Blue Hour", categories: ["r", "a"]),
            Self.item("Loose", categories: []),
        ]
        let tabs = YKLibraryGrouping.tabs(
            items: grouped, categories: categories,
            globalSort: YKLibrarySort(.alphabetical, ascending: true),
            categorizedDisplay: true, randomSeed: 0)
        expect(tabs.map { $0.name } == ["Default", "Reading", "Archive", "Empty"], "tab order and empty tab")
        expect(tabs.first?.itemIDs.count == 1, "default only uncategorized")
        expect(tabs.first { $0.name == "Reading" }?.itemIDs == ["source\u{1F}/One Piece", "source\u{1F}/Blue Hour"],
               "per-category descending sort")
        expect(tabs.last?.count == 0, "empty category tab")

        let noDefault = YKLibraryGrouping.tabs(
            items: [Self.item("One Piece", categories: ["r"])],
            categories: [YKLibraryCategoryInfo(id: "r", name: "Reading", order: 0)],
            globalSort: .default, categorizedDisplay: false, randomSeed: 0)
        expect(noDefault.map { $0.name } == ["Reading"], "default hidden when every item is categorized")
        expect(noDefault.first?.sort == .default, "global sort when categorized display off")

        expect(YKLibraryGrid.columns(configuration: 4, width: 353) == 4, "fixed columns")
        expect(YKLibraryGrid.columns(configuration: 0, width: 353) == 2, "auto columns")
        expect(YKLibraryGrid.columns(configuration: 0, width: 800) == 5, "auto wide")
        expect(YKLibraryGrid.columns(configuration: 99, width: 353) == 10, "column clamp")

        if failures > 0 {
            print("\(failures) library check(s) failed")
            exit(1)
        }
        print("Library query and behavior check passed")
    }
}
