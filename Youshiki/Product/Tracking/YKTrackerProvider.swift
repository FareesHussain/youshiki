import Foundation

/// The twelve trackers of Mihon v0.21.2, in the app's fixed order.
/// Raw values are the provider ids used by Mihon, so a restored binding keeps its meaning.
enum YKTrackerID: Int, CaseIterable, Codable, Sendable, Identifiable {
    case myAnimeList = 1
    case aniList = 2
    case kitsu = 3
    case shikimori = 4
    case bangumi = 5
    case komga = 6
    case mangaUpdates = 7
    case kavita = 8
    case suwayomi = 9
    case hikka = 10
    case mangaBaka = 11
    case comick = 12

    var id: Int { rawValue }

    /// TrackerManager.trackers order in the source (`TrackerManager.kt`).
    static let displayOrder: [YKTrackerID] = [
        .mangaBaka, .myAnimeList, .aniList, .kitsu, .shikimori, .bangumi,
        .komga, .mangaUpdates, .kavita, .suwayomi, .hikka, .comick,
    ]

    var name: String {
        switch self {
        case .myAnimeList: "MyAnimeList"
        case .aniList: "AniList"
        case .kitsu: "Kitsu"
        case .shikimori: "Shikimori"
        case .bangumi: "Bangumi"
        case .komga: "Komga"
        case .mangaUpdates: "MangaUpdates"
        case .kavita: "Kavita"
        case .suwayomi: "Suwayomi"
        case .hikka: "Hikka"
        case .mangaBaka: "MangaBaka"
        case .comick: "Comick"
        }
    }

    /// Enhanced trackers bind only to their own source and never search.
    var isEnhanced: Bool {
        switch self {
        case .komga, .kavita, .suwayomi: true
        default: false
        }
    }

    var supportsReadingDates: Bool {
        switch self {
        case .myAnimeList, .aniList, .kitsu, .hikka, .mangaBaka: true
        default: false
        }
    }

    var supportsPrivateTracking: Bool {
        switch self {
        case .aniList, .kitsu, .bangumi, .mangaBaka: true
        default: false
        }
    }

    var authMethod: YKTrackerAuthMethod {
        switch self {
        case .myAnimeList: .browserPublicClient
        case .aniList: .browserImplicitToken
        case .mangaBaka, .comick: .browserPublicPKCE
        case .shikimori, .bangumi, .hikka: .browserRegisteredClient
        case .kitsu: .passwordRegisteredClient
        case .mangaUpdates: .usernamePassword
        case .komga, .kavita, .suwayomi: .enhanced
        }
    }

    var statuses: [YKTrackerStatus] {
        switch self {
        case .myAnimeList:
            [.init(value: 1, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 3, title: "On hold"),
             .init(value: 4, title: "Dropped"), .init(value: 6, title: "Plan to read"), .init(value: 7, title: "Rereading")]
        case .aniList, .shikimori:
            [.init(value: 1, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 3, title: "On hold"),
             .init(value: 4, title: "Dropped"), .init(value: 5, title: "Plan to read"), .init(value: 6, title: "Rereading")]
        case .kitsu:
            [.init(value: 1, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 3, title: "On hold"),
             .init(value: 4, title: "Dropped"), .init(value: 5, title: "Plan to read")]
        case .bangumi:
            [.init(value: 3, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 4, title: "On hold"),
             .init(value: 5, title: "Dropped"), .init(value: 1, title: "Plan to read")]
        case .komga, .kavita, .suwayomi:
            [.init(value: 1, title: "Unread"), .init(value: 2, title: "Reading"), .init(value: 3, title: "Completed")]
        case .mangaUpdates:
            [.init(value: 0, title: "Reading List"), .init(value: 2, title: "Complete List"), .init(value: 4, title: "On Hold List"),
             .init(value: 3, title: "Unfinished List"), .init(value: 1, title: "Wish List")]
        case .hikka:
            [.init(value: 0, title: "Reading"), .init(value: 1, title: "Completed"), .init(value: 2, title: "On hold"),
             .init(value: 3, title: "Dropped"), .init(value: 4, title: "Plan to read"), .init(value: 5, title: "Rereading")]
        case .mangaBaka:
            [.init(value: 1, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 3, title: "Paused"),
             .init(value: 4, title: "Dropped"), .init(value: 5, title: "Plan to read"), .init(value: 6, title: "Rereading"),
             .init(value: 7, title: "Considering")]
        case .comick:
            [.init(value: 1, title: "Reading"), .init(value: 2, title: "Completed"), .init(value: 3, title: "On hold"),
             .init(value: 4, title: "Dropped"), .init(value: 5, title: "Plan to read")]
        }
    }

    var readingStatus: Int {
        switch self {
        case .bangumi: 3
        case .mangaUpdates: 0
        case .hikka: 0
        case .komga, .kavita, .suwayomi: 2
        default: 1
        }
    }

    var completionStatus: Int {
        switch self {
        case .bangumi: 2
        case .mangaUpdates: 2
        case .hikka: 1
        case .komga, .kavita, .suwayomi: 3
        default: 2
        }
    }

    /// nil means the provider has no rereading state (Mihon uses -1).
    var rereadingStatus: Int? {
        switch self {
        case .myAnimeList: 7
        case .aniList, .shikimori: 6
        case .hikka: 5
        case .mangaBaka: 6
        default: nil
        }
    }

    var completionRule: YKTrackerCompletionRule {
        switch self {
        case .myAnimeList, .aniList, .kitsu, .hikka, .mangaBaka: .finishWithDate
        case .shikimori, .bangumi, .komga, .kavita, .suwayomi: .finishWithoutDate
        case .mangaUpdates, .comick: .readingOnly
        }
    }

    /// Providers that set the start date when the first chapter is reported as read.
    var startsReadingAtFirstChapter: Bool {
        switch self {
        case .myAnimeList, .aniList, .kitsu, .hikka, .mangaBaka, .comick: true
        default: false
        }
    }

    /// The default status for a new binding when no chapter was read.
    var planToReadStatus: Int {
        switch self {
        case .myAnimeList: 6
        case .aniList, .kitsu, .shikimori, .mangaBaka, .comick: 5
        case .bangumi, .mangaUpdates: 1
        case .hikka: 4
        case .komga, .kavita, .suwayomi: 1
        }
    }

    /// Enhanced services are connected explicitly, only when a matching real source exists.
    var enhancedPreferenceKey: String? {
        switch self {
        case .komga: "tracking.enhanced.komga"
        case .kavita: "tracking.enhanced.kavita"
        case .suwayomi: "tracking.enhanced.suwayomi"
        default: nil
        }
    }

    func statusTitle(_ value: Int) -> String? {
        statuses.first { $0.value == value }?.title
    }

    /// Source proof: EnhancedTracker.getAcceptedSources in each provider file.
    func accepts(sourceName: String, packageName: String) -> Bool {
        let name = sourceName.lowercased()
        let package = packageName.lowercased()
        switch self {
        case .komga:
            return name.contains("komga") || package.contains("komga")
        case .kavita:
            return name.contains("kavita") || package.contains("kavita")
        case .suwayomi:
            return name.contains("suwayomi") || name.contains("tachidesk")
                || package.contains("suwayomi") || package.contains("tachidesk")
        default:
            return false
        }
    }
}

struct YKTrackerStatus: Hashable, Sendable {
    let value: Int
    let title: String
}

enum YKTrackerAuthMethod: Sendable {
    /// OAuth with an upstream public client that needs no secret on iOS.
    case browserPublicClient
    /// AniList's implicit flow returns the token in the callback fragment.
    case browserImplicitToken
    /// OAuth with PKCE and a public client, no secret.
    case browserPublicPKCE
    /// OAuth where the token exchange needs a client secret. The owner registers the client.
    case browserRegisteredClient
    /// Username and password against a registered client.
    case passwordRegisteredClient
    /// Username and password with no client registration.
    case usernamePassword
    /// Komga, Kavita and Suwayomi are activated by a matching real source.
    case enhanced
}

enum YKTrackerCompletionRule: Sendable {
    case finishWithDate
    case finishWithoutDate
    case readingOnly
}

/// Score scales. The score is always stored in the provider's native scale, as in Mihon.
enum YKTrackerScoreFormat: Hashable, Sendable {
    case mal
    case anilist(YKAniListScoreType)
    case kitsu(YKKitsuRatingSystem)
    case shikimori
    case bangumi
    case mangaUpdates
    case hikka
    case mangaBaka(YKMangaBakaScoreStep)
    case comick
    case none

    var choices: [String] {
        switch self {
        case .mal, .shikimori, .bangumi, .hikka, .comick:
            return (0...10).map(String.init)
        case .anilist(let type):
            switch type {
            case .point10: return (0...10).map(String.init)
            case .point100: return (0...100).map(String.init)
            case .point5: return (0...5).map { "\($0) ★" }
            case .point3: return ["-", "😦", "😐", "😊"]
            case .point10Decimal: return (0...100).map { Self.decimal(Double($0) / 10) }
            }
        case .kitsu(let system):
            switch system {
            case .simple: return ["-", "😡", "😐", "😊", "😀"]
            case .regular:
                return (0...10).map { "\(Self.decimal(Double($0) / 2)) ★" }
            case .advanced:
                return ["0"] + (2...20).map { Self.decimal(Double($0) / 2) }
            }
        case .mangaUpdates:
            return (0...10).flatMap { decimal -> [String] in
                switch decimal {
                case 0: return ["-"]
                case 10: return ["10.0"]
                default: return (0...9).map { "\(decimal).\($0)" }
                }
            }
        case .mangaBaka(let step):
            return stride(from: 0, through: 100, by: step.rawValue).map(String.init)
        case .none:
            return []
        }
    }

    func score(at index: Int) -> Double {
        let clamped = max(0, min(index, choices.count - 1))
        switch self {
        case .mal, .shikimori, .bangumi, .hikka, .comick:
            return Double(clamped)
        case .anilist(let type):
            switch type {
            case .point10: return Double(clamped) * 10
            case .point100, .point10Decimal: return Double(clamped)
            case .point5: return clamped == 0 ? 0 : Double(clamped) * 20 - 10
            case .point3: return clamped == 0 ? 0 : Double(clamped) * 25 + 10
            }
        case .kitsu(let system):
            guard clamped > 0 else { return 0 }
            let scale: [Int]
            switch system {
            case .simple: scale = Array(stride(from: 2, through: 20, by: 6))
            case .regular: scale = Array(stride(from: 2, through: 20, by: 2))
            case .advanced: scale = Array(2...20)
            }
            return Double(scale[min(clamped - 1, scale.count - 1)])
        case .mangaUpdates:
            guard clamped > 0 else { return 0 }
            return Double(choices[clamped].replacingOccurrences(of: "-", with: "0")) ?? 0
        case .mangaBaka(let step):
            return Double(clamped * step.rawValue)
        case .none:
            return 0
        }
    }

    func display(_ score: Double) -> String {
        switch self {
        case .mal, .shikimori, .bangumi, .hikka, .comick:
            return String(Int(score))
        case .anilist(let type):
            switch type {
            case .point10: return String(Int(score) / 10)
            case .point100: return String(Int(score))
            case .point5:
                if score == 0 { return "0 ★" }
                return "\(Int((score + 10) / 20)) ★"
            case .point3:
                if score == 0 { return "0" }
                if score <= 35 { return "😦" }
                if score <= 60 { return "😐" }
                return "😊"
            case .point10Decimal: return Self.decimal(score / 10)
            }
        case .kitsu(let system):
            let scale: [Int]
            let list: [String]
            switch system {
            case .simple: scale = Array(stride(from: 2, through: 20, by: 6)); list = choices
            case .regular: scale = Array(stride(from: 2, through: 20, by: 2)); list = choices
            case .advanced: scale = Array(2...20); list = choices
            }
            let index = scale.lastIndex { Double($0) <= score }.map { $0 + 1 } ?? 0
            return list[min(index, list.count - 1)]
        case .mangaUpdates:
            if score < 0 { return "-" }
            return String(format: "%.1f", score)
        case .mangaBaka:
            return String(Int(score))
        case .none:
            return ""
        }
    }

    /// The picker index for a stored score, matching Mihon's `getScoreList().indexOf(displayScore)`.
    func index(of score: Double) -> Int {
        choices.firstIndex(of: display(score)) ?? 0
    }

    /// A 10-point scale value for statistics (Mihon get10PointScore).
    func tenPointScore(_ score: Double) -> Double {
        switch self {
        case .anilist, .mangaBaka: return score / 10
        case .kitsu: return score / 2
        default: return score
        }
    }

    private static func decimal(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.1f", value)
    }
}

enum YKAniListScoreType: String, CaseIterable, Sendable {
    case point100 = "POINT_100"
    case point10 = "POINT_10"
    case point10Decimal = "POINT_10_DECIMAL"
    case point5 = "POINT_5"
    case point3 = "POINT_3"
}

enum YKKitsuRatingSystem: String, CaseIterable, Sendable {
    case simple
    case regular
    case advanced
}

enum YKMangaBakaScoreStep: Int, CaseIterable, Sendable {
    case one = 1
    case five = 5
    case ten = 10
    case twenty = 20
    case twentyFive = 25
}

struct YKTrackerDescriptor: Hashable, Sendable, Identifiable {
    let kind: YKTrackerID
    let scoreFormat: YKTrackerScoreFormat

    var id: Int { kind.rawValue }
    var name: String { kind.name }
    var isEnhanced: Bool { kind.isEnhanced }
    var statuses: [YKTrackerStatus] { kind.statuses }
    var supportsReadingDates: Bool { kind.supportsReadingDates }
    var supportsPrivateTracking: Bool { kind.supportsPrivateTracking }
    var authMethod: YKTrackerAuthMethod { kind.authMethod }
    var scoreChoices: [String] { scoreFormat.choices }
}

/// Pure read-progress rule for automatic completion and mark-read sync.
enum YKTrackerProgressRule {
    struct Outcome: Equatable, Sendable {
        var status: Int
        var startDate: Date?
        var finishDate: Date?
    }

    /// Chapter completion or mark-read (`didReadChapter == true`).
    static func afterRead(
        kind: YKTrackerID,
        status: Int,
        progress: Double,
        totalChapters: Int,
        startedAt: Date?,
        finishedAt: Date?,
        now: Date
    ) -> Outcome {
        var outcome = Outcome(status: status, startDate: startedAt, finishDate: finishedAt)
        guard status != kind.completionStatus else { return outcome }

        switch kind.completionRule {
        case .finishWithDate, .finishWithoutDate:
            let reachedTotal = totalChapters > 0 && Int64(progress) == Int64(totalChapters)
            if reachedTotal {
                outcome.status = kind.completionStatus
                if kind.completionRule == .finishWithDate { outcome.finishDate = now }
                return outcome
            }
            if let rereading = kind.rereadingStatus, status == rereading {
                return outcome
            }
            outcome.status = kind.readingStatus
            if kind.startsReadingAtFirstChapter && progress == 1 { outcome.startDate = now }
        case .readingOnly:
            outcome.status = kind.readingStatus
            if kind == .comick {
                guard status != kind.readingStatus else { return outcome }
                if progress == 1 { outcome.startDate = now }
            }
        }
        return outcome
    }

    /// Explicit "last chapter read" edit, matching BaseTracker.setRemoteLastChapterRead.
    static func afterProgressEdit(
        kind: YKTrackerID,
        status: Int,
        oldProgress: Double,
        newProgress: Double,
        totalChapters: Int,
        finishedAt: Date?,
        now: Date
    ) -> Outcome {
        var outcome = Outcome(status: status, startDate: nil, finishDate: finishedAt)
        if oldProgress == 0, oldProgress < newProgress, status != kind.rereadingStatus {
            outcome.status = kind.readingStatus
        }
        if totalChapters != 0, Int64(newProgress) == Int64(totalChapters) {
            outcome.status = kind.completionStatus
            outcome.finishDate = now
        }
        return outcome
    }
}
