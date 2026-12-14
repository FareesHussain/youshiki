import Foundation

@MainActor
protocol YKTrackerProvider: Sendable {
    var kind: YKTrackerID { get }
    func search(_ query: String) async throws -> [YKTrackSearchResult]
    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack
    func update(_ track: YKTrack) async throws -> YKTrack
    func refresh(_ track: YKTrack) async throws -> YKTrack
    func delete(_ track: YKTrack) async throws
    /// Username/password providers only. Stored tokens live in Keychain, never the password.
    func passwordLogin(username: String, password: String) async throws -> YKTrackerLoginResult
    /// Enhanced services only: the real server entry for a manga from the accepted source.
    func match(_ manga: YKManga) async throws -> YKTrack?
    /// Enhanced services only: a real authenticated check of the configured server.
    func verifyConnection() async throws
}

@MainActor
extension YKTrackerProvider {
    func delete(_ track: YKTrack) async throws {
        throw YKTrackingError.configurationRequired(kind, detail: "This tracker cannot remove a remote entry.")
    }

    func passwordLogin(username: String, password: String) async throws -> YKTrackerLoginResult {
        throw YKTrackingError.configurationRequired(kind, detail: "This tracker does not use a password login.")
    }

    func match(_ manga: YKManga) async throws -> YKTrack? { nil }

    func verifyConnection() async throws {}
}

@MainActor
enum YKTrackerRegistry {
    static func provider(
        kind: YKTrackerID, session: YKTrackerSession, http: YKTrackerHTTP = .init(),
        sources: [YKSource] = []
    ) -> any YKTrackerProvider {
        switch kind {
        case .mangaBaka: YKTrackerMangaBakaProvider(session: session, http: http)
        case .myAnimeList: YKTrackerMyAnimeListProvider(session: session, http: http)
        case .aniList: YKTrackerAniListProvider(session: session, http: http)
        case .kitsu: YKTrackerKitsuProvider(session: session, http: http)
        case .shikimori: YKTrackerShikimoriProvider(session: session, http: http)
        case .bangumi: YKTrackerBangumiProvider(session: session, http: http)
        case .mangaUpdates: YKTrackerMangaUpdatesProvider(session: session, http: http)
        case .hikka: YKTrackerHikkaProvider(session: session, http: http)
        case .comick: YKTrackerComickProvider(session: session, http: http)
        case .komga: YKTrackerKomgaProvider(sources: sources)
        case .kavita: YKTrackerKavitaProvider(session: session, http: http, sources: sources)
        case .suwayomi: YKTrackerSuwayomiProvider(sources: sources)
        }
    }
}

enum YKTrackerSupport {
    static func dateOnly(_ date: Date?, calendar: Calendar = .current) -> String? {
        guard let date else { return nil }
        var calendar = calendar
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Provider date strings can be full ISO 8601; Mihon keeps the date part at local start of day.
    static func parseDate(_ text: String?, calendar: Calendar = .current) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let datePart = String(text.prefix(while: { $0 != "T" && $0 != " " }))
        let parts = datePart.split(separator: "-")
        if parts.count == 3,
           let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
           let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
            return calendar.startOfDay(for: date)
        }
        if parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]),
           let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
            return calendar.startOfDay(for: date)
        }
        if parts.count == 1, let year = Int(parts[0]),
           let date = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) {
            return calendar.startOfDay(for: date)
        }
        return nil
    }

    static func isoDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func htmlDecoded(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    static func string(_ object: [String: Any], _ key: String) -> String? {
        if let value = object[key] as? String { return value }
        return nil
    }

    static func int(_ object: [String: Any], _ key: String) -> Int? {
        if let value = object[key] as? Int { return value }
        if let value = object[key] as? Double { return Int(value) }
        if let value = object[key] as? String { return Int(value) }
        return nil
    }

    static func double(_ object: [String: Any], _ key: String) -> Double? {
        if let value = object[key] as? Double { return value }
        if let value = object[key] as? Int { return Double(value) }
        if let value = object[key] as? String { return Double(value) }
        return nil
    }

    static func bool(_ object: [String: Any], _ key: String) -> Bool? {
        object[key] as? Bool
    }

    static func add(_ track: YKTrack, to object: inout [String: Any], progress: Bool = true) {
        if progress, track.lastChapterRead > 0 {
            object["progress"] = track.lastChapterRead
        }
    }

    /// The latest continuously read recognized chapter number, as AddTracks uses on bind.
    static func latestContinuousRead(chapters: [YKChapter], state: YKReadingState) -> Double? {
        let ordered = chapters
            .filter { $0.number >= 0 }
            .sorted { $0.number < $1.number }
        var latest: Double?
        for chapter in ordered {
            guard state.progress[chapter.id]?.isRead == true else { break }
            latest = chapter.number
        }
        return latest
    }

    static func hasReadChapter(chapters: [YKChapter], state: YKReadingState) -> Bool {
        chapters.contains { state.progress[$0.id]?.isRead == true }
    }
}
