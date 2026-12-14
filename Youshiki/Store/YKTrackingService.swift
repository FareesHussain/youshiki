import UIKit

/// Tracking for the twelve Mihon v0.21.2 providers. It owns binding records (stored in
/// `YKReadingState.tracks`), the durable retry queue, per-provider sessions and the provider adapters.
/// Tokens and client secrets live only in Keychain. Every remote failure keeps the local intent.
@MainActor
final class YKTrackingService {
    private let context: YKAppContext
    private var sessions: [YKTrackerID: YKTrackerSession] = [:]
    private var sourcesCache: [YKSource]?
    private let http = YKTrackerHTTP()
    private var flushTask: Task<Void, Error>?

    private static let retryQueueFile = "tracking-queue.json"

    init(context: YKAppContext) {
        self.context = context
    }

    // MARK: - Descriptors and accounts

    /// The twelve trackers in Mihon's `TrackerManager.trackers` order.
    func trackers() -> [YKTrackerDescriptor] {
        YKTrackerID.displayOrder.map { kind in
            YKTrackerDescriptor(kind: kind, scoreFormat: scoreFormat(kind))
        }
    }

    func account(_ kind: YKTrackerID) async -> YKTrackerAccount {
        if kind.isEnhanced {
            let enabled = kind.enhancedPreferenceKey.map { context.preferences.bool($0) } ?? false
            var source: YKSource?
            var sourceError: String?
            do {
                source = try await matchingSource(kind)
            } catch {
                sourceError = "The source list is not ready. \(error.localizedDescription)"
            }
            var detail: String?
            var error: String?
            if enabled && source == nil {
                detail = sourceError ?? "The matching source is not installed."
                error = sourceError
            }
            let name = await session(kind).displayName()
            return YKTrackerAccount(
                kind: kind, isConnected: enabled && source != nil, displayName: name,
                needsClientRegistration: false, detail: detail, error: error)
        }

        let blob = try? await session(kind).blob()
        let connected = blob?.token != nil && blob?.isExpired == false
        let requiresClient = YKTrackingAuth.requiresRegisteredClient(kind)
        let hasClient = blob?.client?.clientID.isEmpty == false
            && (blob?.client?.clientSecret ?? "").isEmpty == false
        let expired = blob?.isExpired == true
        var detail: String?
        if connected {
            detail = (blob?.displayName).flatMap { $0.isEmpty ? nil : $0 }
        } else if expired {
            detail = "Login expired. Log in again."
        } else if requiresClient && !hasClient {
            detail = "Client registration required."
        }
        return YKTrackerAccount(
            kind: kind, isConnected: connected, displayName: blob?.displayName ?? "",
            needsClientRegistration: requiresClient && !hasClient,
            detail: detail, error: expired && !connected ? detail : nil)
    }

    func loggedInTrackerSummaries() async -> [YKTrackerSummary] {
        var result: [YKTrackerSummary] = []
        for kind in YKTrackerID.displayOrder {
            if await isConnected(kind) {
                result.append(YKTrackerSummary(id: kind.rawValue, name: kind.name))
            }
        }
        return result
    }

    // MARK: - Login and configuration

    /// Browser OAuth login. Password providers use `passwordLogin` from the login sheet.
    func login(kind: YKTrackerID, presenting: UIViewController) async throws {
        if kind.isEnhanced {
            try await connectEnhanced(kind: kind)
            return
        }
        switch kind.authMethod {
        case .browserPublicClient, .browserImplicitToken, .browserPublicPKCE, .browserRegisteredClient:
            break
        case .passwordRegisteredClient, .usernamePassword:
            throw YKTrackingError.configurationRequired(
                kind, detail: "Enter the account details in the login sheet.")
        case .enhanced:
            return
        }
        let config = await session(kind).clientConfig()
        let request = try await YKTrackingAuth.authorizationRequest(kind: kind, config: config)
        guard let anchor = presenting.view.window ?? Self.keyWindow() else {
            throw YKTrackingError.configurationRequired(kind, detail: "No window can present the browser.")
        }
        let callback = try await YKTrackerWebLogin(kind: kind, anchor: anchor)
            .run(url: request.url, scheme: request.callbackScheme)
        let result = try await YKTrackingAuth.complete(request, callback: callback, config: config)
        try await applyLogin(result, kind: kind)
    }

    /// Kitsu and MangaUpdates. The password is used once and is never stored.
    func passwordLogin(
        kind: YKTrackerID, username: String, password: String
    ) async throws {
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty, !password.isEmpty else {
            throw YKTrackingError.configurationRequired(kind, detail: "Enter both fields.")
        }
        let result = try await provider(for: kind).passwordLogin(username: trimmedUser, password: password)
        try await applyLogin(result, kind: kind)
    }

    func configure(kind: YKTrackerID, clientID: String, clientSecret: String?) async throws {
        guard !kind.isEnhanced else { return }
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            throw YKTrackingError.configurationRequired(kind, detail: "Enter the client ID.")
        }
        let secret = clientSecret?.trimmingCharacters(in: .whitespacesAndNewlines)
        if YKTrackingAuth.requiresRegisteredClient(kind), (secret ?? "").isEmpty {
            throw YKTrackingError.clientRegistrationRequired(
                kind, registerURL: YKTrackingAuth.registrationURL(kind) ?? "the provider website")
        }
        try await session(kind).setClientConfig(
            YKTrackerClientConfig(clientID: id, clientSecret: (secret ?? "").isEmpty ? nil : secret))
    }

    func clientConfiguration(kind: YKTrackerID) async -> YKTrackerClientConfig? {
        await session(kind).clientConfig()
    }

    /// Shared login UI for Settings. The sheet presents itself; callers reload on appear.
    @discardableResult
    func presentLoginSheet(
        kind: YKTrackerID, from presenter: UIViewController
    ) -> YKTrackingLoginSheet {
        let sheet = YKTrackingLoginSheet(context: context, kind: kind)
        YKSheetController.present(sheet, from: presenter)
        return sheet
    }

    /// Turns on an enhanced service. It binds only to a real matching source; Kavita also proves the
    /// server and API key with a real token request.
    func connectEnhanced(
        kind: YKTrackerID, serverURL: String? = nil, apiKey: String? = nil
    ) async throws {
        guard kind.isEnhanced, let key = kind.enhancedPreferenceKey else {
            throw YKTrackingError.configurationRequired(kind, detail: "This is not an enhanced tracker.")
        }
        let source = try await matchingSource(kind)
        guard source != nil else {
            throw YKTrackingError.enhancedSourceMissing(kind)
        }
        if kind == .kavita {
            let raw = serverURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !raw.isEmpty {
                let keyValue = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard let url = URL(string: raw),
                      let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
                      url.host != nil, !keyValue.isEmpty else {
                    throw YKTrackingError.configurationRequired(
                        kind, detail: "Use the full server URL and non-empty API key.")
                }
                try await session(kind).setEnhancedServer(
                    YKTrackerClientConfig(clientID: raw, clientSecret: keyValue))
            }
            // Without an explicit pair this reads the real Kavita source preferences.
            try await provider(for: kind).verifyConnection()
        } else if kind == .suwayomi {
            try await provider(for: kind).verifyConnection()
        }
        context.preferences.set(true, for: key)
    }

    /// Removes only this provider's credentials. Bindings and queued local changes stay.
    func logout(kind: YKTrackerID) async throws {
        try await session(kind).clear()
        if let key = kind.enhancedPreferenceKey {
            context.preferences.set(false, for: key)
        }
    }

    // MARK: - Search and binding

    func search(kind: YKTrackerID, query: String) async throws -> [YKTrackSearchResult] {
        guard !kind.isEnhanced else {
            throw YKTrackingError.configurationRequired(
                kind, detail: "This service binds from the manga, not from a search.")
        }
        guard await isConnected(kind) else { throw YKTrackingError.notLoggedIn(kind) }
        do {
            return try await provider(for: kind).search(query)
        } catch {
            await expireIfNeeded(error, kind: kind)
            throw error
        }
    }

    func bind(
        kind: YKTrackerID, result: YKTrackSearchResult, manga: YKManga, isPrivate: Bool
    ) async throws -> YKTrack {
        guard !kind.isEnhanced else {
            throw YKTrackingError.configurationRequired(kind, detail: "This service binds from the manga.")
        }
        guard await isConnected(kind) else { throw YKTrackingError.notLoggedIn(kind) }
        let state = try await snapshot()
        let chapters = state.chapters[manga.id] ?? []
        let hasRead = YKTrackerSupport.hasReadChapter(chapters: chapters, state: state)
        var track = YKTrack(
            id: YKTrack.identifier(mangaID: manga.id, tracker: kind),
            mangaID: manga.id, trackerID: kind.rawValue, remoteID: result.remoteID,
            title: result.title,
            lastChapterRead: 0, totalChapters: result.totalChapters,
            status: hasRead ? kind.readingStatus : kind.planToReadStatus,
            score: 0, remoteURL: result.trackingURL, isPrivate: isPrivate)
        do {
            track = try await provider(for: kind).bind(
                track, manga: manga, hasReadChapters: hasRead, isPrivate: isPrivate)
            track = try await afterBind(track, state: state)
        } catch {
            await expireIfNeeded(error, kind: kind)
            throw error
        }
        try await upsert(track)
        // A new remote identity must not inherit intents from a previous binding.
        try? removePending(trackID: track.id)
        return track
    }

    /// Binds Komga, Kavita and Suwayomi automatically when their real source and server match.
    func bindEnhancedIfPossible(manga: YKManga) async throws {
        guard let sources = try? await loadSources() else { return }
        let state = try await snapshot()
        for kind in YKTrackerID.displayOrder where kind.isEnhanced {
            guard let key = kind.enhancedPreferenceKey,
                  context.preferences.bool(key),
                  !state.tracks.values.contains(where: {
                      $0.mangaID == manga.id && $0.trackerID == kind.rawValue
                  }),
                  YKEnhancedSupport.source(for: kind, manga: manga, sources: sources) != nil
            else { continue }
            do {
                let provider = YKTrackerRegistry.provider(
                    kind: kind, session: session(kind), http: http, sources: sources)
                guard var track = try await provider.match(manga) else { continue }
                track = try await syncEnhanced(track)
                try await upsert(track)
                try? removePending(trackID: track.id)
            } catch {
                // Mihon logs and continues: one unreachable enhanced server must not block a library add.
                continue
            }
        }
    }

    // MARK: - Reading sync

    /// Chapter completion (`manual == false`) or user mark-read (`manual == true`).
    /// Partial page progress is never sent. Failures are queued durably.
    func record(manga: YKManga, chapter: YKChapter, manual: Bool = false) async throws {
        guard chapter.number >= 0 else { return }
        guard context.preferences.bool("pref_auto_update_manga_sync_key", default: true) else { return }
        if manual {
            let setting = context.preferences.string(
                "pref_auto_update_manga_on_mark_read", default: "ALWAYS").lowercased()
            if setting == "never" { return }
            // "ask" is confirmed by Reader/Detail before it calls record(manual: true).
        }
        let state = try await snapshot()
        let tracks = state.tracks.values
            .filter { $0.mangaID == manga.id && chapter.number > $0.lastChapterRead }
            .sorted { $0.trackerID < $1.trackerID }
        var firstError: Error?
        for track in tracks {
            guard await isConnected(track.kind ?? .myAnimeList) else { continue }
            do {
                try await applyProgress(track, number: chapter.number)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
    }

    func recordMarkRead(manga: YKManga, chapters: [YKChapter]) async throws {
        let recognized = chapters.filter { $0.number >= 0 }
        guard let chapter = recognized.max(by: { $0.number < $1.number }) else { return }
        try await record(manga: manga, chapter: chapter, manual: true)
    }

    /// Sends every queued local change that a provider did not accept. A retry never lowers progress.
    /// Only one flush runs at a time, and each commit re-reads the queue so a newer intent survives.
    func flush() async throws {
        if let existing = flushTask { return try await existing.value }
        let task = Task { [weak self] in
            guard let self else { return }
            try await self.performFlush()
        }
        flushTask = task
        do {
            try await task.value
            flushTask = nil
        } catch {
            flushTask = nil
            throw error
        }
    }

    private func performFlush() async throws {
        let initial = try loadQueue()
        guard !initial.isEmpty else { return }
        var firstError: Error?
        for processed in initial.values.sorted(by: { $0.createdAt < $1.createdAt }) {
            var kind = YKTrackerID(rawValue: processed.trackerID)
            do {
                let state = try await snapshot()
                guard let track = state.tracks[processed.trackID] else {
                    try removePendingIfUnchanged(
                        trackID: processed.trackID, expectedRevision: processed.revision)
                    continue
                }
                guard let trackKind = track.kind else {
                    try removePendingIfUnchanged(
                        trackID: processed.trackID, expectedRevision: processed.revision)
                    continue
                }
                kind = trackKind
                // Take the newest intent now. A newer patch already contains the older one.
                guard try queueEntry(trackID: processed.trackID) != nil else { continue }
                guard await isConnected(trackKind) else {
                    try recordQueueFailure(
                        trackID: processed.trackID, processed: processed,
                        error: "Log in to the tracker to send this change.")
                    if firstError == nil { firstError = YKTrackingError.notLoggedIn(trackKind) }
                    continue
                }
                let provider = try await provider(for: trackKind)
                let remote = try await provider.refresh(track)
                // The user may have edited, unbound or rebound while the network call ran.
                let latestState = try await snapshot()
                guard let latestTrack = latestState.tracks[track.id] else {
                    try removePendingIfUnchanged(
                        trackID: processed.trackID, expectedRevision: processed.revision)
                    continue
                }
                guard latestTrack.remoteID == track.remoteID else {
                    // Rebound to a different remote entry. The old queued intent is stale.
                    try removePendingIfUnchanged(
                        trackID: processed.trackID, expectedRevision: processed.revision)
                    continue
                }
                guard let pending = try queueEntry(trackID: processed.trackID) else { continue }
                let effective = YKTrackingMerge.effectiveProgress(
                    local: max(track.lastChapterRead, latestTrack.lastChapterRead),
                    remote: remote.lastChapterRead,
                    queued: pending.patch.lastChapterRead)
                var outbound = YKTrackingMerge.afterRemote(
                    remote: remote, latest: latestTrack, baseline: track, exactProgress: false)
                var patch = pending.patch
                patch.lastChapterRead = effective
                outbound = patch.applied(to: outbound)
                outbound.lastChapterRead = max(outbound.lastChapterRead, effective)
                // Any intent that lands during update is a newer revision and stays queued.
                let updated = try await provider.update(outbound)
                _ = try await commitRemote(
                    remote: updated, baseline: outbound, exactProgress: false)
                try removePendingIfUnchanged(
                    trackID: pending.trackID, expectedRevision: pending.revision)
            } catch {
                if let kind { await expireIfNeeded(error, kind: kind) }
                try? recordQueueFailure(
                    trackID: processed.trackID, processed: processed,
                    error: error.localizedDescription)
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
    }

    func pendingChanges() throws -> [YKPendingTrackUpdate] {
        try loadQueue().values.sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: - Editing one binding

    func setStatus(_ status: Int, for track: YKTrack) async throws -> YKTrack {
        var patch = YKTrackPatch(status: status)
        if status == (track.kind?.completionStatus ?? status), track.totalChapters != 0 {
            patch.lastChapterRead = Double(track.totalChapters)
        }
        return try await edit(track, patch: patch, exactProgress: false)
    }

    func setProgress(_ number: Double, for track: YKTrack) async throws -> YKTrack {
        guard let kind = track.kind else { throw YKTrackingError.storage("Unknown tracker.") }
        let outcome = YKTrackerProgressRule.afterProgressEdit(
            kind: kind, status: track.status, oldProgress: track.lastChapterRead,
            newProgress: number, totalChapters: track.totalChapters,
            finishedAt: track.finishDate, now: Date())
        var patch = YKTrackPatch(lastChapterRead: number, status: outcome.status)
        if let finish = outcome.finishDate { patch.finishDate = finish }
        return try await edit(track, patch: patch, exactProgress: true)
    }

    func setScore(index: Int, for track: YKTrack) async throws -> YKTrack {
        guard let kind = track.kind else { throw YKTrackingError.storage("Unknown tracker.") }
        let score = scoreFormat(kind).score(at: index)
        return try await edit(track, patch: YKTrackPatch(score: score), exactProgress: false)
    }

    func setStartDate(_ date: Date?, for track: YKTrack) async throws -> YKTrack {
        let patch = date.map { YKTrackPatch(startDate: $0) } ?? YKTrackPatch(clearStartDate: true)
        return try await edit(track, patch: patch, exactProgress: false)
    }

    func setFinishDate(_ date: Date?, for track: YKTrack) async throws -> YKTrack {
        let patch = date.map { YKTrackPatch(finishDate: $0) } ?? YKTrackPatch(clearFinishDate: true)
        return try await edit(track, patch: patch, exactProgress: false)
    }

    func setPrivate(_ isPrivate: Bool, for track: YKTrack) async throws -> YKTrack {
        try await edit(track, patch: YKTrackPatch(isPrivate: isPrivate), exactProgress: false)
    }

    func refresh(track: YKTrack) async throws -> YKTrack {
        guard let kind = track.kind else { throw YKTrackingError.storage("Unknown tracker.") }
        do {
            let provider = try await provider(for: kind)
            var refreshed = try await provider.refresh(track)
            refreshed = YKTrackingMerge.remote(refreshed, into: track)
            if kind.isEnhanced { refreshed = try await syncEnhanced(refreshed) }
            switch try await commitRemote(
                remote: refreshed, baseline: track, exactProgress: false) {
            case .written(let merged):
                return merged
            case .skipped:
                // The binding was removed or rebound; never resurrect the old identity.
                return track
            }
        } catch {
            await expireIfNeeded(error, kind: kind)
            throw error
        }
    }

    func refreshTracks(mangaID: String) async throws -> [YKTrack] {
        let state = try await snapshot()
        let tracks = state.tracks.values
            .filter { $0.mangaID == mangaID }
            .sorted { $0.trackerID < $1.trackerID }
        var result: [YKTrack] = []
        var firstError: Error?
        for track in tracks {
            do {
                result.append(try await refresh(track: track))
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
        return result
    }

    /// Removes the local binding only. Mihon keeps the remote entry.
    /// Mihon `TrackInfoDialog`: the local unlink, and the remote delete too when the user asks for it.
    func unbind(_ track: YKTrack, alsoDelete: Bool) async throws {
        if alsoDelete, let kind = YKTrackerID(rawValue: track.trackerID) {
            try await provider(for: kind).delete(track)
        }
        try await context.reading.update { state in
            state.tracks.removeValue(forKey: track.id)
        }
        try? removePending(trackID: track.id)
        NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
    }

    // MARK: - Read-only access for other features

    func tracks(mangaID: String) async throws -> [YKTrack] {
        let state = try await snapshot()
        let order = Dictionary(uniqueKeysWithValues: YKTrackerID.displayOrder.enumerated()
            .map { ($0.element.rawValue, $0.offset) })
        return state.tracks.values
            .filter { $0.mangaID == mangaID }
            .sorted { (order[$0.trackerID] ?? 99) < (order[$1.trackerID] ?? 99) }
    }

    func trackCount(mangaID: String) async throws -> Int {
        try await tracks(mangaID: mangaID).count
    }

    func trackerIDs(mangaID: String) async throws -> Set<Int> {
        var result = Set<Int>()
        for track in try await tracks(mangaID: mangaID) {
            guard let kind = track.kind, await isConnected(kind) else { continue }
            result.insert(track.trackerID)
        }
        return result
    }

    func trackerScores10(mangaID: String) async throws -> [Int: Double] {
        var result: [Int: Double] = [:]
        for track in try await tracks(mangaID: mangaID) {
            guard let kind = track.kind, await isConnected(kind), track.score > 0 else { continue }
            result[track.trackerID] = scoreFormat(kind).tenPointScore(track.score)
        }
        return result
    }

    func trackerScore10(mangaID: String, trackerID: Int) async throws -> Double? {
        try await trackerScores10(mangaID: mangaID)[trackerID]
    }

    func statistics() async throws -> YKTrackingStatistics {
        let state = try await snapshot()
        var connected = Set<Int>()
        for kind in YKTrackerID.displayOrder {
            if await isConnected(kind) { connected.insert(kind.rawValue) }
        }
        let tracks = state.tracks.values.filter { connected.contains($0.trackerID) }
        let mangas = Set(tracks.map(\.mangaID))
        var scores: [Double] = []
        for track in tracks where track.score > 0 {
            guard let kind = track.kind else { continue }
            scores.append(scoreFormat(kind).tenPointScore(track.score))
        }
        return YKTrackingStatistics(
            trackedTitleCount: mangas.count,
            loggedInTrackerCount: connected.count,
            meanScore: scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count),
            scores: scores,
            titlesWithScore: scores.count)
    }

    // MARK: - Bind helpers

    private func afterBind(_ track: YKTrack, state: YKReadingState) async throws -> YKTrack {
        guard let kind = track.kind else { return track }
        var result = track
        let chapters = state.chapters[track.mangaID] ?? []
        var changed = false
        if let latest = YKTrackerSupport.latestContinuousRead(chapters: chapters, state: state),
           latest > result.lastChapterRead {
            let outcome = YKTrackerProgressRule.afterProgressEdit(
                kind: kind, status: result.status, oldProgress: result.lastChapterRead,
                newProgress: latest, totalChapters: result.totalChapters,
                finishedAt: result.finishDate, now: Date())
            result.lastChapterRead = latest
            result.status = outcome.status
            if let finish = outcome.finishDate { result.finishDate = finish }
            changed = true
        }
        if result.startDate == nil, kind.supportsReadingDates,
           let firstRead = state.history
            .filter({ $0.manga.id == track.mangaID })
            .compactMap(\.lastReadAt).min() {
            result.startDate = firstRead
            changed = true
        }
        if kind.isEnhanced {
            return try await syncEnhanced(result)
        }
        if changed {
            result = try await provider(for: kind).update(result)
            result.lastChapterRead = max(result.lastChapterRead, track.lastChapterRead)
        }
        return result
    }

    /// SyncChapterProgressWithTrack: mark local chapters the server says are read, then raise remote progress.
    private func syncEnhanced(_ track: YKTrack) async throws -> YKTrack {
        guard let kind = track.kind, kind.isEnhanced else { return track }
        var state = try await snapshot()
        let chapters = state.chapters[track.mangaID] ?? []
        let toMark = chapters.filter {
            $0.number >= 0 && $0.number <= track.lastChapterRead
                && state.progress[$0.id]?.isRead != true
        }
        if !toMark.isEmpty {
            try await context.reading.markRead(chapters: toMark, isRead: true)
            state = try await snapshot()
        }
        let localLast = YKTrackerSupport.latestContinuousRead(
            chapters: state.chapters[track.mangaID] ?? [], state: state) ?? 0
        let lastRead = max(track.lastChapterRead, localLast)
        guard lastRead > track.lastChapterRead else { return track }
        var updated = track
        updated.lastChapterRead = lastRead
        let remote = try await provider(for: kind).update(updated)
        var merged = YKTrackingMerge.remote(remote, into: updated)
        merged.lastChapterRead = max(merged.lastChapterRead, lastRead)
        return merged
    }

    private func applyProgress(_ track: YKTrack, number: Double) async throws {
        guard let kind = track.kind else { return }
        let outcome = YKTrackerProgressRule.afterRead(
            kind: kind, status: track.status, progress: number,
            totalChapters: track.totalChapters, startedAt: track.startDate,
            finishedAt: track.finishDate, now: Date())
        var patch = YKTrackPatch(lastChapterRead: number, status: outcome.status)
        if let start = outcome.startDate { patch.startDate = start }
        if let finish = outcome.finishDate { patch.finishDate = finish }
        _ = try await edit(track, patch: patch, exactProgress: false)
    }

    private func edit(
        _ track: YKTrack, patch: YKTrackPatch, exactProgress: Bool
    ) async throws -> YKTrack {
        guard let kind = track.kind else { throw YKTrackingError.storage("Unknown tracker.") }
        let local = patch.applied(to: track, exactProgress: exactProgress)
        let existing = try? queueEntry(trackID: track.id)
        let expectedRevision = existing?.revision
        let remote: YKTrack
        do {
            remote = try await provider(for: kind).update(local)
        } catch let remoteError {
            await expireIfNeeded(remoteError, kind: kind)
            if !patch.isEmpty {
                try enqueue(local, patch: patch, error: remoteError.localizedDescription)
                // The queue is the durable intent; a local save failure must not hide the provider error.
                _ = try? await saveLocalIfBound(
                    local, baseline: track, exactProgress: exactProgress)
            }
            throw remoteError
        }
        switch try await commitRemote(
            remote: remote, baseline: local, exactProgress: exactProgress) {
        case .written(let merged):
            // Keep a newer intent, or an older queued field that this edit did not cover.
            try? removePendingIfUnchanged(
                trackID: merged.id, expectedRevision: expectedRevision, coveredBy: local)
            return merged
        case .skipped:
            throw YKTrackingError.storage(
                "The tracking binding was removed or changed while the update was in flight.")
        }
    }

    private enum CommitOutcome: Sendable {
        case written(YKTrack)
        case skipped
    }

    private final class CommitFlag: @unchecked Sendable {
        var outcome: CommitOutcome?
    }

    /// Commits inside the reading-store transaction. A missing binding stays missing, and a rebound
    /// identity is never overwritten. Newer local fields and progress win over the remote response.
    private func commitRemote(
        remote: YKTrack, baseline: YKTrack, exactProgress: Bool
    ) async throws -> CommitOutcome {
        let flag = CommitFlag()
        do {
            try await context.reading.update { state in
                guard let latest = state.tracks[baseline.id],
                      YKTrackingCommitPolicy.canCommit(latest: latest, baseline: baseline) else {
                    flag.outcome = .skipped
                    return
                }
                let merged = YKTrackingMerge.afterRemote(
                    remote: remote, latest: latest, baseline: baseline,
                    exactProgress: exactProgress)
                state.tracks[baseline.id] = merged
                flag.outcome = .written(merged)
            }
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
        guard let outcome = flag.outcome else {
            throw YKTrackingError.storage("The reading store did not commit the tracking update.")
        }
        if case .written = outcome {
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
        }
        return outcome
    }

    /// Keeps a failed local intent without resurrecting an unbound binding or overwriting a rebound one.
    private func saveLocalIfBound(
        _ local: YKTrack, baseline: YKTrack, exactProgress: Bool
    ) async throws -> Bool {
        let flag = CommitFlag()
        do {
            try await context.reading.update { state in
                guard let latest = state.tracks[baseline.id],
                      YKTrackingCommitPolicy.canCommit(latest: latest, baseline: baseline) else {
                    flag.outcome = .skipped
                    return
                }
                let merged = YKTrackingMerge.afterRemote(
                    remote: local, latest: latest, baseline: baseline,
                    exactProgress: exactProgress)
                state.tracks[baseline.id] = merged
                flag.outcome = .written(merged)
            }
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
        guard let outcome = flag.outcome else {
            throw YKTrackingError.storage("The reading store did not keep the local intent.")
        }
        if case .written = outcome {
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
            return true
        }
        return false
    }

    // MARK: - Storage

    private func snapshot() async throws -> YKReadingState {
        do {
            return try await context.reading.snapshot()
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    private func upsert(_ track: YKTrack) async throws {
        do {
            try await context.reading.update { state in
                state.tracks[track.id] = track
            }
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    private var queueFile: JSONFile<[String: YKPendingTrackUpdate]> {
        JSONFile(
            url: context.paths.root.appendingPathComponent(Self.retryQueueFile),
            schemaVersion: 1)
    }

    private func loadQueue() throws -> [String: YKPendingTrackUpdate] {
        do {
            return try queueFile.load() ?? [:]
        } catch {
            if let backup = try? queueFile.loadBackup() {
                return backup
            }
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    private func saveQueue(_ queue: [String: YKPendingTrackUpdate]) throws {
        do {
            try queueFile.save(queue)
        } catch {
            throw YKTrackingError.storage(error.localizedDescription)
        }
    }

    private func enqueue(_ track: YKTrack, patch: YKTrackPatch, error: String) throws {
        var queue = try loadQueue()
        let pending = YKPendingTrackUpdate(
            track: track, patch: patch, error: String(error.prefix(200)))
        queue[track.id] = queue[track.id]?.merged(with: pending) ?? pending
        try saveQueue(queue)
    }

    private func queueEntry(trackID: String) throws -> YKPendingTrackUpdate? {
        try loadQueue()[trackID]
    }

    private func removePending(trackID: String) throws {
        var queue = try loadQueue()
        guard queue.removeValue(forKey: trackID) != nil else { return }
        try saveQueue(queue)
    }

    /// Removes only the revision an operation processed. A newer intent is never dropped.
    private func removePendingIfUnchanged(
        trackID: String, expectedRevision: Int?, coveredBy local: YKTrack? = nil
    ) throws {
        var queue = try loadQueue()
        guard let current = queue[trackID] else { return }
        guard let expectedRevision,
              YKTrackingQueuePolicy.removes(
                currentRevision: current.revision, processedRevision: expectedRevision)
        else { return }
        if let local, !queuedPatchCovered(current, by: local) { return }
        queue.removeValue(forKey: trackID)
        try saveQueue(queue)
    }

    /// True when the provider was sent every queued field. Otherwise the queue keeps the intent.
    private func queuedPatchCovered(_ pending: YKPendingTrackUpdate, by local: YKTrack) -> Bool {
        let patch = pending.patch
        if let value = patch.lastChapterRead, local.lastChapterRead < value { return false }
        if let value = patch.status, local.status != value { return false }
        if let value = patch.score, local.score != value { return false }
        if let value = patch.isPrivate, local.isPrivate != value { return false }
        if patch.clearStartDate {
            if local.startDate != nil { return false }
        } else if let value = patch.startDate, local.startDate != value {
            return false
        }
        if patch.clearFinishDate {
            if local.finishDate != nil { return false }
        } else if let value = patch.finishDate, local.finishDate != value {
            return false
        }
        return true
    }

    /// Re-reads the latest entry, preserves its newer patch, and records one failed attempt.
    private func recordQueueFailure(
        trackID: String, processed: YKPendingTrackUpdate, error: String
    ) throws {
        var queue = try loadQueue()
        guard var current = queue[trackID] else { return }
        current.attempts = max(current.attempts, processed.attempts) + 1
        current.lastError = String(error.prefix(200))
        queue[trackID] = current
        try saveQueue(queue)
    }

    // MARK: - Provider plumbing

    private func session(_ kind: YKTrackerID) -> YKTrackerSession {
        if let session = sessions[kind] { return session }
        let session = YKTrackerSession(kind: kind)
        sessions[kind] = session
        return session
    }

    private func provider(for kind: YKTrackerID) async throws -> any YKTrackerProvider {
        let sources = kind.isEnhanced ? try await loadSources() : []
        return YKTrackerRegistry.provider(kind: kind, session: session(kind), http: http, sources: sources)
    }

    private func loadSources() async throws -> [YKSource] {
        if let sourcesCache { return sourcesCache }
        do {
            let sources = try await YKEngineAPI.sources(paths: context.paths)
            sourcesCache = sources
            return sources
        } catch {
            throw YKTrackingError.sourcesUnavailable(error.localizedDescription)
        }
    }

    private func matchingSource(_ kind: YKTrackerID) async throws -> YKSource? {
        let sources = try await loadSources()
        return sources.first { kind.accepts(sourceName: $0.name, packageName: $0.packageName) }
    }

    private func isConnected(_ kind: YKTrackerID) async -> Bool {
        if kind.isEnhanced {
            guard let key = kind.enhancedPreferenceKey, context.preferences.bool(key) else { return false }
            return (try? await matchingSource(kind)) != nil
        }
        return await session(kind).isConnected()
    }

    private func applyLogin(_ result: YKTrackerLoginResult, kind: YKTrackerID) async throws {
        let session = session(kind)
        try await session.setToken(result.token)
        try await session.setUsername(result.accountID)
        try await session.setDisplayName(result.displayName)
        switch kind {
        case .aniList:
            if let raw = result.scoreFormat, YKAniListScoreType(rawValue: raw) != nil {
                context.preferences.set(raw, for: "anilist_score_type")
            }
        case .kitsu:
            if let raw = result.ratingSystem,
               YKKitsuRatingSystem(rawValue: raw.lowercased()) != nil {
                context.preferences.set(raw.lowercased(), for: "kitsu_score_type")
            }
        case .mangaBaka:
            if let step = result.mangaBakaStep {
                context.preferences.set("STEP_\(step.rawValue)", for: "mangabaka_score_type")
            }
        default:
            break
        }
    }

    /// A 401 from a provider ends the session honestly, so the account row asks for a new login.
    private func expireIfNeeded(_ error: Error, kind: YKTrackerID) async {
        guard let tracking = error as? YKTrackingError else { return }
        if case .loginExpired = tracking {
            try? await session(kind).markExpired()
        }
    }

    private func scoreFormat(_ kind: YKTrackerID) -> YKTrackerScoreFormat {
        switch kind {
        case .myAnimeList: .mal
        case .aniList:
            .anilist(YKAniListScoreType(rawValue: context.preferences.string(
                "anilist_score_type", default: "POINT_10")) ?? .point10)
        case .kitsu:
            .kitsu(YKKitsuRatingSystem(rawValue: context.preferences.string(
                "kitsu_score_type", default: "advanced").lowercased()) ?? .advanced)
        case .shikimori: .shikimori
        case .bangumi: .bangumi
        case .mangaUpdates: .mangaUpdates
        case .hikka: .hikka
        case .mangaBaka:
            .mangaBaka(mangaBakaStep())
        case .comick: .comick
        case .komga, .kavita, .suwayomi: .none
        }
    }

    private func mangaBakaStep() -> YKMangaBakaScoreStep {
        let raw = context.preferences.string("mangabaka_score_type", default: "STEP_1")
        let value = Int(raw.replacingOccurrences(of: "STEP_", with: "")) ?? 1
        return YKMangaBakaScoreStep(rawValue: value) ?? .one
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.keyWindow
    }
}
