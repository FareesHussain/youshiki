import Foundation

/// Comick (Mihon id 12). OAuth PKCE with the public client, no reading dates, no private tracking.
@MainActor
struct YKTrackerComickProvider: YKTrackerProvider {
    let kind = YKTrackerID.comick
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://api.comick.dev/integrations/v1"

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:") {
            let hid = query.dropFirst(3).trimmingCharacters(in: .whitespaces)
            return try await details(hid, token: token).map { [searchResult($0)] } ?? []
        }
        guard let url = YKTrackerHTTP.query(
            "\(Self.api)/titles",
            [("q", String(query.prefix(100))), ("media_type", "manga"), ("limit", "20")])
        else { throw YKTrackingError.invalidResponse(kind, detail: "The search URL is invalid.") }
        let data = try await http.success(kind, url, headers: authorization(token))
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let items = (root["data"] as? [[String: Any]]) ?? []
        return items.map(searchResult)
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        if let remote = try await find(track) {
            var merged = track
            merged.status = remote.status
            merged.score = remote.score
            merged.lastChapterRead = remote.lastChapterRead
            merged.title = remote.title
            if merged.status != kind.completionStatus {
                let isRereading = merged.status == kind.rereadingStatus
                if !isRereading && hasReadChapters { merged.status = kind.readingStatus }
            }
            return try await update(merged)
        }
        var created = track
        created.status = hasReadChapters ? kind.readingStatus : 5
        created.score = 0
        try await add(created)
        return created
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        var object: [String: Any] = [
            "rating": track.score > 0 ? Int(track.score) : NSNull(),
            "status": try Self.apiStatus(track.status),
            "progress": ["number": Self.progressText(track.lastChapterRead)],
        ]
        if track.score <= 0 { object["rating"] = NSNull() }
        guard let url = URL(string: "\(Self.api)/me/library/\(Self.hid(track.remoteID))") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let body = try YKTrackerHTTP.jsonBody(object)
        _ = try await http.success(
            kind, url, method: "PATCH",
            headers: authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        return track
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        guard let remote = try await find(track) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your Comick library.")
        }
        var result = track
        result.title = remote.title
        result.status = remote.status
        result.score = remote.score
        result.lastChapterRead = remote.lastChapterRead
        return result
    }

    func delete(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/me/library/\(Self.hid(track.remoteID))") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(
            kind, url, method: "DELETE", headers: authorization(token), body: Data())
    }

    private func add(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        var object: [String: Any] = [
            "status": try Self.apiStatus(track.status),
            "progress": track.lastChapterRead > 0
                ? ["number": Self.progressText(track.lastChapterRead)] as [String: Any]
                : NSNull(),
        ]
        if track.lastChapterRead <= 0 { object["progress"] = NSNull() }
        guard let url = URL(string: "\(Self.api)/me/library/\(Self.hid(track.remoteID))") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let body = try YKTrackerHTTP.jsonBody(object)
        _ = try await http.success(
            kind, url, method: "PUT",
            headers: authorization(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
    }

    private func find(_ track: YKTrack) async throws -> YKTrack? {
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/me/library/\(Self.hid(track.remoteID))") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let (data, status) = try await http.data(kind, url, headers: authorization(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the list entry.")
        }
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        guard let entry = root["data"] as? [String: Any],
              let hid = entry["hid"] as? String,
              let status = YKTrackerSupport.int(entry, "status")
        else { throw YKTrackingError.invalidResponse(kind, detail: "The list entry is incomplete.") }
        var result = track
        result.remoteID = Self.decodeHID(hid) ?? track.remoteID
        result.title = entry["title"] as? String ?? track.title
        result.status = Self.status(status)
        result.lastChapterRead = YKTrackerSupport.double(
            entry["progress"] as? [String: Any] ?? [:], "number") ?? 0
        result.score = Double(YKTrackerSupport.int(entry, "rating") ?? 0)
        return result
    }

    private func details(_ hid: String, token: YKTrackerToken) async throws -> [String: Any]? {
        guard let url = URL(string: "\(Self.api)/titles/\(hid)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The title URL is invalid.")
        }
        let (data, status) = try await http.data(kind, url, headers: authorization(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the title.")
        }
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        return root["data"] as? [String: Any]
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult {
        let hid = object["hid"] as? String ?? ""
        let id = Self.decodeHID(hid) ?? 0
        let publishingStatus: String
        switch YKTrackerSupport.int(object, "status") {
        case 1: publishingStatus = "Ongoing"
        case 2: publishingStatus = "Completed"
        case 3: publishingStatus = "Cancelled"
        case 4: publishingStatus = "Hiatus"
        default: publishingStatus = ""
        }
        let type: String
        switch object["country"] as? String {
        case "kr": type = "Manhwa"
        case "cn": type = "Manhua"
        case "fr": type = "Manfra"
        default: type = "Manga"
        }
        return YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: object["title"] as? String ?? "",
            summary: object["description"] as? String ?? "",
            coverURL: object["cover_url"] as? String ?? "",
            totalChapters: 0,
            score: YKTrackerSupport.double(object, "bayesian_rating") ?? -1,
            trackingURL: object["url"] as? String ?? "",
            publishingStatus: publishingStatus,
            publishingType: type,
            startDate: YKTrackerSupport.int(object, "year").map(String.init) ?? "")
    }

    private func authorization(_ token: YKTrackerToken) -> [String: String] {
        ["Authorization": "Bearer \(token.accessToken)", "Accept": "application/json"]
    }

    private static func progressText(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.2f", rounded)
            .replacingOccurrences(of: "0$", with: "", options: .regularExpression)
    }

    static func decodeHID(_ hid: String) -> Int64? {
        guard hid.count == 8 else { return nil }
        let base64 = hid
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/") + "=="
        guard let data = Data(base64Encoded: base64), data.count == 6 else { return nil }
        var value: Int64 = 0
        for byte in data { value = (value << 8) | Int64(byte) }
        return value
    }

    static func hid(_ value: Int64) -> String {
        guard value >= 0, value < (1 << 48) else { return "" }
        var bytes = [UInt8]()
        for index in 0..<6 {
            bytes.append(UInt8((value >> (8 * (5 - index))) & 0xFF))
        }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func apiStatus(_ status: Int) throws -> Int {
        switch status {
        case 1, 2, 3, 4, 5: status
        default: throw YKTrackingError.invalidResponse(.comick, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ value: Int) -> Int {
        (1...5).contains(value) ? value : 1
    }
}
