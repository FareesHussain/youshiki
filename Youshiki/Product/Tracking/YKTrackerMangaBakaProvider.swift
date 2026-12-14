import Foundation

/// MangaBaka (Mihon id 11). OAuth PKCE S256, public client, reading dates and private tracking.
@MainActor
struct YKTrackerMangaBakaProvider: YKTrackerProvider {
    let kind = YKTrackerID.mangaBaka
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = URL(string: "https://api.mangabaka.org/v1")!
    private static let site = "https://mangabaka.org"

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        if query.hasPrefix("id:"), let id = Int64(query.dropFirst(3).trimmingCharacters(in: .whitespaces)) {
            guard let item = try await series(id) else { return [] }
            return [searchResult(item)]
        }
        guard let url = YKTrackerHTTP.query(
            "https://api.mangabaka.org/v1/series/search",
            [("q", query), ("type_not", "novel")])
        else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the search URL.") }
        let data = try await http.success(kind, url)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let items = (root["data"] as? [[String: Any]]) ?? []
        return items.map { searchResult($0) }
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        if let remote = try await find(track) {
            var merged = track
            merged.title = remote.title
            merged.remoteID = remote.remoteID
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.startDate = remote.startDate
            merged.finishDate = remote.finishDate
            merged.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            if merged.status != kind.completionStatus {
                let isRereading = merged.status == kind.rereadingStatus
                if !isRereading && hasReadChapters { merged.status = kind.readingStatus }
            }
            merged.isPrivate = isPrivate
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 5
        created.score = 0
        created.isPrivate = isPrivate
        try await add(created)
        return created
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        var object: [String: Any] = [
            "state": try Self.state(track.status),
            "is_private": track.isPrivate,
            "progress_chapter": track.lastChapterRead > 0 ? track.lastChapterRead : NSNull(),
            "rating": track.score > 0 ? Int(track.score.rounded()) : NSNull(),
            "start_date": YKTrackerSupport.dateOnly(track.startDate) ?? NSNull(),
            "finish_date": YKTrackerSupport.dateOnly(track.finishDate) ?? NSNull(),
        ]
        if track.lastChapterRead <= 0 { object["progress_chapter"] = NSNull() }
        let body = try YKTrackerHTTP.jsonBody(object)
        let url = Self.api.appendingPathComponent("my/library/\(track.remoteID)")
        _ = try await http.success(
            kind, url, method: "PUT",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let remote = try await find(track) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your MangaBaka library.")
        }
        var result = track
        result.title = remote.title
        result.remoteID = remote.remoteID
        result.status = remote.status
        result.score = remote.score
        result.lastChapterRead = remote.lastChapterRead
        result.startDate = remote.startDate
        result.finishDate = remote.finishDate
        result.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
        result.isPrivate = remote.isPrivate
        return result
    }

    func delete(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        let url = Self.api.appendingPathComponent("my/library/\(track.remoteID)")
        _ = try await http.success(kind, url, method: "DELETE", headers: YKTrackingAuth.authorization(token))
    }

    // MARK: - Remote reads

    private func find(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        let url = Self.api.appendingPathComponent("my/library/\(track.remoteID)")
        let (data, status) = try await http.data(kind, url, headers: YKTrackingAuth.authorization(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the list entry.")
        }
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let entry = root["data"] as? [String: Any],
              let item = try await series(track.remoteID)
        else { return nil }

        var result = YKTrack(
            id: track.id, mangaID: track.mangaID, trackerID: track.trackerID, remoteID: track.remoteID,
            title: Self.title(item), status: Self.status(entry["state"] as? String),
            remoteURL: "\(Self.site)/\(track.remoteID)")
        result.score = YKTrackerSupport.double(entry, "rating") ?? 0
        result.lastChapterRead = YKTrackerSupport.double(entry, "progress_chapter") ?? 0
        result.startDate = YKTrackerSupport.parseDate(entry["start_date"] as? String)
        result.finishDate = YKTrackerSupport.parseDate(entry["finish_date"] as? String)
        result.isPrivate = YKTrackerSupport.bool(entry, "is_private") ?? false
        result.totalChapters = track.totalChapters
        return result
    }

    private func series(_ id: Int64) async throws -> [String: Any]? {
        let token = try await session.validToken()
        let url = Self.api.appendingPathComponent("series/\(id)")
        let (data, status) = try await http.data(kind, url, headers: YKTrackingAuth.authorization(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the series.")
        }
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        return root["data"] as? [String: Any]
    }

    private func add(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        var object: [String: Any] = [
            "is_private": track.isPrivate,
            "state": try Self.state(track.status),
        ]
        if track.lastChapterRead > 0 { object["progress_chapter"] = track.lastChapterRead }
        if track.score > 0 { object["rating"] = Int(track.score.rounded()) }
        if let start = YKTrackerSupport.dateOnly(track.startDate) { object["start_date"] = start }
        if let finish = YKTrackerSupport.dateOnly(track.finishDate) { object["finish_date"] = finish }
        let body = try YKTrackerHTTP.jsonBody(object)
        let url = Self.api.appendingPathComponent("my/library/\(track.remoteID)")
        _ = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
    }

    private func searchResult(_ item: [String: Any]) -> YKTrackSearchResult {
        let id = Int64(YKTrackerSupport.int(item, "id") ?? 0)
        let cover = ((item["cover"] as? [String: Any])?["x250"] as? [String: Any])?["x1"] as? String
        let published = item["published"] as? [String: Any]
        let rating = YKTrackerSupport.double(item, "rating")
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: Self.title(item),
            authors: item["authors"] as? [String] ?? [],
            artists: item["artists"] as? [String] ?? [],
            summary: (item["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            coverURL: cover ?? "",
            totalChapters: 0,
            score: rating.map { ($0 * 100).rounded() / 100 } ?? -1,
            trackingURL: "\(Self.site)/\(id)",
            publishingStatus: item["status"] as? String ?? "",
            publishingType: (item["type"] as? String ?? "").capitalized,
            startDate: published?["start_date"] as? String ?? "")
    }

    private static func title(_ item: [String: Any]) -> String {
        let priorities = ["en", "ja-Latn", "ja", "ko-Latn", "ko", "zh-Latn", "zh"]
        let titles = item["titles"] as? [[String: Any]] ?? []
        for language in priorities {
            let candidates = titles.filter { $0["language"] as? String == language }
            let best = candidates.min { left, right in
                rank(left) < rank(right)
            }
            if let title = best?["title"] as? String, !title.isEmpty { return title }
        }
        if let title = titles.first?["title"] as? String, !title.isEmpty { return title }
        let id = YKTrackerSupport.int(item, "id") ?? 0
        return "MangaBaka \(id)"
    }

    private static func rank(_ title: [String: Any]) -> Int {
        if title["is_primary"] as? Bool == true { return 0 }
        let traits = title["traits"] as? [String] ?? []
        if traits.contains("official") { return 1 }
        if traits.contains("native") { return 2 }
        return 3
    }

    private static func state(_ status: Int) throws -> String {
        switch status {
        case 1: "reading"
        case 2: "completed"
        case 3: "paused"
        case 4: "dropped"
        case 5: "plan_to_read"
        case 6: "rereading"
        case 7: "considering"
        default:
            throw YKTrackingError.invalidResponse(.mangaBaka, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ state: String?) -> Int {
        switch state {
        case "considering": 7
        case "completed": 2
        case "dropped": 4
        case "paused": 3
        case "plan_to_read": 5
        case "rereading": 6
        default: 1
        }
    }
}
