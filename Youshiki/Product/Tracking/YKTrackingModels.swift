import Foundation

/// One local binding to a tracker. The record is durable and lives in `YKReadingState.tracks`
/// keyed by `id`, the same role as Mihon's `track` table row.
struct YKTrack: Codable, Hashable, Sendable, Identifiable {
    /// manga.id + U+001F + trackerID.
    var id: String
    var mangaID: String
    var trackerID: Int
    var remoteID: Int64
    var libraryID: Int64?
    var title: String
    var lastChapterRead: Double
    var totalChapters: Int
    var status: Int
    /// Provider-native score scale (Mihon stores it the same way).
    var score: Double
    var remoteURL: String
    var startDate: Date?
    var finishDate: Date?
    var isPrivate: Bool
    var updatedAt: Date

    init(
        id: String, mangaID: String, trackerID: Int, remoteID: Int64, libraryID: Int64? = nil,
        title: String, lastChapterRead: Double = 0, totalChapters: Int = 0, status: Int,
        score: Double = 0, remoteURL: String = "", startDate: Date? = nil, finishDate: Date? = nil,
        isPrivate: Bool = false, updatedAt: Date = Date()
    ) {
        self.id = id
        self.mangaID = mangaID
        self.trackerID = trackerID
        self.remoteID = remoteID
        self.libraryID = libraryID
        self.title = title
        self.lastChapterRead = lastChapterRead
        self.totalChapters = totalChapters
        self.status = status
        self.score = score
        self.remoteURL = remoteURL
        self.startDate = startDate
        self.finishDate = finishDate
        self.isPrivate = isPrivate
        self.updatedAt = updatedAt
    }

    static func identifier(mangaID: String, tracker: YKTrackerID) -> String {
        mangaID + "\u{1F}" + String(tracker.rawValue)
    }

    var kind: YKTrackerID? { YKTrackerID(rawValue: trackerID) }
}

/// A remote search hit, before it becomes a binding.
struct YKTrackSearchResult: Codable, Hashable, Sendable, Identifiable {
    var trackerID: Int
    var remoteID: Int64
    var title: String
    var authors: [String] = []
    var artists: [String] = []
    var summary: String = ""
    var coverURL: String = ""
    var totalChapters: Int = 0
    /// Provider average score in its native scale; -1 when unknown.
    var score: Double = -1
    var trackingURL: String = ""
    var publishingStatus: String = ""
    var publishingType: String = ""
    var startDate: String = ""

    var id: String { String(trackerID) + ":" + String(remoteID) }
}

/// One local change that the remote write did not accept.
struct YKPendingTrackUpdate: Codable, Hashable, Sendable {
    var trackID: String
    var mangaID: String
    var trackerID: Int
    var patch: YKTrackPatch
    var createdAt: Date
    var attempts: Int
    var lastError: String?
    /// Bumped whenever a newer intent is merged. A flush removes only the revision it processed.
    var revision: Int

    private enum CodingKeys: String, CodingKey {
        case trackID, mangaID, trackerID, patch, createdAt, attempts, lastError, revision
    }

    init(
        track: YKTrack, patch: YKTrackPatch, now: Date = Date(), error: String? = nil
    ) {
        self.trackID = track.id
        self.mangaID = track.mangaID
        self.trackerID = track.trackerID
        self.patch = patch
        self.createdAt = now
        self.attempts = error == nil ? 0 : 1
        self.lastError = error
        self.revision = 1
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        trackID = try container.decode(String.self, forKey: .trackID)
        mangaID = try container.decode(String.self, forKey: .mangaID)
        trackerID = try container.decode(Int.self, forKey: .trackerID)
        patch = try container.decode(YKTrackPatch.self, forKey: .patch)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        attempts = try container.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
        lastError = try container.decodeIfPresent(String.self, forKey: .lastError)
        revision = try container.decodeIfPresent(Int.self, forKey: .revision) ?? 1
    }

    /// A later intent wins field by field. Progress only increases, so a retry can never lower a remote value.
    func merged(with newer: YKPendingTrackUpdate) -> YKPendingTrackUpdate {
        var result = self
        result.patch = patch.merged(with: newer.patch)
        result.createdAt = min(createdAt, newer.createdAt)
        result.attempts = max(attempts, newer.attempts)
        result.lastError = newer.lastError ?? lastError
        result.revision = max(revision, newer.revision) + 1
        return result
    }

    func applied(to track: YKTrack, now: Date = Date()) -> YKTrack { patch.applied(to: track, now: now) }
}

/// Field-wise intent. A clear flag exists because `nil` also means "no change".
struct YKTrackPatch: Codable, Hashable, Sendable {
    var lastChapterRead: Double?
    var status: Int?
    var score: Double?
    var isPrivate: Bool?
    var startDate: Date?
    var clearStartDate: Bool = false
    var finishDate: Date?
    var clearFinishDate: Bool = false

    init(
        lastChapterRead: Double? = nil, status: Int? = nil, score: Double? = nil,
        isPrivate: Bool? = nil, startDate: Date? = nil, clearStartDate: Bool = false,
        finishDate: Date? = nil, clearFinishDate: Bool = false
    ) {
        self.lastChapterRead = lastChapterRead
        self.status = status
        self.score = score
        self.isPrivate = isPrivate
        self.startDate = startDate
        self.clearStartDate = clearStartDate
        self.finishDate = finishDate
        self.clearFinishDate = clearFinishDate
    }

    var isEmpty: Bool {
        lastChapterRead == nil && status == nil && score == nil && isPrivate == nil
            && startDate == nil && !clearStartDate && finishDate == nil && !clearFinishDate
    }

    func merged(with newer: YKTrackPatch) -> YKTrackPatch {
        var result = self
        if let progress = newer.lastChapterRead {
            result.lastChapterRead = max(result.lastChapterRead ?? progress, progress)
        }
        if let status = newer.status { result.status = status }
        if let score = newer.score { result.score = score }
        if let isPrivate = newer.isPrivate { result.isPrivate = isPrivate }
        if newer.clearStartDate {
            result.startDate = nil
            result.clearStartDate = true
        } else if let date = newer.startDate {
            result.startDate = date
            result.clearStartDate = false
        }
        if newer.clearFinishDate {
            result.finishDate = nil
            result.clearFinishDate = true
        } else if let date = newer.finishDate {
            result.finishDate = date
            result.clearFinishDate = false
        }
        return result
    }

    func applied(to track: YKTrack, now: Date = Date(), exactProgress: Bool = false) -> YKTrack {
        var result = track
        if let progress = lastChapterRead {
            result.lastChapterRead = exactProgress ? progress : max(result.lastChapterRead, progress)
        }
        if let status { result.status = status }
        if let score { result.score = score }
        if let isPrivate { result.isPrivate = isPrivate }
        if clearStartDate { result.startDate = nil }
        if let startDate { result.startDate = startDate }
        if clearFinishDate { result.finishDate = nil }
        if let finishDate { result.finishDate = finishDate }
        result.updatedAt = now
        return result
    }
}

enum YKTrackingMerge {
    /// A remote refresh never lowers local progress and never drops a local library id.
    static func remote(_ remote: YKTrack, into local: YKTrack, now: Date = Date()) -> YKTrack {
        var result = local
        result.remoteID = remote.remoteID
        result.libraryID = remote.libraryID ?? local.libraryID
        result.title = remote.title.isEmpty ? local.title : remote.title
        result.status = remote.status
        result.score = remote.score
        result.startDate = remote.startDate
        result.finishDate = remote.finishDate
        result.isPrivate = remote.isPrivate
        result.lastChapterRead = max(local.lastChapterRead, remote.lastChapterRead)
        if remote.totalChapters > 0 { result.totalChapters = remote.totalChapters }
        result.updatedAt = now
        return result
    }

    /// The progress to write after a remote refresh: max of local, remote and queued intent.
    static func effectiveProgress(local: Double, remote: Double, queued: Double?) -> Double {
        max(local, max(remote, queued ?? 0))
    }

    /// A queued intent applied to a track, keeping the greater progress.
    static func queued(_ track: YKTrack, _ pending: YKPendingTrackUpdate, now: Date = Date()) -> YKTrack {
        pending.applied(to: track, now: now)
    }

    /// Commit a provider response against the latest local record. A newer local edit wins field by field;
    /// an unbound or rebound identity is never resurrected or overwritten.
    static func afterRemote(
        remote: YKTrack, latest: YKTrack, baseline: YKTrack, exactProgress: Bool,
        now: Date = Date()
    ) -> YKTrack {
        guard latest.remoteID == baseline.remoteID else { return latest }
        var result = self.remote(remote, into: latest, now: now)
        if latest.status != baseline.status { result.status = latest.status }
        if latest.score != baseline.score { result.score = latest.score }
        if latest.isPrivate != baseline.isPrivate { result.isPrivate = latest.isPrivate }
        if latest.startDate != baseline.startDate { result.startDate = latest.startDate }
        if latest.finishDate != baseline.finishDate { result.finishDate = latest.finishDate }
        if latest.totalChapters != baseline.totalChapters { result.totalChapters = latest.totalChapters }
        if latest.lastChapterRead != baseline.lastChapterRead {
            result.lastChapterRead = latest.lastChapterRead
        } else if exactProgress {
            result.lastChapterRead = remote.lastChapterRead
        } else {
            result.lastChapterRead = max(result.lastChapterRead, latest.lastChapterRead)
        }
        result.remoteID = latest.remoteID
        result.libraryID = latest.libraryID ?? remote.libraryID
        return result
    }
}

/// A queue entry is removed only when no newer intent replaced it.
enum YKTrackingQueuePolicy {
    static func removes(currentRevision: Int, processedRevision: Int) -> Bool {
        currentRevision == processedRevision
    }
}

/// A remote result may commit only to the same binding. A deleted binding stays deleted, and a
/// rebound binding keeps its new remote identity.
enum YKTrackingCommitPolicy {
    static func canCommit(latest: YKTrack?, baseline: YKTrack) -> Bool {
        guard let latest else { return false }
        return latest.remoteID == baseline.remoteID
    }
}

struct YKTrackerAccount: Hashable, Sendable {
    let kind: YKTrackerID
    var isConnected: Bool
    var displayName: String
    var needsClientRegistration: Bool
    var detail: String?
    var error: String?
}


/// The small shape Library needs for its tracker filters and the mean-score sort.
struct YKTrackerSummary: Sendable, Hashable, Identifiable {
    let id: Int
    let name: String
}

struct YKTrackingStatistics: Sendable, Equatable {
    var trackedTitleCount: Int
    var loggedInTrackerCount: Int
    var meanScore: Double?
    var scores: [Double]
    var titlesWithScore: Int
}

enum YKTrackingError: LocalizedError, Sendable, Equatable {
    case notLoggedIn(YKTrackerID)
    case loginExpired(YKTrackerID)
    case cancelled(YKTrackerID)
    case clientRegistrationRequired(YKTrackerID, registerURL: String)
    case configurationRequired(YKTrackerID, detail: String)
    case http(YKTrackerID, status: Int, message: String)
    case invalidResponse(YKTrackerID, detail: String)
    case oauthStateMismatch(YKTrackerID)
    case oauthDenied(YKTrackerID, message: String)
    case oauthRejected(YKTrackerID, detail: String)
    case enhancedSourceMissing(YKTrackerID)
    case enhancedServerMismatch(YKTrackerID)
    case sourcesUnavailable(String)
    case rateLimited(YKTrackerID)
    case storage(String)

    var errorDescription: String? {
        switch self {
        case .notLoggedIn(let kind):
            "Log in to \(kind.name)."
        case .loginExpired(let kind):
            "The \(kind.name) login expired. Log in again."
        case .cancelled(let kind):
            "The \(kind.name) login was cancelled."
        case .clientRegistrationRequired(let kind, let url):
            "\(kind.name) needs a client you register. Create one at \(url), then enter its client ID and secret."
        case .configurationRequired(let kind, let detail):
            "\(kind.name) needs setup. \(detail)"
        case .http(let kind, let status, let message):
            message.isEmpty ? "\(kind.name) returned HTTP \(status)." : "\(kind.name) returned HTTP \(status): \(message)"
        case .invalidResponse(let kind, let detail):
            "\(kind.name) sent data the app cannot read. \(detail)"
        case .oauthStateMismatch(let kind):
            "\(kind.name) returned a login response that does not match this request. Nothing was saved."
        case .oauthDenied(let kind, let message):
            "\(kind.name) did not approve the login. \(message)"
        case .oauthRejected(let kind, let detail):
            "\(kind.name) rejected the login. \(detail)"
        case .enhancedSourceMissing(let kind):
            "\(kind.name) needs its real source installed and configured first."
        case .enhancedServerMismatch(let kind):
            "This manga does not come from the \(kind.name) server you configured."
        case .sourcesUnavailable(let detail):
            "The source list is not ready. \(detail)"
        case .rateLimited(let kind):
            "\(kind.name) is rate limited. Try again in a minute."
        case .storage(let detail):
            "Tracking data could not be saved. \(detail)"
        }
    }
}
