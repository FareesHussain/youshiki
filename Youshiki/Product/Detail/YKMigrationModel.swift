import Foundation

// MARK: - Migration flags
//
// Mihon v0.21.2 `MigrationFlag`. Bit 4 was the old tracker flag and stays unused.

struct YKMigrationFlags: OptionSet, Hashable, Sendable {
    let rawValue: Int

    static let chapter = YKMigrationFlags(rawValue: 1)
    static let category = YKMigrationFlags(rawValue: 2)
    static let customCover = YKMigrationFlags(rawValue: 8)
    static let removeDownload = YKMigrationFlags(rawValue: 16)
    static let notes = YKMigrationFlags(rawValue: 32)

    /// `MigrationFlag.entries.toSet()`: every flag. Mihon deletes the old downloads by
    /// default; the options sheet shows that switch checked before the user confirms.
    static let defaults: YKMigrationFlags = [.chapter, .category, .customCover, .removeDownload, .notes]

    static let selectable: [(flag: YKMigrationFlags, title: String, detail: String)] = [
        (.chapter, "Chapters", "Copy read and bookmark state by chapter number"),
        (.category, "Categories", "Keep the same categories"),
        (.customCover, "Custom cover", "Copy the cover you set"),
        (.notes, "Notes", "Copy your notes"),
        (.removeDownload, "Remove downloads", "Delete the old source's downloaded chapters"),
    ]

    static func from(rawValue: Int) -> YKMigrationFlags {
        YKMigrationFlags(rawValue: rawValue & 0b111011)
    }
}

enum YKMigrationSort: String, Sendable, CaseIterable {
    case alphabetical = "ALPHABETICAL"
    case total = "TOTAL"

    var title: String {
        switch self {
        case .alphabetical: "Alphabetically"
        case .total: "Library count"
        }
    }
}

enum YKMigrationDirection: String, Sendable {
    case ascending = "ASCENDING"
    case descending = "DESCENDING"

    var title: String {
        switch self {
        case .ascending: "Ascending"
        case .descending: "Descending"
        }
    }
}

/// A library source that the installed extensions no longer provide. The name comes from the
/// reading state, which keeps the source name that the library entry does not.
struct YKMissingSource: Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let count: Int
}

enum YKSourceCatalog {
    /// One row per source id that library titles point at but the installed extensions do not
    /// offer, sorted by name. The source id is the name when the reading state has none.
    static func missingSources(mangas: [YKManga], installedIDs: Set<String>) -> [YKMissingSource] {
        var counts: [String: Int] = [:]
        var names: [String: String] = [:]
        for manga in mangas where !installedIDs.contains(manga.sourceID) {
            counts[manga.sourceID, default: 0] += 1
            if names[manga.sourceID] == nil, let name = manga.sourceName, !name.isEmpty {
                names[manga.sourceID] = name
            }
        }
        return counts.map { id, count in
            YKMissingSource(id: id, name: names[id] ?? id, count: count)
        }.sorted { left, right in
            let order = left.name.localizedCaseInsensitiveCompare(right.name)
            return order == .orderedSame ? left.id < right.id : order == .orderedAscending
        }
    }
}

/// One row of the "migrate from" picker. `installed` is false for a library source whose
/// extension is gone; that row keeps its name, its entry count and the "Not installed" mark.
struct YKMigrationFromSource: Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let count: Int
    let installed: Bool
}

enum YKMigrationFromList {
    /// Every source that holds library entries: the installed ones plus the missing ones.
    static func make(installed: [YKSource], mangas: [YKManga]) -> [YKMigrationFromSource] {
        var counts: [String: Int] = [:]
        for manga in mangas { counts[manga.sourceID, default: 0] += 1 }
        let installedRows = installed.compactMap { source -> YKMigrationFromSource? in
            let count = counts[source.id] ?? 0
            guard count > 0 else { return nil }
            return YKMigrationFromSource(id: source.id, name: source.name, count: count, installed: true)
        }
        let missingRows = YKSourceCatalog
            .missingSources(mangas: mangas, installedIDs: Set(installed.map(\.id)))
            .map { YKMigrationFromSource(id: $0.id, name: $0.name, count: $0.count, installed: false) }
        return installedRows + missingRows
    }

    static func sorted(_ rows: [YKMigrationFromSource], sort: YKMigrationSort,
                       direction: YKMigrationDirection) -> [YKMigrationFromSource] {
        let ordered: [YKMigrationFromSource]
        switch sort {
        case .alphabetical:
            ordered = rows.sorted { left, right in
                let order = left.name.localizedCaseInsensitiveCompare(right.name)
                return order == .orderedSame ? left.id < right.id : order == .orderedAscending
            }
        case .total:
            ordered = rows.sorted { left, right in
                if left.count != right.count { return left.count > right.count }
                let order = left.name.localizedCaseInsensitiveCompare(right.name)
                return order == .orderedSame ? left.id < right.id : order == .orderedAscending
            }
        }
        return direction == .ascending ? ordered : ordered.reversed()
    }
}

/// One installed source with its real flags, for the migration picker.
struct YKMigrationSourceOption: Equatable, Sendable, Identifiable {
    var source: YKSource
    var isEnabled: Bool
    var isPinned: Bool

    var id: String { source.id }
}

enum YKMigrationSources {
    /// Select all / none / enabled / pinned. The result keeps the current order.
    static func select(_ mode: YKMigrationSelection, from options: [YKMigrationSourceOption]) -> [String] {
        switch mode {
        case .all: options.map(\.id)
        case .none: []
        case .enabled: options.filter(\.isEnabled).map(\.id)
        case .pinned: options.filter(\.isPinned).map(\.id)
        }
    }

    /// The picker order. The selected list keeps its own drag order; this sorts the
    /// available list only.
    static func sorted(_ options: [YKMigrationSourceOption], sort: YKMigrationSort,
                       direction: YKMigrationDirection, favoriteCounts: [String: Int]) -> [YKMigrationSourceOption] {
        let ordered: [YKMigrationSourceOption]
        switch sort {
        case .alphabetical:
            ordered = options.sorted { left, right in
                let order = left.source.name.compare(right.source.name,
                                                     options: [.caseInsensitive, .diacriticInsensitive])
                if order != .orderedSame { return order == .orderedAscending }
                return left.id < right.id
            }
        case .total:
            ordered = options.sorted { left, right in
                let leftCount = favoriteCounts[left.id] ?? 0
                let rightCount = favoriteCounts[right.id] ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
                return left.source.name.localizedCaseInsensitiveCompare(right.source.name) == .orderedAscending
            }
        }
        return direction == .ascending ? ordered : ordered.reversed()
    }

    /// The selected ids in saved order, then any enabled source the user has not chosen.
    static func ordered(_ options: [YKMigrationSourceOption], selectedIDs: [String]) -> [YKMigrationSourceOption] {
        let byID = Dictionary(uniqueKeysWithValues: options.map { ($0.id, $0) })
        var result: [YKMigrationSourceOption] = []
        for id in selectedIDs {
            if let option = byID[id], !result.contains(where: { $0.id == id }) {
                result.append(option)
            }
        }
        return result
    }
}

enum YKMigrationSelection: Sendable {
    case all
    case none
    case enabled
    case pinned
}

// MARK: - Smart source search
//
// Mihon `BaseSmartSearchEngine`: normalized Levenshtein similarity, a 0.4 cutoff,
// one query for a regular search and a five-query set for a deep search.

enum YKMigrationMatcher {
    static let minimumSimilarity = 0.4

    /// Extra query text is appended to every query, like `extraSearchParams`.
    static func searchQueries(title: String, deepSearch: Bool, extra: String) -> [String] {
        let base = deepSearch ? deepQueries(for: title) : [title]
        let trimmedExtra = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedExtra.isEmpty else { return base }
        return base.map { "\($0) \(trimmedExtra)" }
    }

    /// Mihon query order: whole cleaned title, two longest words, longest word,
    /// first two words, first word. Duplicates removed.
    static func deepQueries(for title: String) -> [String] {
        let cleaned = cleanTitle(title)
        let words = cleaned.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        let byLength = words.sorted { $0.count > $1.count }
        let candidates: [String] = [
            cleaned,
            byLength.prefix(2).joined(separator: " "),
            byLength.prefix(1).joined(separator: " "),
            words.prefix(2).joined(separator: " "),
            words.prefix(1).joined(separator: " "),
        ]
        var seen = Set<String>()
        return candidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func similarity(_ left: String, _ right: String) -> Double {
        let a = Array(left.lowercased())
        let b = Array(right.lowercased())
        if a.isEmpty && b.isEmpty { return 1 }
        let longest = max(a.count, b.count)
        guard longest > 0 else { return 1 }
        return 1 - Double(levenshtein(a, b)) / Double(longest)
    }

    /// Similarity of one candidate title against the query. Deep search compares the
    /// cleaned titles, regular search the raw titles.
    static func similarity(title: String, candidate: String, deepSearch: Bool) -> Double {
        if deepSearch {
            let left = cleanTitle(title)
            let right = cleanTitle(candidate)
            guard !left.isEmpty || !right.isEmpty else { return 1 }
            return similarity(left, right)
        }
        return similarity(title, candidate)
    }

    /// Eligible candidates, best first. A lone result of a lone query scores 1.
    static func rank(_ candidates: [YKManga], title: String,
                     queryCount: Int, deepSearch: Bool) -> [(manga: YKManga, similarity: Double)] {
        let scored = candidates.map { manga -> (YKManga, Double) in
            let score: Double
            if queryCount > 1 || candidates.count > 1 {
                score = similarity(title: title, candidate: manga.title, deepSearch: deepSearch)
            } else {
                score = 1
            }
            return (manga, score)
        }
        return scored
            .filter { $0.1 >= minimumSimilarity }
            .sorted { left, right in
                if left.1 != right.1 { return left.1 > right.1 }
                return left.0.title < right.0.title
            }
    }

    /// Removes bracket groups the way `removeTextInBrackets` does.
    static func cleanTitle(_ title: String) -> String {
        let lower = title.lowercased()
        var cleaned = removeBrackets(Array(lower), forward: true)
        if cleaned.count <= 5 {
            cleaned = Array(removeBrackets(Array(lower), forward: false))
        }
        var text = String(cleaned)
        // " - часть 12" and " - глава 12" are chapter references, not titles.
        text = text.replacingOccurrences(
            of: "(- часть|- глава) ?[0-9]*", with: " ", options: .regularExpression)
        let ascii = String(text.unicodeScalars.filter { scalar in
            (scalar.value >= 97 && scalar.value <= 122)
                || (scalar.value >= 48 && scalar.value <= 57)
                || scalar == "-" || scalar == " "
        })
        if ascii.count <= 5 {
            // Keep letters of any script when the ASCII form is too short to search.
            text = String(text.unicodeScalars.filter { scalar in
                CharacterSet.letters.contains(scalar)
                    || (scalar.value >= 48 && scalar.value <= 57)
                    || scalar == "-" || scalar == " "
            })
        } else {
            text = ascii
        }
        text = text.replacingOccurrences(of: " - ", with: " ")
        text = text.replacingOccurrences(of: " +", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func removeBrackets(_ characters: [Character], forward: Bool) -> [Character] {
        let opening: Set<Character> = forward ? ["(", "[", "<", "{"] : [")", "]", ">", "}"]
        let closing: Set<Character> = forward ? [")", "]", ">", "}"] : ["(", "[", "<", "{"]
        var depth = 0
        var result: [Character] = []
        for character in forward ? characters : characters.reversed() {
            if opening.contains(character) {
                depth += 1
            } else if closing.contains(character) {
                if depth > 0 { depth -= 1 }
            } else if depth == 0 {
                if forward {
                    result.append(character)
                } else {
                    result.insert(character, at: 0)
                }
            }
        }
        return result
    }

    private static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}

// MARK: - Migration transfer

/// One target chapter that receives state from the old entry.
struct YKChapterMigration: Equatable, Sendable {
    let chapter: YKChapter
    let isRead: Bool
    let isBookmarked: Bool
}

enum YKMigrationTransfer {
    /// `MigrateMangaUseCase`: match a target chapter by identity (URL) first, then by
    /// chapter number. Every target chapter at or below the highest read chapter becomes
    /// read; a matched chapter also copies its bookmark.
    static func chapterMigrations(current: [YKChapterItem], target: [YKChapter],
                                  flags: YKMigrationFlags) -> [YKChapterMigration] {
        var migrations: [YKChapterMigration] = []
        guard flags.contains(.chapter) else { return migrations }
        let maxRead = current
            .filter { $0.isRead && $0.number >= 0 }
            .map(\.number)
            .max()
        var byNumber: [Double: YKChapterItem] = [:]
        var byID: [String: YKChapterItem] = [:]
        for item in current {
            byID[item.id] = item
            if item.number >= 0 { byNumber[item.number] = item }
        }
        for chapter in target {
            guard chapter.number >= 0 else { continue }
            let match = byID[chapter.id] ?? byNumber[chapter.number]
            let read = maxRead.map { chapter.number <= $0 } ?? false
            let bookmarked = match?.isBookmarked ?? false
            if read || bookmarked || match != nil {
                migrations.append(YKChapterMigration(chapter: chapter, isRead: read, isBookmarked: bookmarked))
            }
        }
        return migrations
    }

    /// The highest chapter number the new entry should be caught up to.
    static func highestReadNumber(current: [YKChapterItem]) -> Double? {
        current.filter { $0.isRead && $0.number >= 0 }.map(\.number).max()
    }

    static func latestChapter(_ chapters: [YKChapter]) -> Double? {
        chapters.map(\.number).filter { $0 >= 0 }.max()
    }

    /// `migration_hide_without_updates`: hide when the target has no newer chapter.
    static func isWithoutUpdates(currentLatest: Double?, targetLatest: Double?) -> Bool {
        (targetLatest ?? 0) <= (currentLatest ?? 0)
    }
}
