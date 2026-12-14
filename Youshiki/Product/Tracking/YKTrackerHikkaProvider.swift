import CryptoKit
import Foundation

/// Hikka (Mihon id 10). OAuth reference with an owner-registered client, reading dates,
/// no private tracking. Remote ids are the MD5-name UUID of the slug, as Mihon stores them.
@MainActor
struct YKTrackerHikkaProvider: YKTrackerProvider {
    let kind = YKTrackerID.hikka
    let session: YKTrackerSession
    let http: YKTrackerHTTP

    private static let api = "https://api.hikka.io"
    private static let site = "https://hikka.io"

    func search(_ query: String) async throws -> [YKTrackSearchResult] {
        let token = try await session.validToken()
        if query.hasPrefix("id:") {
            let slug = query.dropFirst(3).trimmingCharacters(in: .whitespaces)
            return try await manga(slug: slug, token: token).map { [$0] } ?? []
        }
        guard let url = URL(string: "\(Self.api)/manga?page=1&size=50") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The search URL is invalid.")
        }
        let body = try YKTrackerHTTP.jsonBody([
            "media_type": [],
            "status": [],
            "only_translated": false,
            "magazines": [],
            "genres": [],
            "score": [0, 10],
            "query": query,
            "sort": ["score:desc", "scored_by:desc"],
        ])
        let data = try await http.success(
            kind, url, method: "POST", headers: headers(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        let root = YKTrackerHTTP.parseJSONObject(data) ?? [:]
        let list = (root["list"] as? [[String: Any]]) ?? []
        return list.map(searchResult)
    }

    func bind(
        _ track: YKTrack, manga: YKManga, hasReadChapters: Bool, isPrivate: Bool
    ) async throws -> YKTrack {
        let token = try await session.validToken()
        let slug = Self.slug(track)
        guard let remote = try await self.manga(slug: slug, token: token) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not on Hikka.")
        }
        let read = try await read(slug: slug, token: token)?.track
        var merged = track
        merged.title = remote.title
        merged.remoteID = Self.number(slug)
        merged.libraryID = merged.remoteID
        merged.totalChapters = remote.totalChapters
        merged.remoteURL = remote.trackingURL
        if let read {
            merged.score = read.score
            merged.lastChapterRead = read.lastChapterRead
            merged.status = read.status
            merged.startDate = read.startDate
            merged.finishDate = read.finishDate
        }
        if merged.status != kind.completionStatus {
            let isRereading = merged.status == kind.rereadingStatus
            if !isRereading && hasReadChapters { merged.status = kind.readingStatus }
        }
        if read == nil {
            merged.status = hasReadChapters ? kind.readingStatus : 4
            merged.score = 0
        }
        return try await put(merged, slug: slug, token: token)
    }

    func update(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        return try await put(track, slug: Self.slug(track), token: token)
    }

    func refresh(_ track: YKTrack) async throws -> YKTrack {
        let token = try await session.validToken()
        let slug = Self.slug(track)
        guard let remote = try await manga(slug: slug, token: token) else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not on Hikka.")
        }
        guard let read = try await read(slug: slug, token: token)?.track else {
            throw YKTrackingError.http(kind, status: 404, message: "This title is not in your Hikka list.")
        }
        var result = track
        result.title = remote.title
        result.totalChapters = remote.totalChapters
        result.lastChapterRead = read.lastChapterRead
        result.score = read.score
        result.status = read.status
        result.startDate = read.startDate
        result.finishDate = read.finishDate
        return result
    }

    func delete(_ track: YKTrack) async throws {
        let token = try await session.validToken()
        guard let url = URL(string: "\(Self.api)/read/manga/\(Self.slug(track))") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        _ = try await http.success(kind, url, method: "DELETE", headers: headers(token))
    }

    private func put(_ track: YKTrack, slug: String, token: YKTrackerToken) async throws -> YKTrack {
        let read = try await read(slug: slug, token: token)
        var rereads = read.flatMap { YKTrackerSupport.int($0.fields, "rereads") } ?? 0
        if track.status == kind.rereadingStatus && rereads == 0 { rereads = 1 }
        var payload: [String: Any] = [
            "note": read?.fields["note"] as? String ?? "",
            "chapters": Int(track.lastChapterRead),
            "volumes": read.flatMap { YKTrackerSupport.int($0.fields, "volumes") } ?? 0,
            "rereads": rereads,
            "score": Int(track.score),
            "status": try Self.apiStatus(track.status),
            "start_date": track.startDate.map { Int($0.timeIntervalSince1970) } ?? NSNull(),
            "end_date": track.finishDate.map { Int($0.timeIntervalSince1970) } ?? NSNull(),
        ]
        if track.startDate == nil { payload["start_date"] = NSNull() }
        if track.finishDate == nil { payload["end_date"] = NSNull() }
        guard let url = URL(string: "\(Self.api)/read/manga/\(slug)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let body = try YKTrackerHTTP.jsonBody(payload)
        let data = try await http.success(
            kind, url, method: "PUT", headers: headers(token).merging(["Content-Type": "application/json"]) { $1 },
            body: body)
        var result = track
        if let object = YKTrackerHTTP.parseJSONObject(data), let read = readObject(object, track: track) {
            result.lastChapterRead = read.lastChapterRead
            result.score = read.score
            result.status = read.status
            result.startDate = read.startDate
            result.finishDate = read.finishDate
            if result.libraryID == nil { result.libraryID = result.remoteID }
        }
        return result
    }

    private func manga(slug: String, token: YKTrackerToken) async throws -> YKTrackSearchResult? {
        guard let url = URL(string: "\(Self.api)/manga/\(slug)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The manga URL is invalid.")
        }
        let (data, status) = try await http.data(kind, url, headers: headers(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the title.")
        }
        guard let object = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The title is not JSON.")
        }
        return searchResult(object)
    }

    private func read(slug: String, token: YKTrackerToken) async throws -> (track: YKTrack, fields: [String: Any])? {
        guard let url = URL(string: "\(Self.api)/read/manga/\(slug)") else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list URL is invalid.")
        }
        let (data, status) = try await http.data(kind, url, headers: headers(token))
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw YKTrackingError.http(kind, status: status, message: "Could not read the list entry.")
        }
        guard let object = YKTrackerHTTP.parseJSONObject(data) else {
            throw YKTrackingError.invalidResponse(kind, detail: "The list entry is not JSON.")
        }
        var track = YKTrack(
            id: "", mangaID: "", trackerID: kind.rawValue, remoteID: Self.number(slug),
            title: "", status: Self.status(object["status"] as? String))
        track.lastChapterRead = YKTrackerSupport.double(object, "chapters") ?? 0
        track.score = Double(YKTrackerSupport.int(object, "score") ?? 0)
        track.startDate = Self.epoch(object["start_date"])
        track.finishDate = Self.epoch(object["end_date"])
        return (track, object)
    }

    private func readObject(_ object: [String: Any], track: YKTrack) -> YKTrack? {
        guard object["status"] as? String != nil else { return nil }
        var result = track
        result.lastChapterRead = YKTrackerSupport.double(object, "chapters") ?? track.lastChapterRead
        result.score = Double(YKTrackerSupport.int(object, "score") ?? Int(track.score))
        result.status = Self.status(object["status"] as? String)
        result.startDate = Self.epoch(object["start_date"])
        result.finishDate = Self.epoch(object["end_date"])
        return result
    }

    private func searchResult(_ object: [String: Any]) -> YKTrackSearchResult {
        let slug = object["slug"] as? String ?? ""
        let read = (object["read"] as? [[String: Any]])?.first
        let id = Self.number(slug)
        var result = YKTrackSearchResult(
            trackerID: kind.rawValue,
            remoteID: id,
            title: Self.title(object),
            summary: "",
            coverURL: object["image"] as? String ?? "",
            totalChapters: YKTrackerSupport.int(object, "chapters") ?? 0,
            score: YKTrackerSupport.double(object, "score") ?? -1,
            trackingURL: "\(Self.site)/manga/\(slug)",
            publishingStatus: object["status"] as? String ?? "",
            publishingType: (object["media_type"] as? String ?? "").replacingOccurrences(of: "_", with: " "))
        if let read {
            result.startDate = Self.epochText(read["start_date"])
        }
        return result
    }

    private func headers(_ token: YKTrackerToken) -> [String: String] {
        ["auth": token.accessToken, "accept": "application/json"]
    }

    private static func title(_ object: [String: Any]) -> String {
        (object["title_ua"] as? String)
            ?? (object["title_en"] as? String)
            ?? (object["title_original"] as? String)
            ?? ""
    }

    private static func slug(_ track: YKTrack) -> String {
        let parts = track.remoteURL.split(separator: "/")
        return parts.count > 4 ? String(parts[4]) : String(track.remoteID)
    }

    /// UUID.nameUUIDFromBytes(input).mostSignificantBits & Long.MAX_VALUE.
    static func number(_ slug: String) -> Int64 {
        var digest = Array(Insecure.MD5.hash(data: Data(slug.utf8)))
        digest[6] = (digest[6] & 0x0F) | 0x30
        digest[8] = (digest[8] & 0x3F) | 0x80
        var value: UInt64 = 0
        for index in 0..<8 { value = (value << 8) | UInt64(digest[index]) }
        return Int64(value & 0x7FFF_FFFF_FFFF_FFFF)
    }

    private static func epoch(_ raw: Any?) -> Date? {
        guard let value = raw as? TimeInterval, value > 0 else { return nil }
        return Date(timeIntervalSince1970: value)
    }

    private static func epochText(_ raw: Any?) -> String {
        guard let value = raw as? TimeInterval, value > 0 else { return "" }
        return YKTrackerSupport.dateOnly(Date(timeIntervalSince1970: value)) ?? ""
    }

    private static func apiStatus(_ status: Int) throws -> String {
        switch status {
        case 0: "reading"
        case 1: "completed"
        case 2: "on_hold"
        case 3: "dropped"
        case 4: "planned"
        case 5: "reading"
        default: throw YKTrackingError.invalidResponse(.hikka, detail: "Unknown status \(status).")
        }
    }

    private static func status(_ text: String?) -> Int {
        switch text {
        case "completed": 1
        case "on_hold": 2
        case "dropped": 3
        case "planned": 4
        default: 0
        }
    }
}
