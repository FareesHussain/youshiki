import Foundation

/// AniList (Mihon id 2). Implicit OAuth token, GraphQL, reading dates and private tracking.
@MainActor
struct YKTrackerAniListProvider: YKTrackerProvider {
    let kind = YKTrackerID.aniList
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let endpoint = "https://graphql.anilist.co"

    private static let fragment = """
    fragment MangaFragment on Media {
      id
      staff { edges { role node { name { userPreferred } } } }
      title { userPreferred }
      coverImage { large }
      format
      countryOfOrigin
      status
      chapters
      description
      startDate { year month day }
      averageScore
    }
    """

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:"), let id = Int(query.dropFirst(3).trimmingCharacters(in: .whitespaces)) {
            let payload = try await graphQL(
                """
                query ($manga_id: Int!) {
                  Page(perPage: 1) {
                    media(id: $manga_id, type: MANGA, format_not_in: [NOVEL]) { ...MangaFragment }
                  }
                }
                \(Self.fragment)
                """,
                variables: ["manga_id": id], token: token)
            let media = page(payload, "media")
            return media.compactMap(searchResult)
        }
        let payload = try await graphQL(
            """
            query ($search: String!) {
              Page(perPage: 50) {
                media(search: $search, type: MANGA, format_not_in: [NOVEL]) { ...MangaFragment }
              }
            }
            \(Self.fragment)
            """,
            variables: ["search": query], token: token)
        return page(payload, "media").compactMap(searchResult)
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        let userID = try await userID()
        if let remote = try await find(track, userID: userID) {
            var merged = track
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.startDate = remote.startDate
            merged.finishDate = remote.finishDate
            merged.libraryID = remote.libraryID
            merged.title = remote.title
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
        let saved = try await add(created)
        return saved
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        var track = track
        let token = try await session.validToken()
        if track.libraryID == nil || track.libraryID == 0 {
            let userID = try await userID()
            guard let remote = try await find(track, userID: userID), let libraryID = remote.libraryID else {
                throw YKTrackingError.http(kind, status: 404, message: "This title is not in your AniList list.")
            }
            track.libraryID = libraryID
        }
        let payload = try await graphQL(
            """
            mutation (
              $library_id: Int!, $progress: Int!, $status: MediaListStatus!, $private: Boolean!,
              $score: Int!, $startedAt: FuzzyDateInput!, $completedAt: FuzzyDateInput!
            ) {
              SaveMediaListEntry(
                id: $library_id, progress: $progress, status: $status, private: $private,
                scoreRaw: $score, startedAt: $startedAt, completedAt: $completedAt
              ) { id }
            }
            """,
            variables: [
                "library_id": Int(track.libraryID ?? 0),
                "progress": Int(track.lastChapterRead),
                "status": try Self.apiStatus(track.status),
                "private": track.isPrivate,
                "score": Int(track.score),
                "startedAt": fuzzyDate(track.startDate),
                "completedAt": fuzzyDate(track.finishDate),
            ], token: token)
        guard let entry = payload["SaveMediaListEntry"] as? [String: Any],
              let libraryID = YKTrackerSupport.int(entry, "id") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list entry was not saved.")
        }
        track.libraryID = Int64(libraryID)
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        let userID = try await userID()
        guard let remote = try await find(track, userID: userID) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your AniList list.")
        }
        var result = track
        result.libraryID = remote.libraryID
        result.title = remote.title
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
        var libraryID = track.libraryID
        if libraryID == nil || libraryID == 0 {
            let userID = try await userID()
            libraryID = try await find(track, userID: userID)?.libraryID
        }
        guard let libraryID else { return }
        let token = try await session.validToken()
        _ = try await graphQL(
            """
            mutation ($library_id: Int!) { DeleteMediaListEntry(id: $library_id) { deleted } }
            """,
            variables: ["library_id": Int(libraryID)], token: token)
    }

    private func add(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            mutation ($manga_id: Int!, $progress: Int!, $status: MediaListStatus!, $private: Boolean!) {
              SaveMediaListEntry(mediaId: $manga_id, progress: $progress, status: $status, private: $private) { id }
            }
            """,
            variables: [
                "manga_id": Int(track.remoteID),
                "progress": Int(track.lastChapterRead),
                "status": try Self.apiStatus(track.status),
                "private": track.isPrivate,
            ], token: token)
        guard let entry = payload["SaveMediaListEntry"] as? [String: Any],
              let libraryID = YKTrackerSupport.int(entry, "id") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list entry was not created.")
        }
        var result = track
        result.libraryID = Int64(libraryID)
        return result
    }

    private func find(_ track: YKTrack, userID: Int) async throws -> YKTrack? {
        let token = try await session.validToken()
        let payload = try await graphQL(
            """
            query ($user_id: Int!, $manga_id: Int!) {
              Page {
                mediaList(userId: $user_id, type: MANGA, mediaId: $manga_id) {
                  id status scoreRaw: score(format: POINT_100) progress private
                  startedAt { year month day } completedAt { year month day }
                  media { ...MangaFragment }
                }
              }
            }
            \(Self.fragment)
            """,
            variables: ["user_id": userID, "manga_id": Int(track.remoteID)], token: token)
        guard let entry = page(payload, "mediaList").first,
              let media = entry["media"] as? [String: Any],
              let libraryID = YKTrackerSupport.int(entry, "id") else { return nil }
        let found = searchResult(media) ?? YKTrackSearchResult(
            trackerID: kind.rawValue, remoteID: track.remoteID, title: track.title)
        var remote = YKTrack(
            id: track.id, mangaID: track.mangaID, trackerID: track.trackerID,
            remoteID: found.remoteID, libraryID: Int64(libraryID), title: found.title,
            lastChapterRead: 0, totalChapters: found.totalChapters,
            status: Self.status(entry["status"] as? String), remoteURL: found.trackingURL)
        remote.score = YKTrackerSupport.double(entry, "scoreRaw") ?? 0
        remote.lastChapterRead = YKTrackerSupport.double(entry, "progress") ?? 0
        remote.startDate = fuzzy(entry["startedAt"] as? [String: Any])
        remote.finishDate = fuzzy(entry["completedAt"] as? [String: Any])
        remote.isPrivate = entry["private"] as? Bool ?? false
        return remote
    }

    private func userID() async throws -> Int {
        guard let id = Int(await session.username()) else {
            throw YKTrackingError.loginExpired(kind)
        }
        return id
    }

    private func page(_ payload: [String: Any], _ key: String) -> [[String: Any]] {
        guard let page = payload["Page"] as? [String: Any],
              let raw = page[key] as? [Any] else { return [] }
        return raw.compactMap { $0 as? [String: Any] }
    }

    private func searchResult(_ media: [String: Any]) -> YKTrackSearchResult? {
        guard let id = YKTrackerSupport.int(media, "id") else { return nil }
        let title = (media["title"] as? [String: Any])?["userPreferred"] as? String ?? ""
        let cover = (media["coverImage"] as? [String: Any])?["large"] as? String ?? ""
        let staff = ((media["staff"] as? [String: Any])?["edges"] as? [[String: Any]]) ?? []
        func names(role: String) -> [String] {
            staff.compactMap { edge in
                let edgeRole = edge["role"] as? String ?? ""
                guard edgeRole.contains(role),
                      let node = edge["node"] as? [String: Any],
                      let name = (node["name"] as? [String: Any])?["userPreferred"] as? String
                else { return nil }
                return name
            }
        }
        let start = media["startDate"] as? [String: Any]
        var startText = ""
        if let year = YKTrackerSupport.int(start ?? [:], "year") {
            startText = String(year)
            if let month = YKTrackerSupport.int(start ?? [:], "month") { startText += "-\(month)" }
            if let day = YKTrackerSupport.int(start ?? [:], "day") { startText += "-\(day)" }
        }
        let format = media["format"] as? String
        let country = media["countryOfOrigin"] as? String
        let type: String
        if format == nil {
            type = "Manga"
        } else if format != "MANGA" {
            type = (format ?? "").replacingOccurrences(of: "_", with: "-")
        } else if country == "KR" {
            type = "Manhwa"
        } else if country == "CN" || country == "TW" {
            type = "Manhua"
        } else {
            type = "Manga"
        }
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: Int64(id),
            title: title,
            authors: names(role: "Story"),
            artists: names(role: "Art"),
            summary: YKTrackerSupport.htmlDecoded(media["description"] as? String ?? ""),
            coverURL: cover,
            totalChapters: YKTrackerSupport.int(media, "chapters") ?? 0,
            score: YKTrackerSupport.double(media, "averageScore") ?? -1,
            trackingURL: "https://anilist.co/manga/\(id)",
            publishingStatus: media["status"] as? String ?? "",
            publishingType: type,
            startDate: startText)
    }

    private func graphQL(
        _ query: String, variables: [String: Any], token: YKTrackerToken
    ) async throws -> [String: Any] {
        try await YKTrackingAuth.graphQL(
            kind: kind, url: Self.endpoint, query: query, variables: variables, token: token, http: http)
    }

    private func fuzzyDate(_ date: Date?) -> [String: Any] {
        guard let date else { return [:] }
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return [:] }
        return ["year": year, "month": month, "day": day]
    }

    private func fuzzy(_ object: [String: Any]?) -> Date? {
        guard let object,
              let year = YKTrackerSupport.int(object, "year"),
              let month = YKTrackerSupport.int(object, "month"),
              let day = YKTrackerSupport.int(object, "day") else { return nil }
        return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func apiStatus(_ status: Int) throws -> String {
        switch status {
        case 1: "CURRENT"
        case 2: "COMPLETED"
        case 3: "PAUSED"
        case 4: "DROPPED"
        case 5: "PLANNING"
        case 6: "REPEATING"
        default: throw YKTrackingError.invalidResponse(.aniList, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ value: String?) -> Int {
        switch value {
        case "COMPLETED": 2
        case "PAUSED": 3
        case "DROPPED": 4
        case "PLANNING": 5
        case "REPEATING": 6
        default: 1
        }
    }
}
