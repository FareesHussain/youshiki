import Foundation

/// Deterministic tracking check. It compiles with YKTrackerProvider.swift and YKTrackingModels.swift.
/// Covers every provider's status/score mapping, the completion rules and the retry merge that must never
/// lower progress or lose a local change. Run it together with the storage check when the parent integrates.
///
///   xcrun swiftc -D DEBUG \
///     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Product/Tracking/YKTrackerProvider.swift \
///     Youshiki/Product/Tracking/YKTrackingModels.swift \
///     tests/TrackingStateCheck.swift -o /tmp/tracking-state-check && /tmp/tracking-state-check
@main
struct TrackingStateCheck {
    static func main() throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        // Identity and every provider's status list remain distinct and complete.
        expect(YKTrackerID.allCases.count == 12, "twelve providers")
        expect(Set(YKTrackerID.allCases.map(\.rawValue)) == Set([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
               "Mihon provider ids 1...12")
        expect(Set(YKTrackerID.displayOrder) == Set(YKTrackerID.allCases), "display order covers every provider")
        expect(YKTrackerID.displayOrder.first == .mangaBaka, "Mihon order starts with MangaBaka")
        let mangaID = "source#0\u{1F}/manga/1"
        let trackID = YKTrack.identifier(mangaID: mangaID, tracker: .aniList)
        expect(trackID == mangaID + "\u{1F}2", "composite track id")

        // Status scales from the source.
        expect(YKTrackerID.myAnimeList.statuses.map(\.value) == [1, 2, 3, 4, 6, 7], "MAL statuses")
        expect(YKTrackerID.aniList.statuses.map(\.value) == [1, 2, 3, 4, 5, 6], "AniList statuses")
        expect(YKTrackerID.kitsu.statuses.map(\.value) == [1, 2, 3, 4, 5], "Kitsu statuses")
        expect(YKTrackerID.bangumi.statuses.map(\.value) == [3, 2, 4, 5, 1], "Bangumi statuses")
        expect(YKTrackerID.hikka.statuses.map(\.value) == [0, 1, 2, 3, 4, 5], "Hikka statuses")
        expect(YKTrackerID.mangaBaka.statuses.map(\.value) == [1, 2, 3, 4, 5, 6, 7], "MangaBaka statuses")
        expect(YKTrackerID.mangaUpdates.statuses.map(\.value) == [0, 2, 4, 3, 1], "MangaUpdates statuses")
        expect(YKTrackerID.komga.statuses.map(\.value) == [1, 2, 3], "Komga statuses")
        expect(YKTrackerID.kavita.statuses.map(\.value) == [1, 2, 3], "Kavita statuses")
        expect(YKTrackerID.suwayomi.statuses.map(\.value) == [1, 2, 3], "Suwayomi statuses")
        expect(YKTrackerID.comick.statuses.map(\.value) == [1, 2, 3, 4, 5], "Comick statuses")
        expect(YKTrackerID.shikimori.statuses.map(\.value) == [1, 2, 3, 4, 5, 6], "Shikimori statuses")

        // Score scales and conversions.
        let anilist10 = YKTrackerScoreFormat.anilist(.point10)
        expect(anilist10.choices.count == 11, "POINT_10 choices")
        expect(anilist10.score(at: 8) == 80, "POINT_10 index 8 is 80/100")
        expect(anilist10.display(80) == "8", "POINT_10 display")
        expect(anilist10.index(of: 80) == 8, "POINT_10 round trip")
        expect(anilist10.tenPointScore(80) == 8, "POINT_10 ten point")

        let anilist5 = YKTrackerScoreFormat.anilist(.point5)
        expect(anilist5.score(at: 1) == 10 && anilist5.score(at: 5) == 90, "POINT_5 raw scores")
        expect(anilist5.display(90) == "5 ★", "POINT_5 display")
        expect(anilist5.index(of: 90) == 5, "POINT_5 round trip")

        let anilist3 = YKTrackerScoreFormat.anilist(.point3)
        expect(anilist3.score(at: 0) == 0, "POINT_3 unset")
        expect(anilist3.display(35) == "😦", "POINT_3 low")
        expect(anilist3.display(60) == "😐", "POINT_3 mid")
        expect(anilist3.display(61) == "😊", "POINT_3 high")

        let anilistDecimal = YKTrackerScoreFormat.anilist(.point10Decimal)
        expect(anilistDecimal.score(at: 85) == 85, "POINT_10_DECIMAL raw")
        expect(anilistDecimal.display(85) == "8.5", "POINT_10_DECIMAL display")
        expect(anilistDecimal.index(of: 85) == 85, "POINT_10_DECIMAL round trip")

        let anilist100 = YKTrackerScoreFormat.anilist(.point100)
        expect(anilist100.choices.count == 101, "POINT_100 choices")
        expect(anilist100.display(73) == "73", "POINT_100 display")

        let kitsu = YKTrackerScoreFormat.kitsu(.advanced)
        expect(kitsu.choices.first == "0" && kitsu.choices.count == 20, "Kitsu advanced choices")
        expect(kitsu.score(at: 0) == 0, "Kitsu unset")
        expect(kitsu.score(at: 1) == 2, "Kitsu advanced first value")
        expect(kitsu.score(at: 19) == 20, "Kitsu advanced last value")
        expect(kitsu.display(20) == "10", "Kitsu display")

        let kitsuRegular = YKTrackerScoreFormat.kitsu(.regular)
        expect(kitsuRegular.choices.count == 11, "Kitsu regular choices")
        expect(kitsuRegular.score(at: 10) == 20, "Kitsu regular last value")

        let kitsuSimple = YKTrackerScoreFormat.kitsu(.simple)
        expect(kitsuSimple.choices.count == 5, "Kitsu simple choices")
        expect(kitsuSimple.score(at: 4) == 20, "Kitsu simple last value")

        let mangaBaka = YKTrackerScoreFormat.mangaBaka(.five)
        expect(mangaBaka.choices.count == 21, "MangaBaka STEP_5 choices")
        expect(mangaBaka.score(at: 7) == 35, "MangaBaka STEP_5 value")
        expect(mangaBaka.display(35) == "35", "MangaBaka display")
        expect(mangaBaka.tenPointScore(35) == 3.5, "MangaBaka ten point")

        let mangaUpdates = YKTrackerScoreFormat.mangaUpdates
        expect(mangaUpdates.choices.first == "-", "MangaUpdates unset score")
        expect(mangaUpdates.choices.count == 92, "MangaUpdates tenths list")
        let tenths47 = 1 + (4 - 1) * 10 + 7
        expect(mangaUpdates.choices[tenths47] == "4.7", "MangaUpdates 4.7")
        expect(mangaUpdates.score(at: 0) == 0, "MangaUpdates placeholder")
        expect(mangaUpdates.score(at: 1) == 1, "MangaUpdates minimum score")
        expect(mangaUpdates.score(at: tenths47) == 4.7, "MangaUpdates value")

        let mal = YKTrackerScoreFormat.mal
        expect(mal.choices.count == 11 && mal.score(at: 10) == 10, "MAL score")
        expect(YKTrackerScoreFormat.none.choices.isEmpty, "enhanced score list is empty")

        // Completion rules, one provider per rule.
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let malDone = YKTrackerProgressRule.afterRead(
            kind: .myAnimeList, status: 1, progress: 40, totalChapters: 40,
            startedAt: nil, finishedAt: nil, now: now)
        expect(malDone.status == 2, "MAL completes at total")
        expect(malDone.finishDate == now, "MAL writes finish date")

        let malFirst = YKTrackerProgressRule.afterRead(
            kind: .myAnimeList, status: 6, progress: 1, totalChapters: 40,
            startedAt: nil, finishedAt: nil, now: now)
        expect(malFirst.status == 1, "MAL reads on first chapter")
        expect(malFirst.startDate == now, "MAL writes start date")

        let malReread = YKTrackerProgressRule.afterRead(
            kind: .myAnimeList, status: 7, progress: 5, totalChapters: 40,
            startedAt: nil, finishedAt: nil, now: now)
        expect(malReread.status == 7, "MAL keeps rereading")

        let shikimoriDone = YKTrackerProgressRule.afterRead(
            kind: .shikimori, status: 1, progress: 12, totalChapters: 12,
            startedAt: nil, finishedAt: nil, now: now)
        expect(shikimoriDone.status == 2, "Shikimori completes")
        expect(shikimoriDone.finishDate == nil, "Shikimori has no finish date")

        let comick = YKTrackerProgressRule.afterRead(
            kind: .comick, status: 5, progress: 12, totalChapters: 12,
            startedAt: nil, finishedAt: nil, now: now)
        expect(comick.status == 1, "Comick only reads")
        expect(comick.finishDate == nil, "Comick never auto-completes")

        let mangaUpdatesRead = YKTrackerProgressRule.afterRead(
            kind: .mangaUpdates, status: 1, progress: 3, totalChapters: 12,
            startedAt: nil, finishedAt: nil, now: now)
        expect(mangaUpdatesRead.status == 0, "MangaUpdates reads")
        expect(mangaUpdatesRead.finishDate == nil, "MangaUpdates never writes dates")

        let komgaDone = YKTrackerProgressRule.afterRead(
            kind: .komga, status: 2, progress: 5, totalChapters: 5,
            startedAt: nil, finishedAt: nil, now: now)
        expect(komgaDone.status == 3, "Komga completes")
        expect(komgaDone.finishDate == nil, "Komga has no finish date")

        let completedStays = YKTrackerProgressRule.afterRead(
            kind: .aniList, status: 2, progress: 41, totalChapters: 40,
            startedAt: nil, finishedAt: nil, now: now)
        expect(completedStays.status == 2, "completed status is not reopened")

        let edited = YKTrackerProgressRule.afterProgressEdit(
            kind: .aniList, status: 5, oldProgress: 0, newProgress: 1,
            totalChapters: 10, finishedAt: nil, now: now)
        expect(edited.status == 1, "first manual chapter reads")

        let editedDone = YKTrackerProgressRule.afterProgressEdit(
            kind: .aniList, status: 1, oldProgress: 9, newProgress: 10,
            totalChapters: 10, finishedAt: nil, now: now)
        expect(editedDone.status == 2 && editedDone.finishDate == now, "manual progress completes")

        // A failed remote write keeps the intent and never lowers progress.
        let local = YKTrack(
            id: trackID, mangaID: mangaID, trackerID: 2, remoteID: 77, libraryID: 900,
            title: "Local", lastChapterRead: 10, totalChapters: 40, status: 1, score: 80,
            remoteURL: "https://anilist.co/manga/77", startDate: now, finishDate: nil)
        var remote = local
        remote.title = "Remote"
        remote.lastChapterRead = 6
        remote.status = 2
        remote.score = 70
        remote.libraryID = nil
        let merged = YKTrackingMerge.remote(remote, into: local, now: now)
        expect(merged.lastChapterRead == 10, "refresh never lowers local progress")
        expect(merged.libraryID == 900, "refresh keeps a local library id")
        expect(merged.title == "Remote", "remote title wins when non-empty")
        expect(merged.status == 2, "remote status is authoritative")
        expect(merged.score == 70, "remote score is authoritative")

        let pendingA = YKPendingTrackUpdate(
            track: local, patch: YKTrackPatch(lastChapterRead: 12, status: 1),
            now: now.addingTimeInterval(-60), error: "offline")
        let pendingB = YKPendingTrackUpdate(
            track: local, patch: YKTrackPatch(lastChapterRead: 11, score: 85),
            now: now, error: "rate limited")
        let combined = pendingA.merged(with: pendingB)
        expect(combined.patch.lastChapterRead == 12, "retry keeps the greatest progress")
        expect(combined.patch.status == 1, "earlier status is kept without a newer value")
        expect(combined.patch.score == 85, "newer field wins")
        expect(combined.attempts == 1, "attempts never decrease")
        expect(combined.createdAt == pendingA.createdAt, "queue keeps the first intent time")
        expect(combined.lastError == "rate limited", "newest honest error is shown")

        let effective = YKTrackingMerge.effectiveProgress(local: 11, remote: 13, queued: 12)
        expect(effective == 13, "a retry uses the greatest of local, remote and queued")
        let effectiveQueued = YKTrackingMerge.effectiveProgress(local: 11, remote: 6, queued: 12)
        expect(effectiveQueued == 12, "queued intent can raise remote progress")

        let applied = combined.applied(to: local, now: now)
        expect(applied.lastChapterRead == 12, "queued progress applied")
        expect(applied.score == 85, "queued score applied")
        expect(applied.title == "Local", "queued patch leaves title alone")

        var clearStart = YKTrackPatch(startDate: now.addingTimeInterval(500))
        clearStart = clearStart.merged(with: YKTrackPatch(clearStartDate: true))
        expect(clearStart.clearStartDate, "newer clear wins")
        expect(clearStart.applied(to: local, now: now).startDate == nil, "clear removes the date")

        let exact = YKTrackPatch(lastChapterRead: 3).applied(to: local, now: now, exactProgress: true)
        expect(exact.lastChapterRead == 3, "explicit edit may lower progress")
        let neverLower = YKTrackPatch(lastChapterRead: 3).applied(to: local, now: now)
        expect(neverLower.lastChapterRead == 10, "a queued change may not lower progress")

        // Queue payload round-trips through Codable without losing intent.
        let encoded = try JSONEncoder().encode([trackID: combined])
        let decoded = try JSONDecoder().decode([String: YKPendingTrackUpdate].self, from: encoded)
        expect(decoded[trackID]?.patch.lastChapterRead == 12, "queue decode keeps progress")
        expect(decoded[trackID]?.lastError == "rate limited", "queue decode keeps error")
        expect(decoded[trackID]?.revision == combined.revision, "queue decode keeps revision")

        // A flush removes only the revision it processed, so a newer intent survives.
        let olderIntent = YKPendingTrackUpdate(
            track: local, patch: YKTrackPatch(lastChapterRead: 11), now: now)
        let newerIntent = YKPendingTrackUpdate(
            track: local, patch: YKTrackPatch(score: 90), now: now.addingTimeInterval(1))
        let mergedIntent = olderIntent.merged(with: newerIntent)
        expect(mergedIntent.revision > olderIntent.revision, "newer intent bumps revision")
        expect(
            !YKTrackingQueuePolicy.removes(
                currentRevision: mergedIntent.revision,
                processedRevision: olderIntent.revision),
            "flush keeps a newer queued intent")
        expect(
            YKTrackingQueuePolicy.removes(currentRevision: 4, processedRevision: 4),
            "flush removes the exact processed revision")
        expect(
            mergedIntent.patch.lastChapterRead == 11 && mergedIntent.patch.score == 90,
            "newer intent keeps both fields")

        // A deleted or rebound binding never accepts an old remote result.
        expect(
            !YKTrackingCommitPolicy.canCommit(latest: nil, baseline: local),
            "deleted binding is not resurrected")
        var rebound = local
        rebound.remoteID += 1
        expect(
            !YKTrackingCommitPolicy.canCommit(latest: rebound, baseline: local),
            "rebound remote identity is not overwritten")
        expect(
            YKTrackingCommitPolicy.canCommit(latest: local, baseline: local),
            "same binding may commit")

        // Local edits made while the network call ran win over the remote response.
        var remoteResult = local
        remoteResult.lastChapterRead = 12
        remoteResult.score = 70
        var latestLocal = local
        latestLocal.lastChapterRead = 20
        latestLocal.score = 9
        let guarded = YKTrackingMerge.afterRemote(
            remote: remoteResult, latest: latestLocal, baseline: local,
            exactProgress: false, now: now)
        expect(guarded.lastChapterRead == 20, "newer local progress wins on commit")
        expect(guarded.score == 9, "newer local score wins on commit")

        // Enhanced services only accept their own real source.
        expect(YKTrackerID.komga.accepts(sourceName: "Komga", packageName: "x"), "Komga source match")
        expect(YKTrackerID.kavita.accepts(sourceName: "Kavita", packageName: "x"), "Kavita source match")
        expect(YKTrackerID.suwayomi.accepts(sourceName: "Tachidesk", packageName: "x"), "Suwayomi source match")
        expect(!YKTrackerID.komga.accepts(sourceName: "Kavita", packageName: "x"), "no cross-source bind")
        expect(!YKTrackerID.myAnimeList.isEnhanced, "MAL is not enhanced")

        // Capabilities match the source flags.
        expect(YKTrackerID.myAnimeList.supportsReadingDates, "MAL dates")
        expect(!YKTrackerID.shikimori.supportsReadingDates, "Shikimori has no dates")
        expect(YKTrackerID.aniList.supportsPrivateTracking, "AniList private")
        expect(!YKTrackerID.myAnimeList.supportsPrivateTracking, "MAL no private")
        expect(YKTrackerID.bangumi.supportsPrivateTracking, "Bangumi private")
        expect(YKTrackerID.hikka.rereadingStatus == 5, "Hikka rereading id")
        expect(YKTrackerID.bangumi.rereadingStatus == nil, "Bangumi has no rereading id")

        print("tracking state check passed")
    }
}
