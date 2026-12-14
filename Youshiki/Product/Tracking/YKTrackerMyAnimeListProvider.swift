import Foundation

/// MyAnimeList (Mihon id 1). OAuth PKCE with the public client, reading dates, no private tracking.
@MainActor
struct YKTrackerMyAnimeListProvider: YKTrackerProvider {
    let kind = YKTrackerID.myAnimeList
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://api.myanimelist.net/v2"
    private static let fields =
        "id,title,synopsis,num_chapters,mean,main_picture,status,media_type,start_date,authors{first_name,last_name}"

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:"),
           let id = Int(query.dropFirst(3).trimmingCharacters(in: .whitespaces)) {
            let url = try url("/manga/\(id)", [("fields", Self.fields)])
            let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
            return [searchResult(YKTrackerHTTP.parseJSONObject(data) ?? [:])]
        }
        if query.hasPrefix("my:") {
            return try await listSearch(String(query.dropFirst(3)), token: token)
        }
        guard let url = YKTrackerHTTP.query(
            "\(Self.api)/manga",
            [("q", String(query.prefix(64))), ("nsfw", "true"), ("fields", Self.fields)])
        else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the search URL.") }
        let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let nodes = (root["data"] as? [[String: Any]]) ?? []
        return nodes.compactMap { entry in
            guard let node = entry["node"] as? [String: Any] else { return nil }
            let mediaType = node["media_type"] as? String ?? ""
            return mediaType.contains("novel") ? nil : searchResult(node)
        }
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        if let remote = try await find(track) {
            var merged = track
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.startDate = remote.startDate
            merged.finishDate = remote.finishDate
            merged.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            merged.remoteID = remote.remoteID
            if merged.status != kind.completionStatus {
                let isRereading = merged.status == kind.rereadingStatus
                if !isRereading && hasReadChapters { merged.status = kind.readingStatus }
            }
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 6
        created.score = 0
        return try await update(created)
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let fields: [String: String] = [
            "status": try Self.status(track.status),
            "is_rereading": String(track.status == kind.rereadingStatus),
            "score": String(Int(track.score)),
            "num_chapters_read": String(Int(track.lastChapterRead)),
            "start_date": YKTrackerSupport.dateOnly(track.startDate) ?? "",
            "finish_date": YKTrackerSupport.dateOnly(track.finishDate) ?? "",
        ]
        let body = YKTrackerHTTP.formBody(fields)
        guard let url = URL(string: "\(Self.api)/manga/\(track.remoteID)/my_list_status") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "PUT",
            headers: YKTrackingAuth.authorization(token).merging(
                ["Content-Type": "application/x-www-form-urlencoded"]) { $1 },
            body: body)
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        var result = track
        apply(object, to: &result)
        return result
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        if let remote = try await find(track) {
            var result = track
            result.status = remote.status
            result.score = remote.score
            result.lastChapterRead = remote.lastChapterRead
            result.startDate = remote.startDate
            result.finishDate = remote.finishDate
            result.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            return result
        }
        return try await update(track)
    }

    func delete(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/manga/\(track.remoteID)/my_list_status") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(kind, url, method: "DELETE", headers: YKTrackingAuth.authorization(token))
    }

    private func find(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        let url = try url(
            "/manga/\(track.remoteID)",
            [("fields", "num_chapters,my_list_status{start_date,finish_date}")])
        let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let status = object["my_list_status"] as? [String: Any] else { return nil }
        var result = track
        result.totalChapters = YKTrackerSupport.int(object, "num_chapters") ?? track.totalChapters
        apply(status, to: &result)
        return result
    }

    private func apply(_ object: [String: Any], to track: inout YKTrack) {
        let isRereading = object["is_rereading"] as? Bool ?? false
        track.status = isRereading ? kind.rereadingStatus! : Self.status(object["status"] as? String)
        track.lastChapterRead = YKTrackerSupport.double(object, "num_chapters_read") ?? 0
        track.score = Double(YKTrackerSupport.int(object, "score") ?? 0)
        if let start = object["start_date"] as? String { track.startDate = YKTrackerSupport.parseDate(start) }
        if let finish = object["finish_date"] as? String { track.finishDate = YKTrackerSupport.parseDate(finish) }
    }

    private func listSearch(_ searchQuery: String, token: YKTrackerToken) async throws -> [YKTrackSearchResult] {
        var results: [YKTrackSearchResult] = []
        var offset = 0
        for _ in 0..<YKTrackingPolicy.maximumListPages {
            var query: [(String, String)] = [("fields", Self.fields), ("limit", "250")]
            if offset > 0 { query.append(("offset", String(offset))) }
            guard let url = YKTrackerHTTP.query("\(Self.api)/users/@me/mangalist", query)
            else { throw YKTrackingError.invalidResponse(kind, detail: "Cannot build the list URL.") }
            let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
            let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
            let nodes = (root["data"] as? [[String: Any]]) ?? []
            for entry in nodes {
                guard let node = entry["node"] as? [String: Any] else { continue }
                let title = node["title"] as? String ?? ""
                if title.localizedCaseInsensitiveContains(searchQuery) { results.append(searchResult(node)) }
            }
            let next = (root["paging"] as? [String: Any])?["next"] as? String
            guard let next, !next.isEmpty else { break }
            offset += 250
        }
        return results
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult {
        let id = Int64(YKTrackerSupport.int(object, "id") ?? 0)
        let covers = object["main_picture"] as? [String: Any]
        let authors = (object["authors"] as? [[String: Any]]) ?? []
        func names(role: String) -> [String] {
            authors.compactMap { entry in
                let roleText = entry["role"] as? String ?? ""
                guard roleText.contains(role), let node = entry["node"] as? [String: Any] else { return nil }
                let first = node["first_name"] as? String ?? ""
                let last = node["last_name"] as? String ?? ""
                let name = (first + " " + last).trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : name
            }
        }
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: object["title"] as? String ?? "",
            authors: names(role: "Story"),
            artists: names(role: "Art"),
            summary: object["synopsis"] as? String ?? "",
            coverURL: covers?["large"] as? String ?? "",
            totalChapters: YKTrackerSupport.int(object, "num_chapters") ?? 0,
            score: YKTrackerSupport.double(object, "mean") ?? -1,
            trackingURL: "https://myanimelist.net/manga/\(id)",
            publishingStatus: (object["status"] as? String ?? "").replacingOccurrences(of: "_", with: " "),
            publishingType: (object["media_type"] as? String ?? "").replacingOccurrences(of: "_", with: " "),
            startDate: object["start_date"] as? String ?? "")
    }

    private func url(_ path: String, _ query: [(String, String)]) throws -> URL {
        guard let value = YKTrackerHTTP.query(Self.api + path, query) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The request URL is invalid.")
        }
        return value
    }

    private static func status(_ text: String?) -> Int {
        switch text {
        case "completed": 2
        case "on_hold": 3
        case "dropped": 4
        case "plan_to_read": 6
        default: 1
        }
    }

    private static func status(_ value: Int) throws -> String {
        switch value {
        case 1, 7: "reading"
        case 2: "completed"
        case 3: "on_hold"
        case 4: "dropped"
        case 6: "plan_to_read"
        default: throw YKTrackingError.invalidResponse(.myAnimeList, detail: "Unknown status \(value).")
        }
    }
}
