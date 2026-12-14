import Foundation

// MARK: - Fields

/// Mihon `MangaField` v0.21.2.
enum YKLibraryMangaField: String, CaseIterable, Sendable {
    case title
    case author
    case artist
    case description
    case genre
    case source
    case notes
    case language
    case sourceID = "source_id"

    var aliases: [String] {
        switch self {
        case .title: ["title"]
        case .author: ["author"]
        case .artist: ["artist"]
        case .description: ["description", "desc"]
        case .genre: ["genre", "tag"]
        case .source: ["source", "src"]
        case .notes: ["notes", "note"]
        case .language: ["language", "lang"]
        case .sourceID: ["source_id", "sourceid", "src_id", "srcid"]
        }
    }

    static func from(_ name: String) -> YKLibraryMangaField? {
        let lower = name.lowercased()
        return allCases.first { $0.aliases.contains(lower) }
    }
}

/// Mihon `ComparisonField`.
enum YKLibraryComparisonField: String, CaseIterable, Sendable {
    case id
    case added
    case fetchInterval = "fetchinterval"
    case nextUpdate = "nextupdate"
    case unread
    case read
    case total

    var aliases: [String] {
        switch self {
        case .id: ["id"]
        case .added: ["added"]
        case .fetchInterval: ["fetchinterval", "fi"]
        case .nextUpdate: ["nextupdate", "nu"]
        case .unread: ["unread"]
        case .read: ["read"]
        case .total: ["total"]
        }
    }

    static func from(_ name: String) -> YKLibraryComparisonField? {
        let lower = name.lowercased()
        return allCases.first { $0.aliases.contains(lower) }
    }
}

enum YKLibraryComparator: String, CaseIterable, Sendable {
    case greaterOrEqual = ">="
    case lessOrEqual = "<="
    case greater = ">"
    case less = "<"
    case equal = "="

    func apply<T: Comparable>(_ left: T, _ right: T) -> Bool {
        switch self {
        case .greaterOrEqual: left >= right
        case .lessOrEqual: left <= right
        case .greater: left > right
        case .less: left < right
        case .equal: left == right
        }
    }
}

// MARK: - Tokens

/// Exact port of Mihon `LibrarySearchLexer.Token`.
enum YKLibrarySearchToken: Equatable, Sendable {
    case leftParen
    case rightParen
    case and
    case or
    case not
    case comparison(field: String, comparator: String, value: String)
    case field(name: String, value: String)
    case general(String)
}

enum YKLibrarySearchLexer {
    /// The v0.21.2 pattern, in the same alternative order. Kotlin `COMMENTS` mode
    /// only removed the whitespace and the `#` lines of the source pattern.
    private static let pattern = #"(\()|(\))|(-(?![\s,]))|(\|\|)|(&&)|([a-zA-Z_][a-zA-Z0-9_]*)(>=|<=|>|<|=)(?:"([^"]*)"|'([^']*)'|([^\s,()]+))|([a-zA-Z_][a-zA-Z0-9_]*):(?:"([^"]*)"|'([^']*)'|([^\s,()]+))|(?:"([^"]*)"|'([^']*)'|([^\s,()]+))|([\s,]+)"#

    static func tokenize(_ input: String) -> [YKLibrarySearchToken] {
        guard !input.isEmpty else { return [] }
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(pattern: pattern)
        } catch {
            preconditionFailure("The library search pattern is invalid: \(error)")
        }
        let text = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: text.length))
        var tokens: [YKLibrarySearchToken] = []
        tokens.reserveCapacity(matches.count)

        func group(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            let range = match.range(at: index)
            guard range.location != NSNotFound else { return nil }
            return text.substring(with: range)
        }

        for match in matches {
            if group(match, 18) != nil { continue }               // Separator
            if group(match, 5) != nil { tokens.append(.and); continue }
            if group(match, 4) != nil { tokens.append(.or); continue }
            if group(match, 3) != nil { tokens.append(.not); continue }
            if group(match, 1) != nil { tokens.append(.leftParen); continue }
            if group(match, 2) != nil { tokens.append(.rightParen); continue }

            if let field = group(match, 6) {
                tokens.append(.comparison(
                    field: field,
                    comparator: group(match, 7) ?? "",
                    value: group(match, 8) ?? group(match, 9) ?? group(match, 10) ?? ""))
                continue
            }
            if let field = group(match, 11) {
                tokens.append(.field(
                    name: field,
                    value: group(match, 12) ?? group(match, 13) ?? group(match, 14) ?? ""))
                continue
            }
            let value = group(match, 15) ?? group(match, 16) ?? group(match, 17) ?? ""
            tokens.append(.general(value))
        }
        return tokens
    }
}

// MARK: - AST

indirect enum YKLibraryQueryNode: Equatable, Sendable {
    case and([YKLibraryQueryNode])
    case or([YKLibraryQueryNode])
    case not(YKLibraryQueryNode)
    case empty
    case general(value: String, negated: Bool)
    case field(YKLibraryMangaField, value: String, negated: Bool)
    case comparison(YKLibraryComparisonField, value: String, comparator: YKLibraryComparator, negated: Bool)

    var negatedDescription: String? {
        switch self {
        case .general(let value, let negated): "\(negated ? "-" : "")\(value)"
        case .field(let field, let value, let negated): "\(negated ? "-" : "")\(field.rawValue):\(value)"
        case .comparison(let field, let value, let comparator, let negated):
            "\(negated ? "-" : "")\(field.rawValue)\(comparator.rawValue)\(value)"
        default: nil
        }
    }
}

/// Exact port of Mihon `LibrarySearchParser`.
struct YKLibrarySearchParser {
    private let tokens: [YKLibrarySearchToken]
    private var index = 0

    init(tokens: [YKLibrarySearchToken]) {
        self.tokens = tokens
    }

    private func peek() -> YKLibrarySearchToken? {
        tokens.indices.contains(index) ? tokens[index] : nil
    }

    private mutating func advance() -> YKLibrarySearchToken? {
        guard tokens.indices.contains(index) else { return nil }
        defer { index += 1 }
        return tokens[index]
    }

    mutating func parse() -> YKLibraryQueryNode {
        if tokens.isEmpty { return .and([]) }
        return parseOr()
    }

    private mutating func parseOr() -> YKLibraryQueryNode {
        var nodes: [YKLibraryQueryNode] = [parseAnd()]
        while peek() == .or {
            _ = advance()
            nodes.append(parseAnd())
        }
        return nodes.count == 1 ? nodes[0] : .or(nodes)
    }

    private mutating func parseAnd() -> YKLibraryQueryNode {
        var nodes: [YKLibraryQueryNode] = []
        while index < tokens.count, peek() != .or, peek() != .rightParen {
            if peek() == .and { _ = advance() }
            nodes.append(parseTerm())
        }
        let filtered = nodes.filter { $0 != .empty }
        if filtered.isEmpty { return .empty }
        return filtered.count == 1 ? filtered[0] : .and(filtered)
    }

    private mutating func parseTerm() -> YKLibraryQueryNode {
        var negated = false
        while peek() == .not {
            _ = advance()
            negated = !negated
        }
        if peek() == .leftParen {
            _ = advance()
            let subTree = parseOr()
            if peek() == .rightParen { _ = advance() }
            return negated ? .not(subTree) : subTree
        }
        guard let token = advance() else { return .empty }
        switch token {
        case .general(let value):
            return .general(value: value, negated: negated)
        case .field(let name, let value):
            if let field = YKLibraryMangaField.from(name) {
                return .field(field, value: value, negated: negated)
            }
            return .general(value: "\(name):\(value)", negated: negated)
        case .comparison(let name, let comparator, let value):
            if let field = YKLibraryComparisonField.from(name),
               let parsedComparator = YKLibraryComparator(rawValue: comparator) {
                return .comparison(field, value: value, comparator: parsedComparator, negated: negated)
            }
            return .general(value: "\(name)\(comparator)\(value)", negated: negated)
        default:
            return .empty
        }
    }
}

// MARK: - Entry point

enum YKLibraryQuery {
    static func node(for query: String) -> YKLibraryQueryNode {
        var parser = YKLibrarySearchParser(tokens: YKLibrarySearchLexer.tokenize(query))
        return parser.parse()
    }

    static func matches(_ item: YKLibraryItem, query: String) -> Bool {
        node(for: query).matches(item)
    }
}

// MARK: - Evaluation

extension YKLibraryQueryNode {
    func matches(_ item: YKLibraryItem) -> Bool {
        switch self {
        case .and(let children):
            return children.allSatisfy { $0.matches(item) }
        case .or(let children):
            return children.contains { $0.matches(item) }
        case .not(let child):
            return !child.matches(item)
        case .empty:
            return true
        case .general(let value, let negated):
            let match = general(value, item)
            return negated ? !match : match
        case .field(let field, let value, let negated):
            let match = self.field(field, value, item)
            return negated ? !match : match
        case .comparison(let field, let value, let comparator, let negated):
            let match = self.comparison(field, value, comparator, item) ?? false
            return negated ? !match : match
        }
    }

    private func contains(_ text: String?, _ value: String) -> Bool {
        text?.range(of: value, options: .caseInsensitive) != nil
    }

    private func general(_ value: String, _ item: YKLibraryItem) -> Bool {
        // A bare term searches the title. Every other field needs its own prefix
        // (`author:`, `artist:`, `description:`, `genre:`, `source:`, `notes:`).
        // Matching those fields unasked makes a title search return series whose
        // description happens to hold the word, which reads as an unfiltered grid.
        contains(item.title, value)
    }

    private func sourceMatches(_ value: String, _ item: YKLibraryItem) -> Bool {
        if item.sourceName.range(of: value, options: .caseInsensitive) != nil { return true }
        return item.isLocal && value.caseInsensitiveCompare("local") == .orderedSame
    }

    private func field(_ field: YKLibraryMangaField, _ value: String, _ item: YKLibraryItem) -> Bool {
        switch field {
        case .genre:
            if value.isEmpty { return item.genres.isEmpty }
            return item.genres.contains { $0.range(of: value, options: .caseInsensitive) != nil }
        case .source:
            if value.isEmpty { return item.sourceName.isEmpty }
            return sourceMatches(value, item)
        case .sourceID:
            guard let wanted = Int64(value), let actual = Int64(item.stableSourceID) else { return false }
            return wanted == actual
        case .title:
            return value.isEmpty ? item.title.isEmpty : contains(item.title, value)
        case .author:
            return value.isEmpty ? (item.author?.isEmpty ?? true) : contains(item.author, value)
        case .artist:
            return value.isEmpty ? (item.artist?.isEmpty ?? true) : contains(item.artist, value)
        case .description:
            return value.isEmpty ? (item.descriptionText?.isEmpty ?? true) : contains(item.descriptionText, value)
        case .notes:
            return value.isEmpty ? item.notes.isEmpty : contains(item.notes, value)
        case .language:
            return value.isEmpty ? item.sourceLanguage.isEmpty : contains(item.sourceLanguage, value)
        }
    }

    private func comparison(
        _ field: YKLibraryComparisonField, _ value: String,
        _ comparator: YKLibraryComparator, _ item: YKLibraryItem
    ) -> Bool? {
        func compareDates(_ date: Date?) -> Bool? {
            guard let date, let wanted = YKLibraryDate.isoDay(value) else { return nil }
            let actual = YKLibraryDate.day(date)
            return comparator.apply(actual, wanted)
        }

        switch field {
        case .id:
            return Int64(value).map { comparator.apply(item.queryID, $0) }
        case .added:
            return compareDates(item.addedAt)
        case .fetchInterval:
            guard let wanted = Int(value) else { return nil }
            let actual = item.fetchInterval == Int.min ? Int.max : abs(item.fetchInterval)
            return comparator.apply(actual, wanted)
        case .nextUpdate:
            return compareDates(item.nextUpdateAt)
        case .unread:
            return Int64(value).map { comparator.apply(Int64(item.unreadCount), $0) }
        case .read:
            return Int64(value).map { comparator.apply(Int64(item.readCount), $0) }
        case .total:
            return Int64(value).map { comparator.apply(Int64(item.totalChapters), $0) }
        }
    }
}

// MARK: - Dates

enum YKLibraryDate {
    /// `LocalDate.parse`: `yyyy-MM-dd`, strict digits, valid calendar day.
    static func isoDay(_ text: String, calendar: Calendar = .current) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return calendar.startOfDay(for: date)
    }

    static func day(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }
}
