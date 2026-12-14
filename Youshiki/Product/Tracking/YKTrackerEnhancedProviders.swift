import Foundation

/// Shared rules for the three enhanced services: a real matching source must exist, and every
/// request goes to that server. No dummy credential is ever saved.
enum YKEnhancedSupport {
    static func source(for kind: YKTrackerID, manga: YKManga, sources: [YKSource]) -> YKSource? {
        sources.first { source in
            source.id == manga.sourceID
                && kind.accepts(sourceName: source.name, packageName: source.packageName)
        }
    }

    static func source(for kind: YKTrackerID, mangaID: String, sources: [YKSource]) throws -> YKSource {
        guard let source = sources.first(where: {
            mangaID.hasPrefix($0.id + "\u{1F}") && kind.accepts(sourceName: $0.name, packageName: $0.packageName)
        }) else { throw YKTrackingError.enhancedSourceMissing(kind) }
        return source
    }

    @MainActor
    static func request(_ kind: YKTrackerID, source: YKSource, url: URL,
                        method: String = "GET", body: Data? = nil) async throws -> Data {
        let (data, status) = try await YKEngineAPI.sourceRequest(sourceID: source.id, url: url, method: method, body: body)
        guard (200...299).contains(status) else {
            let message = (300...399).contains(status)
                ? "Set the final server URL in the source settings."
                : "Check the server and account in the source settings."
            throw YKTrackingError.http(kind, status: status, message: message)
        }
        return data
    }

    /// The stored manga URL wins when it is absolute. Otherwise resolve it against the real source base.
    static func absoluteURL(_ value: String, source: YKSource) -> URL? {
        if let url = URL(string: value), url.scheme != nil { return url }
        guard let base = URL(string: source.baseURL) else { return nil }
        return URL(string: value, relativeTo: base)?.absoluteURL
    }

    static func mangaID(from url: String) -> Int64? {
        Int64(url.split(separator: "/").last.map(String.init) ?? "")
    }
}

// MARK: - Komga

/// Komga (Mihon id 6). Binds only to a real Komga source; the series URL is the identity.
@MainActor
struct YKTrackerKomgaProvider: YKTrackerProvider {
    let kind = YKTrackerID.komga
    let sources: [YKSource]

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        throw YKTrackingError.configurationRequired(kind, detail: "Komga has no title search.")
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        track
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let (_, progressURL, isSeries) = try urls(for: track)
        let payload: Data
        if isSeries {
            payload = try YKTrackerHTTP.jsonBody(["lastBookNumberSortRead": track.lastChapterRead])
        } else {
            payload = try YKTrackerHTTP.jsonBody(["lastBookRead": Int(track.lastChapterRead)])
        }
        _ = try await YKEnhancedSupport.request(
            kind, source: YKEnhancedSupport.source(for: kind, mangaID: track.mangaID, sources: sources),
            url: progressURL, method: "PUT", body: payload)
        return try await refresh(track)
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        let (url, progressURL, isSeries) = try urls(for: track)
        let source = try YKEnhancedSupport.source(for: kind, mangaID: track.mangaID, sources: sources)
        let data = try await YKEnhancedSupport.request(kind, source: source, url: url)
        guard let object = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "Komga returned no series JSON.")
        }
        let metadata = object["metadata"] as? [String: Any] ?? [:]
        var result = track
        result.title = isSeries
            ? ((metadata["title"] as? String) ?? track.title)
            : ((object["name"] as? String) ?? track.title)
        result.remoteURL = track.remoteURL
        let progressData = try await YKEnhancedSupport.request(kind, source: source, url: progressURL)
        guard let progress = YKTrackerHTTP.parseJSONObject(progressData),
              let booksCount = YKTrackerSupport.int(progress, "booksCount"), booksCount >= 0,
              let readCount = YKTrackerSupport.int(progress, "booksReadCount"), readCount >= 0,
              let unreadCount = YKTrackerSupport.int(progress, "booksUnreadCount"), unreadCount >= 0 else {
            throw YKTrackingError.invalidResponse(kind, detail: "Komga returned no progress JSON.")
        }
        result.status = unreadCount == booksCount ? 1 : (readCount == booksCount ? 3 : 2)
        if isSeries {
            result.lastChapterRead = YKTrackerSupport.double(progress, "lastReadContinuousNumberSort") ?? 0
            let maximum = YKTrackerSupport.double(progress, "maxNumberSort") ?? 0
            guard let count = Int(exactly: maximum.rounded(.towardZero)), count >= 0 else {
                throw YKTrackingError.invalidResponse(kind, detail: "Komga returned an invalid chapter count.")
            }
            result.totalChapters = count
        } else {
            result.lastChapterRead = YKTrackerSupport.double(progress, "lastReadContinuousIndex") ?? 0
            result.totalChapters = booksCount
        }
        return result
    }

    func match(_ manga: YKManga) async throws -> YKTrack? {
        guard let source = YKEnhancedSupport.source(for: kind, manga: manga, sources: sources) else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        guard let url = YKEnhancedSupport.absoluteURL(manga.url, source: source) else { return nil }
        var track = YKTrack(
            id: YKTrack.identifier(mangaID: manga.id, tracker: kind), mangaID: manga.id,
            trackerID: kind.rawValue, remoteID: 0, title: manga.title,
            status: kind.readingStatus, remoteURL: url.absoluteString)
        track = try await refresh(track)
        return track
    }

    private func urls(for track: YKTrack) throws -> (series: URL, progress: URL, isSeries: Bool) {
        guard var components = URLComponents(string: track.remoteURL),
              components.query == nil, components.fragment == nil,
              components.user == nil, components.password == nil, let series = components.url else {
            throw YKTrackingError.invalidResponse(kind, detail: "The series URL is invalid.")
        }
        let isSeries = components.path.contains("/api/v1/series/")
        components.path = components.path.replacingOccurrences(of: "/api/v1/series/", with: "/api/v2/series/")
        guard let base = components.url else {
            throw YKTrackingError.invalidResponse(kind, detail: "The progress URL is invalid.")
        }
        return (series, base.appending(path: "read-progress/tachiyomi"), isSeries)
    }

    func verifyConnection() async throws {
        guard let source = sources.first(where: { kind.accepts(sourceName: $0.name, packageName: $0.packageName) }) else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        _ = try await YKEngineAPI.popular(sourceID: source.id, page: 1)
    }
}

// MARK: - Kavita

/// Kavita (Mihon id 8). Binds only to a real Kavita source on the owner's server.
@MainActor
struct YKTrackerKavitaProvider: YKTrackerProvider {
    let kind = YKTrackerID.kavita
    let session: YKTrackerSession
    let http: YKTrackerHTTP
    let sources: [YKSource]

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        throw YKTrackingError.configurationRequired(kind, detail: "Kavita has no title search.")
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        track
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let (api, token) = try await connection(for: track)
        let seriesID = try seriesID(track.remoteURL)
        guard let url = URL(string:
            "\(api)/Tachiyomi/mark-chapter-until-as-read?seriesId=\(seriesID)&chapterNumber=\(track.lastChapterRead)")
        else { throw YKTrackingError.invalidResponse(kind, detail: "The progress URL is invalid.") }
        _ = try await http.success(
            kind, url, method: "POST",
            headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"],
            body: Data("{}".utf8))
        return try await refresh(track)
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let seriesURL = URL(string: track.remoteURL) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The series URL is invalid.")
        }
        let (api, token) = try await connection(for: track)
        let headers = ["Authorization": "Bearer \(token)"]
        let data = try await http.success(kind, seriesURL, headers: headers)
        guard let series = YKTrackerHTTP.parseJSONObject(data),
              let pages = YKTrackerSupport.int(series, "pages"), pages >= 0,
              let pagesRead = YKTrackerSupport.int(series, "pagesRead"), pagesRead >= 0 else {
            throw YKTrackingError.invalidResponse(kind, detail: "Kavita returned no series JSON.")
        }
        var result = track
        result.title = series["name"] as? String ?? track.title
        result.status = pagesRead == pages ? kind.completionStatus
            : (pagesRead == 0 ? 1 : kind.readingStatus)
        result.totalChapters = Int(try await totalChapters(api: api, seriesURL: track.remoteURL, token: token))
        result.lastChapterRead = try await latestChapterRead(api: api, seriesURL: track.remoteURL, token: token)
        return result
    }

    func match(_ manga: YKManga) async throws -> YKTrack? {
        guard let source = YKEnhancedSupport.source(for: kind, manga: manga, sources: sources) else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        guard let url = YKEnhancedSupport.absoluteURL(manga.url, source: source) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The series URL is invalid.")
        }
        var track = YKTrack(
            id: YKTrack.identifier(mangaID: manga.id, tracker: kind), mangaID: manga.id,
            trackerID: kind.rawValue, remoteID: 0, title: manga.title,
            status: kind.readingStatus, remoteURL: url.absoluteString)
        track = try await refresh(track)
        return track
    }

    func verifyConnection() async throws {
        _ = try await connection()
    }

    private func connection(for track: YKTrack? = nil) async throws -> (api: String, token: String) {
        let sourceID = try track.map { try YKEnhancedSupport.source(for: kind, mangaID: $0.mangaID, sources: sources).id }
        guard let server = try await resolvedServer(sourceID: sourceID),
              let serverURL = URL(string: server.url),
              let scheme = serverURL.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = serverURL.host?.lowercased(), !host.isEmpty,
              serverURL.user == nil, serverURL.password == nil, serverURL.query == nil, serverURL.fragment == nil else {
            throw YKTrackingError.configurationRequired(kind, detail: "Set the server URL and API key in the Kavita source settings.")
        }
        if let track {
            guard let url = URL(string: track.remoteURL), url.user == nil, url.password == nil,
                  url.query == nil, url.fragment == nil,
                  url.scheme?.lowercased() == scheme, url.host?.lowercased() == host,
                  (url.port ?? (scheme == "https" ? 443 : 80)) == (serverURL.port ?? (scheme == "https" ? 443 : 80)) else {
                throw YKTrackingError.enhancedServerMismatch(kind)
            }
        }
        var raw = server.url
        while raw.hasSuffix("/") { raw.removeLast() }
        if raw.contains("/api/") {
            raw = String(raw.split(separator: "/api/").first ?? "") + "/api"
        } else if !raw.hasSuffix("/api") {
            raw += "/api"
        }
        if let track, let apiURL = URL(string: raw),
           URL(string: track.remoteURL)?.path.hasPrefix(apiURL.path + "/") != true {
            throw YKTrackingError.enhancedServerMismatch(kind)
        }
        return (raw, try await authenticate(raw, key: server.key))
    }

    /// The tracker keeps an explicit pair in Keychain when the owner enters one here. Otherwise it
    /// reads the real APIURL/APIKEY source preferences, exactly like Mihon. No dummy value is saved.
    private func resolvedServer(sourceID: String?) async throws -> (url: String, key: String)? {
        let configured = await session.enhancedServer()
        if sourceID == nil, let url = configured?.serverURL, let key = configured?.apiKey {
            return (url, key)
        }
        if let source = sources.first(where: {
            (sourceID == nil || $0.id == sourceID) && kind.accepts(sourceName: $0.name, packageName: $0.packageName)
        }), let preferences = try? await YKEngineAPI.sourcePreferences(sourceID: source.id),
           let url = Self.string(preferences, "APIURL"), let key = Self.string(preferences, "APIKEY"),
           !url.isEmpty, !key.isEmpty {
            return (url, key)
        }
        if let url = configured?.serverURL, let key = configured?.apiKey { return (url, key) }
        return nil
    }

    private static func string(_ preferences: [YKSourcePreference], _ key: String) -> String? {
        guard let item = preferences.first(where: { $0.key == key }) else { return nil }
        if case .string(let value) = item.value { return value }
        return nil
    }

    private func authenticate(_ api: String, key: String) async throws -> String {
        guard let url = YKTrackerHTTP.query(
            "\(api)/Plugin/authenticate", [("apiKey", key), ("pluginName", "Youshiki-Tracking")]) else {
            throw YKTrackingError.configurationRequired(kind, detail: "The API key is missing.")
        }
        let data: Data
        do {
            data = try await http.success(
                kind, url, method: "POST", headers: ["Content-Type": "application/json"],
                body: Data("{}".utf8))
        } catch {
            // The URL carries the API key; never surface a transport error that could include it.
            throw YKTrackingError.configurationRequired(
                kind, detail: "Could not authenticate with the Kavita server. Check the URL and API key.")
        }
        guard let token = YKTrackerHTTP.parseJSONObject(data)?["token"] as? String, !token.isEmpty else {
            throw YKTrackingError.invalidResponse(kind, detail: "Kavita returned no session token.")
        }
        return token
    }

    private func seriesID(_ url: String) throws -> Int {
        guard let components = URLComponents(string: url), components.query == nil, components.fragment == nil,
              let value = components.path.split(separator: "/").last, let id = Int(value), id >= 0 else {
            throw YKTrackingError.invalidResponse(kind, detail: "The series id is missing from the URL.")
        }
        return id
    }

    private func totalChapters(api: String, seriesURL: String, token: String) async throws -> Int64 {
        let seriesID = try seriesID(seriesURL)
        guard let url = URL(string: "\(api)/Series/volumes?seriesId=\(seriesID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The volumes URL is invalid.")
        }
        let data = try await http.success(kind, url, headers: ["Authorization": "Bearer \(token)"])
        guard let volumes = YKTrackerHTTP.parseJSONArray(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "Kavita returned no volumes JSON.")
        }
        var volumeNumber: Int64 = 0
        var maxChapter: Int64 = 0
        for volume in volumes {
            let chapters = volume["chapters"] as? [[String: Any]] ?? []
            let numbers = chapters.compactMap { YKTrackerSupport.double($0, "number") }
            if (numbers.max() ?? 0) == 0 {
                volumeNumber += 1
            } else if let maximum = numbers.max(), let count = Int64(exactly: maximum.rounded(.towardZero)), count > maxChapter {
                maxChapter = count
            }
        }
        return max(maxChapter, volumeNumber)
    }

    private func latestChapterRead(api: String, seriesURL: String, token: String) async throws -> Double {
        let seriesID = try seriesID(seriesURL)
        guard let url = URL(string: "\(api)/Tachiyomi/latest-chapter?seriesId=\(seriesID)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The progress URL is invalid.")
        }
        let (data, response) = try await http.data(kind, url, headers: ["Authorization": "Bearer \(token)"])
        if response == 204 { return 0 }
        guard (200...299).contains(response) else {
            throw YKTrackingError.http(kind, status: response, message: "Could not read progress.")
        }
        guard let object = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "Kavita returned no progress JSON.")
        }
        let number = (object["number"] as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
            ?? YKTrackerSupport.double(object, "number")
        guard let number, number.isFinite, number >= 0 else {
            throw YKTrackingError.invalidResponse(kind, detail: "Kavita returned an invalid chapter number.")
        }
        return number
    }
}

// MARK: - Suwayomi

/// Suwayomi/Tachidesk (Mihon id 9). Binds only to a real Tachidesk source and uses its GraphQL API.
@MainActor
struct YKTrackerSuwayomiProvider: YKTrackerProvider {
    let kind = YKTrackerID.suwayomi
    let sources: [YKSource]

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        throw YKTrackingError.configurationRequired(kind, detail: "Suwayomi has no title search.")
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        track
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let source = try YKEnhancedSupport.source(for: kind, mangaID: track.mangaID, sources: sources)
        let base = try await baseURL(for: track)
        let chapters = try await unreadChapters(
            source: source, base: base, mangaID: Int(track.remoteID), progress: track.lastChapterRead)
        if !chapters.isEmpty {
            if await deletesOnServer(source: source) {
                _ = try await graphQL(
                    source: source, base: base,
                    query: """
                    mutation ($chapters: [Int!]!) {
                      updateChapters(input: { ids: $chapters, patch: { isRead: true } }) { __typename }
                      deleteDownloadedChapters(input: { ids: $chapters }) { __typename }
                    }
                    """,
                    variables: ["chapters": chapters])
            } else {
                _ = try await graphQL(
                    source: source, base: base,
                    query: """
                    mutation ($chapters: [Int!]!) {
                      updateChapters(input: { ids: $chapters, patch: { isRead: true } }) { __typename }
                    }
                    """,
                    variables: ["chapters": chapters])
            }
        }
        _ = try await graphQL(
            source: source, base: base,
            query: """
            mutation ($mangaId: Int!) { trackProgress(input: { mangaId: $mangaId }) { __typename } }
            """,
            variables: ["mangaId": Int(track.remoteID)])
        return try await refresh(track)
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        let source = try YKEnhancedSupport.source(for: kind, mangaID: track.mangaID, sources: sources)
        let base = try await baseURL(for: track)
        let payload = try await graphQL(
            source: source, base: base,
            query: """
            query ($mangaId: Int!) {
              manga(id: $mangaId) {
                description id status thumbnailUrl title url
                chapters { totalCount }
                latestReadChapter { chapterNumber }
                unreadCount
              }
            }
            """,
            variables: ["mangaId": Int(track.remoteID)])
        guard let manga = payload["manga"] as? [String: Any] else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not on the server.")
        }
        return try Self.track(manga, base: base, template: track)
    }

    func match(_ manga: YKManga) async throws -> YKTrack? {
        guard let source = YKEnhancedSupport.source(for: kind, manga: manga, sources: sources) else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        guard let id = YKEnhancedSupport.mangaID(from: manga.url) else { return nil }
        var base = source.baseURL
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else {
            throw YKTrackingError.configurationRequired(kind, detail: "Set the server URL in the source.")
        }
        var track = YKTrack(
            id: YKTrack.identifier(mangaID: manga.id, tracker: kind), mangaID: manga.id,
            trackerID: kind.rawValue, remoteID: id, title: manga.title,
            status: kind.readingStatus, remoteURL: "\(base)/manga/\(id)")
        track = try await refresh(track)
        return track
    }

    func verifyConnection() async throws {
        guard let source = sources.first(where: { kind.accepts(sourceName: $0.name, packageName: $0.packageName) }) else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        let base = try await baseURL()
        _ = try await graphQL(source: source, base: base, query: "{ __typename }", variables: [:])
    }

    /// Suwayomi source preference `Tracker Delete`, default false, as Mihon reads it.
    private func deletesOnServer(source: YKSource) async -> Bool {
        guard let preferences = try? await YKEngineAPI.sourcePreferences(sourceID: source.id),
              let item = preferences.first(where: { $0.key == "Tracker Delete" })
        else { return false }
        if case .bool(let value) = item.value { return value }
        return false
    }

    private func baseURL() async throws -> String {
        let source = sources.first { kind.accepts(sourceName: $0.name, packageName: $0.packageName) }
        guard var base = source?.baseURL, !base.isEmpty else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        while base.hasSuffix("/") { base.removeLast() }
        return base
    }

    /// A bound record keeps its own server, so two Suwayomi sources cannot cross-update.
    private func baseURL(for track: YKTrack) async throws -> String {
        let suffix = "/manga/\(track.remoteID)"
        if track.remoteURL.hasSuffix(suffix) {
            return String(track.remoteURL.dropLast(suffix.count))
        }
        return try YKEnhancedSupport.source(for: kind, mangaID: track.mangaID, sources: sources).baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func unreadChapters(source: YKSource, base: String, mangaID: Int, progress: Double) async throws -> [Int] {
        let payload = try await graphQL(
            source: source, base: base,
            query: """
            query ($mangaId: Int!, $chapterNumber: Float!) {
              chapters(
                condition: { mangaId: $mangaId, isRead: false },
                filter: { and: [
                  { chapterNumber: { lessThanOrEqualTo: $chapterNumber } },
                  { chapterNumber: { greaterThan: 0 } }
                ] }
              ) { nodes { id chapterNumber } }
            }
            """,
            variables: ["mangaId": mangaID, "chapterNumber": progress])
        let nodes = ((payload["chapters"] as? [String: Any])?["nodes"] as? [[String: Any]]) ?? []
        return nodes.compactMap { YKTrackerSupport.int($0, "id") }
    }

    private func graphQL(source: YKSource, base: String, query: String, variables: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: "\(base)/api/graphql") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The GraphQL URL is invalid.")
        }
        let body = try YKTrackerHTTP.jsonBody(["query": query, "variables": variables])
        let data = try await YKEnhancedSupport.request(kind, source: source, url: url, method: "POST", body: body)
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

    private static func track(
        _ manga: [String: Any], base: String, template: YKTrack
    ) throws -> YKTrack {
        guard let id = YKTrackerSupport.int(manga, "id") else {
            throw YKTrackingError.invalidResponse(.suwayomi, detail: "The title has no id.")
        }
        let chapters = manga["chapters"] as? [String: Any] ?? [:]
        let totalCount = YKTrackerSupport.int(chapters, "totalCount") ?? 0
        let unread = YKTrackerSupport.int(manga, "unreadCount") ?? 0
        let latest = (manga["latestReadChapter"] as? [String: Any]).flatMap {
            YKTrackerSupport.double($0, "chapterNumber")
        } ?? 0
        var track = template
        track.remoteID = Int64(id)
        track.title = manga["title"] as? String ?? template.title
        track.totalChapters = totalCount
        track.lastChapterRead = latest
        track.status = unread == totalCount ? 1 : (unread == 0 ? 3 : 2)
        track.remoteURL = "\(base)/manga/\(id)"
        return track
    }
}

private extension String {
    var doubleValue: Double { Double(self) ?? 0 }
}
