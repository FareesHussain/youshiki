import CryptoKit
import ImageIO
import UIKit

/// Typed page failure. `Result` needs an Error failure type, and a global `String: Error`
/// conformance is forbidden, so every page failure is one of these cases.
enum YKReaderPageError: LocalizedError, Equatable, Sendable {
    case cancelled
    case missingPageList
    case missingImageFile
    /// A page-list or image-loader failure, already described for the viewer.
    case load(String)

    var errorDescription: String? {
        switch self {
        case .cancelled: "The page load was cancelled."
        case .missingPageList: "This page list is no longer loaded. Close and reopen the chapter."
        case .missingImageFile: "The image file is missing or unreadable."
        case .load(let message): message
        }
    }
}

/// Loads chapter page lists and page images. Downloaded files win. Cached pages come from the
/// shared image loader, so a cold offline open makes no network call. No native source fallback.
@MainActor
final class YKReaderPageSource {
    private let context: YKAppContext
    private let manga: YKManga

    private var remoteURLs: [String: [String]] = [:]
    private var downloadedFiles: [String: [URL]] = [:]
    private var pageListTasks: [String: Task<[String], any Error>] = [:]

    private var imageTasks: [String: Task<Void, Never>] = [:]
    /// Bumped on every start and cancel. A cancelled task still runs to its end (the decode
    /// is detached); when it finishes it must not clear the registration or drain the
    /// handlers of the replacement task a reappearing page started meanwhile — that stole
    /// the live page's completion and left it showing "load was cancelled" for the session.
    private var imageGenerations: [String: UInt64] = [:]
    /// Every caller waiting on a key. One slot per key used to drop all but the last caller
    /// (a preview and a reader load of the same page clobbered each other), leaving the first
    /// caller spinning forever.
    private var completions: [String: [(Result<UIImage, YKReaderPageError>) -> Void]] = [:]

    let renderCache = YKReaderRenderCache()
    private var currentStyle = YKReaderImageStyle()

    /// Page-list cache so a chapter whose images are cached still opens without the source.
    private let pageListDirectory: URL
    private var pageListWrites = 0

    init(context: YKAppContext, manga: YKManga) {
        self.context = context
        self.manga = manga
        let directory = context.paths.caches.appendingPathComponent("ReaderPageLists", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.pageListDirectory = directory
    }

    var mangaID: String { manga.id }
    var mangaTitle: String { manga.title }

    /// The source URL of one page, for a page that answers with HTML instead of media.
    func pageURL(for id: YKReaderPageID) -> URL? {
        guard let raw = remoteURLs[id.chapterID]?[safeIndex: id.pageIndex] else { return nil }
        return URL(string: raw)
    }

    func pageCount(chapterID: String) -> Int? {
        if let files = downloadedFiles[chapterID] { return files.count }
        return remoteURLs[chapterID]?.count
    }

    func isDownloaded(chapterID: String) -> Bool {
        downloadedFiles[chapterID] != nil
    }

    /// Drops cached download state after an explicit delete. Rendered pages stay in memory.
    /// The caller reloads the page list, so later pages come from the source.
    func forgetDownload(chapterID: String) {
        downloadedFiles[chapterID] = nil
        remoteURLs[chapterID] = nil
    }

    /// Fills the download state for a filtered chapter list. Runs only when a download filter is on.
    func refreshDownloadStates(chapters: [YKChapter]) async {
        for chapter in chapters where downloadedFiles[chapter.id] == nil {
            if let files = try? await context.downloads.pageURLs(chapterID: chapter.id) {
                downloadedFiles[chapter.id] = files
                remoteURLs[chapter.id] = nil
            }
        }
    }

    /// Resolves the ordered page list. Download files, then the disk cache, then the source.
    func loadPageList(chapter: YKChapter) async throws -> [String] {
        if let files = downloadedFiles[chapter.id] { return files.map(\.lastPathComponent) }
        if let urls = remoteURLs[chapter.id] { return urls }

        if let task = pageListTasks[chapter.id] {
            return try await task.value
        }

        let task = Task<[String], any Error> { [context, manga, chapter] in
            // A downloaded chapter uses its manifest files before any network call.
            if let files = try? await context.downloads.pageURLs(chapterID: chapter.id) {
                return files.map(\.lastPathComponent)
            }
            if let cached = Self.readPageList(directory: pageListDirectory, chapterID: chapter.id) {
                return cached
            }
            let urls: [String]
            if manga.sourceID == YKLocalSource.sourceID {
                // Local pages are real file paths; the engine has no local source.
                let service = YKLocalSourceService(context: context)
                urls = try await service.pages(sourceID: manga.sourceID, chapterURL: chapter.url)
                    .map(\.pageURL)
            } else {
                urls = try await YKEngineAPI.pages(sourceID: manga.sourceID, chapter: chapter)
                    .map(\.pageURL)
            }
            Self.writePageList(directory: pageListDirectory, chapterID: chapter.id, urls: urls)
            return urls
        }
        pageListTasks[chapter.id] = task
        defer { pageListTasks[chapter.id] = nil }

        let urls = try await task.value
        await refreshDownloadState(chapter: chapter)
        await store(urls: urls, chapter: chapter)
        pageListWrites &+= 1
        if pageListWrites % YoushikiPolicy.readerPageListPruneEvery == 0 {
            Self.prune(directory: pageListDirectory, keeping: YoushikiPolicy.readerPageListCacheFiles)
        }
        return downloadedFiles[chapter.id]?.map(\.lastPathComponent) ?? urls
    }

    private func store(urls: [String], chapter: YKChapter) async {
        if downloadedFiles[chapter.id] == nil, remoteURLs[chapter.id] == nil {
            remoteURLs[chapter.id] = urls
        }
    }

    private func refreshDownloadState(chapter: YKChapter) async {
        guard downloadedFiles[chapter.id] == nil else { return }
        if let files = try? await context.downloads.pageURLs(chapterID: chapter.id) {
            downloadedFiles[chapter.id] = files
            remoteURLs[chapter.id] = nil
        }
    }

    /// Returns the actual local file for page actions, share and custom cover.
    func localFile(for id: YKReaderPageID) async -> URL? {
        if let file = downloadedFiles[id.chapterID]?[safeIndex: id.pageIndex] { return file }
        guard let url = remoteURLs[id.chapterID]?[safeIndex: id.pageIndex] else { return nil }
        if let cached = context.images.cachedURL(sourceID: manga.sourceID, url: url, kind: .page) {
            return cached
        }
        _ = try? await context.images.image(
            sourceID: manga.sourceID,
            url: url,
            kind: .page,
            maximumPixel: Self.maximumPixel
        )
        return context.images.cachedURL(sourceID: manga.sourceID, url: url, kind: .page)
    }

    /// The real local file for an animated page, without a network call.
    func immediateFileURL(for id: YKReaderPageID) -> URL? {
        if let file = downloadedFiles[id.chapterID]?[safeIndex: id.pageIndex] { return file }
        guard let url = remoteURLs[id.chapterID]?[safeIndex: id.pageIndex] else { return nil }
        return context.images.cachedURL(sourceID: manga.sourceID, url: url, kind: .page)
    }

    func cachedImage(for id: YKReaderPageID) -> UIImage? {
        renderCache.image(for: renderKey(id, currentStyle))
    }

    /// Loads one page. A failure reports a real message; the page view offers a retry.
    /// Requests and prefetches share one task per render key, and the result reaches whichever
    /// completion registered while the task runs.
    func loadImage(
        for id: YKReaderPageID,
        style: YKReaderImageStyle,
        completion: @escaping (Result<UIImage, YKReaderPageError>) -> Void
    ) {
        currentStyle = style
        let key = renderKey(id, style)
        if let cached = renderCache.image(for: key) {
            completion(.success(cached))
            return
        }
        completions[key, default: []].append(completion)
        startTask(for: id, style: style, key: key)
    }

    /// Warms the next pages without a completion handler. Bounded by the caller's window.
    func prefetch(_ ids: [YKReaderPageID], style: YKReaderImageStyle) {
        currentStyle = style
        for id in ids {
            let key = renderKey(id, style)
            guard renderCache.image(for: key) == nil else { continue }
            startTask(for: id, style: style, key: key)
        }
    }

    private func startTask(for id: YKReaderPageID, style: YKReaderImageStyle, key: String) {
        guard imageTasks[key] == nil else { return }
        let generation = (imageGenerations[key] ?? 0) &+ 1
        imageGenerations[key] = generation
        imageTasks[key] = Task { [weak self] in
            guard let self else { return }
            let result = await self.fetch(id, style: style, key: key)
            guard self.imageGenerations[key] == generation else { return }
            self.imageTasks[key] = nil
            let handlers = self.completions.removeValue(forKey: key) ?? []
            for handler in handlers { handler(result) }
        }
    }

    func cancel(_ id: YKReaderPageID) {
        let prefix = pagePrefix(id)
        for (key, task) in imageTasks where key.hasPrefix(prefix) {
            imageGenerations[key] = (imageGenerations[key] ?? 0) &+ 1
            task.cancel()
            imageTasks[key] = nil
            // Call back instead of dropping: a dropped completion leaves the waiter spinning.
            let handlers = completions.removeValue(forKey: key) ?? []
            for handler in handlers { handler(.failure(.cancelled)) }
        }
    }

    func cancelAll() {
        for key in imageTasks.keys { imageGenerations[key] = (imageGenerations[key] ?? 0) &+ 1 }
        for task in imageTasks.values { task.cancel() }
        imageTasks.removeAll()
        let handlers = completions.values.flatMap { $0 }
        completions.removeAll()
        for handler in handlers { handler(.failure(.cancelled)) }
        for task in pageListTasks.values { task.cancel() }
        pageListTasks.removeAll()
    }

    func clearMemory() {
        renderCache.removeAll()
    }

    // MARK: - Private

    private func fetch(_ id: YKReaderPageID, style: YKReaderImageStyle, key: String) async -> Result<UIImage, YKReaderPageError> {
        if Task.isCancelled { return .failure(.cancelled) }
        let raw: UIImage?
        let cap = style.maximumPixel > 0 ? style.maximumPixel : Self.maximumPixel
        if let file = downloadedFiles[id.chapterID]?[safeIndex: id.pageIndex] {
            raw = await Self.decode(file: file, widthLimit: cap)
        } else if let url = remoteURLs[id.chapterID]?[safeIndex: id.pageIndex] {
            do {
                raw = try await context.images.image(
                    sourceID: manga.sourceID,
                    url: url,
                    kind: .page,
                    maximumPixel: cap
                )
            } catch {
                return .failure(.load(Self.describe(error)))
            }
        } else {
            // The page list was lost, for example after a cache clear. Reload it once.
            return .failure(.missingPageList)
        }
        guard let raw else { return .failure(.missingImageFile) }
        if Task.isCancelled { return .failure(.cancelled) }
        let styled: UIImage
        if style.needsProcessing {
            let box = YKReaderImageBox(image: raw)
            let rendered = await Task.detached(priority: .userInitiated) {
                YKReaderImageBox(image: YKReaderImageRenderer.render(box.image, style: style))
            }.value
            styled = rendered.image
        } else {
            styled = raw
        }
        renderCache.store(styled, for: key)
        return .success(styled)
    }

    private func pagePrefix(_ id: YKReaderPageID) -> String {
        "\(id.chapterID)|\(id.pageIndex)|\(id.half)|"
    }

    private func renderKey(_ id: YKReaderPageID, _ style: YKReaderImageStyle) -> String {
        pagePrefix(id) + "\(style.hashValue)"
    }

    private static func describe(_ error: any Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription { return localized }
        return error.localizedDescription.isEmpty ? "The page did not load." : error.localizedDescription
    }

    static let maximumPixel = YoushikiPolicy.pageMaximumPixel

    /// Width-first decode, the same rule as the shared loader: cap the width, then shrink only
    /// to the decoded pixel budget. A tall strip keeps its width so the 4096-high tiling slices
    /// real pixels. Scale stays 1 so points equal pixels.
    nonisolated static func decode(
        file: URL,
        widthLimit: Int = YoushikiPolicy.pageMaximumPixel,
        maximumPixels: Int = YoushikiPolicy.readerDecodedPagePixels
    ) async -> UIImage? {
        let box: YKReaderImageBox? = await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
            let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
            var longestSide = 0
            if width > 0, height > 0 {
                var scale = min(1, Double(widthLimit) / width)
                let pixels = width * height * scale * scale
                if pixels > Double(maximumPixels), pixels > 0 {
                    scale *= (Double(maximumPixels) / pixels).squareRoot()
                }
                longestSide = max(1, Int((max(width, height) * scale).rounded(.down)))
            }
            var options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            if longestSide > 0 {
                options[kCGImageSourceThumbnailMaxPixelSize] = longestSide
            }
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return YKReaderImageBox(image: UIImage(cgImage: image, scale: 1, orientation: .up))
        }.value
        return box?.image
    }

    // MARK: - Page list cache

    nonisolated private static func fileName(chapterID: String) -> String {
        let digest = SHA256.hash(data: Data(chapterID.utf8))
        return digest.map { String(format: "%02x", $0) }.joined() + ".json"
    }

    nonisolated static func readPageList(directory: URL, chapterID: String) -> [String]? {
        let file = directory.appendingPathComponent(fileName(chapterID: chapterID))
        guard let data = try? Data(contentsOf: file),
              let urls = try? JSONDecoder().decode([String].self, from: data),
              !urls.isEmpty else { return nil }
        return urls
    }

    nonisolated static func writePageList(directory: URL, chapterID: String, urls: [String]) {
        guard !urls.isEmpty, let data = try? JSONEncoder().encode(urls) else { return }
        let file = directory.appendingPathComponent(fileName(chapterID: chapterID))
        try? data.write(to: file, options: .atomic)
    }

    /// Call after `YKImageLoader.clearCache(kind: .page)`, so the page-list cache and the page
    /// images expire together. Never touches downloads.
    nonisolated static func clearPageListCache(paths: AppPaths) {
        let directory = paths.caches.appendingPathComponent("ReaderPageLists", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
    }

    nonisolated static func prune(directory: URL, keeping limit: Int) {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ), files.count > limit else { return }
        let sorted = files.sorted { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return left > right
        }
        for file in sorted.dropFirst(limit) {
            try? manager.removeItem(at: file)
        }
    }
}

extension Array {
    subscript(safeIndex index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension YKReaderPageError {
    /// A video-only post answers with an HTML document. The engine rejects any body that is not an
    /// image, so the reader offers the page itself and the site's own player runs there.
    var isWebOnlyPage: Bool {
        localizedDescription.contains("not JPEG/PNG/GIF/WebP")
    }
}
