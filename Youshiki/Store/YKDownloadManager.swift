import CryptoKit
import Foundation
import ImageIO
import Network
import UserNotifications

// MARK: - Job

/// One chapter in the durable download queue. `id` is `chapter.id`.
struct YKDownloadJob: Codable, Identifiable, Hashable, Sendable {
    enum State: String, Codable, Sendable, CaseIterable, Equatable {
        case queued, downloading, paused, failed, complete
    }

    var id: String
    var manga: YKManga
    var chapter: YKChapter
    /// One of queued, downloading, paused, failed, complete. The contract field is a string.
    var state: String
    var completedPages: Int
    var totalPages: Int
    var error: String?
    var createdAt: Date

    init(manga: YKManga, chapter: YKChapter, createdAt: Date = Date()) {
        id = chapter.id
        self.manga = manga
        self.chapter = chapter
        state = State.queued.rawValue
        completedPages = 0
        totalPages = 0
        error = nil
        self.createdAt = createdAt
    }

    /// Typed view of `state`, for callers that prefer `.complete` over a raw string.
    /// An unknown saved value reads as queued, never complete.
    var status: State { State(rawValue: state) ?? .queued }
}

// MARK: - Durable manifest

/// Written only after every page, `ComicInfo.xml` and the published file exist.
/// A chapter without a valid manifest never looks complete.
struct YKDownloadManifest: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable, Equatable {
        case directory, cbz
    }

    struct Page: Codable, Sendable, Equatable {
        var name: String
        var bytes: Int64
    }

    var schemaVersion: Int
    var chapterID: String
    var kind: Kind
    /// Path relative to `Downloads/`. Never absolute.
    var relativePath: String
    /// Source page count. `pages` can hold more files when a tall page is split.
    var pageCount: Int
    var pages: [Page]
    var archiveBytes: Int64?
    var completedAt: Date
}

// MARK: - Settings snapshot

struct YKDownloadSettings: Sendable, Equatable {
    var onlyWiFi: Bool
    var saveAsCBZ: Bool
    var splitTallImages: Bool
    var sourceLimit: Int
    var pageLimit: Int
    var disallowNonASCII: Bool
    var chapterNameHash: Bool
}

// MARK: - Deletion trigger

enum YKDownloadDeleteTrigger: Sendable, Equatable {
    /// The chapter was just marked read. Obeys `pref_remove_after_marked_as_read_key`.
    case markedRead
    /// The reader passed the chapter that is `remove_after_read_slots` positions back.
    case readSlots
}

// MARK: - File names

enum YKDownloadFileNames {
    static let maximumNameBytes = 240

    /// Mirrors `DiskUtil.buildValidFilename`: trim dots and spaces, replace FAT-invalid
    /// characters with `_`, hex-encode non-ASCII when asked, truncate on a UTF-8 boundary.
    static func valid(_ original: String, maxBytes: Int = maximumNameBytes, disallowNonASCII: Bool = false) -> String {
        let trimmed = original.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        guard !trimmed.isEmpty else { return "(invalid)" }

        var result = ""
        var used = 0
        for scalar in trimmed.unicodeScalars {
            let piece: String
            if disallowNonASCII && scalar.value >= 0x80 {
                piece = scalar.utf8.map { String(format: "%02x", $0) }.joined()
            } else if isInvalid(scalar) {
                piece = "_"
            } else {
                piece = String(scalar)
            }
            let count = piece.utf8.count
            if used + count > maxBytes { break }
            result += piece
            used += count
        }
        return result.isEmpty ? "(invalid)" : result
    }

    private static func isInvalid(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.value < 0x20 || scalar.value == 0x7F { return true }
        return switch scalar.value {
        case 0x22, 0x2A, 0x2F, 0x3A, 0x3C, 0x3E, 0x3F, 0x5C, 0x7C: true
        default: false
        }
    }

    /// `[scanlator_]chapter[_hash]`. The hash is the first six hex characters of MD5(url),
    /// matching the source naming rule. Seven bytes stay free for the hash and extension.
    static func chapterDirectory(
        _ chapter: YKChapter,
        hash: Bool,
        disallowNonASCII: Bool
    ) -> String {
        let name = chapter.name.isEmpty ? "Chapter" : chapter.name
        let combined = (chapter.scanlator?.isEmpty == false) ? "\(chapter.scanlator!)_\(name)" : name
        let base = valid(combined, maxBytes: maximumNameBytes - 11, disallowNonASCII: disallowNonASCII)
        guard hash else { return base }
        return base + "_" + md5Prefix(chapter.url)
    }

    static func md5Prefix(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(6))
    }

    /// Page file stem, zero-padded to at least three digits, 0-based like the source page list.
    static func pagePrefix(index: Int, total: Int) -> String {
        let width = max(3, String(max(total, 1)).count)
        return String(format: "%0\(width)d", index)
    }

    static func imageExtension(forContentType contentType: String) -> String {
        let lower = contentType.lowercased()
        if lower.contains("png") { return "png" }
        if lower.contains("webp") { return "webp" }
        if lower.contains("gif") { return "gif" }
        return "jpg"
    }

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif"]

    static func isImageName(_ name: String) -> Bool {
        imageExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Page index from `000.jpg` or `000__002.jpg`. Returns nil for anything else.
    static func pageIndex(_ name: String) -> Int? {
        let stem = name.split(separator: ".", maxSplits: 1).first.map(String.init) ?? name
        let prefix = stem.split(separator: "_", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? stem
        return Int(prefix)
    }

    static func isComicInfo(_ name: String) -> Bool { name == "ComicInfo.xml" }
    static func isTemporary(_ name: String) -> Bool { name.hasSuffix(".part") || name.hasSuffix(".tmp") }
}

// MARK: - Storage helpers

enum YKDownloadStorage {
    static let manifestSchema = 1

    static func downloadsRoot(_ paths: AppPaths) -> URL {
        paths.root.appendingPathComponent("Downloads", isDirectory: true)
    }

    static func manifests(_ paths: AppPaths) -> URL {
        downloadsRoot(paths).appendingPathComponent(".manifests", isDirectory: true)
    }

    static func derived(_ paths: AppPaths) -> URL {
        downloadsRoot(paths).appendingPathComponent(".derived", isDirectory: true)
    }

    static func manifestKey(_ chapterID: String) -> String {
        let digest = SHA256.hash(data: Data(chapterID.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func manifestURL(_ chapterID: String, paths: AppPaths) -> URL {
        manifests(paths).appendingPathComponent(manifestKey(chapterID) + ".json")
    }

    /// Resolves a path relative to `Downloads/`. Rejects absolute paths and `..` escapes.
    static func resolve(_ relative: String, downloadsRoot root: URL) -> URL? {
        let components = relative.split(separator: "/")
        guard root.isFileURL, !relative.hasPrefix("/"), !relative.contains("\0"),
              !components.isEmpty, !components.contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        var candidate = root.resolvingSymlinksInPath()
        // ponytail: Download paths use plain directories, not links. Choose the final directory instead of a symlink.
        for component in components {
            candidate.appendPathComponent(String(component), isDirectory: false)
            do {
                let attributes = try FileManager.default.attributesOfItem(atPath: candidate.path)
                if attributes[.type] as? FileAttributeType == .typeSymbolicLink { return nil }
            } catch {
                let error = error as NSError
                guard error.domain == NSCocoaErrorDomain, error.code == NSFileReadNoSuchFileError else { return nil }
            }
        }
        return candidate
    }

    static func loadManifest(chapterID: String, paths: AppPaths) -> YKDownloadManifest? {
        guard let manifest = loadManifest(at: manifestURL(chapterID, paths: paths), paths: paths),
              manifest.chapterID == chapterID else { return nil }
        return manifest
    }

    private static func loadManifest(at url: URL, paths: AppPaths) -> YKDownloadManifest? {
        guard let data = try? Data(contentsOf: url),
              let manifest = try? decoder().decode(YKDownloadManifest.self, from: data),
              manifest.schemaVersion <= manifestSchema,
              url.lastPathComponent == manifestKey(manifest.chapterID) + ".json",
              manifest.pageCount > 0,
              Set(manifest.pages.compactMap { YKDownloadFileNames.pageIndex($0.name) })
                == Set(0..<manifest.pageCount),
              resolve(manifest.relativePath, downloadsRoot: downloadsRoot(paths)) != nil
        else { return nil }
        return manifest
    }

    static func downloadedChapterIDs(paths: AppPaths) throws -> Set<String> {
        let files = try FileManager.default.contentsOfDirectory(
            at: manifests(paths), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var result: Set<String> = []
        for file in files where file.pathExtension == "json" {
            guard let manifest = loadManifest(at: file, paths: paths) else { continue }
            let valid = manifest.kind == .directory
                ? verifyDirectory(manifest, paths: paths)
                : verifyArchive(manifest, paths: paths)
            if valid { result.insert(manifest.chapterID) }
        }
        return result
    }

    static func writeManifest(_ manifest: YKDownloadManifest, paths: AppPaths) throws {
        let directory = manifests(paths)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try encoder().encode(manifest)
        try data.write(to: manifestURL(manifest.chapterID, paths: paths), options: .atomic)
    }

    static func removeManifest(chapterID: String, paths: AppPaths) {
        try? FileManager.default.removeItem(at: manifestURL(chapterID, paths: paths))
    }

    /// Directory download: every manifest page exists with its recorded byte count.
    static func verifyDirectory(_ manifest: YKDownloadManifest, paths: AppPaths) -> Bool {
        guard manifest.kind == .directory,
              let directory = resolve(manifest.relativePath, downloadsRoot: downloadsRoot(paths))
        else { return false }
        for page in manifest.pages {
            let file = directory.appendingPathComponent(page.name)
            guard let size = fileSize(file), size == page.bytes, hasImageHeader(file) else { return false }
        }
        return !manifest.pages.isEmpty
    }

    /// CBZ download: the archive exists with the recorded size.
    static func verifyArchive(_ manifest: YKDownloadManifest, paths: AppPaths) -> Bool {
        guard manifest.kind == .cbz,
              let file = resolve(manifest.relativePath, downloadsRoot: downloadsRoot(paths)),
              let size = fileSize(file)
        else { return false }
        return size > 0 && (manifest.archiveBytes == nil || size == manifest.archiveBytes)
    }

    static func fileSize(_ url: URL) -> Int64? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        return Int64(size)
    }

    /// Cheap damage check: the first bytes still look like a supported image.
    static func hasImageHeader(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: 12)) ?? Data()
        guard data.count >= 4 else { return false }
        let bytes = [UInt8](data)
        if bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF { return true }
        if bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 { return true }
        if bytes[0] == 0x47, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x38 { return true }
        if bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46,
           bytes.count >= 12,
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50 { return true }
        return false
    }

    static func imageFiles(in directory: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { YKDownloadFileNames.isImageName($0) }
            .sorted(by: pageOrder)
            .map { directory.appendingPathComponent($0) }
    }

    /// Page order: numeric prefix first, then the split suffix. Plain page 0 precedes `000__001`.
    static func pageOrder(_ left: String, _ right: String) -> Bool {
        let a = YKDownloadFileNames.pageIndex(left) ?? Int.max
        let b = YKDownloadFileNames.pageIndex(right) ?? Int.max
        if a != b { return a < b }
        return left.localizedStandardCompare(right) == .orderedAscending
    }

    static func directorySize(_ directory: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true, let size = values?.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

// MARK: - Limits

/// Numbers from the source behavior. Report to the parent for `YoushikiPolicy`.
enum YKDownloadLimits {
    static let minimumFreeBytes: Int64 = 200 * 1024 * 1024
    static let pageRetries = 3
    static let retryDelaysSeconds: [UInt64] = [2, 4, 8]
    static let splitMinimumImageHeight = 3_584
    static let splitMaximumPixels = 20_000_000
    static let backgroundAssertionSeconds: TimeInterval = 25
}

// MARK: - Internal state

private struct YKDownloadState: Codable, Sendable {
    var jobs: [YKDownloadJob] = []
    var isPaused = false
    /// nil in an older file. True only when the user pressed Pause.
    var pausedByUser: Bool?
    var comicCategories: [String: [String]] = [:]
}

private struct YKDownloadOutcome: Sendable {
    var state: YKDownloadJob.State
    var completedPages: Int
    var totalPages: Int
    var error: String?
}

private enum YKDownloadNetworkState: Sendable {
    case unknown, offline, wifi, cellular, other
}

private enum YKDownloadPageResult: Sendable {
    case success
    case cancelled
    case failed(String)
}

/// A counted page gate, one per source, mirroring Downloader's `Semaphore(parallelPageLimit)`.
/// Every queued chapter of a source holds a slot while its page downloads, so a source with
/// several chapters in the queue downloads them together instead of one chapter at a time.
private actor YKDownloadPageGate {
    private var free: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(_ count: Int) {
        free = max(1, count)
    }

    func acquire() async {
        if free > 0 {
            free -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            free += 1
        }
    }
}

// MARK: - Manager

/// Owns the durable queue and one worker. The queue and complete manifests live in
/// `Application Support/Downloads`, so clearing caches never removes a download.
@MainActor
final class YKDownloadManager {

    let paths: AppPaths
    private let preferences: YKPreferences
    private let file: JSONFile<YKDownloadState>
    private var state: YKDownloadState
    private var worker: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private var monitorStarted = false
    private var networkState: YKDownloadNetworkState = .unknown
    /// One write clock for the whole queue. With several chapters running, a per-chapter clock
    /// wrote the full queue state dozens of times a second.
    private var lastProgressWrite: TimeInterval = 0

    private(set) var loadError: String?
    private(set) var blockedReason: String?

    init(paths: AppPaths) {
        self.paths = paths
        preferences = YKPreferences()
        file = JSONFile(url: paths.downloads, schemaVersion: 1)

        for directory in [
            YKDownloadStorage.downloadsRoot(paths),
            YKDownloadStorage.manifests(paths),
            YKDownloadStorage.derived(paths),
        ] {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        do {
            state = try file.load() ?? YKDownloadState()
        } catch {
            // Keep the damaged file. The next save moves it to `.bak`; files stay on disk.
            state = YKDownloadState()
            loadError = error.localizedDescription
        }
        reconcile()
        startMonitor()
    }

    // MARK: Public API

    func jobs() async throws -> [YKDownloadJob] {
        state.jobs
    }

    /// Adds completed jobs that already have a valid manifest. A restored data folder can hold
    /// manifests without the job rows, and the Downloads screen lists jobs. Idempotent on id.
    @discardableResult
    func restoreCompletedJobs(_ jobs: [YKDownloadJob]) -> Int {
        var added = 0
        for job in jobs where !state.jobs.contains(where: { $0.id == job.id }) {
            state.jobs.append(job)
            added += 1
        }
        if added > 0 {
            persist()
            announce()
        }
        return added
    }

    var isPaused: Bool { state.isPaused }

    var hasPendingWork: Bool {
        state.jobs.contains { $0.status == .queued || $0.status == .downloading }
    }

    /// Adds chapters in order. Idempotent on chapter id. A chapter with a valid manifest is skipped.
    /// `categories` are category display names for ComicInfo; omit them rather than pass ids.
    func enqueue(
        manga: YKManga,
        chapters: [YKChapter],
        categories: [String] = [],
        startImmediately: Bool = true
    ) async throws {
        guard try await queue(manga: manga, chapters: chapters, categories: categories) else { return }
        persist()
        announce()
        requestNotificationPermission()
        if startImmediately { startWorkerIfNeeded() }
    }

    /// Adds jobs without starting the worker. Returns true when the queue changed.
    private func queue(manga: YKManga, chapters: [YKChapter], categories: [String]) async throws -> Bool {
        var added = false
        for chapter in chapters {
            if state.jobs.contains(where: { $0.id == chapter.id }) { continue }
            if YKDownloadStorage.loadManifest(chapterID: chapter.id, paths: paths) != nil,
               try await isDownloaded(chapterID: chapter.id) {
                continue
            }
            state.jobs.append(YKDownloadJob(manga: manga, chapter: chapter))
            if !categories.isEmpty { state.comicCategories[chapter.id] = categories }
            added = true
        }
        return added
    }

    func pause() async throws {
        await setPaused(user: true)
    }

    private func setPaused(user: Bool) async {
        state.isPaused = true
        if user { state.pausedByUser = true }
        for index in state.jobs.indices where state.jobs[index].status == .downloading {
            state.jobs[index].state = YKDownloadJob.State.paused.rawValue
        }
        worker?.cancel()
        // Persist before waiting: an expiring assertion may end during the current page.
        persist()
        announce()
        await worker?.value
        worker = nil
    }

    /// Clears a pause that the system or the background assertion caused, not a user pause.
    private func resumeAfterSuspension() {
        guard state.isPaused, state.pausedByUser != true else { return }
        state.isPaused = false
        for index in state.jobs.indices where state.jobs[index].status == .paused {
            state.jobs[index].state = YKDownloadJob.State.queued.rawValue
        }
        persist()
    }

    func resume() async throws {
        state.isPaused = false
        state.pausedByUser = false
        blockedReason = nil
        for index in state.jobs.indices where state.jobs[index].status == .paused {
            state.jobs[index].state = YKDownloadJob.State.queued.rawValue
        }
        persist()
        announce()
        startWorkerIfNeeded()
    }

    func cancel(jobID: String) async throws {
        guard let job = state.jobs.first(where: { $0.id == jobID }) else { return }
        if job.status == .complete {
            return
        }
        if try await isDownloaded(chapterID: job.id) {
            // Published files already exist; cancel must not remove a finished download.
            if let index = state.jobs.firstIndex(where: { $0.id == jobID }) {
                state.jobs[index].state = YKDownloadJob.State.complete.rawValue
                state.jobs[index].error = nil
            }
            persist()
            announce()
            return
        }
        await stopWorkerForEdit()
        if try await isDownloaded(chapterID: job.id) {
            if let index = state.jobs.firstIndex(where: { $0.id == jobID }) {
                state.jobs[index].state = YKDownloadJob.State.complete.rawValue
                state.jobs[index].error = nil
            }
            persist()
            announce()
            return
        }
        removePartialFiles(for: job)
        state.jobs.removeAll { $0.id == jobID }
        state.comicCategories[jobID] = nil
        persist()
        announce()
        if !state.isPaused { startWorkerIfNeeded() }
    }

    func retry(jobID: String) async throws {
        guard let index = state.jobs.firstIndex(where: { $0.id == jobID }) else { return }
        guard state.jobs[index].status != .complete else { return }
        state.jobs[index].state = YKDownloadJob.State.queued.rawValue
        state.jobs[index].error = nil
        state.isPaused = false
        state.pausedByUser = false
        persist()
        announce()
        startWorkerIfNeeded()
    }

    /// Starts one chapter now and moves it to the front of the queue.
    func prioritize(jobID: String) async throws {
        guard let index = state.jobs.firstIndex(where: { $0.id == jobID }) else { return }
        guard state.jobs[index].status != .complete else { return }
        var job = state.jobs.remove(at: index)
        if job.status == .failed || job.status == .paused { job.state = YKDownloadJob.State.queued.rawValue }
        job.error = nil
        state.jobs.insert(job, at: 0)
        state.isPaused = false
        state.pausedByUser = false
        for other in state.jobs.indices where state.jobs[other].status == .paused {
            state.jobs[other].state = YKDownloadJob.State.queued.rawValue
        }
        persist()
        announce()
        startWorkerIfNeeded()
    }

    /// Reorders the queue. Unknown ids are ignored; jobs that left the queue stay out.
    func reorder(chapterIDs: [String]) async throws {
        let jobsByID = Dictionary(uniqueKeysWithValues: state.jobs.map { ($0.id, $0) })
        let ordered = chapterIDs.compactMap { jobsByID[$0] }
        let known = Set(ordered.map(\.id))
        state.jobs = ordered + state.jobs.filter { !known.contains($0.id) }
        persist()
        announce()
    }

    /// Removes queued work for these chapters without touching downloaded files.
    func cancelQueued(chapterIDs: [String]) async throws {
        let ids = Set(chapterIDs)
        let matching = state.jobs.filter { ids.contains($0.id) && $0.status != .complete }
        guard !matching.isEmpty else { return }
        await stopWorkerForEdit()
        for job in matching {
            if try await isDownloaded(chapterID: job.id) {
                if let index = state.jobs.firstIndex(where: { $0.id == job.id }) {
                    state.jobs[index].state = YKDownloadJob.State.complete.rawValue
                    state.jobs[index].error = nil
                }
                continue
            }
            removePartialFiles(for: job)
            state.jobs.removeAll { $0.id == job.id }
            state.comicCategories[job.id] = nil
        }
        persist()
        announce()
        if !state.isPaused { startWorkerIfNeeded() }
    }

    /// Deletes downloaded chapters and any queued or partial work for exactly these ids.
    /// Deletion policy (bookmarks, categories) belongs to the caller for explicit deletes.
    func remove(chapterIDs: [String]) async throws {
        let ids = Set(chapterIDs)
        let matching = state.jobs.filter { ids.contains($0.id) }
        await stopWorkerForEdit()
        var byManga: Set<String> = []
        for job in matching {
            removeFiles(for: job)
            byManga.insert(job.manga.title)
            state.jobs.removeAll { $0.id == job.id }
            state.comicCategories[job.id] = nil
        }
        // A manifest also exists for downloads without a queue record.
        for id in ids {
            if let manifest = YKDownloadStorage.loadManifest(chapterID: id, paths: paths),
               let url = YKDownloadStorage.resolve(manifest.relativePath,
                                                   downloadsRoot: YKDownloadStorage.downloadsRoot(paths)) {
                try? FileManager.default.removeItem(at: url)
                removeIfEmpty(url.deletingLastPathComponent())
                removeIfEmpty(url.deletingLastPathComponent().deletingLastPathComponent())
            }
            YKDownloadStorage.removeManifest(chapterID: id, paths: paths)
            try? FileManager.default.removeItem(at: derivedDirectory(for: id))
        }
        pruneEmptyDirectories(around: byManga)
        persist()
        announce()
        if !state.isPaused { startWorkerIfNeeded() }
    }

    /// Sort order: page files, or derived files extracted from the CBZ. Nil when not downloaded.
    func pageURLs(chapterID: String) async throws -> [URL]? {
        guard let manifest = YKDownloadStorage.loadManifest(chapterID: chapterID, paths: paths) else {
            return nil
        }
        if manifest.kind == .directory {
            guard YKDownloadStorage.verifyDirectory(manifest, paths: paths),
                  let directory = YKDownloadStorage.resolve(manifest.relativePath,
                                                            downloadsRoot: YKDownloadStorage.downloadsRoot(paths))
            else { return nil }
            return manifest.pages.map { directory.appendingPathComponent($0.name) }
        }

        guard YKDownloadStorage.verifyArchive(manifest, paths: paths),
              let archive = YKDownloadStorage.resolve(manifest.relativePath,
                                                      downloadsRoot: YKDownloadStorage.downloadsRoot(paths))
        else { return nil }

        let derived = derivedDirectory(for: chapterID)
        if let urls = existingDerivedPages(manifest: manifest, directory: derived) {
            return urls
        }

        try? FileManager.default.removeItem(at: derived)
        let list = try await EngineClient.call("archive", [
            "extract", archive.path, derived.path, paths.root.path,
        ])
        let names = (list["pages"] as? [String]) ?? []
        var urls: [URL] = []
        for name in names {
            let file = derived.appendingPathComponent(name)
            guard let size = YKDownloadStorage.fileSize(file), size > 0 else {
                throw EngineFailure(message: "The downloaded archive is missing page \(name).")
            }
            urls.append(file)
        }
        guard urls.count == manifest.pages.count else {
            throw EngineFailure(message: "The downloaded archive has \(urls.count) of \(manifest.pages.count) page files.")
        }
        return urls
    }

    func isDownloaded(chapterID: String) async throws -> Bool {
        guard let manifest = YKDownloadStorage.loadManifest(chapterID: chapterID, paths: paths) else {
            return false
        }
        switch manifest.kind {
        case .directory: return YKDownloadStorage.verifyDirectory(manifest, paths: paths)
        case .cbz: return YKDownloadStorage.verifyArchive(manifest, paths: paths)
        }
    }

    /// Published files, not queue history, define a completed download.
    func downloadedChapterIDs() async throws -> Set<String> {
        // Reconciliation already verified every manifest this launch, so the job rows answer
        // without touching 584 files again. An empty queue still reads the disk, which is how a
        // restored data folder finds its downloads.
        if !state.jobs.isEmpty {
            return Set(state.jobs.filter { $0.status == .complete }.map(\.chapter.id))
        }
        let paths = self.paths
        return try await Task.detached(priority: .utility) {
            try YKDownloadStorage.downloadedChapterIDs(paths: paths)
        }.value
    }

    func storageBytes() async throws -> Int64 {
        YKDownloadStorage.directorySize(YKDownloadStorage.downloadsRoot(paths))
    }

    /// Applies `remove_after_read_slots`, bookmark and excluded-category rules, then deletes.
    func deleteAfterRead(
        manga: YKManga,
        chapter: YKChapter,
        isBookmarked: Bool,
        categoryIDs: [String],
        trigger: YKDownloadDeleteTrigger = .markedRead
    ) async throws {
        if trigger == .markedRead,
           !preferences.bool("pref_remove_after_marked_as_read_key", default: false) {
            return
        }
        if isBookmarked && !preferences.bool("pref_remove_bookmarked", default: false) {
            return
        }
        let excluded = Set(preferences.strings("remove_exclude_categories", default: []))
        if !excluded.isEmpty && !Set(categoryIDs).isDisjoint(with: excluded) {
            // The rule keeps read chapters in excluded categories. This chapter just became read.
            return
        }
        try await remove(chapterIDs: [chapter.id])
    }

    /// Downloads newly found chapters after the source and category rules pass.
    /// `readNumbers` are recognized chapter numbers already read in the manga.
    func enqueueNewChapters(
        manga: YKManga,
        newChapters: [YKChapter],
        categories: [String],
        readNumbers: Set<Double>
    ) async throws {
        guard !newChapters.isEmpty,
              preferences.bool("download_new", default: false)
        else { return }
        let included = Set(preferences.strings("download_new_categories", default: []))
        let excluded = Set(preferences.strings("download_new_categories_exclude", default: []))
        let effective = categoryIDsForDownload(categoryIDs: categories)
        if !excluded.isEmpty && !Set(effective).isDisjoint(with: excluded) { return }
        if !included.isEmpty && Set(effective).isDisjoint(with: included) { return }

        var chosen = newChapters
        if preferences.bool("download_new_unread_chapters_only", default: false) {
            chosen = chosen.filter { !readNumbers.contains($0.number) }
        }
        // The library update owns the source before it finishes; do not start pages mid-update.
        // `categories` here are UUIDs for the rule; ComicInfo takes display names, which the updater lacks.
        try await enqueue(
            manga: manga,
            chapters: chosen.sorted { $0.number > $1.number },
            categories: [],
            startImmediately: false
        )
    }

    // MARK: Lifecycle

    /// Foreground reconciliation only. It never starts a library network update.
    func foreground() async {
        reconcile()
        resumeAfterSuspension()
        persist()
        if !state.isPaused { startWorkerIfNeeded() }
    }

    /// Runs the queue for a BGProcessingTask. Returns true when no work is left.
    func runBackground() async -> Bool {
        reconcile()
        resumeAfterSuspension()
        persist()
        if state.isPaused { return false }
        startWorkerIfNeeded()
        while hasPendingWork {
            if Task.isCancelled {
                pauseForSuspensionNow()
                return false
            }
            if blockedReason != nil {
                // The system retries later; do not hold the background task open for Wi-Fi.
                return false
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return true
    }

    /// Gives the queue a short window under a background assertion, then pauses and persists.
    func runForBackgroundAssertion(seconds: TimeInterval) async -> Bool {
        if state.isPaused { return !hasPendingWork }
        startWorkerIfNeeded()
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if !hasPendingWork { return true }
            if Task.isCancelled || blockedReason != nil { break }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return !hasPendingWork
    }

    /// Persists the pause immediately. Safe to call from a background assertion expiry handler.
    func pauseForSuspensionNow() {
        state.isPaused = true
        for index in state.jobs.indices where state.jobs[index].status == .downloading {
            state.jobs[index].state = YKDownloadJob.State.paused.rawValue
        }
        worker?.cancel()
        persist()
        announce()
    }


    // MARK: Worker

    private func startWorkerIfNeeded() {
        guard worker == nil, !state.isPaused else { return }
        guard state.jobs.contains(where: { $0.status == .queued }) else { return }
        worker = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.drain()
            self.worker = nil
        }
    }

    private func drain() async {
        while !Task.isCancelled && !state.isPaused {
            let settings = currentSettings()
            if let reason = networkBlock(settings: settings) {
                blockedReason = reason
                persist()
                announce()
                return
            }
            blockedReason = nil
            do {
                // A background launch may reach here before the shell's prewarm finishes.
                try await YKEngineAPI.prepare(paths: paths)
            } catch {
                blockedReason = error.localizedDescription
                persist()
                announce()
                return
            }

            let batch = nextBatch(settings: settings)
            guard !batch.isEmpty else { return }
            for job in batch { setState(.downloading, for: job.id) }
            persist()
            announce()

            let categories = state.comicCategories
            let paths = self.paths
            // One gate per source, shared by all of its chapters, exactly Downloader.launchSourceJob:
            // a source runs several chapters at once and its pages share the parallel page limit.
            var gates: [String: YKDownloadPageGate] = [:]
            for job in batch where gates[job.chapter.sourceID] == nil {
                gates[job.chapter.sourceID] = YKDownloadPageGate(settings.pageLimit)
            }
            let outcomes = await withTaskGroup(of: (String, YKDownloadOutcome).self) { group in
                for job in batch {
                    let jobCategories = categories[job.id] ?? []
                    let gate = gates[job.chapter.sourceID]
                    let progress: @Sendable (Int, Int) async -> Void = { [weak self] completed, total in
                        await self?.updateProgress(chapterID: job.id, completed: completed, total: total)
                    }
                    group.addTask {
                        let outcome: YKDownloadOutcome = await Self.downloadChapter(
                            job: job,
                            settings: settings,
                            paths: paths,
                            gate: gate,
                            categories: jobCategories,
                            progress: progress
                        )
                        return (job.id, outcome)
                    }
                }
                var results: [(String, YKDownloadOutcome)] = []
                for await result in group { results.append(result) }
                return results
            }

            apply(outcomes.filter { !Task.isCancelled || $0.1.state == .paused })
            persist()
            announce()
            if Task.isCancelled { return }
        }
    }

    /// Downloader: up to `sourceLimit` sources run at once, and each one runs all of its queued
    /// chapters together, so a single manga is not stuck on one chapter at a time.
    private func nextBatch(settings: YKDownloadSettings) -> [YKDownloadJob] {
        var sources: [String] = []
        var batch: [YKDownloadJob] = []
        for job in state.jobs where job.status == .queued {
            let source = job.chapter.sourceID
            if !sources.contains(source) {
                guard sources.count < settings.sourceLimit else { continue }
                sources.append(source)
            }
            batch.append(job)
        }
        return batch
    }

    private func apply(_ outcomes: [(String, YKDownloadOutcome)]) {
        for (id, outcome) in outcomes {
            guard let index = state.jobs.firstIndex(where: { $0.id == id }) else { continue }
            state.jobs[index].state = outcome.state.rawValue
            state.jobs[index].completedPages = outcome.completedPages
            state.jobs[index].totalPages = outcome.totalPages
            state.jobs[index].error = outcome.error
            let job = state.jobs[index]
            if outcome.state == .complete {
                state.jobs.remove(at: index)
                state.jobs.append(job)
                state.comicCategories[id] = nil
                notify(job)
            } else if outcome.state == .failed {
                state.jobs.remove(at: index)
                state.jobs.append(job)
                notify(job)
            }
        }
    }

    private func updateProgress(chapterID: String, completed: Int, total: Int) {
        guard let index = state.jobs.firstIndex(where: { $0.id == chapterID }) else { return }
        state.jobs[index].completedPages = completed
        if total > 0 { state.jobs[index].totalPages = total }
        let now = Date().timeIntervalSince1970
        if now - lastProgressWrite >= 0.5 {
            lastProgressWrite = now
            persist()
            announce()
        }
    }

    private func setState(_ newState: YKDownloadJob.State, for id: String) {
        guard let index = state.jobs.firstIndex(where: { $0.id == id }) else { return }
        state.jobs[index].state = newState.rawValue
    }

    /// Stops the worker before a queue edit. Leaves the queue state and files alone.
    private func stopWorkerForEdit() async {
        worker?.cancel()
        await worker?.value
        worker = nil
        for index in state.jobs.indices where state.jobs[index].status == .downloading {
            state.jobs[index].state = (state.isPaused ? YKDownloadJob.State.paused : .queued).rawValue
        }
    }

    // MARK: Settings and network

    private func currentSettings() -> YKDownloadSettings {
        let sourceLimit = min(10, max(1, preferences.int("download_parallel_source_limit", default: 5)))
        let pageLimit = min(15, max(1, preferences.int("download_parallel_page_limit", default: 5)))
        return YKDownloadSettings(
            onlyWiFi: preferences.bool("pref_download_only_over_wifi_key", default: true),
            saveAsCBZ: preferences.bool("save_chapter_as_cbz", default: true),
            splitTallImages: preferences.bool("split_tall_images", default: true),
            sourceLimit: sourceLimit,
            pageLimit: pageLimit,
            disallowNonASCII: preferences.bool("disallow_non_ascii_filenames", default: true),
            chapterNameHash: preferences.bool("pref_enable_chapter_name_hash", default: false)
        )
    }

    private func startMonitor() {
        guard !monitorStarted else { return }
        monitorStarted = true
        monitor.pathUpdateHandler = { [weak self] path in
            let state: YKDownloadNetworkState
            if path.status != .satisfied {
                state = .offline
            } else if path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet) {
                state = .wifi
            } else if path.usesInterfaceType(.cellular) {
                state = .cellular
            } else {
                state = .other
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.networkState = state
                self.networkDidChange()
            }
        }
        monitor.start(queue: DispatchQueue(label: "app.farees.youshiki.downloads.network"))
    }

    /// A blocked queue starts again when the allowed network comes back.
    private func networkDidChange() {
        guard !state.isPaused, hasPendingWork else { return }
        if networkBlock(settings: currentSettings()) == nil {
            blockedReason = nil
            announce()
            startWorkerIfNeeded()
        }
    }

    private func networkBlock(settings: YKDownloadSettings) -> String? {
        switch networkState {
        case .offline:
            return YKText("No network connection available", key: "download_notifier_no_network")
        case .cellular, .other:
            return settings.onlyWiFi
                ? YKText("No Wi-Fi connection available", key: "download_notifier_text_only_wifi")
                : nil
        case .unknown, .wifi:
            return nil
        }
    }

    // MARK: Reconciliation

    /// Repairs every job from the real files. Complete only when a valid manifest still matches disk.
    private func reconcile() {
        var changed = false
        var keepCategories: [String: [String]] = [:]
        for index in state.jobs.indices {
            let job = state.jobs[index]
            keepCategories[job.id] = state.comicCategories[job.id]
            switch job.status {
            case .complete:
                if let manifest = YKDownloadStorage.loadManifest(chapterID: job.id, paths: paths) {
                    let valid = manifest.kind == .directory
                        ? YKDownloadStorage.verifyDirectory(manifest, paths: paths)
                        : YKDownloadStorage.verifyArchive(manifest, paths: paths)
                    if valid {
                        if state.jobs[index].totalPages != manifest.pageCount ||
                            state.jobs[index].completedPages != manifest.pageCount {
                            state.jobs[index].totalPages = manifest.pageCount
                            state.jobs[index].completedPages = manifest.pageCount
                            changed = true
                        }
                    } else {
                        let existing = existingPageCount(for: job, settings: currentSettings())
                        state.jobs[index].state = YKDownloadJob.State.failed.rawValue
                        state.jobs[index].error = missingFileMessage(manifest: manifest)
                        state.jobs[index].completedPages = existing
                        state.jobs[index].totalPages = manifest.pageCount
                        changed = true
                    }
                } else {
                    state.jobs[index].state = YKDownloadJob.State.failed.rawValue
                    state.jobs[index].error = "The download record is missing or damaged."
                    changed = true
                }
            case .downloading:
                state.jobs[index].state = (state.isPaused ? YKDownloadJob.State.paused : .queued).rawValue
                state.jobs[index].completedPages = existingPageCount(for: job, settings: currentSettings())
                changed = true
            case .queued, .paused, .failed:
                let existing = existingPageCount(for: job, settings: currentSettings())
                if existing != state.jobs[index].completedPages {
                    state.jobs[index].completedPages = existing
                    changed = true
                }
            }
        }
        state.comicCategories = keepCategories
        if changed { persist() }
    }

    private func existingPageCount(for job: YKDownloadJob, settings: YKDownloadSettings) -> Int {
        guard let staging = stagingDirectory(for: job, settings: settings) else { return 0 }
        var prefixes: Set<Int> = []
        for file in YKDownloadStorage.imageFiles(in: staging) {
            if let index = YKDownloadFileNames.pageIndex(file.lastPathComponent) { prefixes.insert(index) }
        }
        return prefixes.count
    }

    private func missingFileMessage(manifest: YKDownloadManifest) -> String {
        guard let root = YKDownloadStorage.resolve(manifest.relativePath,
                                                   downloadsRoot: YKDownloadStorage.downloadsRoot(paths)) else {
            return "The download path is not valid."
        }
        switch manifest.kind {
        case .directory:
            for page in manifest.pages {
                let file = root.appendingPathComponent(page.name)
                if YKDownloadStorage.fileSize(file) != page.bytes {
                    return "Page \(page.name) is missing or damaged."
                }
            }
            return "The download is incomplete."
        case .cbz:
            return YKDownloadStorage.fileSize(root) == nil
                ? "The downloaded archive is missing."
                : "The downloaded archive is damaged."
        }
    }

    // MARK: Files

    private func derivedDirectory(for chapterID: String) -> URL {
        YKDownloadStorage.derived(paths).appendingPathComponent(YKDownloadStorage.manifestKey(chapterID))
    }

    private func existingDerivedPages(manifest: YKDownloadManifest, directory: URL) -> [URL]? {
        var urls: [URL] = []
        for page in manifest.pages {
            let file = directory.appendingPathComponent(page.name)
            guard let size = YKDownloadStorage.fileSize(file), size == page.bytes else { return nil }
            urls.append(file)
        }
        return urls.isEmpty ? nil : urls
    }

    private func stagingDirectory(for job: YKDownloadJob, settings: YKDownloadSettings) -> URL? {
        let base = YKDownloadFileNames.chapterDirectory(
            job.chapter, hash: settings.chapterNameHash, disallowNonASCII: settings.disallowNonASCII)
        let mangaPath = "\(YKDownloadFileNames.valid(job.manga.sourceName ?? job.manga.stableSourceID ?? job.manga.sourceID))/" +
            YKDownloadFileNames.valid(job.manga.title)
        return YKDownloadStorage.resolve("\(mangaPath)/\(base)_tmp",
                                         downloadsRoot: YKDownloadStorage.downloadsRoot(paths))
    }

    /// Removes only queued partial data. A published directory or CBZ stays.
    private func removePartialFiles(for job: YKDownloadJob) {
        let settings = currentSettings()
        if let staging = stagingDirectory(for: job, settings: settings) {
            try? FileManager.default.removeItem(at: staging)
        }
        let base = YKDownloadFileNames.chapterDirectory(
            job.chapter, hash: settings.chapterNameHash, disallowNonASCII: settings.disallowNonASCII)
        let manga = stagingDirectory(for: job, settings: settings)?.deletingLastPathComponent()
        for suffix in [".part", ".tmp"] {
            if let file = manga?.appendingPathComponent(base + suffix) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func removeFiles(for job: YKDownloadJob) {
        let settings = currentSettings()
        let base = YKDownloadFileNames.chapterDirectory(
            job.chapter, hash: settings.chapterNameHash, disallowNonASCII: settings.disallowNonASCII)
        let mangaPath = "\(YKDownloadFileNames.valid(job.manga.sourceName ?? job.manga.stableSourceID ?? job.manga.sourceID))/" +
            YKDownloadFileNames.valid(job.manga.title)
        let root = YKDownloadStorage.downloadsRoot(paths)
        for relative in ["\(mangaPath)/\(base)_tmp", "\(mangaPath)/\(base)", "\(mangaPath)/\(base).cbz"] {
            if let url = YKDownloadStorage.resolve(relative, downloadsRoot: root) {
                try? FileManager.default.removeItem(at: url)
            }
        }
        if let manifest = YKDownloadStorage.loadManifest(chapterID: job.id, paths: paths),
           let url = YKDownloadStorage.resolve(manifest.relativePath, downloadsRoot: root) {
            try? FileManager.default.removeItem(at: url)
        }
        YKDownloadStorage.removeManifest(chapterID: job.id, paths: paths)
        try? FileManager.default.removeItem(at: derivedDirectory(for: job.id))
    }

    private func pruneEmptyDirectories(around mangaTitles: Set<String>) {
        let root = YKDownloadStorage.downloadsRoot(paths)
        for title in mangaTitles {
            let name = YKDownloadFileNames.valid(title)
            guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { continue }
            var candidates: [URL] = []
            for case let url as URL in enumerator where url.lastPathComponent == name {
                candidates.append(url)
            }
            for candidate in candidates {
                removeIfEmpty(candidate)
                removeIfEmpty(candidate.deletingLastPathComponent())
            }
        }
    }

    private func removeIfEmpty(_ url: URL) {
        guard url.path != YKDownloadStorage.downloadsRoot(paths).path else { return }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        if contents.isEmpty { try? FileManager.default.removeItem(at: url) }
    }

    private func categoryIDsForDownload(categoryIDs: [String]) -> [String] {
        categoryIDs.isEmpty ? ["0"] : categoryIDs
    }

    // MARK: Persistence and events

    private func persist() {
        do {
            try file.save(state)
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func announce() {
        NotificationCenter.default.post(name: .ykDownloadsChanged, object: nil)
    }

    private func requestNotificationPermission() {
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    private func notify(_ job: YKDownloadJob) {
        guard job.status == .complete || job.status == .failed else { return }
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized ||
                    settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            if job.status == .complete {
                content.title = "\(job.manga.title) - \(job.chapter.name)"
                content.body = YKText("Pages saved on this iPhone: \(job.completedPages)")
            } else {
                content.title = "\(job.manga.title) - \(job.chapter.name)"
                content.body = YKText("The download did not finish. Open Downloads for the error.")
            }
            let text = YKNotificationPrivacy.content(
                title: content.title, body: content.body, preferences: preferences)
            content.title = text.title
            content.body = text.body
            content.userInfo = ["destination": "downloads"]
            content.sound = .default
            let identifier = "download." + String(YKDownloadStorage.manifestKey(job.id).prefix(24))
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            try? await center.add(request)
        }
    }

    // MARK: Download pipeline

    private nonisolated static func downloadChapter(
        job: YKDownloadJob,
        settings: YKDownloadSettings,
        paths: AppPaths,
        gate: YKDownloadPageGate?,
        categories: [String],
        progress: @escaping @Sendable (Int, Int) async -> Void
    ) async -> YKDownloadOutcome {
        let stage = {
            (state: YKDownloadJob.State, completed: Int, total: Int, error: String?) -> YKDownloadOutcome in
            YKDownloadOutcome(state: state, completedPages: completed, totalPages: total, error: error)
        }

        if let free = freeBytes(paths), free < YKDownloadLimits.minimumFreeBytes {
            return stage(.failed, job.completedPages, job.totalPages,
                         "Not enough free storage to start this download.")
        }

        let pages: [String]
        do {
            pages = try await pageList(sourceID: job.chapter.sourceID, chapterURL: job.chapter.url)
        } catch {
            return stage(.failed, job.completedPages, job.totalPages, message(error))
        }
        let total = pages.count
        guard total > 0 else {
            return stage(.failed, 0, 0, "The source returned no pages for this chapter.")
        }
        await progress(job.completedPages.clamped(to: 0...total), total)

        let downloadsRoot = YKDownloadStorage.downloadsRoot(paths)
        // java.nio on iOS encodes a path with the platform charset, which is not UTF-8 here, so
        // every folder in the tree needs the same rule the chapter name already follows.
        let sourceName = YKDownloadFileNames.valid(
            job.manga.sourceName ?? job.manga.stableSourceID ?? job.manga.sourceID,
            disallowNonASCII: settings.disallowNonASCII)
        let mangaName = YKDownloadFileNames.valid(
            job.manga.title, disallowNonASCII: settings.disallowNonASCII)
        let base = YKDownloadFileNames.chapterDirectory(
            job.chapter, hash: settings.chapterNameHash, disallowNonASCII: settings.disallowNonASCII)
        let mangaPath = "\(sourceName)/\(mangaName)"
        let stagingRelative = "\(mangaPath)/\(base)_tmp"
        let finalRelative = settings.saveAsCBZ ? "\(mangaPath)/\(base).cbz" : "\(mangaPath)/\(base)"

        guard let staging = YKDownloadStorage.resolve(stagingRelative, downloadsRoot: downloadsRoot),
              let final = YKDownloadStorage.resolve(finalRelative, downloadsRoot: downloadsRoot)
        else {
            return stage(.failed, 0, total, "The download path is not valid.")
        }

        // A crash after publishing but before the manifest write is recoverable without a network read.
        if let recovered = await recoverPublished(
            job: job, kind: settings.saveAsCBZ ? .cbz : .directory,
            final: final, finalRelative: finalRelative, total: total,
            paths: paths, categories: categories
        ) {
            return recovered
        }

        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            return stage(.failed, 0, total, message(error))
        }

        var completed = 0
        var firstError: String?
        let results = await withTaskGroup(of: (Int, YKDownloadPageResult).self) { group in
            for index in 0..<total {
                let pageURL = pages[index]
                group.addTask {
                    // The gate is shared with the source's other chapters, as in Mihon. A chapter
                    // gets a slot per page, so several chapters make progress at the same time.
                    await gate?.acquire()
                    do {
                        try await fetchPage(
                            sourceID: job.chapter.sourceID,
                            pageURL: pageURL,
                            index: index,
                            total: total,
                            staging: staging,
                            stagingRelative: stagingRelative,
                            paths: paths,
                            splitTallImages: settings.splitTallImages
                        )
                        await gate?.release()
                        return (index, YKDownloadPageResult.success)
                    } catch is CancellationError {
                        await gate?.release()
                        return (index, YKDownloadPageResult.cancelled)
                    } catch {
                        await gate?.release()
                        return (index, YKDownloadPageResult.failed(message(error)))
                    }
                }
            }
            var output: [(Int, YKDownloadPageResult)] = []
            for await result in group { output.append(result) }
            return output
        }
        for (_, result) in results {
            switch result {
            case .success:
                completed += 1
                await progress(completed, total)
            case .cancelled:
                return stage(.paused, completed, total, nil)
            case .failed(let reason):
                if firstError == nil { firstError = reason }
            }
        }
        if Task.isCancelled { return stage(.paused, completed, total, nil) }

        guard completed == total else {
            let failed = total - completed
            let detail = firstError.map { " \($0)" } ?? ""
            return stage(.failed, completed, total,
                         "\(failed) of \(total) pages did not download.\(detail)")
        }

        if let mismatch = pageListMismatch(verifiedPageIndexes(in: staging), total: total) {
            return stage(.failed, completed, total, mismatch)
        }
        removeTemporaryFiles(in: staging)

        do {
            try writeComicInfo(
                directory: staging,
                manga: job.manga,
                chapter: job.chapter,
                categories: categories
            )
        } catch {
            return stage(.failed, completed, total, "ComicInfo.xml could not be written. \(message(error))")
        }

        let images = YKDownloadStorage.imageFiles(in: staging)
        let manifestPages = images.compactMap { url -> YKDownloadManifest.Page? in
            guard let size = YKDownloadStorage.fileSize(url) else { return nil }
            return YKDownloadManifest.Page(name: url.lastPathComponent, bytes: size)
        }
        let distinctPages = Set(manifestPages.compactMap { YKDownloadFileNames.pageIndex($0.name) })
        if let mismatch = pageListMismatch(distinctPages, total: total) {
            return stage(.failed, completed, total, mismatch)
        }

        do {
            var archiveBytes: Int64?
            if settings.saveAsCBZ {
                if FileManager.default.fileExists(atPath: final.path) {
                    try? FileManager.default.removeItem(at: final)
                }
                try await zipDirectory(staging, to: final, paths: paths, expectedFiles: manifestPages.count)
                archiveBytes = YKDownloadStorage.fileSize(final)
                try? FileManager.default.removeItem(at: staging)
            } else {
                if FileManager.default.fileExists(atPath: final.path) {
                    try? FileManager.default.removeItem(at: final)
                }
                try FileManager.default.moveItem(at: staging, to: final)
            }

            let manifest = YKDownloadManifest(
                schemaVersion: YKDownloadStorage.manifestSchema,
                chapterID: job.id,
                kind: settings.saveAsCBZ ? .cbz : .directory,
                relativePath: finalRelative,
                pageCount: total,
                pages: manifestPages,
                archiveBytes: archiveBytes,
                completedAt: Date()
            )
            try YKDownloadStorage.writeManifest(manifest, paths: paths)
        } catch {
            return stage(.failed, completed, total, message(error))
        }

        return stage(.complete, total, total, nil)
    }

    private nonisolated static func pageList(sourceID: String, chapterURL: String) async throws -> [String] {
        let response = try await EngineClient.call("pages", [sourceID, chapterURL])
        guard let raw = response["pages"] as? [[String: Any]] else {
            throw EngineFailure(message: "The source returned an unreadable page list.")
        }
        let pages = raw.compactMap { item -> String? in
            (item["pageUrl"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (item["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        guard pages.count == raw.count else {
            throw EngineFailure(message: "The source page list has a page without a reference.")
        }
        return pages
    }

    private nonisolated static func fetchPage(
        sourceID: String,
        pageURL: String,
        index: Int,
        total: Int,
        staging: URL,
        stagingRelative: String,
        paths: AppPaths,
        splitTallImages: Bool
    ) async throws {
        let prefix = YKDownloadFileNames.pagePrefix(index: index, total: total)
        if let existing = existingPage(prefix: prefix, in: staging) {
            if let size = YKDownloadStorage.fileSize(existing), size > 0,
               YKDownloadStorage.hasImageHeader(existing) {
                return
            }
            try? FileManager.default.removeItem(at: existing)
        }

        let partName = prefix + ".part"
        let partRelative = stagingRelative + "/" + partName
        let part = staging.appendingPathComponent(partName)
        try? FileManager.default.removeItem(at: part)

        var lastError: Error = EngineFailure(message: "The page did not download.")
        for attempt in 0...YKDownloadLimits.pageRetries {
            if Task.isCancelled { throw CancellationError() }
            do {
                let result = try await EngineClient.call("imageTo", [sourceID, pageURL, partRelative])
                guard let returned = result["path"] as? String else {
                    throw EngineFailure(message: "The engine did not return the image path.")
                }
                guard let written = YKDownloadStorage.resolve(returned, downloadsRoot: paths.root) else {
                    throw EngineFailure(message: "The engine wrote outside the download folder.")
                }
                let contentType = result["contentType"] as? String ?? ""
                let ext = YKDownloadFileNames.imageExtension(forContentType: contentType)
                let destination = staging.appendingPathComponent("\(prefix).\(ext)")
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: written, to: destination)
                if splitTallImages {
                    splitIfNeeded(destination, prefix: prefix)
                }
                return
            } catch {
                lastError = error
                if error is CancellationError { throw error }
                try? FileManager.default.removeItem(at: part)
                if attempt < YKDownloadLimits.pageRetries {
                    let delay = YKDownloadLimits.retryDelaysSeconds[min(attempt, 2)]
                    try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                }
            }
        }
        throw lastError
    }

    private nonisolated static func removeTemporaryFiles(in directory: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where YKDownloadFileNames.isTemporary(name) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    /// A finished page for this index, never a `.part` or `.tmp`. A partial file with an image
    /// header made a retry count the page as done and leave it out of the staged images.
    private nonisolated static func existingPage(prefix: String, in directory: URL) -> URL? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { YKDownloadFileNames.isImageName($0) }
            .filter { $0.hasPrefix(prefix + ".") || $0.hasPrefix(prefix + "__001.") }
            .sorted()
            .first
            .map { directory.appendingPathComponent($0) }
    }

    /// Names the missing and extra page numbers. A bare "does not match" gives the owner nothing.
    nonisolated static func pageListMismatch(_ have: Set<Int>, total: Int) -> String? {
        let expected = Set(0..<total)
        guard have != expected else { return nil }
        var text = "The downloaded files do not match the page list."
        let missing = expected.subtracting(have).sorted()
        let extra = have.subtracting(expected).sorted()
        if !missing.isEmpty {
            text += " Missing: " + missing.prefix(6).map(String.init).joined(separator: ",") + "."
        }
        if !extra.isEmpty {
            text += " Extra: " + extra.prefix(6).map(String.init).joined(separator: ",") + "."
        }
        return text
    }

    private nonisolated static func verifiedPageIndexes(in directory: URL) -> Set<Int> {
        Set(YKDownloadStorage.imageFiles(in: directory).compactMap {
            YKDownloadFileNames.pageIndex($0.lastPathComponent)
        })
    }

    private nonisolated static func recoverPublished(
        job: YKDownloadJob,
        kind: YKDownloadManifest.Kind,
        final: URL,
        finalRelative: String,
        total: Int,
        paths: AppPaths,
        categories: [String]
    ) async -> YKDownloadOutcome? {
        guard FileManager.default.fileExists(atPath: final.path) else { return nil }
        let manifest: YKDownloadManifest
        switch kind {
        case .directory:
            let images = YKDownloadStorage.imageFiles(in: final)
            let distinct = Set(images.compactMap { YKDownloadFileNames.pageIndex($0.lastPathComponent) })
            let readable = images.allSatisfy {
                (YKDownloadStorage.fileSize($0) ?? 0) > 0 && YKDownloadStorage.hasImageHeader($0)
            }
            guard distinct == Set(0..<total), readable else {
                try? FileManager.default.removeItem(at: final)
                return nil
            }
            let comicInfo = final.appendingPathComponent("ComicInfo.xml")
            if !FileManager.default.fileExists(atPath: comicInfo.path) {
                try? writeComicInfo(directory: final, manga: job.manga, chapter: job.chapter, categories: categories)
            }
            let pages = images.compactMap { url -> YKDownloadManifest.Page? in
                guard let size = YKDownloadStorage.fileSize(url) else { return nil }
                return YKDownloadManifest.Page(name: url.lastPathComponent, bytes: size)
            }
            guard pages.count == images.count else { return nil }
            manifest = YKDownloadManifest(
                schemaVersion: YKDownloadStorage.manifestSchema, chapterID: job.id, kind: .directory,
                relativePath: finalRelative, pageCount: total, pages: pages,
                archiveBytes: nil, completedAt: Date())
        case .cbz:
            guard let listing = try? await EngineClient.call(
                "archive", ["list", final.path, "", paths.root.path]),
                  let entries = listing["entries"] as? [[String: Any]],
                  entries.contains(where: { ($0["name"] as? String) == "ComicInfo.xml" }),
                  let names = listing["pages"] as? [String]
            else {
                try? FileManager.default.removeItem(at: final)
                return nil
            }
            let distinct = Set(names.compactMap { YKDownloadFileNames.pageIndex($0) })
            guard distinct == Set(0..<total) else {
                try? FileManager.default.removeItem(at: final)
                return nil
            }
            let pages = names.compactMap { name -> YKDownloadManifest.Page? in
                let entry = entries.first { ($0["name"] as? String) == name }
                guard let size = (entry?["size"] as? NSNumber)?.int64Value, size > 0 else { return nil }
                return YKDownloadManifest.Page(name: name, bytes: size)
            }
            guard pages.count == names.count else { return nil }
            manifest = YKDownloadManifest(
                schemaVersion: YKDownloadStorage.manifestSchema, chapterID: job.id, kind: .cbz,
                relativePath: finalRelative, pageCount: total, pages: pages,
                archiveBytes: YKDownloadStorage.fileSize(final), completedAt: Date())
        }
        guard (try? YKDownloadStorage.writeManifest(manifest, paths: paths)) != nil else { return nil }
        return YKDownloadOutcome(state: .complete, completedPages: total, totalPages: total, error: nil)
    }

    private nonisolated static func zipDirectory(
        _ directory: URL,
        to archive: URL,
        paths: AppPaths,
        expectedFiles: Int
    ) async throws {
        _ = try await EngineClient.call("archive", ["zip", directory.path, archive.path, paths.root.path])
        let listing = try await EngineClient.call("archive", ["list", archive.path, "", paths.root.path])
        let pages = (listing["pages"] as? [String]) ?? []
        let entries = (listing["entries"] as? [[String: Any]]) ?? []
        let hasComicInfo = entries.contains { ($0["name"] as? String) == "ComicInfo.xml" }
        guard pages.count == expectedFiles, hasComicInfo else {
            try? FileManager.default.removeItem(at: archive)
            throw EngineFailure(message: "The CBZ archive did not pass the page check.")
        }
    }

    private nonisolated static func freeBytes(_ paths: AppPaths) -> Int64? {
        let values = try? YKDownloadStorage.downloadsRoot(paths).resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    private nonisolated static func message(_ error: Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        return error.localizedDescription
    }

    // MARK: ComicInfo

    private nonisolated static func writeComicInfo(
        directory: URL,
        manga: YKManga,
        chapter: YKChapter,
        categories: [String]
    ) throws {
        var lines: [String] = [
            #"<?xml version="1.0" encoding="utf-8"?>"#,
            #"<ComicInfo xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:ty="http://www.w3.org/2001/XMLSchema" xmlns:mh="http://www.w3.org/2001/XMLSchema">"#,
            element("Title", chapter.name),
            element("Series", manga.title),
        ]
        if chapter.number >= 0 {
            let number = chapter.number.rounded(.towardZero) == chapter.number
                ? String(Int(chapter.number))
                : String(chapter.number)
            lines.append(element("Number", number))
        }
        if let description = manga.description, !description.isEmpty {
            lines.append(element("Summary", description))
        }
        if let author = manga.author, !author.isEmpty {
            lines.append(element("Writer", author))
        }
        if let artist = manga.artist, !artist.isEmpty {
            lines.append(element("Penciller", artist))
        }
        if let scanlator = chapter.scanlator, !scanlator.isEmpty {
            lines.append(element("Translator", scanlator))
        }
        if !manga.genres.isEmpty {
            lines.append(element("Genre", manga.genres.joined(separator: ", ")))
        }
        if !chapter.url.isEmpty {
            lines.append(element("Web", chapter.url))
        }
        if let uploaded = chapter.uploadedAt {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let parts = calendar.dateComponents([.year, .month, .day], from: uploaded)
            if let year = parts.year { lines.append(element("Year", String(year))) }
            if let month = parts.month { lines.append(element("Month", String(month))) }
            if let day = parts.day { lines.append(element("Day", String(day))) }
        }
        lines.append(element("PublishingStatusTachiyomi", publishingStatus(manga.status)))
        if !categories.isEmpty {
            lines.append(element("CategoriesTachiyomi", categories.joined(separator: ", ")))
        }
        if let source = manga.sourceName ?? manga.stableSourceID, !source.isEmpty {
            lines.append(element("SourceMihon", source))
        }
        lines.append("</ComicInfo>")

        let data = Data(lines.joined(separator: "\n").utf8)
        try data.write(to: directory.appendingPathComponent("ComicInfo.xml"), options: .atomic)
    }

    private nonisolated static func element(_ name: String, _ value: String) -> String {
        "<\(name)>\(xmlEscape(value))</\(name)>"
    }

    private nonisolated static func xmlEscape(_ value: String) -> String {
        var escaped = value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        escaped = escaped.replacingOccurrences(of: "\"", with: "&quot;")
        escaped = escaped.replacingOccurrences(of: "'", with: "&apos;")
        return escaped
    }

    private nonisolated static func publishingStatus(_ status: Int) -> String {
        switch status {
        case 1: "Ongoing"
        case 2: "Completed"
        case 3: "Licensed"
        case 4: "Publishing finished"
        case 5: "Cancelled"
        case 6: "On hiatus"
        default: "Unknown"
        }
    }

    // MARK: Tall image split

    /// Splits when height > width × 3 and the image is taller than twice the display height.
    /// Splits are JPEG files named `prefix__001.jpg`; the original is removed only after all parts exist.
    private nonisolated static func splitIfNeeded(_ file: URL, prefix: String) {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { return }
        let optimal = YKDownloadLimits.splitMinimumImageHeight
        let parts = (height - 1) / optimal + 1
        guard height > width * 3, parts > 1, width * height <= YKDownloadLimits.splitMaximumPixels else { return }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }

        let directory = file.deletingLastPathComponent()
        var written: [URL] = []
        autoreleasepool {
            let splitHeight = height / parts
            for index in 0..<parts {
                let top = index * splitHeight
                var sliceHeight = min(splitHeight, height - top)
                if index == parts - 1 { sliceHeight += height - (top + sliceHeight) }
                guard sliceHeight > 0,
                      let slice = image.cropping(to: CGRect(x: 0, y: CGFloat(top), width: CGFloat(width), height: CGFloat(sliceHeight)))
                else { return }
                let name = String(format: "%@__%03d.jpg", prefix, index + 1)
                let destination = directory.appendingPathComponent(name)
                let temporary = directory.appendingPathComponent(name + ".part")
                let data = NSMutableData()
                guard let writer = CGImageDestinationCreateWithData(
                    data as CFMutableData, "public.jpeg" as CFString, 1, nil)
                else { return }
                CGImageDestinationAddImage(writer, slice, [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
                guard CGImageDestinationFinalize(writer) else { return }
                do {
                    try (data as Data).write(to: temporary, options: .atomic)
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    written.append(destination)
                } catch {
                    try? FileManager.default.removeItem(at: temporary)
                    return
                }
            }
        }
        if written.count == parts {
            try? FileManager.default.removeItem(at: file)
        } else {
            for url in written { try? FileManager.default.removeItem(at: url) }
        }
    }
}

// MARK: - Small helpers

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - DEBUG state and manifest check

#if DEBUG
extension YKDownloadManager {
    /// Deterministic check of queue persistence, manifest rules and missing-file reconciliation.
    /// Run in the signed DEBUG app with `-YoushikiParityCheck`. It uses an isolated directory and no network.
    static func runStateCheck() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        expect(YKDownloadFileNames.valid("  a:b?c  ") == "a_b_c", "invalid characters")
        expect(YKDownloadFileNames.valid("...") == "(invalid)", "empty name")
        expect(YKDownloadFileNames.valid("é", disallowNonASCII: true) == "c3a9", "non-ASCII hex")
        expect(YKDownloadFileNames.valid(String(repeating: "a", count: 300), maxBytes: 10) == "aaaaaaaaaa",
               "byte truncation")
        expect(YKDownloadFileNames.pageIndex("000__002.jpg") == 0, "split page index")
        expect(YKDownloadFileNames.imageExtension(forContentType: "image/webp") == "webp", "extension")

        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("youshiki-downloads-\(UUID())")
        let paths = AppPaths(root: root, caches: root.appendingPathComponent("Caches"))
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let downloadsRoot = YKDownloadStorage.downloadsRoot(paths)
        try FileManager.default.createDirectory(at: downloadsRoot, withIntermediateDirectories: true)
        expect(YKDownloadStorage.resolve("../outside", downloadsRoot: downloadsRoot) == nil, "parent path cannot escape")
        expect(YKDownloadStorage.resolve("/outside", downloadsRoot: downloadsRoot) == nil, "absolute path cannot escape")
        let outside = root.appendingPathComponent("Outside", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: downloadsRoot.appendingPathComponent("link"), withDestinationURL: outside)
        expect(YKDownloadStorage.resolve("link/page.jpg", downloadsRoot: downloadsRoot) == nil, "symlink cannot escape")

        let manga = YKManga(
            sourceID: "1", url: "/manga/1", title: "Test: Manga?", author: "A", artist: nil,
            thumbnailURL: nil, description: "D", genres: ["G"], status: 1,
            sourceName: "Source", stableSourceID: "stable-1")
        let chapter = YKChapter(
            sourceID: "1", mangaURL: "/manga/1", url: "/chapter/1", name: "Ch 1",
            number: 1, uploadedAt: Date(timeIntervalSince1970: 1_600_000_000), scanlator: nil)

        let relative = "Source/Test_ Manga_/Ch 1"
        guard let directory = YKDownloadStorage.resolve(
            relative, downloadsRoot: YKDownloadStorage.downloadsRoot(paths)) else {
            preconditionFailure("check path")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: directory.appendingPathComponent("000.jpg"))
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: directory.appendingPathComponent("001.png"))
        try Data("<ComicInfo/>".utf8).write(to: directory.appendingPathComponent("ComicInfo.xml"))

        let manifest = YKDownloadManifest(
            schemaVersion: 1,
            chapterID: chapter.id,
            kind: .directory,
            relativePath: relative,
            pageCount: 2,
            pages: [
                .init(name: "000.jpg", bytes: 4),
                .init(name: "001.png", bytes: 4),
            ],
            archiveBytes: nil,
            completedAt: Date()
        )
        try YKDownloadStorage.writeManifest(manifest, paths: paths)

        var job = YKDownloadJob(manga: manga, chapter: chapter)
        job.state = YKDownloadJob.State.complete.rawValue
        job.completedPages = 2
        job.totalPages = 2

        let manager = YKDownloadManager(paths: paths)
        manager.seedForCheck(jobs: [job])
        let stored = try await manager.jobs()
        expect(stored.count == 1, "queue persisted")
        let downloaded = try await manager.isDownloaded(chapterID: chapter.id)
        expect(downloaded, "complete manifest is downloaded")
        manager.seedForCheck(jobs: [])
        let manifestOnly = try await manager.downloadedChapterIDs()
        expect(manifestOnly.contains(chapter.id), "a restored download does not need a queue job")
        manager.seedForCheck(jobs: [job])
        let urls = try await manager.pageURLs(chapterID: chapter.id)
        expect(urls?.count == 2, "two offline pages")

        // A split source page is one page count with several files.
        let splitChapter = YKChapter(
            sourceID: "1", mangaURL: "/manga/1", url: "/chapter/2", name: "Ch 2", number: 2)
        let splitRelative = "Source/Test_ Manga_/Ch 2"
        guard let splitDirectory = YKDownloadStorage.resolve(
            splitRelative, downloadsRoot: YKDownloadStorage.downloadsRoot(paths)) else {
            preconditionFailure("split path")
        }
        try FileManager.default.createDirectory(at: splitDirectory, withIntermediateDirectories: true)
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: splitDirectory.appendingPathComponent("000__001.jpg"))
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: splitDirectory.appendingPathComponent("000__002.jpg"))
        try YKDownloadStorage.writeManifest(YKDownloadManifest(
            schemaVersion: 1,
            chapterID: splitChapter.id,
            kind: .directory,
            relativePath: splitRelative,
            pageCount: 1,
            pages: [
                .init(name: "000__001.jpg", bytes: 4),
                .init(name: "000__002.jpg", bytes: 4),
            ],
            archiveBytes: nil,
            completedAt: Date()
        ), paths: paths)
        let splitURLs = try await manager.pageURLs(chapterID: splitChapter.id)
        expect(splitURLs?.count == 2, "split page files stay one source page")

        // A page directory without a manifest never counts as complete.
        YKDownloadStorage.removeManifest(chapterID: chapter.id, paths: paths)
        let withoutManifest = try await manager.isDownloaded(chapterID: chapter.id)
        expect(withoutManifest == false, "no manifest is not complete")

        // Restore the manifest, then damage one page.
        try YKDownloadStorage.writeManifest(manifest, paths: paths)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("001.png"))
        let damaged = try await manager.isDownloaded(chapterID: chapter.id)
        expect(damaged == false, "missing page is not complete")
        let afterDamage = try await manager.downloadedChapterIDs()
        expect(!afterDamage.contains(chapter.id), "download totals exclude a damaged directory")
        manager.reconcileNowForCheck()
        let failed = try await manager.jobs().first
        expect(failed?.status == .failed, "reconciliation marks the damaged download failed")
        expect(failed?.error?.contains("001.png") == true, "error names the missing page")

        // A second manager reads the failed record after process death.
        let reopened = YKDownloadManager(paths: paths)
        let persisted = try await reopened.jobs().first
        expect(persisted?.status == .failed, "failed state survives relaunch")
        expect(persisted?.totalPages == 2, "real page count survives relaunch")

        // A downloading job with one staged page returns as queued with real progress.
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: directory.appendingPathComponent("000.jpg"))
        YKDownloadStorage.removeManifest(chapterID: chapter.id, paths: paths)
        var partial = YKDownloadJob(manga: manga, chapter: chapter)
        partial.state = YKDownloadJob.State.downloading.rawValue
        partial.completedPages = 0
        partial.totalPages = 4
        manager.seedForCheck(jobs: [partial], paused: false)
        guard let staging = manager.stagingDirectoryForCheck(partial) else {
            preconditionFailure("staging path")
        }
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: staging.appendingPathComponent("000.jpg"))
        let resumed = YKDownloadManager(paths: paths)
        let resumedJob = try await resumed.jobs().first
        expect(resumedJob?.status == .queued, "interrupted work returns queued")
        expect(resumedJob?.completedPages == 1, "staged page counted after relaunch")
        expect(resumedJob?.status != .complete, "partial work never looks complete")
    }

    private func seedForCheck(jobs: [YKDownloadJob], paused: Bool = true) {
        state.jobs = jobs
        state.isPaused = paused
        persist()
    }

    private func reconcileNowForCheck() {
        reconcile()
        persist()
    }

    private func stagingDirectoryForCheck(_ job: YKDownloadJob) -> URL? {
        let settings = currentSettings()
        let base = YKDownloadFileNames.chapterDirectory(
            job.chapter, hash: settings.chapterNameHash, disallowNonASCII: settings.disallowNonASCII)
        let source = YKDownloadFileNames.valid(
            job.manga.sourceName ?? job.manga.stableSourceID ?? job.manga.sourceID)
        let manga = YKDownloadFileNames.valid(job.manga.title)
        return YKDownloadStorage.resolve("\(source)/\(manga)/\(base)_tmp",
                                         downloadsRoot: YKDownloadStorage.downloadsRoot(paths))
    }
}
#endif
