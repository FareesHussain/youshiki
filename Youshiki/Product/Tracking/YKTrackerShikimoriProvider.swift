import Foundation

/// Shikimori (Mihon id 4). OAuth code with an owner-registered client, GraphQL reads and REST v2 writes.
@MainActor
struct YKTrackerShikimoriProvider: YKTrackerProvider {
    let kind = YKTrackerID.shikimori
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://shikimori.io/api"
    private static let endpoint = "https://shikimori.io/api/graphql"

    private static let fragment = """
    fragment MangaFragment on Manga {
      id
      name
      chapters
      kind
      poster { mainUrl }
      score
      url
      status
      airedOn { date }
      description
      personRoles { person { name } rolesEn }
    }
    """

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:"),
           let id = Int(query.dropFirst(3).trimmingCharacters(in: .whitespaces)) {
            let payload = try await graphQL(
                """
                query ($query: String!) {
                  mangas(ids: $query, limit: 1, kind: "!light_novel,!novel") { ...MangaFragment }
                }
                \(Self.fragment)
                """,
                variables: ["query": String(id)], token: token)
            return mangas(payload).compactMap(searchResult)
        }
        let payload = try await graphQL(
            """
            query ($search: String!) {
              mangas(search: $search, limit: 20, kind: "!light_novel,!novel") { ...MangaFragment }
            }
            \(Self.fragment)
            """,
            variables: ["search": query], token: token)
        return mangas(payload).compactMap(searchResult)
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        if let remote = try await find(track) {
            var merged = track
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.libraryID = remote.libraryID
            merged.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            if merged.status != kind.completionStatus {
                let isRereading = merged.status == kind.rereadingStatus
                if !isRereading && hasReadChapters { merged.status = kind.readingStatus }
            }
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 5
        created.score = 0
        return try await add(created)
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        guard let libraryID = track.libraryID else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list entry id is missing.")
        }
        let token = try await session.validToken()
        let body = try YKTrackerHTTP.jsonBody([
            "user_rate": [
                "chapters": Int(track.lastChapterRead),
                "score": Int(track.score),
                "status": try Self.apiStatus(track.status),
            ],
        ])
        guard let url = URL(string: "\(Self.api)/v2/user_rates/\(libraryID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "PUT",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        var result = track
        if let id = YKTrackerSupport.int(object, "id") { result.libraryID = Int64(id) }
        return result
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let remote = try await find(track) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your Shikimori list.")
        }
        var result = track
        result.libraryID = remote.libraryID
        result.status = remote.status
        result.score = remote.score
        result.lastChapterRead = remote.lastChapterRead
        result.totalChapters = remote.totalChapters
        return result
    }

    func delete(_ track: YKTrack) async throws {
        guard let libraryID = track.libraryID else { return }
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/v2/user_rates/\(libraryID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(kind, url, method: "DELETE", headers: YKTrackingAuth.authorization(token))
    }

    private func add(_ track: YKTrack) async throws -> YKTrack {
        guard let userID = Int(await session.username()) else {
            throw YKTrackingError.loginExpired(kind)
        }
        let token = try await session.validToken()
        let body = try YKTrackerHTTP.jsonBody([
            "user_rate": [
                "user_id": userID,
                "target_id": Int(track.remoteID),
                "target_type": "Manga",
                "chapters": Int(track.lastChapterRead),
                "score": Int(track.score),
                "status": try Self.apiStatus(track.status),
            ],
        ])
        guard let url = URL(string: "\(Self.api)/v2/user_rates") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        var result = track
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        if let id = YKTrackerSupport.int(object, "id") { result.libraryID = Int64(id) }
        return result
    }

    private func find(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            query ($remote_id: String!) {
              mangas(ids: $remote_id, limit: 1) {
                id url name chapters
                userRate { id chapters status score }
              }
            }
            """,
            variables: ["remote_id": String(track.remoteID)], token: token)
        guard let object = mangas(payload).first,
              let userRate = object["userRate"] as? [String: Any],
              let libraryID = YKTrackerSupport.int(userRate, "id") else { return nil }
        var remote = track
        remote.title = object["name"] as? String ?? track.title
        remote.totalChapters = YKTrackerSupport.int(object, "chapters") ?? 0
        remote.libraryID = Int64(libraryID)
        remote.lastChapterRead = YKTrackerSupport.double(userRate, "chapters") ?? 0
        remote.score = Double(YKTrackerSupport.int(userRate, "score") ?? 0)
        remote.status = Self.status(userRate["status"] as? String)
        if let url = object["url"] as? String { remote.remoteURL = url }
        return remote
    }

    private func mangas(_ payload: [String: Any]) -> [[String: Any]] {
        (payload["mangas"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult? {
        guard let id = YKTrackerSupport.int(object, "id") else { return nil }
        let roles = object["personRoles"] as? [[String: Any]] ?? []
        func names(role: String) -> [String] {
            roles.compactMap { entry in
                let rolesEn = entry["rolesEn"] as? [String] ?? []
                guard rolesEn.contains(role), let person = entry["person"] as? [String: Any] else { return nil }
                return person["name"] as? String
            }
        }
        let score = YKTrackerSupport.double(object, "score") ?? 0
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: Int64(id),
            title: object["name"] as? String ?? "",
            authors: names(role: "Story"),
            artists: names(role: "Art"),
            summary: object["description"] as? String ?? "",
            coverURL: (object["poster"] as? [String: Any])?["mainUrl"] as? String ?? "",
            totalChapters: YKTrackerSupport.int(object, "chapters") ?? 0,
            score: score > 0 ? score : -1,
            trackingURL: object["url"] as? String ?? "https://shikimori.io/mangas/\(id)",
            publishingStatus: Self.publishingStatus(object["status"] as? String),
            publishingType: Self.publishingKind(object["kind"] as? String),
            startDate: (object["airedOn"] as? [String: Any])?["date"] as? String ?? "")
    }

    private func graphQL(
        _ query: String, variables: [String: Any], token: YKTrackerToken
    ) async throws -> [String: Any] {
        try await YKTrackingAuth.graphQL(
            kind: kind, url: Self.endpoint, query: query, variables: variables, token: token, http: http)
    }

    private static func apiStatus(_ status: Int) throws -> String {
        switch status {
        case 1: "watching"
        case 2: "completed"
        case 3: "on_hold"
        case 4: "dropped"
        case 5: "planned"
        case 6: "rewatching"
        default: throw YKTrackingError.invalidResponse(.shikimori, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ text: String?) -> Int {
        switch text {
        case "completed": 2
        case "on_hold": 3
        case "dropped": 4
        case "planned": 5
        case "rewatching": 6
        default: 1
        }
    }

    private static func publishingStatus(_ text: String?) -> String {
        switch text {
        case "anons": "Planned"
        case "ongoing": "Ongoing"
        case "released": "Released"
        case "paused": "Paused"
        case "discontinued": "Discontinued"
        default: ""
        }
    }

    private static func publishingKind(_ text: String?) -> String {
        switch text {
        case "manga": "Manga"
        case "manhwa": "Manhwa"
        case "manhua": "Manhua"
        case "one_shot": "Oneshot"
        case "doujin": "Doujin"
        default: ""
        }
    }
}
