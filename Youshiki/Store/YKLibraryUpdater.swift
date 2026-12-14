import Foundation
import Network
import UIKit
import UserNotifications
import OSLog

private let updateLogger = Logger(subsystem: "app.farees.youshiki", category: "updates")

// MARK: - Report types

enum YKUpdateSkipReason: String, Codable, Sendable, Equatable {
    case notInLibrary
    case notAlwaysUpdate
    case completed
    case hasUnread
    case notStarted
    case outsideReleasePeriod
    case categoryExcluded
    case automaticOff
    case deviceRestricted
}

struct YKUpdateSkip: Codable, Sendable, Equatable, Identifiable {
    var mangaID: String
    var title: String
    var sourceID: String
    var reason: YKUpdateSkipReason
    var id: String { mangaID + "\u{1F}" + reason.rawValue }
}

struct YKUpdateFailure: Codable, Sendable, Equatable, Identifiable {
    var mangaID: String
    var title: String
    var sourceID: String
    var message: String
    var id: String { mangaID + "\u{1F}" + message }
}

struct YKUpdateWarning: Codable, Sendable, Equatable, Identifiable {
    var mangaID: String?
    var message: String
    var id: String { (mangaID ?? "") + "\u{1F}" + message }
}

struct YKUpdateOutcome: Codable, Sendable, Equatable, Identifiable {
    var mangaID: String
    var title: String
    var sourceID: String
    var added: Int
    var removed: Int
    var restored: Int
    var newChapters: Int
    var seconds: Double
    var id: String { mangaID }
}

struct YKLibraryUpdateReport: Codable, Sendable, Equatable {
    var startedAt: Date
    var finishedAt: Date
    var manual: Bool
    var cancelled: Bool
    var newChapterCount: Int
    var outcomes: [YKUpdateOutcome]
    var skipped: [YKUpdateSkip]
    var failures: [YKUpdateFailure]
    var warnings: [YKUpdateWarning]

    var didChangeAnything: Bool { !outcomes.isEmpty }
}

struct YKLibraryUpdateProgress: Sendable, Equatable {
    var total: Int
    var completed: Int
    var failed: Int
    var newChapters: Int
    var currentTitles: [String]
    var cancelling: Bool
    var startedAt: Date

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(completed) / Double(total))
    }
}

struct YKUpdateGuard: Sendable, Equatable {
    var allowed: Bool
    var reason: String?
}

struct YKUpcomingItem: Sendable, Hashable {
    var manga: YKManga
    var expectedNextUpdate: Date
}

enum YKUpdateError: LocalizedError, Equatable {
    case alreadyRunning
    case restricted(String)
    case partial(Int)
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .alreadyRunning: "An update is already running."
        case .restricted(let reason): reason
        case .partial(let count): "\(count) title\(count == 1 ? "" : "s") could not be refreshed. The others were saved."
        case .unavailable(let message): message
        }
    }
}

// MARK: - Updater

private final class YKPathProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !finished else { return false }
        finished = true
        return true
    }
}

private final class YKMonitorBox: @unchecked Sendable {
    let monitor = NWPathMonitor()
}

/// Library chapter refresh. One job per context. It refreshes each library title's
/// chapter list through the source, never the source latest feed, and writes one
/// atomic reading transaction per title. A failed title never rolls back another.
@MainActor
final class YKLibraryUpdater {
    private static let reportFileName = "library-update.json"
    private static let lastUpdatedKey = "library_update_last_timestamp"
    private static let unseenCountKey = "library_unseen_updates_count"
    private static let updateIntervalKey = "pref_library_update_interval_key"
    private static let deviceRestrictionsKey = "library_update_restriction"
    private static let mangaRestrictionsKey = "library_update_manga_restriction"
    private static let updateCategoriesKey = "library_update_categories"
    private static let updateCategoriesExcludeKey = "library_update_categories_exclude"
    private static let titleUpdateKey = "pref_update_library_manga_titles"
    private static let autoMetadataKey = "auto_update_metadata"
    private static let markDuplicateKey = "mark_duplicate_read_chapter_read"
    private static let downloadNewKey = "download_new"

    private struct ReportHistory: Codable, Sendable {
        var runs: [YKLibraryUpdateReport]
    }

    private struct Target: Sendable {
        let manga: YKManga
        let entry: LibraryEntry
        let unreadCount: Int
        let totalChapters: Int
        let hasStarted: Bool
        let nextUpdate: Date?
    }

    private enum MetadataMode: Sendable {
        case preference
        case metadata
        case covers
    }

    private struct SyncSummary: Sendable {
        var manga: YKManga
        var added: Int
        var removed: Int
        var restored: Int
        var newChapterCount: Int
        var unreadCount: Int
        var releaseChapters: [YKChapter]
        var removedChapterIDs: [String]
        var categories: [String]
        var readNumbers: Set<Double>
    }

    private struct ProcessResult: Sendable {
        var outcome: YKUpdateOutcome?
        var skip: YKUpdateSkip?
        var failure: YKUpdateFailure?
        var warnings: [YKUpdateWarning]
        var queuedDownloads = false
    }

    /// Carries the transaction result out of the `@Sendable` update closure.
    /// The reading store runs the closure synchronously on its actor.
    private final class SyncSink: @unchecked Sendable {
        var summary: SyncSummary?
    }

    private let context: YKAppContext
    private let reportFile: JSONFile<ReportHistory>

    private(set) var isRunning = false
    private(set) var progress: YKLibraryUpdateProgress?
    private(set) var lastReport: YKLibraryUpdateReport?
    private(set) var lastReportSaveError: String?
    private var cancelRequested = false
    private var startedAt = Date()

    /// Called on the main actor for every progress change. It is not retained by the updater.
    var progressHandler: (@MainActor (YKLibraryUpdateProgress) -> Void)?

    init(context: YKAppContext) {
        self.context = context
        reportFile = JSONFile(
            url: context.paths.root.appendingPathComponent(Self.reportFileName),
            schemaVersion: 1
        )
    }

    // MARK: Public actions

    func loadLastReport() throws -> YKLibraryUpdateReport? {
        let history = try reportFile.load()
        lastReport = history?.runs.last
        return lastReport
    }

    func cancel() {
        guard isRunning else { return }
        cancelRequested = true
        progress?.cancelling = true
        publishProgress()
    }

    /// Automatic runs must pass the user's device restrictions. Manual runs do not.
    func canRunAutomaticUpdate() async -> YKUpdateGuard {
        guard !isRunning else {
            return YKUpdateGuard(allowed: false, reason: "An update is already running.")
        }
        let interval = context.preferences.int(Self.updateIntervalKey, default: 0)
        guard interval > 0 else {
            return YKUpdateGuard(allowed: false, reason: "Automatic updates are off. Set an interval in Settings.")
        }
        if context.preferences.bool("library_auto_update_skip_low_battery", default: false),
           ProcessInfo.processInfo.isLowPowerModeEnabled {
            return YKUpdateGuard(allowed: false, reason: "Low Power Mode is on.")
        }
        let restrictions = Set(context.preferences.strings(Self.deviceRestrictionsKey, default: ["wifi"]))
        let path = await Self.currentNetworkPath(timeout: 2)
        guard path.connected else {
            return YKUpdateGuard(allowed: false, reason: "No network connection.")
        }
        if restrictions.contains("wifi"), !path.wifi {
            return YKUpdateGuard(allowed: false, reason: "Wi-Fi is required for automatic updates.")
        }
        if restrictions.contains("network_not_metered"), path.metered {
            return YKUpdateGuard(allowed: false, reason: "A metered network is not allowed for automatic updates.")
        }
        if restrictions.contains("ac") {
            let state = UIDevice.current.batteryState
            guard state == .charging || state == .full else {
                return YKUpdateGuard(allowed: false, reason: "Connect the charger for automatic updates.")
            }
        }
        return YKUpdateGuard(allowed: true, reason: nil)
    }

    /// Refreshes every title in `mangaIDs`, or every library title when nil.
    /// Throws `CancellationError` after the finished partial result is saved.
    func update(mangaIDs: [String]? = nil, manual: Bool = true) async throws {
        guard !isRunning else { throw YKUpdateError.alreadyRunning }
        if !manual {
            let gate = await canRunAutomaticUpdate()
            guard gate.allowed else { throw YKUpdateError.restricted(gate.reason ?? "Automatic update restricted.") }
            // A manual run can start while the automatic gate awaits the network path.
            guard !isRunning else { throw YKUpdateError.alreadyRunning }
        }

        isRunning = true
        cancelRequested = false
        lastReportSaveError = nil
        startedAt = Date()
        progress = YKLibraryUpdateProgress(
            total: 0, completed: 0, failed: 0, newChapters: 0,
            currentTitles: [], cancelling: false, startedAt: startedAt)
        publishProgress()
        context.preferences.set(startedAt.timeIntervalSince1970, for: Self.lastUpdatedKey)
        defer {
            isRunning = false
            progress = nil
        }

        var outcomes: [YKUpdateOutcome] = []
        var skipped: [YKUpdateSkip] = []
        var failures: [YKUpdateFailure] = []
        var warnings: [YKUpdateWarning] = []
        var queuedDownloads = false
        var reportWritten = false

        do {
            try await YKEngineAPI.prepare(paths: context.paths)
            let state = try await context.reading.snapshot()
            let entries = try await context.library.entries()
            let plan = makePlan(entries: entries, state: state, mangaIDs: mangaIDs, manual: manual)
            skipped = plan.skipped
            progress?.total = plan.targets.count + plan.skipped.count
            for _ in plan.skipped {
                progress?.completed += 1
                publishProgress()
            }

            let groups = Dictionary(grouping: plan.targets, by: { $0.manga.sourceID })
                .sorted { $0.key < $1.key }
                .map(\.value)
            let concurrency = max(1, YoushikiPolicy.libraryUpdateConcurrency)
            var timedOut = false

            outer: for start in stride(from: 0, to: groups.count, by: concurrency) {
                if cancelRequested || Task.isCancelled { break }
                let slice = Array(groups[start..<min(start + concurrency, groups.count)])
                let batch = await withTaskGroup(of: [ProcessResult].self) { group in
                    for sourceTargets in slice {
                        group.addTask { await self.processGroup(sourceTargets, mode: .preference) }
                    }
                    var collected: [ProcessResult] = []
                    for await part in group { collected.append(contentsOf: part) }
                    return collected
                }
                for result in batch {
                    if let outcome = result.outcome { outcomes.append(outcome) }
                    if let skip = result.skip { skipped.append(skip) }
                    if let failure = result.failure { failures.append(failure) }
                    warnings.append(contentsOf: result.warnings)
                    queuedDownloads = queuedDownloads || result.queuedDownloads
                }
                if cancelRequested || Task.isCancelled { break outer }
                if Date().timeIntervalSince(startedAt) > YoushikiPolicy.updateRunTimeout {
                    timedOut = true
                    failures.append(YKUpdateFailure(
                        mangaID: "", title: "Library update", sourceID: "",
                        message: "The update stopped after \(Int(YoushikiPolicy.updateRunTimeout)) seconds."))
                    break outer
                }
            }

            let cancelled = cancelRequested || Task.isCancelled
            if queuedDownloads, !cancelled {
                do {
                    try await context.downloads.resume()
                } catch {
                    warnings.append(YKUpdateWarning(
                        mangaID: nil,
                        message: "New chapters were queued, but the download queue did not start: \(error.localizedDescription)"))
                }
            }
            let report = makeReport(
                startedAt: startedAt, manual: manual, cancelled: cancelled || timedOut,
                outcomes: outcomes, skipped: skipped, failures: failures, warnings: warnings)
            lastReport = report
            persist(report)
            reportWritten = true
            finish(report)
            if cancelled || timedOut { throw CancellationError() }
        } catch {
            if !reportWritten {
                let isCancellation = error is CancellationError
                let report = makeReport(
                    startedAt: startedAt, manual: manual, cancelled: isCancellation,
                    outcomes: outcomes, skipped: skipped,
                    failures: failures.isEmpty
                        ? [YKUpdateFailure(mangaID: "", title: "Library update", sourceID: "",
                                           message: error.localizedDescription)]
                        : failures,
                    warnings: warnings)
                lastReport = report
                persist(report)
                finish(report)
            }
            throw error
        }
    }

    /// Explicit metadata request. It respects the title setting and preserves custom covers.
    func refreshMetadata(mangaIDs: [String]? = nil) async throws {
        guard !isRunning else { throw YKUpdateError.alreadyRunning }
        do {
            try await context.images.clearCache(kind: .cover)
        } catch {
            throw YKUpdateError.unavailable("The cover cache could not be cleared: \(error.localizedDescription)")
        }
        try await runMetadata(mangaIDs: mangaIDs, mode: .metadata)
    }

    /// Explicit cover request. It clears the cover cache, then refreshes stored cover URLs.
    func refreshCovers(mangaIDs: [String]? = nil) async throws {
        guard !isRunning else { throw YKUpdateError.alreadyRunning }
        do {
            try await context.images.clearCache(kind: .cover)
        } catch {
            throw YKUpdateError.unavailable("The cover cache could not be cleared: \(error.localizedDescription)")
        }
        try await runMetadata(mangaIDs: mangaIDs, mode: .covers)
    }

    /// Real stored release dates for the Upcoming screen. No date is estimated here.
    func upcoming() async throws -> [YKUpcomingItem] {
        let state = try await context.reading.snapshot()
        let entries = try await context.library.entries()
        let included = Set(context.preferences.strings("pref_filter_upcoming_included_categories", default: []))
        let excluded = Set(context.preferences.strings("pref_filter_upcoming_excluded_categories", default: []))
        let today = Calendar.current.startOfDay(for: Date())
        var items: [YKUpcomingItem] = []
        for entry in entries {
            let manga = state.mangas[entry.id] ?? YKManga(entry: entry)
            guard manga.status == 1 || manga.status == 4 else { continue }
            guard let next = Self.nextUpdateDate(for: entry.id, state: state), next >= today else { continue }
            let categories = Set(state.categoryIDs[entry.id] ?? [])
            guard YKUpdateRules.categoryMatches(categoryIDs: categories, included: included, excluded: excluded) else {
                continue
            }
            items.append(YKUpcomingItem(manga: manga, expectedNextUpdate: next))
        }
        return items.sorted {
            if $0.expectedNextUpdate != $1.expectedNextUpdate {
                return $0.expectedNextUpdate < $1.expectedNextUpdate
            }
            return $0.manga.title.localizedCaseInsensitiveCompare($1.manga.title) == .orderedAscending
        }
    }

    // MARK: Planning

    private struct UpdatePlan {
        var targets: [Target]
        var skipped: [YKUpdateSkip]
    }

    private func makePlan(
        entries: [LibraryEntry], state: YKReadingState, mangaIDs: [String]?, manual: Bool
    ) -> UpdatePlan {
        let wanted = mangaIDs.map(Set.init)
        let included = Set(context.preferences.strings(Self.updateCategoriesKey, default: []))
        let excluded = Set(context.preferences.strings(Self.updateCategoriesExcludeKey, default: []))
        let restrictions = Set(context.preferences.strings(Self.mangaRestrictionsKey, default: [
            "manga_fully_read", "manga_ongoing", "manga_started", "manga_outside_release_period",
        ]))
        let now = Date()
        var targets: [Target] = []
        var skipped: [YKUpdateSkip] = []

        if let wanted {
            let known = Set(entries.map(\.id))
            for id in wanted.subtracting(known).sorted() {
                skipped.append(YKUpdateSkip(mangaID: id, title: id, sourceID: "", reason: .notInLibrary))
            }
        }

        let candidates = entries
            .filter { wanted?.contains($0.id) ?? true }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        for entry in candidates {
            let manga = state.mangas[entry.id] ?? YKManga(entry: entry)
            let chapters = state.chapters[entry.id] ?? []
            let progress = chapters.compactMap { state.progress[$0.id] }
            let unread = chapters.reduce(into: 0) { count, chapter in
                if state.progress[chapter.id]?.isRead != true { count += 1 }
            }
            let started = progress.contains { $0.page > 0 || $0.isRead }
            let next = Self.nextUpdateDate(for: entry.id, state: state)
            let categories = Set(state.categoryIDs[entry.id] ?? [])

            // A selection or category call already chose its titles. A global library call obeys the category setting.
            if wanted == nil,
               !YKUpdateRules.categoryMatches(categoryIDs: categories, included: included, excluded: excluded) {
                skipped.append(YKUpdateSkip(mangaID: entry.id, title: manga.title,
                                            sourceID: manga.sourceID, reason: .categoryExcluded))
                continue
            }
            if Self.optionInt(state.mangaOptions[entry.id]?["updateStrategy"]) == 1, !chapters.isEmpty {
                skipped.append(YKUpdateSkip(mangaID: entry.id, title: manga.title,
                                            sourceID: manga.sourceID, reason: .notAlwaysUpdate))
                continue
            }
            guard YKUpdateRules.passesSmartRestrictions(
                manga: manga, unreadCount: unread, totalChapters: chapters.count,
                hasStarted: started, nextUpdate: next, restrictions: restrictions, now: now
            ) else {
                let reason: YKUpdateSkipReason
                if restrictions.contains("manga_fully_read"), unread != 0 {
                    reason = .hasUnread
                } else if restrictions.contains("manga_ongoing"), manga.status == 2 {
                    reason = .completed
                } else if restrictions.contains("manga_started"), chapters.count > 0, !started {
                    reason = .notStarted
                } else {
                    reason = .outsideReleasePeriod
                }
                skipped.append(YKUpdateSkip(mangaID: entry.id, title: manga.title,
                                            sourceID: manga.sourceID, reason: reason))
                continue
            }
            targets.append(Target(
                manga: manga, entry: entry, unreadCount: unread, totalChapters: chapters.count,
                hasStarted: started, nextUpdate: next))
        }
        return UpdatePlan(targets: targets, skipped: skipped)
    }

    // MARK: Processing

    private func processGroup(_ targets: [Target], mode: MetadataMode) async -> [ProcessResult] {
        var results: [ProcessResult] = []
        for target in targets {
            if cancelRequested || Task.isCancelled { break }
            progress?.currentTitles = [target.manga.title]
            publishProgress()
            let itemStart = Date()
            do {
                let result = try await process(target, mode: mode, itemStart: itemStart)
                results.append(result)
            } catch is CancellationError {
                cancelRequested = true
                break
            } catch {
                results.append(ProcessResult(
                    failure: YKUpdateFailure(
                        mangaID: target.manga.id, title: target.manga.title,
                        sourceID: target.manga.sourceID, message: error.localizedDescription),
                    warnings: []))
                progress?.failed += 1
            }
            progress?.completed += 1
            publishProgress()
        }
        return results
    }

    private func process(_ target: Target, mode: MetadataMode, itemStart: Date) async throws -> ProcessResult {
        let prefs = context.preferences
        let isStillInLibrary: Bool
        do {
            isStillInLibrary = try await context.library.entry(id: target.entry.id) != nil
        } catch {
            throw error
        }
        guard isStillInLibrary else {
            return ProcessResult(
                skip: YKUpdateSkip(
                    mangaID: target.entry.id, title: target.manga.title,
                    sourceID: target.manga.sourceID, reason: .notInLibrary),
                warnings: [])
        }
        let detailsWanted = mode != .preference || prefs.bool(Self.autoMetadataKey, default: false)
        let incoming: [YKChapter]
        let remote: YKManga?
        do {
            incoming = try await YKEngineAPI.chapters(
                sourceID: target.manga.sourceID, mangaURL: target.manga.url)
            guard !incoming.isEmpty else {
                throw YKUpdateError.unavailable("The source returned no chapters.")
            }
            remote = detailsWanted
                ? try await YKEngineAPI.details(sourceID: target.manga.sourceID, mangaURL: target.manga.url)
                : nil
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw error
        }
        try Task.checkCancellation()
        if cancelRequested { throw CancellationError() }

        let now = Date()
        let sink = SyncSink()
        let updateTitles = prefs.bool(Self.titleUpdateKey, default: false)
        let markDuplicate = prefs.strings(Self.markDuplicateKey, default: []).contains("new")
        let coverOnly = mode == .covers
        let includeMetadata = remote != nil && !coverOnly
        let forceCover = mode != .preference
        let entry = target.entry
        do {
            try await context.reading.update { state in
                sink.summary = try Self.applySync(
                    state: &state,
                    entry: entry,
                    remote: remote,
                    incoming: incoming,
                    now: now,
                    updateTitles: updateTitles,
                    includeMetadata: includeMetadata,
                    forceCover: forceCover,
                    markDuplicateNewAsRead: markDuplicate,
                    maximumTombstones: YoushikiPolicy.chapterTombstoneLimit)
            }
        } catch {
            throw error
        }
        guard let summary = sink.summary else {
            throw YKUpdateError.unavailable("The chapter list could not be saved.")
        }

        var warnings: [YKUpdateWarning] = []
        if !summary.removedChapterIDs.isEmpty {
            do {
                try await context.downloads.cancelQueued(chapterIDs: summary.removedChapterIDs)
            } catch {
                warnings.append(YKUpdateWarning(
                    mangaID: entry.id,
                    message: "Queued downloads for removed chapters did not cancel: \(error.localizedDescription)"))
            }
        }
        let entryUpdate = LibraryEntry(
            sourceID: entry.sourceID,
            mangaURL: entry.mangaURL,
            title: summary.manga.title,
            author: summary.manga.author,
            thumbnailURL: summary.manga.thumbnailURL,
            status: entry.status,
            lastReadChapterURL: entry.lastReadChapterURL,
            lastReadAt: entry.lastReadAt,
            unreadCount: summary.unreadCount,
            addedAt: entry.addedAt)
        do {
            _ = try await context.library.upsert(entryUpdate)
        } catch {
            warnings.append(YKUpdateWarning(
                mangaID: entry.id,
                message: "Chapters were saved, but the library row did not update: \(error.localizedDescription)"))
        }

        var queuedDownloads = false
        if prefs.bool(Self.downloadNewKey, default: false), !summary.releaseChapters.isEmpty {
            do {
                try await context.downloads.enqueueNewChapters(
                    manga: summary.manga,
                    newChapters: summary.releaseChapters,
                    categories: summary.categories,
                    readNumbers: summary.readNumbers)
                queuedDownloads = true
            } catch {
                warnings.append(YKUpdateWarning(
                    mangaID: entry.id,
                    message: "Could not queue new chapters: \(error.localizedDescription)"))
            }
        }

        return ProcessResult(
            outcome: YKUpdateOutcome(
                mangaID: entry.id, title: summary.manga.title, sourceID: entry.sourceID,
                added: summary.added, removed: summary.removed, restored: summary.restored,
                newChapters: summary.newChapterCount,
                seconds: Date().timeIntervalSince(itemStart)),
            warnings: warnings,
            queuedDownloads: queuedDownloads)
    }

    // MARK: Atomic sync

    nonisolated private static func applySync(
        state: inout YKReadingState,
        entry: LibraryEntry,
        remote: YKManga?,
        incoming: [YKChapter],
        now: Date,
        updateTitles: Bool,
        includeMetadata: Bool,
        forceCover: Bool,
        markDuplicateNewAsRead: Bool,
        maximumTombstones: Int
    ) throws -> SyncSummary {
        var manga = state.mangas[entry.id] ?? YKManga(entry: entry)
        if let remote {
            manga = mergeMetadata(
                manga, remote: remote, updateTitle: updateTitles,
                includeMetadata: includeMetadata, forceCover: forceCover)
        }
        manga.sourceID = entry.sourceID
        manga.url = entry.mangaURL
        state.mangas[entry.id] = manga

        let oldChapters = state.chapters[entry.id] ?? []
        let options = state.mangaOptions[entry.id] ?? [:]
        let previousUpdates = Dictionary(
            state.updates.filter { $0.manga.id == entry.id }.map { ($0.chapter.id, $0.fetchedAt) },
            uniquingKeysWith: { first, _ in first })
        let listFetchedAt = state.fetchedAt[entry.id]
        let records = oldChapters.map { chapter -> YKChapterRecord in
            let progress = state.progress[chapter.id]
            return YKChapterRecord(
                url: chapter.url,
                name: chapter.name,
                number: chapter.number,
                uploadedAt: chapter.uploadedAt,
                scanlator: chapter.scanlator,
                page: progress?.page ?? 0,
                pageCount: progress?.pageCount ?? 0,
                isRead: progress?.isRead ?? false,
                isBookmarked: progress?.isBookmarked ?? false,
                lastReadAt: progress?.lastReadAt,
                secondsRead: progress?.secondsRead ?? 0,
                fetchedAt: previousUpdates[chapter.id] ?? listFetchedAt)
        }
        let excludedScanlators = Set(stringArray(options["excludedScanlators"]))
        let diff = YKChapterDiff.apply(
            existing: records,
            incoming: incoming.map {
                YKChapterIncoming(
                    url: $0.url, name: $0.name, number: $0.number,
                    uploadedAt: $0.uploadedAt, scanlator: $0.scanlator)
            },
            now: now,
            tombstones: tombstones(from: options),
            markDuplicateNewAsRead: markDuplicateNewAsRead,
            excludedScanlators: excludedScanlators,
            maximumTombstones: maximumTombstones)

        let removedIDs = Set(oldChapters.lazy
            .filter { diff.removedURLs.contains($0.url) }
            .map(\.id))
        for id in removedIDs {
            state.progress[id] = nil
        }
        state.history.removeAll { entry in removedIDs.contains(entry.chapter.id) }

        var storedChapters: [YKChapter] = []
        var releaseChapters: [YKChapter] = []
        var chapterByURL: [String: YKChapter] = [:]
        for record in diff.chapters {
            let chapter = YKChapter(
                sourceID: entry.sourceID,
                mangaURL: entry.mangaURL,
                url: record.url,
                name: record.name,
                number: record.number,
                uploadedAt: record.uploadedAt,
                scanlator: record.scanlator)
            storedChapters.append(chapter)
            chapterByURL[record.url] = chapter
            var progress = state.progress[chapter.id] ?? YKChapterProgress()
            progress.isRead = record.isRead
            progress.isBookmarked = record.isBookmarked
            if record.pageCount > 0 {
                progress.pageCount = record.pageCount
                progress.page = min(max(0, record.page), record.pageCount - 1)
            } else {
                progress.pageCount = 0
                progress.page = max(0, record.page)
            }
            progress.lastReadAt = record.lastReadAt
            progress.secondsRead = record.secondsRead
            state.progress[chapter.id] = progress
            if diff.releaseURLs.contains(record.url) {
                releaseChapters.append(chapter)
            }
        }
        state.chapters[entry.id] = storedChapters

        state.updates.removeAll { $0.manga.id == entry.id }
        for record in diff.chapters {
            guard let chapter = chapterByURL[record.url] else { continue }
            let date = previousUpdates[chapter.id]
                ?? (diff.updateURLs.contains(record.url) ? record.fetchedAt : nil)
            if let date {
                state.updates.append(YKUpdateEntry(manga: manga, chapter: chapter, fetchedAt: date))
            }
        }

        let customInterval = optionInt(options["fetchInterval"])
        var mutableOptions = options
        mutableOptions["removedReadNumbers"] = .array(diff.tombstones.readNumbers.sorted().map { .double($0) })
        mutableOptions["removedBookmarkedNumbers"] = .array(
            diff.tombstones.bookmarkedNumbers.sorted().map { .double($0) })
        mutableOptions["removedFetchDates"] = .object(Dictionary(
            uniqueKeysWithValues: diff.tombstones.fetchDates.map {
                (String($0.key), .double($0.value.timeIntervalSince1970))
            }))
        let customDays: Int? = customInterval.flatMap { $0 < 0 ? -$0 : nil }
        let schedule = releaseSchedule(
            records: diff.chapters,
            customInterval: customDays,
            today: now,
            storedNext: dateOption(mutableOptions["nextUpdate"]),
            foundRelease: !diff.releaseURLs.isEmpty)
        mutableOptions["fetchInterval"] = .int(customInterval.map { $0 < 0 ? $0 : schedule.interval } ?? schedule.interval)
        mutableOptions["nextUpdate"] = .string(isoString(schedule.nextUpdate))
        state.mangaOptions[entry.id] = mutableOptions
        state.fetchedAt[entry.id] = now

        var unread = 0
        var readNumbers = Set<Double>()
        for chapter in storedChapters {
            if state.progress[chapter.id]?.isRead != true { unread += 1 }
            else if chapter.number >= 0 { readNumbers.insert(chapter.number) }
        }
        return SyncSummary(
            manga: manga,
            added: diff.addedURLs.count,
            removed: diff.removedURLs.count,
            restored: diff.restoredURLs.count,
            newChapterCount: diff.releaseURLs.count,
            unreadCount: unread,
            releaseChapters: releaseChapters,
            removedChapterIDs: Array(removedIDs),
            categories: state.categoryIDs[entry.id] ?? [],
            readNumbers: readNumbers)
    }

    // MARK: Metadata only

    private func runMetadata(mangaIDs: [String]?, mode: MetadataMode) async throws {
        guard !isRunning else { throw YKUpdateError.alreadyRunning }
        isRunning = true
        cancelRequested = false
        lastReportSaveError = nil
        startedAt = Date()
        progress = YKLibraryUpdateProgress(
            total: 0, completed: 0, failed: 0, newChapters: 0,
            currentTitles: [], cancelling: false, startedAt: startedAt)
        publishProgress()
        defer {
            isRunning = false
            progress = nil
        }

        var failures = 0
        do {
            try await YKEngineAPI.prepare(paths: context.paths)
            let entries = try await context.library.entries()
            let wanted = mangaIDs.map(Set.init)
            let targets = entries
                .filter { wanted?.contains($0.id) ?? true }
                .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            progress?.total = targets.count
            for entry in targets {
                if cancelRequested || Task.isCancelled { throw CancellationError() }
                progress?.currentTitles = [entry.title]
                publishProgress()
                do {
                    let remote = try await YKEngineAPI.details(
                        sourceID: entry.sourceID, mangaURL: entry.mangaURL)
                    let sink = SyncSink()
                    let updateTitles = context.preferences.bool(Self.titleUpdateKey, default: false)
                    let includeMetadata = mode == .metadata
                    try await context.reading.update { state in
                        var manga = state.mangas[entry.id] ?? YKManga(entry: entry)
                        manga = Self.mergeMetadata(
                            manga, remote: remote, updateTitle: updateTitles,
                            includeMetadata: includeMetadata, forceCover: true)
                        manga.sourceID = entry.sourceID
                        manga.url = entry.mangaURL
                        state.mangas[entry.id] = manga
                        sink.summary = SyncSummary(
                            manga: manga, added: 0, removed: 0, restored: 0,
                            newChapterCount: 0, unreadCount: entry.unreadCount, releaseChapters: [],
                            removedChapterIDs: [], categories: state.categoryIDs[entry.id] ?? [], readNumbers: [])
                    }
                    if let manga = sink.summary?.manga {
                        _ = try await context.library.upsert(LibraryEntry(
                            sourceID: entry.sourceID, mangaURL: entry.mangaURL, title: manga.title,
                            author: manga.author, thumbnailURL: manga.thumbnailURL, status: entry.status,
                            lastReadChapterURL: entry.lastReadChapterURL, lastReadAt: entry.lastReadAt,
                            unreadCount: entry.unreadCount, addedAt: entry.addedAt))
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    failures += 1
                    progress?.failed += 1
                }
                progress?.completed += 1
                publishProgress()
            }
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
            if failures > 0 { throw YKUpdateError.partial(failures) }
        }
    }

    // MARK: Report and progress

    private func makeReport(
        startedAt: Date, manual: Bool, cancelled: Bool,
        outcomes: [YKUpdateOutcome], skipped: [YKUpdateSkip],
        failures: [YKUpdateFailure], warnings: [YKUpdateWarning]
    ) -> YKLibraryUpdateReport {
        YKLibraryUpdateReport(
            startedAt: startedAt,
            finishedAt: Date(),
            manual: manual,
            cancelled: cancelled,
            newChapterCount: outcomes.reduce(0) { $0 + $1.newChapters },
            outcomes: outcomes,
            skipped: skipped,
            failures: failures,
            warnings: warnings)
    }

    private func persist(_ report: YKLibraryUpdateReport) {
        var runs: [YKLibraryUpdateReport]
        do {
            runs = try reportFile.load()?.runs ?? []
        } catch {
            lastReportSaveError = "The old report could not be read: \(error.localizedDescription)"
            runs = []
        }
        runs.append(report)
        if runs.count > YoushikiPolicy.updateReportLimit {
            runs.removeFirst(runs.count - YoushikiPolicy.updateReportLimit)
        }
        do {
            try reportFile.save(ReportHistory(runs: runs))
        } catch {
            lastReportSaveError = "The update report could not be saved: \(error.localizedDescription)"
        }
    }

    private func finish(_ report: YKLibraryUpdateReport) {
        if report.newChapterCount > 0 {
            let current = context.preferences.int(Self.unseenCountKey, default: 0)
            context.preferences.set(current + report.newChapterCount, for: Self.unseenCountKey)
        }
        NotificationCenter.default.post(name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
        NotificationCenter.default.post(name: .ykLibraryChanged, object: nil)
        Task { @MainActor [weak self, context] in
            if report.newChapterCount > 0 { await self?.notifyNewChapters(report) }
            do {
                try await context.tracking.flush()
            } catch {
                updateLogger.error("Tracking sync needs a retry. The queue keeps the pending changes.")
            }
        }
    }

    private func notifyNewChapters(_ report: YKLibraryUpdateReport) async {
        let center = UNUserNotificationCenter.current()
        do {
            var settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined, report.manual,
               YKAppLockController.shared.isContentAvailable {
                guard try await center.requestAuthorization(options: [.alert, .badge, .sound]) else { return }
                settings = await center.notificationSettings()
            }
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
            let text = YKNotificationPrivacy.content(
                title: YKText("New chapters"),
                body: YKPlural("manga_num_chapters", count: report.newChapterCount),
                preferences: context.preferences)
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.userInfo = ["destination": "updates"]
            if !YKNotificationPrivacy.hidesContent(preferences: context.preferences) {
                content.badge = NSNumber(value: context.preferences.int(Self.unseenCountKey))
            }
            try await center.add(UNNotificationRequest(identifier: "library.updates", content: content, trigger: nil))
        } catch {
            updateLogger.error("The update notification did not post. New chapters stay in Updates.")
        }
    }

    private func publishProgress() {
        guard let progress else { return }
        progressHandler?(progress)
    }

    // MARK: Static data helpers

    nonisolated static func nextUpdateDate(for mangaID: String, state: YKReadingState) -> Date? {
        dateOption(state.mangaOptions[mangaID]?["nextUpdate"])
    }

    private nonisolated static func dateOption(_ value: YKValue?) -> Date? {
        switch value {
        case .string(let text):
            return parseISODate(text)
        case .int(let number):
            return epochDate(Double(number))
        case .double(let number):
            return epochDate(number)
        default:
            return nil
        }
    }

    private nonisolated static func epochDate(_ value: Double) -> Date? {
        guard value.isFinite, value > 0 else { return nil }
        // A backup may store milliseconds. Seconds are the Mihon preference shape.
        let seconds = value > 10_000_000_000 ? value / 1_000 : value
        return Date(timeIntervalSince1970: seconds)
    }

    nonisolated private static func mergeMetadata(
        _ current: YKManga,
        remote: YKManga,
        updateTitle: Bool,
        includeMetadata: Bool,
        forceCover: Bool
    ) -> YKManga {
        var manga = current
        if updateTitle, !remote.title.isEmpty {
            manga.title = remote.title
        }
        if includeMetadata {
            if let author = remote.author { manga.author = author }
            if let artist = remote.artist { manga.artist = artist }
            if let description = remote.description { manga.description = description }
            if !remote.genres.isEmpty { manga.genres = remote.genres }
            manga.status = remote.status
            if let name = remote.sourceName { manga.sourceName = name }
            if let stable = remote.stableSourceID { manga.stableSourceID = stable }
        }
        if let thumbnail = remote.thumbnailURL, !thumbnail.isEmpty,
           forceCover || thumbnail != current.thumbnailURL {
            manga.thumbnailURL = thumbnail
        }
        return manga
    }

    /// Estimated interval and next check day from real chapter dates, or the user's negative custom interval.
    nonisolated private static func releaseSchedule(
        records: [YKChapterRecord],
        customInterval: Int?,
        today: Date,
        storedNext: Date?,
        foundRelease: Bool
    ) -> (interval: Int, nextUpdate: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: today)
        let latestPlausible = todayStart.addingTimeInterval(86_400)
        func days(_ dates: [Date]) -> [Date] {
            let unique = Set(dates
                .map { calendar.startOfDay(for: $0) }
                .filter { $0 <= latestPlausible })
            return unique.sorted(by: >)
        }
        let uploadDays = days(records.compactMap(\.uploadedAt))
        let fetchDays = days(records.compactMap(\.fetchedAt))
        let history: [Date]
        if uploadDays.count >= 3 {
            history = Array(uploadDays.prefix(10))
        } else if fetchDays.count >= 3 {
            history = Array(fetchDays.prefix(10))
        } else {
            history = []
        }
        let maximumInterval = max(1, YoushikiPolicy.upcomingWindowDays)
        let defaultInterval = max(1, maximumInterval / 4)
        var interval: Int
        if let customInterval {
            interval = min(max(1, customInterval), maximumInterval)
        } else if history.count >= 2 {
            let gaps = zip(history, history.dropFirst()).map { newer, older in
                max(1, Int(calendar.dateComponents([.day], from: older, to: newer).day ?? defaultInterval))
            }.sorted()
            interval = min(max(1, gaps[(gaps.count - 1) / 2]), maximumInterval)
        } else {
            interval = defaultInterval
        }
        if interval < 1 { interval = 1 }

        let lastRelease = uploadDays.first ?? fetchDays.first
        if !foundRelease, let storedNext,
           storedNext >= todayStart.addingTimeInterval(-86_400),
           storedNext <= todayStart.addingTimeInterval(86_400) {
            return (interval, storedNext)
        }
        if foundRelease {
            return (interval, todayStart.addingTimeInterval(Double(interval) * 86_400))
        }
        let anchor = lastRelease ?? todayStart
        var next = anchor.addingTimeInterval(Double(interval) * 86_400)
        var guardCount = 0
        while next < todayStart, guardCount < 64 {
            next = next.addingTimeInterval(Double(interval) * 86_400)
            guardCount += 1
        }
        let cap = todayStart.addingTimeInterval(Double(maximumInterval) * 86_400)
        return (interval, min(next, cap))
    }

    nonisolated private static func tombstones(from options: [String: YKValue]) -> YKChapterTombstones {
        let read = Set(numberArray(options["removedReadNumbers"]).filter { $0 >= 0 })
        let bookmarked = Set(numberArray(options["removedBookmarkedNumbers"]).filter { $0 >= 0 })
        var dates: [Double: Date] = [:]
        if case .object(let object)? = options["removedFetchDates"] {
            for (key, value) in object {
                if let number = Double(key), let seconds = numberValue(value) {
                    dates[number] = Date(timeIntervalSince1970: seconds)
                }
            }
        }
        return YKChapterTombstones(readNumbers: read, bookmarkedNumbers: bookmarked, fetchDates: dates)
    }

    nonisolated private static func optionInt(_ value: YKValue?) -> Int? {
        switch value {
        case .int(let number): number
        case .double(let number): Int(number)
        default: nil
        }
    }

    nonisolated private static func numberValue(_ value: YKValue) -> Double? {
        switch value {
        case .int(let number): Double(number)
        case .double(let number): number
        default: nil
        }
    }

    nonisolated private static func numberArray(_ value: YKValue?) -> [Double] {
        guard case .array(let values)? = value else { return [] }
        return values.compactMap(numberValue)
    }

    nonisolated private static func stringArray(_ value: YKValue?) -> [String] {
        guard case .array(let values)? = value else { return [] }
        return values.compactMap {
            if case .string(let text) = $0 { return text }
            return nil
        }
    }

    nonisolated private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    nonisolated private static func parseISODate(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withFullDate]
        return formatter.date(from: text)
    }

    // MARK: Network

    private nonisolated static func currentNetworkPath(
        timeout: TimeInterval
    ) async -> (connected: Bool, wifi: Bool, metered: Bool) {
        await withCheckedContinuation { continuation in
            let box = YKMonitorBox()
            let probe = YKPathProbe()
            let queue = DispatchQueue(label: "app.farees.youshiki.update-network")
            box.monitor.pathUpdateHandler = { path in
                guard probe.claim() else { return }
                box.monitor.cancel()
                continuation.resume(returning: (
                    path.status == .satisfied,
                    path.usesInterfaceType(.wifi),
                    path.isExpensive || path.isConstrained))
            }
            box.monitor.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                guard probe.claim() else { return }
                box.monitor.cancel()
                continuation.resume(returning: (false, false, true))
            }
        }
    }
}
