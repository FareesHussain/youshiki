import Foundation

/// Rebuilds completed download jobs from the manifests. A restored data folder can hold valid
/// manifests without the job rows; the Downloads screen lists jobs, so the files were invisible.
/// The job's manga and chapter come from the reading state. Idempotent on chapter id.
enum YKDownloadReconcile {
    struct Result: Equatable, Sendable {
        var added = 0
        var unmatched = 0
    }

    @MainActor
    static func rebuild(context: YKAppContext) async throws -> Result {
        let manager = context.downloads
        let currentJobs = try await manager.jobs()
        let existing = Set(currentJobs.map(\.id))
        let downloaded = try YKDownloadStorage.downloadedChapterIDs(paths: context.paths)
        guard !downloaded.isEmpty else { return Result() }

        let state = try await context.reading.snapshot()
        var index: [String: (YKManga, YKChapter)] = [:]
        for (mangaID, chapters) in state.chapters {
            guard let manga = state.mangas[mangaID] else { continue }
            for chapter in chapters { index[chapter.id] = (manga, chapter) }
        }

        var result = Result()
        var jobs: [YKDownloadJob] = []
        for chapterID in downloaded.sorted() where !existing.contains(chapterID) {
            guard let (manga, chapter) = index[chapterID],
                  let manifest = YKDownloadStorage.loadManifest(chapterID: chapterID, paths: context.paths)
            else {
                result.unmatched += 1
                continue
            }
            var job = YKDownloadJob(manga: manga, chapter: chapter, createdAt: manifest.completedAt)
            job.state = YKDownloadJob.State.complete.rawValue
            job.completedPages = manifest.pageCount
            job.totalPages = manifest.pageCount
            jobs.append(job)
        }
        if !jobs.isEmpty {
            result.added = manager.restoreCompletedJobs(jobs)
        }
        return result
    }
}
