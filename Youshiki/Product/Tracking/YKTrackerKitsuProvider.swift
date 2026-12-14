import Foundation

/// Kitsu (Mihon id 3). Password login against an owner-registered OAuth client, GraphQL,
/// reading dates and private tracking.
@MainActor
struct YKTrackerKitsuProvider: YKTrackerProvider {
    let kind = YKTrackerID.kitsu
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let endpoint = "https://kitsu.app/api/graphql"

    private static let fragment = """
    fragment MangaFragment on Manga {
      id
      titles { preferred }
      chapterCount
      staff(first: 5) { nodes { role person { name } } }
      posterImage { views(names: "small") { name url } original { name url } }
      description(locales: "en")
      status
      subtype
      startDate
      slug
      averageRating
    }
    """

    func passwordLogin(username: String, password: String) async throws -> YKTrackerLoginResult {
        guard let config = await session.clientConfig(), !config.clientID.isEmpty,
              let secret = config.clientSecret, !secret.isEmpty else {
            throw YKTrackingError.clientRegistrationRequired(
                kind, registerURL: YKTrackingAuth.registrationURL(kind) ?? "https://kitsu.app/settings/applications")
        }
        let body = YKTrackerHTTP.formBody([
            "username": username, "password": password, "grant_type": "password",
            "client_id": config.clientID, "client_secret": secret,
        ])
        guard let url = URL(string: "https://kitsu.app/api/oauth/token") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The token URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "POST",
            headers: ["Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"],
            body: body)
        let object = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let access = object["access_token"] as? String else {
            throw YKTrackingError.oauthRejected(kind, detail: "No access token was returned.")
        }
        let lifetime = (object["expires_in"] as? TimeInterval) ?? 0
        let created = (object["created_at"] as? TimeInterval).map(Date.init(timeIntervalSince1970:)) ?? Date()
        let token = YKTrackerToken(
            accessToken: access,
            refreshToken: object["refresh_token"] as? String,
            expiresAt: lifetime > 0 ? created.addingTimeInterval(lifetime) : nil)
        let user = try await currentAccount(token: token)
        return .init(
            token: token, displayName: user.name, accountID: user.id, ratingSystem: user.ratingSystem)
    }

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:") {
            let value = query.dropFirst(3).trimmingCharacters(in: .whitespaces)
            if value.allSatisfy(\.isNumber) {
                let payload = try await graphQL(
                    """
                    query ($id: ID!) {
                      findMangaById(id: $id) { ...MangaFragment }
                    }
                    \(Self.fragment)
                    """,
                    variables: ["id": value], token: token)
                guard let object = payload["findMangaById"] as? [String: Any] else { return [] }
                return [searchResult(object)].compactMap { $0 }
            }
            let payload = try await graphQL(
                """
                query ($slug: String!) {
                  findMangaBySlug(slug: $slug) { ...MangaFragment }
                }
                \(Self.fragment)
                """,
                variables: ["slug": value], token: token)
            guard let object = payload["findMangaBySlug"] as? [String: Any] else { return [] }
            return [searchResult(object)].compactMap { $0 }
        }
        let payload = try await graphQL(
            """
            query ($query: String!) {
              searchMangaByTitle(title: $query, first: 20) { nodes { ...MangaFragment } }
            }
            \(Self.fragment)
            """,
            variables: ["query": query], token: token)
        let nodes = ((payload["searchMangaByTitle"] as? [String: Any])?["nodes"] as? [[String: Any]]) ?? []
        return nodes.compactMap { node in
            guard node["subtype"] as? String != "NOVEL" else { return nil }
            return searchResult(node)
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
            merged.libraryID = remote.libraryID
            merged.remoteID = remote.remoteID
            merged.totalChapters = remote.totalChapters > 0 ? remote.totalChapters : track.totalChapters
            if merged.status != kind.completionStatus && hasReadChapters {
                merged.status = kind.readingStatus
            }
            merged.isPrivate = isPrivate
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 5
        created.score = 0
        created.isPrivate = isPrivate
        return try await create(created)
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        guard let libraryID = track.libraryID else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list entry id is missing.")
        }
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            mutation (
              $library_id: ID!, $status: LibraryEntryStatusEnum!, $progress: Int!,
              $private: Boolean!, $rating: Int, $startedAt: ISO8601DateTime, $finishedAt: ISO8601DateTime
            ) {
              libraryEntry {
                update(input: {
                  id: $library_id, status: $status, progress: $progress, private: $private,
                  rating: $rating, startedAt: $startedAt, finishedAt: $finishedAt
                }) {
                  errors { message }
                  libraryEntry { id }
                }
              }
            }
            """,
            variables: [
                "library_id": String(libraryID),
                "status": try Self.apiStatus(track.status),
                "progress": Int(track.lastChapterRead),
                "private": track.isPrivate,
                "rating": track.score > 0 ? Int(track.score) : NSNull(),
                "startedAt": track.startDate.map(YKTrackerSupport.isoDate) ?? NSNull(),
                "finishedAt": track.finishDate.map(YKTrackerSupport.isoDate) ?? NSNull(),
            ], token: token)
        _ = try Self.libraryID(from: payload, key: "update")
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let remote = try await find(track) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your Kitsu library.")
        }
        var result = track
        result.libraryID = remote.libraryID
        result.status = remote.status
        result.score = remote.score
        result.lastChapterRead = remote.lastChapterRead
        result.startDate = remote.startDate
        result.finishDate = remote.finishDate
        result.isPrivate = remote.isPrivate
        result.totalChapters = remote.totalChapters
        return result
    }

    func delete(_ track: YKTrack) async throws {
        guard let libraryID = track.libraryID else { return }
        let token = try await session.validToken()
        do {
            _ = try await graphQL(
                """
                mutation ($library_id: ID!) {
                  libraryEntry { delete(input: { id: $library_id }) { errors { message } libraryEntry { id } } }
                }
                """,
                variables: ["library_id": String(libraryID)], token: token)
        } catch let error as YKTrackingError {
            // Kitsu returns 500 with this message when the entry is already gone; the wish is met.
            if case .http(_, _, let message) = error, message.contains("Couldn't find LibraryEntry") { return }
            throw error
        }
    }

    private func create(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            mutation (
              $media_id: ID!, $status: LibraryEntryStatusEnum!, $progress: Int!,
              $private: Boolean!, $rating: Int
            ) {
              libraryEntry {
                create(input: {
                  mediaId: $media_id, mediaType: MANGA, status: $status,
                  progress: $progress, private: $private, rating: $rating
                }) {
                  errors { message }
                  libraryEntry { id }
                }
              }
            }
            """,
            variables: [
                "media_id": String(track.remoteID),
                "status": try Self.apiStatus(track.status),
                "progress": Int(track.lastChapterRead),
                "private": track.isPrivate,
                "rating": track.score > 0 ? Int(track.score) : NSNull(),
            ], token: token)
        var result = track
        result.libraryID = try Self.libraryID(from: payload, key: "create")
        return result
    }

    private func find(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            query ($remote_id: ID!) {
              findMangaById(id: $remote_id) {
                ...MangaFragment
                myLibraryEntry { id private progress rating status startedAt finishedAt }
              }
            }
            \(Self.fragment)
            """,
            variables: ["remote_id": String(track.remoteID)], token: token)
        guard let object = payload["findMangaById"] as? [String: Any],
              let entry = object["myLibraryEntry"] as? [String: Any],
              let libraryID = YKTrackerSupport.int(entry, "id") else { return nil }
        let found = searchResult(object) ?? YKTrackSearchResult(
            trackerID: kind.rawValue, remoteID: track.remoteID, title: track.title)
        var remote = YKTrack(
            id: track.id, mangaID: track.mangaID, trackerID: track.trackerID,
            remoteID: found.remoteID, libraryID: Int64(libraryID), title: found.title,
            lastChapterRead: YKTrackerSupport.double(entry, "progress") ?? 0,
            totalChapters: found.totalChapters, status: Self.status(entry["status"] as? String),
            remoteURL: found.trackingURL)
        remote.score = YKTrackerSupport.double(entry, "rating") ?? 0
        remote.startDate = Self.date(entry["startedAt"] as? String)
        remote.finishDate = Self.date(entry["finishedAt"] as? String)
        remote.isPrivate = entry["private"] as? Bool ?? false
        return remote
    }

    private func currentAccount(
        token: YKTrackerToken
    ) async throws -> (id: String, name: String, ratingSystem: String) {
        let payload = try await graphQL(
            """
            query { currentAccount { id ratingSystem profile { name } } }
            """,
            variables: [:], token: token)
        guard let account = payload["currentAccount"] as? [String: Any],
              let id = account["id"].map({ String(describing: $0) }),
              let profile = account["profile"] as? [String: Any],
              let name = profile["name"] as? String,
              let ratingSystem = account["ratingSystem"] as? String
        else { throw YKTrackingError.invalidResponse(kind, detail: "No account was returned.") }
        return (id, name, ratingSystem.lowercased())
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult? {
        guard let id = YKTrackerSupport.int(object, "id") else { return nil }
        let titles = object["titles"] as? [String: Any]
        let poster = object["posterImage"] as? [String: Any]
        let view = (poster?["views"] as? [[String: Any]])?.first
        let cover = view?["url"] as? String ?? (poster?["original"] as? [String: Any])?["url"] as? String ?? ""
        let description = object["description"] as? [String: Any]
        let staff = ((object["staff"] as? [String: Any])?["nodes"] as? [[String: Any]]) ?? []
        func names(role: String) -> [String] {
            staff.compactMap { node in
                let nodeRole = node["role"] as? String ?? ""
                guard nodeRole.contains(role), let person = node["person"] as? [String: Any] else { return nil }
                return person["name"] as? String
            }
        }
        let subtype = object["subtype"] as? String ?? ""
        let status = object["status"] as? String ?? ""
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: Int64(id),
            title: titles?["preferred"] as? String ?? "",
            authors: names(role: "Story"),
            artists: names(role: "Art"),
            summary: description?["en"] as? String ?? "",
            coverURL: cover,
            totalChapters: YKTrackerSupport.int(object, "chapterCount") ?? 0,
            score: YKTrackerSupport.double(object, "averageRating") ?? -1,
            trackingURL: "https://kitsu.app/manga/\(object["slug"] as? String ?? String(id))",
            publishingStatus: status.isEmpty ? "" : status.lowercased().capitalized,
            publishingType: subtype.isEmpty ? "" : subtype.lowercased().capitalized,
            startDate: object["startDate"] as? String ?? "")
    }

    private func graphQL(
        _ query: String, variables: [String: Any], token: YKTrackerToken
    ) async throws -> [String: Any] {
        let body = try YKTrackerHTTP.jsonBody(["query": query, "variables": variables])
        guard let url = URL(string: Self.endpoint) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The GraphQL URL is invalid.")
        }
        let data = try await http.success(
            kind, url, method: "POST",
            headers: [
                "Authorization": "Bearer \(token.accessToken)",
                "Accept": "application/vnd.api+json",
                "Content-Type": "application/json",
            ], body: body)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        if let errors = root["errors"] as? [[String: Any]],
           let message = errors.first?["message"] as? String {
            throw YKTrackingError.http(kind, status: 200, message: message)
        }
        guard let payload = root["data"] as? [String: Any] else {
            throw YKTrackingError.invalidResponse(kind, detail: "The GraphQL response has no data.")
        }
        return payload
    }

    private static func libraryID(from payload: [String: Any], key: String) throws -> Int64 {
        guard let wrapper = payload["libraryEntry"] as? [String: Any],
              let result = wrapper[key] as? [String: Any] else {
            throw YKTrackingError.invalidResponse(.kitsu, detail: "The mutation result is missing.")
        }
        if let errors = result["errors"] as? [[String: Any]],
           let message = errors.first?["message"] as? String, !message.isEmpty {
            throw YKTrackingError.http(.kitsu, status: 200, message: message)
        }
        guard let entry = result["libraryEntry"] as? [String: Any],
              let id = YKTrackerSupport.int(entry, "id") else {
            throw YKTrackingError.invalidResponse(.kitsu, detail: "The library entry id is missing.")
        }
        return Int64(id)
    }

    private static func apiStatus(_ status: Int) throws -> String {
        switch status {
        case 1: "CURRENT"
        case 2: "COMPLETED"
        case 3: "ON_HOLD"
        case 4: "DROPPED"
        case 5: "PLANNED"
        default: throw YKTrackingError.invalidResponse(.kitsu, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ text: String?) -> Int {
        switch text {
        case "COMPLETED": 2
        case "ON_HOLD": 3
        case "DROPPED": 4
        case "PLANNED": 5
        default: 1
        }
    }

    private static func date(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
