import Foundation

/// Bangumi (Mihon id 5). OAuth code with an owner-registered client, REST v0,
/// private tracking, no reading dates.
@MainActor
struct YKTrackerBangumiProvider: YKTrackerProvider {
    let kind = YKTrackerID.bangumi
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://api.bgm.tv"

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:"),
           let id = Int(query.dropFirst(3).trimmingCharacters(in: .whitespaces)) {
            return try await details(id, token: token).map { [$0] } ?? []
        }
        let body = try YKTrackerHTTP.jsonBody([
            "keyword": query,
            "sort": "match",
            "filter": ["type": [1]],
        ])
        guard let url = URL(string: "\(Self.api)/v0/search/subjects?limit=20") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The search URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let items = (root["data"] as? [[String: Any]]) ?? []
        return items.compactMap { item in
            let platform = item["platform"] as? String
            guard platform == nil || platform == "漫画" else { return nil }
            return searchResult(item)
        }
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        if let remote = try await status(track) {
            var merged = track
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            if merged.status != kind.completionStatus {
                merged.status = hasReadChapters ? kind.readingStatus : remote.status
            }
            merged.isPrivate = isPrivate
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 1
        created.score = 0
        created.isPrivate = isPrivate
        return try await add(created)
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let body = try Self.collectionBody(track)
        guard let url = URL(string: "\(Self.api)/v0/users/-/collections/\(track.remoteID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The collection URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "PATCH",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let remote = try await status(track) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your Bangumi collection.")
        }
        var result = track
        result.status = remote.status
        result.score = remote.score
        result.lastChapterRead = remote.lastChapterRead
        result.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
        return result
    }

    private func add(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let body = try Self.collectionBody(track)
        guard let url = URL(string: "\(Self.api)/v0/users/-/collections/\(track.remoteID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The collection URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        return track
    }

    private func status(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        let username = await session.username()
        guard !username.isEmpty else { throw YKTrackingError.loginExpired(kind) }
        guard let url = URL(string: "\(Self.api)/v0/users/\(username)/collections/\(track.remoteID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The collection URL is invalid.")
        }
        let (data, status) = try await http.data(kind, url, headers: YKTrackingAuth.authorization(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the collection.")
        }
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let type = YKTrackerSupport.int(object, "type") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The collection has no status.")
        }
        var remote = track
        remote.status = Self.status(type)
        remote.score = Double(YKTrackerSupport.int(object, "rate") ?? 0)
        remote.lastChapterRead = YKTrackerSupport.double(object, "ep_status") ?? 0
        remote.totalChapters = YKTrackerSupport.int(object["subject"] as? [String: Any] ?? [:], "eps") ?? 0
        return remote
    }

    private func details(_ id: Int, token: YKTrackerToken) async throws -> YKTrackSearchResult? {
        guard let url = URL(string: "\(Self.api)/v0/subjects/\(id)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The subject URL is invalid.")
        }
        let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let platform = object["platform"] as? String
        guard platform == nil || platform == "漫画" else { return nil }
        return searchResult(object)
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult {
        let id = Int64(YKTrackerSupport.int(object, "id") ?? 0)
        let name = object["name"] as? String ?? ""
        let nameCN = object["name_cn"] as? String ?? ""
        let summary = object["summary"] as? String ?? ""
        let rated = YKTrackerSupport.double(object["rating"] as? [String: Any] ?? [:], "score")
        let authors: String
        if nameCN.isEmpty {
            authors = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            authors = "作品原名：\(name)\n" + summary.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: nameCN.isEmpty ? name : nameCN,
            summary: authors,
            coverURL: (object["images"] as? [String: Any])?["common"] as? String ?? "",
            totalChapters: YKTrackerSupport.int(object, "eps") ?? 0,
            score: rated ?? -1,
            trackingURL: "https://bangumi.tv/subject/\(id)",
            startDate: object["date"] as? String ?? "")
    }

    private static func collectionBody(_ track: YKTrack) throws -> Data {
        try YKTrackerHTTP.jsonBody([
            "type": try apiStatus(track.status),
            "rate": min(max(Int(track.score), 0), 10),
            "ep_status": Int(track.lastChapterRead),
            "private": track.isPrivate,
        ])
    }

    private static func apiStatus(_ status: Int) throws -> Int {
        switch status {
        case 1: 1
        case 2: 2
        case 3: 3
        case 4: 4
        case 5: 5
        default: throw YKTrackingError.invalidResponse(.bangumi, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ type: Int) -> Int {
        switch type {
        case 1: 1
        case 2: 2
        case 3: 3
        case 4: 4
        case 5: 5
        default: 1
        }
    }
}
