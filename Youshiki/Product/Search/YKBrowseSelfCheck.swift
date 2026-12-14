import Foundation

/// Pure catalogue merge rules. The catalogue and global search share them so a page can never
/// repeat a result it already showed, and pagination keeps the source's own order.
enum YKCatalogueMerge {
    static func deduplicate(_ incoming: [YKManga], existing: [YKManga]) -> [YKManga] {
        var seen = Set(existing.map(\.url))
        return incoming.filter { seen.insert($0.url).inserted }
    }
}

#if DEBUG
/// Runnable self-check for the pure browse/search rules. Call `YKBrowseSelfCheck.run()`
/// from a DEBUG diagnostics screen; it returns one line per violation and never crashes.
@MainActor
enum YKBrowseSelfCheck {
    static func run() -> [String] {
        var failures: [String] = []
        failures += checkDeduplication()
        failures += checkFilterPathUpdate()
        failures += checkFilterValidation()
        failures += checkLanguageOrder()
        failures += checkMissingSources()
        failures += checkFeedOrder()
        return failures
    }

    private static func manga(url: String) -> YKManga {
        YKManga(sourceID: "pkg#0", url: url, title: url)
    }

    private static func checkDeduplication() -> [String] {
        var failures: [String] = []
        let existing = [manga(url: "b")]
        let result = YKCatalogueMerge.deduplicate(
            [manga(url: "a"), manga(url: "b"), manga(url: "a")],
            existing: existing
        )
        if result.map(\.url) != ["a"] {
            failures.append("catalogue dedup: expected [a], got \(result.map(\.url))")
        }
        let appended = YKCatalogueMerge.deduplicate(
            [manga(url: "c"), manga(url: "d"), manga(url: "c")],
            existing: existing + [manga(url: "a")]
        )
        if appended.map(\.url) != ["c", "d"] {
            failures.append("catalogue append dedup: expected [c, d], got \(appended.map(\.url))")
        }
        return failures
    }

    private static func checkFilterPathUpdate() -> [String] {
        var filters = [
            YKFilter(index: 0, type: "group", name: "Genre", state: .null, values: [], children: [
                YKFilter(index: 0, type: "check", name: "Action", state: .bool(false), values: [], children: []),
                YKFilter(index: 1, type: "text", name: "Year", state: .string(""), values: [], children: []),
            ]),
            YKFilter(index: 1, type: "triState", name: "Status", state: .int(0), values: [], children: []),
        ]
        YKFilterTree.update(&filters, path: [0, 0]) { $0.state = .bool(true) }
        YKFilterTree.update(&filters, path: [0, 1]) { $0.state = .string("2024") }
        YKFilterTree.update(&filters, path: [1]) { $0.state = .int(2) }
        guard filters[0].children[0].state == .bool(true),
              filters[0].children[1].state == .string("2024"),
              filters[1].state == .int(2) else {
            return ["filter tree: nested update changed the wrong node"]
        }
        return []
    }

    private static func checkFilterValidation() -> [String] {
        var failures: [String] = []
        let valid = [
            YKFilter(index: 0, type: "text", name: "Author", state: .string("Oda"), values: [], children: []),
            YKFilter(index: 1, type: "select", name: "Sort", state: .int(1), values: ["A", "B"], children: []),
            YKFilter(index: 2, type: "group", name: "Genre", state: .null, values: [], children: [
                YKFilter(index: 0, type: "triState", name: "Status", state: .int(2), values: [], children: []),
            ]),
        ]
        if (try? YKFilterValidation.validate(valid)) == nil {
            failures.append("filter validation: a valid tree was rejected")
        }
        let badCheck = [YKFilter(index: 0, type: "check", name: "On", state: .string("yes"), values: [], children: [])]
        if (try? YKFilterValidation.validate(badCheck)) != nil {
            failures.append("filter validation: a string check state was accepted")
        }
        let badSelect = [YKFilter(index: 0, type: "select", name: "Sort", state: .int(3), values: ["A"], children: [])]
        if (try? YKFilterValidation.validate(badSelect)) != nil {
            failures.append("filter validation: an out-of-range select was accepted")
        }
        return failures
    }

    private static func checkLanguageOrder() -> [String] {
        let sorted = ["en", "all", "ja"].sorted { YKSourceLanguage.sortKey($0) < YKSourceLanguage.sortKey($1) }
        return sorted == ["all", "en", "ja"] ? [] : ["language order: \(sorted)"]
    }

    /// A source that the extensions no longer provide is reported once with its entry count,
    /// and an installed source is never reported.
    /// The Feed list rules: no duplicate pin, a move clamps to the ends, and a remove of an absent
    /// id changes nothing.
    private static func checkFeedOrder() -> [String] {
        var failures: [String] = []
        let a = YKFeedEntry(sourceID: "pkg#0", name: "one")
        let b = YKFeedEntry(sourceID: "pkg#0", name: "two")
        if YKFeedOrder.adding(a, to: [a]) != nil {
            failures.append("feed add: a pinned entry was added twice")
        }
        if YKFeedOrder.adding(a, to: []) != [a] {
            failures.append("feed add: a fresh entry did not append")
        }
        if YKFeedOrder.moving([a, b], id: a.id, to: 9) != [b, a] {
            failures.append("feed move: the end was not clamped")
        }
        if YKFeedOrder.moving([a, b], id: a.id, to: 0) != nil {
            failures.append("feed move: a no-op move returned a new list")
        }
        if YKFeedOrder.removing("missing", from: [a, b]) != nil {
            failures.append("feed remove: an absent id changed the list")
        }
        return failures
    }

    private static func checkMissingSources() -> [String] {
        let mangas = [
            YKManga(sourceID: "pkg#0", url: "a", title: "A"),
            YKManga(sourceID: "pkg#1", url: "b", title: "B", sourceName: "Gone"),
            YKManga(sourceID: "pkg#1", url: "c", title: "C"),
        ]
        let missing = YKSourceCatalog.missingSources(mangas: mangas, installedIDs: ["pkg#0"])
        let expected = [YKMissingSource(id: "pkg#1", name: "Gone", count: 2)]
        return missing == expected ? [] : ["missing sources: \(missing)"]
    }
}
#endif
