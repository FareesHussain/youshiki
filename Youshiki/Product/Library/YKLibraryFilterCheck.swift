import Foundation

#if DEBUG
/// Runnable self-check for the library filter rules the sheet writes. Call it from the parity probe;
/// it returns one line per violation and never crashes.
@MainActor
enum YKLibraryFilterCheck {
    static func run() -> [String] {
        var failures: [String] = []
        failures += checkLewd()
        failures += checkCategories()
        failures += checkGrouping()
        return failures
    }

    private static func item(title: String, genres: [String] = [], categories: [String] = [],
                             source: String = "Alpha", status: Int = 1) -> YKLibraryItem {
        YKLibraryItem(id: title, sourceID: "pkg#0", mangaURL: "/" + title, title: title,
                      genres: genres, sourceName: source, status: status,
                      addedAt: Date(timeIntervalSince1970: 0), categoryIDs: categories)
    }

    private static func checkLewd() -> [String] {
        var failures: [String] = []
        let hentai = item(title: "a", genres: ["Hentai", "Romance"])
        let clean = item(title: "b", genres: ["Action"])
        var filter = YKLibraryFilterState()
        filter.lewd = .included
        if filter.apply(to: [hentai, clean]).map(\.title) != ["a"] {
            failures.append("lewd filter: include kept the wrong set")
        }
        filter.lewd = .excluded
        if filter.apply(to: [hentai, clean]).map(\.title) != ["b"] {
            failures.append("lewd filter: exclude kept the wrong set")
        }
        filter.lewd = .disabled
        if filter.apply(to: [hentai, clean]).count != 2 {
            failures.append("lewd filter: disabled dropped a title")
        }
        return failures
    }

    private static func checkCategories() -> [String] {
        var failures: [String] = []
        let first = item(title: "a", categories: ["one"])
        let second = item(title: "b", categories: ["two"])
        let implicit = item(title: "c")
        var filter = YKLibraryFilterState()
        filter.categoryIDs = ["one"]
        if filter.apply(to: [first, second, implicit]).map(\.title) != ["a"] {
            failures.append("category filter: kept the wrong set")
        }
        filter.categoryIDs = []
        if filter.apply(to: [first, second, implicit]).count != 3 {
            failures.append("category filter: an empty set dropped a title")
        }
        filter.categoryIDs = [""]
        if filter.apply(to: [first, second, implicit]).map(\.title) != ["c"] {
            failures.append("category filter: the Default category did not match")
        }
        return failures
    }

    private static func checkGrouping() -> [String] {
        var failures: [String] = []
        let alpha = item(title: "a", source: "Alpha")
        let beta = item(title: "b", source: "Beta", status: 2)
        if YKLibraryGroupSections.build([alpha, beta], mode: .categories).count != 1 {
            failures.append("grouping: the default mode split the grid")
        }
        let bySource = YKLibraryGroupSections.build([beta, alpha], mode: .source)
        if bySource.map(\.title) != ["Alpha", "Beta"] {
            failures.append("grouping: sources are not in name order: \(bySource.map(\.title))")
        }
        let byStatus = YKLibraryGroupSections.build([beta, alpha], mode: .status)
        if byStatus.map(\.title) != [YKLibraryGroupSections.statusTitle(1),
                                     YKLibraryGroupSections.statusTitle(2)] {
            failures.append("grouping: statuses are not in status order: \(byStatus.map(\.title))")
        }
        let ungrouped = YKLibraryGroupSections.build(
            [item(title: "c", categories: ["one"]), alpha], mode: .ungrouped)
        if ungrouped.flatMap(\.items).map(\.title) != ["a"] {
            failures.append("grouping: ungrouped kept a categorized entry")
        }
        return failures
    }
}
#endif
