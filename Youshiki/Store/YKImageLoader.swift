import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

#if canImport(UIKit)
import UIKit
#endif

/// What a cached image is used for. Covers and pages live in separate cache directories.
enum YKImageKind: String, CaseIterable, Sendable {
    case cover
    case page

    var directoryName: String {
        switch self {
        case .cover: "Covers"
        case .page: "Pages"
        }
    }
}

enum YKImageError: LocalizedError, Sendable {
    case invalidRequest
    case corrupt
    case tooLarge
    case localFile
    case fetch(String)

    var errorDescription: String? {
        switch self {
        case .invalidRequest: "The image request is empty."
        case .corrupt: "The image file is damaged. Try again."
        case .tooLarge: "The image is larger than this app can decode."
        case .localFile: "The local image file is missing or unreadable."
        case .fetch(let message): message
        }
    }
}

/// Decode ceilings live in `YoushikiPolicy`. Mihon uses 128 MiB for one decoded page
/// and 4096 px for one strip. A single UIImage cannot split a long webtoon page, so the
/// width cap wins over height.
/// A decoded bitmap travels from a worker thread to the main actor.
/// CGImage is immutable, and the image is only rendered on the main actor.
struct YKDecodedBitmap: @unchecked Sendable {
    let cgImage: CGImage
    let cost: Int
}

enum YKImageDecoder {
    /// Downsamples for the requested use. For a page, `maximumPixel` is a width cap:
    /// a tall strip keeps its width and gives up height to the decoded-memory budget.
    static func decode(url: URL, kind: YKImageKind, maximumPixel: Int) throws -> YKDecodedBitmap {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              pixelWidth > 0, pixelHeight > 0 else {
            throw YKImageError.corrupt
        }

        let (sourcePixels, overflowed) = Int64(pixelWidth).multipliedReportingOverflow(by: Int64(pixelHeight))
        let sourceLimit = kind == .cover
            ? Int64(YoushikiPolicy.coverMaximumSourcePixels)
            : Int64(YoushikiPolicy.pageMaximumSourcePixels)
        guard !overflowed, sourcePixels <= sourceLimit else { throw YKImageError.tooLarge }

        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let rotated = (5...8).contains(orientation)
        let displayWidth = rotated ? pixelHeight : pixelWidth
        let displayHeight = rotated ? pixelWidth : pixelHeight
        var scale = targetScale(kind: kind,
                                maximumPixel: maximumPixel,
                                width: displayWidth,
                                height: displayHeight)
        let longest = Double(max(displayWidth, displayHeight))
        let budgetPixels = Double(kind == .cover ? YoushikiPolicy.coverDecodedBytes
                                                : YoushikiPolicy.pageDecodedBytes) / 4
        var maxSide = max(1, Int((longest * scale).rounded(.down)))
        let targetWidth = max(1, Int((Double(displayWidth) * scale).rounded(.down)))
        let targetHeight = max(1, Int((Double(displayHeight) * scale).rounded(.down)))
        // Rounding a 1 px wide strip can put the result above the budget. The floored
        // short side is 1 px at the adjusted scale, so capping the long side fits exactly.
        if Double(targetWidth) * Double(targetHeight) > budgetPixels {
            scale = min(scale, budgetPixels / longest)
            maxSide = max(1, Int((longest * scale).rounded(.down)))
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            throw YKImageError.corrupt
        }
        return YKDecodedBitmap(cgImage: image, cost: image.bytesPerRow * image.height)
    }

    /// Returns the scale that satisfies both the pixel cap and the decoded-memory budget.
    /// Visible for the runnable check.
    static func targetScale(kind: YKImageKind,
                            maximumPixel: Int,
                            width: Int,
                            height: Int) -> Double {
        guard width > 0, height > 0 else { return 1 }
        let limit = Double(max(1, maximumPixel))
        let longest = Double(max(width, height))
        var scale: Double
        if kind == .cover {
            scale = min(1, limit / longest)
        } else {
            // A page cap is a width cap. Never turn a long strip into a 4096 px high thumbnail.
            scale = min(1, limit / Double(width))
        }
        let sourcePixels = Double(width) * Double(height)
        let budgetPixels = Double(kind == .cover ? YoushikiPolicy.coverDecodedBytes
                                                : YoushikiPolicy.pageDecodedBytes) / 4
        if sourcePixels * scale * scale > budgetPixels {
            scale = min(scale, (budgetPixels / sourcePixels).squareRoot())
        }
        return max(scale, 1 / longest)
    }

    /// Proves that a file is a real, decodable image before it becomes a durable custom cover.
    static func validateImage(at url: URL, maximumBytes: Int64, maximumPixels: Int64) throws {
        guard let size = url.ykRegularFileSize, size > 0 else { throw YKImageError.corrupt }
        guard size <= maximumBytes else { throw YKImageError.tooLarge }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else {
            throw YKImageError.corrupt
        }
        let (pixels, overflowed) = Int64(width).multipliedReportingOverflow(by: Int64(height))
        guard !overflowed, pixels <= maximumPixels else { throw YKImageError.tooLarge }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 64,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) != nil else {
            throw YKImageError.corrupt
        }
    }

    /// The engine already checks the magic. Swift repeats the check at its own trust boundary.
    static func validateMagic(at url: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: YoushikiPolicy.minimumImageBytes) ?? Data()
        let bytes = [UInt8](data)
        guard bytes.count >= YoushikiPolicy.minimumImageBytes else { throw YKImageError.corrupt }
        let jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF
        let png = bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47
        let gif = bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38
        let webp = bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46
            && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50
        guard jpeg || png || gif || webp else { throw YKImageError.corrupt }
    }
}

/// Owns the on-disk image cache. The engine writes and reads the same directories with
/// URL-derived keys, so an offline lookup needs no JVM call and no persisted absolute path.
actor YKImageDisk {
    private let root: URL
    private let coverDirectory: URL
    private let pageDirectory: URL
    private let customCoverDirectory: URL
    private let coverLimit: Int64
    private let pageLimit: Int64
    private let customCoverLimit: Int64

    init(paths: AppPaths,
         coverLimit: Int64 = Int64(YoushikiPolicy.coverCacheLimitBytes),
         pageLimit: Int64 = Int64(YoushikiPolicy.pageCacheLimitBytes),
         customCoverLimit: Int64 = Int64(YoushikiPolicy.customCoverMaximumBytes)) {
        root = paths.root.standardizedFileURL
        coverDirectory = root.appendingPathComponent(YKImageKind.cover.directoryName, isDirectory: true)
        pageDirectory = root.appendingPathComponent(YKImageKind.page.directoryName, isDirectory: true)
        customCoverDirectory = root.appendingPathComponent("CustomCovers", isDirectory: true)
        self.coverLimit = coverLimit
        self.pageLimit = pageLimit
        self.customCoverLimit = customCoverLimit
        Self.prepare(coverDirectory, excludedFromBackup: true)
        Self.prepare(pageDirectory, excludedFromBackup: true)
        // Custom covers are user data, not a cache. They stay in Application Support and backup.
        Self.prepare(customCoverDirectory, excludedFromBackup: false)
    }

    static func cacheKey(sourceID: String, url: String) -> String {
        sha256Hex(sourceID + "\u{1F}" + url)
    }

    static func customCoverKey(mangaID: String) -> String {
        sha256Hex(mangaID)
    }

    static func fileURL(key: String, kind: YKImageKind, root: URL) -> URL {
        root.standardizedFileURL
            .appendingPathComponent(kind.directoryName, isDirectory: true)
            .appendingPathComponent(key + ".img")
    }

    static func customCoverURL(mangaID: String, root: URL) -> URL {
        root.standardizedFileURL
            .appendingPathComponent("CustomCovers", isDirectory: true)
            .appendingPathComponent(customCoverKey(mangaID: mangaID) + ".img")
    }

    /// Returns the cached file only when it is a regular file with a plausible image size.
    func existing(_ key: String, kind: YKImageKind) -> URL? {
        let url = Self.fileURL(key: key, kind: kind, root: root)
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let size = values.fileSize else {
            return nil
        }
        guard Int64(size) >= Int64(YoushikiPolicy.minimumImageBytes) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url
    }

    func discard(_ key: String, kind: YKImageKind) {
        let url = Self.fileURL(key: key, kind: kind, root: root)
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return }
        try? FileManager.default.removeItem(at: url)
    }

    func clear(_ kind: YKImageKind?) throws {
        var firstError: Error?
        for directory in directories(for: kind) {
            for file in imageFiles(in: directory) {
                do {
                    try FileManager.default.removeItem(at: file)
                } catch {
                    firstError = firstError ?? error
                }
            }
        }
        if let firstError { throw firstError }
    }

    /// Sums real cache bytes. Downloads, Runtime, Extensions and CustomCovers are never counted.
    func totalBytes(_ kind: YKImageKind?) -> Int64 {
        var total: Int64 = 0
        for directory in directories(for: kind) {
            for file in imageFiles(in: directory) {
                guard let size = file.ykRegularFileSize else { continue }
                total += size
            }
        }
        return total
    }

    /// Evicts the oldest files until the cache is under its limit. `protecting` is the file
    /// that the current request still needs.
    func trim(_ kind: YKImageKind, protecting: URL?) {
        let limit = kind == .cover ? coverLimit : pageLimit
        guard limit > 0 else { return }
        let directory = kind == .cover ? coverDirectory : pageDirectory
        var entries: [(url: URL, size: Int64, modified: Date)] = []
        var total: Int64 = 0
        for file in imageFiles(in: directory) {
            guard let size = file.ykRegularFileSize else { continue }
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            entries.append((file, size, modified))
            total += size
        }
        guard total > limit else { return }
        let target = limit
        let protectedPath = protecting?.standardizedFileURL.path
        for entry in entries.sorted(by: { $0.modified < $1.modified }) {
            guard total > target else { break }
            if let protectedPath, entry.url.standardizedFileURL.path == protectedPath { continue }
            do {
                try FileManager.default.removeItem(at: entry.url)
                total -= entry.size
            } catch {
                continue
            }
        }
    }

    func customCover(mangaID: String) -> URL? {
        let url = Self.customCoverURL(mangaID: mangaID, root: root)
        guard let size = url.ykRegularFileSize, size > 0 else { return nil }
        return url
    }

    func setCustomCover(mangaID: String, sourceURL: URL) throws {
        guard !mangaID.isEmpty else { throw YKImageError.invalidRequest }
        let target = Self.customCoverURL(mangaID: mangaID, root: root)
        try YKImageDecoder.validateImage(at: sourceURL,
                                         maximumBytes: customCoverLimit,
                                         maximumPixels: Int64(YoushikiPolicy.customCoverMaximumSourcePixels))
        if sourceURL.standardizedFileURL == target.standardizedFileURL { return }
        let data = try Data(contentsOf: sourceURL, options: [.mappedIfSafe])
        guard Int64(data.count) <= customCoverLimit else { throw YKImageError.tooLarge }
        try FileManager.default.createDirectory(at: customCoverDirectory, withIntermediateDirectories: true)
        // .atomic writes a private temporary file in the same directory and renames it.
        // A failed write leaves the previous custom cover untouched.
        try data.write(to: target, options: [.atomic])
    }

    func removeCustomCover(mangaID: String) throws {
        let target = Self.customCoverURL(mangaID: mangaID, root: root)
        guard (try? target.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return }
        try FileManager.default.removeItem(at: target)
    }

    private func directories(for kind: YKImageKind?) -> [URL] {
        guard let kind else { return [coverDirectory, pageDirectory] }
        return kind == .cover ? [coverDirectory] : [pageDirectory]
    }

    private func imageFiles(in directory: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory,
                                                                       includingPropertiesForKeys: keys,
                                                                       options: [.skipsHiddenFiles]) else {
            return []
        }
        return files.filter { file in
            guard file.pathExtension.lowercased() == "img" else { return false }
            return (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        }
    }

    private static func prepare(_ directory: URL, excludedFromBackup: Bool) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard excludedFromBackup else { return }
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private static func sha256Hex(_ text: String) -> String {
        let digits: [Character] = ["0", "1", "2", "3", "4", "5", "6", "7",
                                   "8", "9", "a", "b", "c", "d", "e", "f"]
        var result = ""
        result.reserveCapacity(64)
        for byte in SHA256.hash(data: Data(text.utf8)) {
            result.append(digits[Int(byte >> 4)])
            result.append(digits[Int(byte & 0x0F)])
        }
        return result
    }
}

#if canImport(UIKit)
private struct YKLocalizedImageError: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

private extension YKImageError {
    /// Static app copy uses the native Mihon tables. Fetch messages stay verbatim because
    /// they carry the engine's actual failure detail.
    @MainActor var localizedMessage: String {
        switch self {
        case .invalidRequest: YKText("The image request is empty.")
        case .corrupt: YKText("The image file is damaged. Try again.")
        case .tooLarge: YKText("The image is larger than this app can decode.")
        case .localFile: YKText("The local image file is missing or unreadable.")
        case .fetch(let message): message
        }
    }
}

private struct Request: Sendable {
    let sourceID: String
    let url: String
    let key: String
    let kind: YKImageKind
    let maximumPixel: Int
}

private struct LoadedImage: @unchecked Sendable {
    let image: UIImage
    let cost: Int
}

/// Fetches covers and pages through the source client, caches raw bytes under stable keys,
/// and decodes off the main thread with ImageIO.
@MainActor
final class YKImageLoader: NSObject {
    typealias Kind = YKImageKind

    private struct PendingImage {
        let id: UUID
        let task: Task<LoadedImage, Error>
    }

    private let paths: AppPaths
    private let disk: YKImageDisk
    private let coverMemory = NSCache<NSString, UIImage>()
    private let pageMemory = NSCache<NSString, UIImage>()
    private var pending: [String: PendingImage] = [:]

    init(paths: AppPaths) {
        self.paths = paths
        disk = YKImageDisk(paths: paths)
        super.init()
        coverMemory.totalCostLimit = YoushikiPolicy.coverMemoryCacheBytes
        pageMemory.totalCostLimit = YoushikiPolicy.pageMemoryCacheBytes
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleMemoryWarning(_:)),
                                               name: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil)
        let disk = self.disk
        Task {
            await disk.trim(.cover, protecting: nil)
            await disk.trim(.page, protecting: nil)
        }
    }

    /// Returns a decoded image. Throws `YKImageError` when the source has no usable bytes,
    /// so a caller can show a retry state instead of a blank cell.
    func image(sourceID: String,
               url: String,
               kind: Kind = .cover,
               maximumPixel: Int? = nil) async throws -> UIImage {
        guard !sourceID.isEmpty, !url.isEmpty else { throw YKImageError.invalidRequest }
        try Task.checkCancellation()

        let pixel = Self.pixelLimit(maximumPixel, kind: kind)
        let key = YKImageDisk.cacheKey(sourceID: sourceID, url: url)
        let taskKey = "\(kind.rawValue)|\(key)|\(pixel)"
        let memory = memoryCache(kind)
        if let hit = memory.object(forKey: taskKey as NSString) { return hit }

        let entry: PendingImage
        if let existing = pending[taskKey] {
            entry = existing
        } else {
            let request = Request(sourceID: sourceID, url: url, key: key, kind: kind, maximumPixel: pixel)
            let disk = self.disk
            let paths = self.paths
            let id = UUID()
            let task = Task<LoadedImage, Error> { @MainActor [weak self] in
                defer {
                    if let self, self.pending[taskKey]?.id == id {
                        self.pending[taskKey] = nil
                    }
                }
                let bitmap = try await Self.produce(request, paths: paths, disk: disk)
                try Task.checkCancellation()
                let image = UIImage(cgImage: bitmap.cgImage)
                self?.store(image, cost: bitmap.cost, key: taskKey, kind: kind)
                return LoadedImage(image: image, cost: bitmap.cost)
            }
            entry = PendingImage(id: id, task: task)
            pending[taskKey] = entry
        }

        let loaded: LoadedImage
        do {
            loaded = try await entry.task.value
        } catch let error as YKImageError {
            try Task.checkCancellation()
            throw YKLocalizedImageError(message: error.localizedMessage)
        }
        // A recycled cell or dismissed reader stops here. The shared task keeps its result
        // for the next consumer and is not poisoned by this cancellation.
        try Task.checkCancellation()
        return loaded.image
    }

    /// Synchronous offline lookup. The key is rebuilt from the source ID and opaque URL,
    /// so this works after process death and a signed reinstall without the engine.
    func cachedURL(sourceID: String, url: String, kind: Kind) -> URL? {
        guard !sourceID.isEmpty, !url.isEmpty else { return nil }
        if sourceID == YKLocalSource.sourceID {
            return try? Self.localFileURL(url: url, root: paths.root)
        }
        let key = YKImageDisk.cacheKey(sourceID: sourceID, url: url)
        let file = YKImageDisk.fileURL(key: key, kind: kind, root: paths.root)
        guard let size = file.ykRegularFileSize, size >= Int64(YoushikiPolicy.minimumImageBytes) else { return nil }
        return file
    }

    /// Clears only the requested cache. Downloads and custom covers are not touched.
    func clearCache(kind: Kind?) async throws {
        if let kind {
            cancelPending(kind)
        } else {
            cancelAllPending()
        }
        try await disk.clear(kind)
        if kind == nil || kind == .cover { coverMemory.removeAllObjects() }
        if kind == nil || kind == .page { pageMemory.removeAllObjects() }
    }

    func cacheBytes(kind: Kind?) async throws -> Int64 {
        await disk.totalBytes(kind)
    }

    func customCoverURL(mangaID: String) -> URL? {
        guard !mangaID.isEmpty else { return nil }
        let url = YKImageDisk.customCoverURL(mangaID: mangaID, root: paths.root)
        guard let size = url.ykRegularFileSize, size >= Int64(YoushikiPolicy.minimumImageBytes) else { return nil }
        return url
    }

    /// True when the file for this URL is already on disk, so a caller can skip a fetch.
    func hasCachedFile(sourceID: String, url: String, kind: Kind = .cover) async -> Bool {
        await disk.existing(YKImageDisk.cacheKey(sourceID: sourceID, url: url), kind: kind) != nil
    }

    func setCustomCover(mangaID: String, sourceURL: URL) async throws {
        guard !mangaID.isEmpty else { throw YKImageError.invalidRequest }
        try await disk.setCustomCover(mangaID: mangaID, sourceURL: sourceURL)
    }

    func removeCustomCover(mangaID: String) async throws {
        guard !mangaID.isEmpty else { throw YKImageError.invalidRequest }
        try await disk.removeCustomCover(mangaID: mangaID)
    }

    @objc private func handleMemoryWarning(_ notification: Notification) {
        coverMemory.removeAllObjects()
        pageMemory.removeAllObjects()
        cancelAllPending()
    }

    nonisolated private static func produce(_ request: Request,
                                            paths: AppPaths,
                                            disk: YKImageDisk) async throws -> YKDecodedBitmap {
        try Task.checkCancellation()
        if request.sourceID == YKLocalSource.sourceID {
            // Local files are the source. Never copy them into the purgeable cache and
            // never call the engine or the network for an imported image.
            let file = try localFileURL(url: request.url, root: paths.root)
            return try await decode(file, request: request)
        }
        if let cached = await disk.existing(request.key, kind: request.kind) {
            do {
                let bitmap = try await decode(cached, request: request)
                await disk.trim(request.kind, protecting: cached)
                return bitmap
            } catch is CancellationError {
                throw CancellationError()
            } catch YKImageError.tooLarge {
                // The file is a valid image that this device will not decode. Keep it so
                // cachedURL and sharing still work; do not refetch it on every appearance.
                throw YKImageError.tooLarge
            } catch {
                // A damaged cache file is deleted, then fetched once more below.
                await disk.discard(request.key, kind: request.kind)
            }
        }

        try Task.checkCancellation()
        let fetched = try await fetch(request, paths: paths)
        try Task.checkCancellation()
        do {
            let bitmap = try await decode(fetched, request: request)
            await disk.trim(request.kind, protecting: fetched)
            return bitmap
        } catch is CancellationError {
            throw CancellationError()
        } catch YKImageError.tooLarge {
            throw YKImageError.tooLarge
        } catch {
            await disk.discard(request.key, kind: request.kind)
            if let imageError = error as? YKImageError { throw imageError }
            throw YKImageError.corrupt
        }
    }

    nonisolated private static func fetch(_ request: Request, paths: AppPaths) async throws -> URL {
        try Task.checkCancellation()
        // Cached files never reach here. A cold launch still needs the engine work root
        // before a source image call; prepare is coalesced and safe to await per request.
        do {
            try await YKEngineAPI.prepare(paths: paths)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw YKImageError.fetch(error.localizedDescription)
        }
        try Task.checkCancellation()
        let method = request.kind == .cover ? "cover" : "image"
        let response: [String: Any]
        do {
            response = try await EngineClient.call(method, [request.sourceID, request.url])
        } catch {
            throw YKImageError.fetch(error.localizedDescription)
        }
        guard let rawPath = response["path"] as? String, !rawPath.isEmpty else {
            throw YKImageError.fetch("The source returned no image file.")
        }
        let directory = paths.root.appendingPathComponent(request.kind.directoryName, isDirectory: true)
        let returned = try resolve(rawPath, root: paths.root, directory: directory)
        let expected = YKImageDisk.fileURL(key: request.key, kind: request.kind, root: paths.root)
        guard returned.standardizedFileURL == expected.standardizedFileURL else {
            throw YKImageError.fetch("The engine wrote an unexpected image path.")
        }
        try validateFetchedFile(returned)
        return expected
    }

    nonisolated private static func resolve(_ path: String, root: URL, directory: URL) throws -> URL {
        let candidate = path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)
        let resolved = candidate.standardizedFileURL
        let prefix = directory.standardizedFileURL.path + "/"
        guard resolved.path.hasPrefix(prefix), resolved.pathExtension.lowercased() == "img" else {
            throw YKImageError.fetch("The engine returned an image path outside its cache.")
        }
        return resolved
    }

    /// Local source images are real files under the LocalSource tree. Reject a relative
    /// path, a path outside that tree, a symlink and a non-regular file. This path never
    /// touches the engine or the network.
    nonisolated private static func localFileURL(url: String, root: URL) throws -> URL {
        guard url.hasPrefix("/") else { throw YKImageError.localFile }
        let base = root.standardizedFileURL
            .appendingPathComponent(YKLocalSource.baseDirectoryName, isDirectory: true)
        let candidate = URL(fileURLWithPath: url).standardizedFileURL
        let resolvedBase = base.resolvingSymlinksInPath().standardizedFileURL
        let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
        // The app container itself is a symlink on iOS (/var vs /private/var). Comparing the
        // fully resolved paths accepts that difference and still rejects an escaping path.
        guard resolved.path.hasPrefix(resolvedBase.path + "/") else { throw YKImageError.localFile }
        guard let values = try? candidate.resourceValues(
            forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        ), values.isRegularFile == true,
           values.isSymbolicLink != true,
           let size = values.fileSize, size > 0 else {
            throw YKImageError.localFile
        }
        return candidate
    }

    nonisolated private static func validateFetchedFile(_ url: URL) throws {
        guard let size = url.ykRegularFileSize else {
            throw YKImageError.fetch("The source image file is missing.")
        }
        guard size >= Int64(YoushikiPolicy.minimumImageBytes) else {
            try? FileManager.default.removeItem(at: url)
            throw YKImageError.corrupt
        }
        guard size <= Int64(YoushikiPolicy.maximumImageBytes) else {
            try? FileManager.default.removeItem(at: url)
            throw YKImageError.tooLarge
        }
        do {
            try YKImageDecoder.validateMagic(at: url)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw YKImageError.corrupt
        }
    }

    nonisolated private static func decode(_ url: URL, request: Request) async throws -> YKDecodedBitmap {
        let kind = request.kind
        let maximumPixel = request.maximumPixel
        return try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let bitmap = try YKImageDecoder.decode(url: url, kind: kind, maximumPixel: maximumPixel)
            try Task.checkCancellation()
            return bitmap
        }.value
    }

    private static func pixelLimit(_ requested: Int?, kind: Kind) -> Int {
        let fallback = kind == .cover ? YoushikiPolicy.coverMaximumPixel : YoushikiPolicy.pageMaximumPixel
        return min(YoushikiPolicy.maximumRequestedPixel, max(1, requested ?? fallback))
    }

    private func memoryCache(_ kind: Kind) -> NSCache<NSString, UIImage> {
        kind == .cover ? coverMemory : pageMemory
    }

    private func store(_ image: UIImage, cost: Int, key: String, kind: Kind) {
        let memory = memoryCache(kind)
        // One huge strip page must not flush every cover and page from the cache.
        guard cost <= memory.totalCostLimit else { return }
        memory.setObject(image, forKey: key as NSString, cost: cost)
    }

    private func cancelPending(_ kind: Kind) {
        let prefix = "\(kind.rawValue)|"
        for key in pending.keys.filter({ $0.hasPrefix(prefix) }) {
            pending[key]?.task.cancel()
            pending[key] = nil
        }
    }

    private func cancelAllPending() {
        let tasks = pending.values.map(\.task)
        pending.removeAll()
        for task in tasks { task.cancel() }
    }
}
#endif

private extension URL {
    /// Returns the byte size only for a regular file. A directory or a missing path is nil,
    /// so cache cleanup never removes a directory by accident.
    var ykRegularFileSize: Int64? {
        guard let values = try? resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let size = values.fileSize else {
            return nil
        }
        return Int64(size)
    }
}
