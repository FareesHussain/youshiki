import Foundation

/// MangaUpdates (Mihon id 7). Username/password login, no reading dates, no private tracking.
@MainActor
struct YKTrackerMangaUpdatesProvider: YKTrackerProvider {
    let kind = YKTrackerID.mangaUpdates
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://api.mangaupdates.com"

    func passwordLogin(username: String, password: String) async throws -> YKTrackerLoginResult {
        let body = try YKTrackerHTTP.jsonBody(["username": username, "password": password])
        guard let url = URL(string: "\(Self.api)/v1/account/login") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The login URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "PUT", headers: ["Content-Type": "application/json"], body: body)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let context = root["context"] as? [String: Any],
              let sessionToken = context["session_token"] as? String, !sessionToken.isEmpty
        else { throw YKTrackingError.oauthRejected(kind, detail: "No session token was returned.") }
        let uid = YKTrackerSupport.int(context, "uid") ?? 0
        let token = YKTrackerToken(accessToken: sessionToken, refreshToken: nil, expiresAt: nil)
        let name = try await currentUser(token: token)
        return .init(token: token, displayName: name, accountID: String(uid))
    }

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        if query.hasPrefix("id:") {
            guard let id = try? Self.seriesID(String(query.dropFirst(3))) else { return [] }
            if let record = try await details(id) { return [searchResult(record)] }
            return []
        }
        let body = try YKTrackerHTTP.jsonBody([
            "search": query,
            "filter_types": ["drama cd", "novel"],
        ])
        guard let url = URL(string: "\(Self.api)/v1/series/search") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The search URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "POST", headers: ["Content-Type": "application/json"], body: body)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let results = (root["results"] as? [[String: Any]]) ?? []
        return results.compactMap { item in
            guard let record = item["record"] as? [String: Any] else { return nil }
            return searchResult(record)
        }
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        do {
            return try await listEntry(track)
        } catch {
            var created = track
            created.score = 0
            created.status = hasReadChapters ? kind.readingStatus : 1
            created.lastChapterRead = 1
            try await add(created)
            return created
        }
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let entries: [[String: Any]] = [
            [
                "series": ["id": track.remoteID],
                "list_id": track.status,
                "status": ["chapter": Int(track.lastChapterRead)],
            ],
        ]
        let body = try JSONSerialization.data(withJSONObject: entries)
        guard let url = URL(string: "\(Self.api)/v1/lists/series/update") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        try await updateRating(track, token: token)
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        try await listEntry(track)
    }

    func delete(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        let body = try JSONSerialization.data(withJSONObject: [track.remoteID])
        guard let url = URL(string: "\(Self.api)/v1/lists/series/delete") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
    }

    private func listEntry(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/v1/lists/series/\(track.remoteID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        var result = track
        result.status = YKTrackerSupport.int(object, "list_id") ?? kind.readingStatus
        result.lastChapterRead = YKTrackerSupport.double(object["status"] as? [String: Any] ?? [:], "chapter") ?? 0
        result.score = (try await rating(track, token: token)) ?? 0
        if let series = object["series"] as? [String: Any], let title = series["title"] as? String, !title.isEmpty {
            result.title = YKTrackerSupport.htmlDecoded(title)
        }
        return result
    }

    private func add(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        let body = try JSONSerialization.data(withJSONObject: [
            ["series": ["id": track.remoteID], "list_id": track.status],
        ])
        guard let url = URL(string: "\(Self.api)/v1/lists/series") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "POST",
            headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
    }

    private func rating(_ track: YKTrack, token: YKTrackerToken) async throws -> Double? {
        guard let url = URL(string: "\(Self.api)/v1/series/\(track.remoteID)/rating") else { return nil }
        guard let data = try? await http.success(kind, url, headers: YKTrackingAuth.authorization(token)) else {
            return nil
        }
        return YKTrackerSupport.double(YKTrackerHTTP.parseJSONObject(data) ?? [:], "rating")
    }

    private func updateRating(_ track: YKTrack, token: YKTrackerToken) async throws {
        guard track.score >= 0 else { return }
        guard let url = URL(string: "\(Self.api)/v1/series/\(track.remoteID)/rating") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The rating URL is invalid.")
        }
        if track.score > 0 {
            let body = try YKTrackerHTTP.jsonBody(["rating": track.score])
            _ = try await http.success(
                kind, url, method: "PUT",
                headers: YKTrackingAuth.authorization(token).merging(["Content-Type": "application/json"]) { $1 },
                body: body)
        } else {
            _ = try await http.success(kind, url, method: "DELETE", headers: YKTrackingAuth.authorization(token))
        }
    }

    private func details(_ id: Int64) async throws -> [String: Any]? {
        guard let url = URL(string: "\(Self.api)/v1/series/\(id)") else { return nil }
        let (data, status) = try await http.data(kind, url)
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the series.")
        }
        return YKTrackerHTTP.parseJSONObject(data)
    }

    private func currentUser(token: YKTrackerToken) async throws -> String {
        guard let url = URL(string: "\(Self.api)/v1/account/profile") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The profile URL is invalid.")
        }
        let data = try await http.success(kind, url, headers: YKTrackingAuth.authorization(token))
        guard let username = YKTrackerHTTP.parseJSONObject(data)?["username"] as? String, !username.isEmpty else {
            throw YKTrackingError.invalidResponse(kind, detail: "No user name was returned.")
        }
        return username
    }

    private func searchResult(_ record: [String: Any]) -> YKTrackSearchResult {
        let id = Int64(YKTrackerSupport.int(record, "series_id") ?? 0)
        let image = record["image"] as? [String: Any]
        let url = image?["url"] as? [String: Any]
        let authors = record["authors"] as? [[String: Any]] ?? []
        let type = record["type"] as? String ?? ""
        let year = record["year"].map { String(describing: $0) } ?? ""
        let rating = YKTrackerSupport.double(record, "bayesian_rating") ?? -1
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: YKTrackerSupport.htmlDecoded(record["title"] as? String ?? ""),
            authors: authors.filter { $0["type"] as? String == "Author" }
                .compactMap { $0["name"] as? String },
            artists: authors.filter { $0["type"] as? String == "Artist" }
                .compactMap { $0["name"] as? String },
            summary: YKTrackerSupport.htmlDecoded(record["description"] as? String ?? ""),
            coverURL: url?["original"] as? String ?? "",
            totalChapters: 0,
            score: rating > 0 ? rating : -1,
            trackingURL: record["url"] as? String ?? "",
            publishingType: type,
            startDate: year)
    }

    private static func seriesID(_ text: String) throws -> Int64 {
        let value = text.trimmingCharacters(in: .whitespaces)
        if let id = Int64(value) { return id }
        guard let id = Int64(value, radix: 36) else {
            throw YKTrackingError.invalidResponse(.mangaUpdates, detail: "The series id is not valid.")
        }
        return id
    }
}
