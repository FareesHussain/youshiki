import CryptoKit
import Foundation

/// Mihon LocalSource identity. The numeric stable ID 0 is the value a Mihon backup
/// carries; `sourceID` stays native and never collides with a package#index source.
enum YKLocalSource {
    static let sourceID = "local"
    static let stableID = "0"
    static let name = "Local source"
    static let baseDirectoryName = "LocalSource"
    static let extractedDirectoryName = ".extracted"
}

struct YKLocalImportResult: Sendable, Equatable {
    let mangas: [YKManga]
    let chapters: Int
    let bytes: Int64
    var warnings: [String] = []
}

/// Reads the owner's local folders and comic archives. Every file is untrusted:
/// archive entry names, sizes and ratios are checked by `EngineArchives` before a
/// byte reaches the app, and this class only writes under `root/LocalSource`.
@MainActor
final class YKLocalSourceService {
    private let context: YKAppContext
    private let paths: AppPaths

    init(context: YKAppContext) {
        self.context = context
        paths = context.paths
    }

    var rootURL: URL {
        paths.root.appendingPathComponent(YKLocalSource.baseDirectoryName, isDirectory: true)
    }

    private var extractedURL: URL {
        rootURL.appendingPathComponent(YKLocalSource.extractedDirectoryName, isDirectory: true)
    }

    // MARK: Library

    func mangas() async throws -> [YKManga] {
        let root = rootURL
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let base = root
        let listing = try await Task.detached(priority: .utility) {
            try Self.scanMangas(base: base)
        }.value
        var result: [YKManga] = []
        for folder in listing {
            let directory = base.appendingPathComponent(folder, isDirectory: true)
            let metadata = await Self.directoryMetadata(directory, root: paths.root)
            let cover = try? await coverURL(mangaURL: folder)
            result.append(YKManga(
                sourceID: YKLocalSource.sourceID,
                url: folder,
                title: Self.nonEmpty(metadata["title"]) ?? folder,
                author: Self.nonEmpty(metadata["author"]),
                artist: Self.nonEmpty(metadata["artist"]),
                thumbnailURL: cover?.path,
                description: Self.nonEmpty(metadata["description"]),
                genres: Self.genres(metadata["genre"]),
                status: 0,
                sourceName: YKLocalSource.name,
                stableSourceID: YKLocalSource.stableID
            ))
        }
        return result
    }

    func chapters(mangaURL: String) async throws -> [YKChapter] {
        guard Self.isSafeComponent(mangaURL) else {
            throw YKLocalSourceError.unsafePath(mangaURL)
        }
        let directory = rootURL.appendingPathComponent(mangaURL, isDirectory: true)
        let workRoot = paths.root
        let files = try await Task.detached(priority: .utility) {
            try Self.scanChapters(mangaDirectory: directory)
        }.value
        var chapters: [YKChapter] = []
        for file in files {
            var metadata: [String: String] = [:]
            if file.isDirectory {
                metadata = await Self.directoryMetadata(file.url, root: workRoot)
            } else if let listing = try? await Self.archiveListing(at: file.url, workRoot: workRoot) {
                metadata = listing.metadata
            }
            let name = Self.nonEmpty(metadata["title"]) ?? file.name
            let number = Self.number(metadata["number"]) ?? Self.chapterNumber(from: file.name)
            let uploaded = Self.nonEmpty(metadata["date"]).flatMap(Self.parseDate) ?? file.modified
            chapters.append(YKChapter(
                sourceID: YKLocalSource.sourceID,
                mangaURL: mangaURL,
                url: "\(mangaURL)/\(file.name)",
                name: name,
                number: number,
                uploadedAt: uploaded,
                scanlator: Self.nonEmpty(metadata["translator"]) ?? Self.nonEmpty(metadata["publisher"])
            ))
        }
        // Mihon sorts local chapters newest name first.
        return chapters.sorted {
            $0.name.compare($1.name, options: [.caseInsensitive, .numeric]) == .orderedDescending
        }
    }

    func pages(sourceID: String, chapterURL: String) async throws -> [YKPage] {
        guard sourceID == YKLocalSource.sourceID else {
            throw YKLocalSourceError.wrongSource(sourceID)
        }
        let parts = chapterURL.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, Self.isSafeComponent(String(parts[0])) else {
            throw YKLocalSourceError.unsafePath(chapterURL)
        }
        let item = rootURL.appendingPathComponent(String(parts[0]), isDirectory: true)
            .appendingPathComponent(String(parts[1]))
        guard item.standardizedFileURL.path.hasPrefix(rootURL.standardizedFileURL.path + "/") else {
            throw YKLocalSourceError.unsafePath(chapterURL)
        }
        if Self.isDirectory(item) {
            let files = try await Task.detached(priority: .utility) {
                try Self.directoryImages(item)
            }.value
            return files.enumerated().map { YKPage(index: $0.offset, pageURL: $0.element.path) }
        }
        guard FileManager.default.fileExists(atPath: item.path) else {
            throw YKLocalSourceError.missing(chapterURL)
        }
        let listing = try await Self.archiveListing(at: item, workRoot: paths.root)
        let destination = await extractionDirectory(for: item)
        let pages = try await ensureExtracted(item: item, listing: listing, destination: destination)
        return pages.enumerated().map { YKPage(index: $0.offset, pageURL: $0.element.path) }
    }

    func coverURL(mangaURL: String) async throws -> URL? {
        guard Self.isSafeComponent(mangaURL) else { return nil }
        let chapters = try await chapters(mangaURL: mangaURL)
        guard let oldest = chapters.last else { return nil }
        let pages = try await pages(sourceID: YKLocalSource.sourceID, chapterURL: oldest.url)
        return pages.first.flatMap { URL(fileURLWithPath: $0.pageURL) }
    }

    // MARK: Import

    func importItem(at url: URL) async throws -> YKLocalImportResult {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let source = url.standardizedFileURL
        let name = source.lastPathComponent
        guard !name.isEmpty, !name.hasPrefix(".") else {
            throw YKLocalSourceError.unsafePath(name)
        }
        var warnings: [String] = []
        let destination: URL
        var chapters = 0
        if Self.isDirectory(source) {
            destination = Self.uniqueDirectory(in: rootURL, name: name)
            let children = try await Task.detached(priority: .utility) {
                try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil,
                                                            options: [.skipsHiddenFiles])
            }.value
            let hasChapters = children.contains { child in
                Self.isDirectory(child) || Self.chapterExtension(child.pathExtension)
            }
            if hasChapters {
                try await Task.detached(priority: .utility) {
                    try Self.copySecure(source: source, destination: destination)
                }.value
                chapters = children.filter { Self.isDirectory($0) || Self.chapterExtension($0.pathExtension) }.count
            } else {
                // A folder of loose pages becomes one real chapter.
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                let chapter = destination.appendingPathComponent("Chapter 1", isDirectory: true)
                try await Task.detached(priority: .utility) {
                    try Self.copySecure(source: source, destination: chapter)
                }.value
                chapters = 1
            }
        } else {
            guard Self.chapterExtension(source.pathExtension) else {
                throw YKLocalSourceError.unsupported(name)
            }
            let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 0, size <= Int(YKBackupLimits.uncompressedBytes) else {
                throw YKLocalSourceError.tooLarge(name)
            }
            let folder = Self.uniqueDirectory(in: rootURL, name: source.deletingPathExtension().lastPathComponent)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            destination = folder
            let target = folder.appendingPathComponent(source.lastPathComponent)
            try await Task.detached(priority: .utility) {
                try Self.copySecure(source: source, destination: target)
            }.value
            chapters = 1
        }

        let mangaURL = destination.lastPathComponent
        let built = try await mangas().first { $0.url == mangaURL }
        let bytes = await Task.detached(priority: .utility) {
            Self.directoryBytes(destination)
        }.value
        guard bytes <= Int64(YKBackupLimits.uncompressedBytes) * 8 else {
            try? FileManager.default.removeItem(at: destination)
            throw YKLocalSourceError.tooLarge(destination.lastPathComponent)
        }
        if built == nil { warnings.append("The imported item has no readable chapter yet.") }
        return YKLocalImportResult(mangas: built.map { [$0] } ?? [], chapters: chapters,
                                   bytes: bytes, warnings: warnings)
    }

    func storageBytes() async -> Int64 {
        let root = rootURL
        return await Task.detached(priority: .utility) {
            Self.directoryBytes(root)
        }.value
    }

    /// Deletes only `.extracted` copies. Original folders, archives and covers stay.
    func clearExtractedCache() throws {
        guard FileManager.default.fileExists(atPath: extractedURL.path) else { return }
        try FileManager.default.removeItem(at: extractedURL)
    }

    // MARK: Archive access

    private struct ArchiveListing {
        var kind: String
        var pages: [String]
        var metadata: [String: String]
    }

    nonisolated private static func archiveListing(at url: URL, workRoot: URL) async throws -> ArchiveListing {
        let payload = try await EngineClient.call("archive", ["list", url.path, "", workRoot.path])
        let pages = payload["pages"] as? [String] ?? []
        let metadata = (payload["metadata"] as? [String: Any])?.reduce(into: [String: String]()) { result, pair in
            if let text = pair.value as? String, !text.isEmpty { result[pair.key] = text }
        } ?? [:]
        return ArchiveListing(kind: payload["kind"] as? String ?? "zip", pages: pages, metadata: metadata)
    }

    nonisolated private static func directoryMetadata(_ directory: URL, root: URL) async -> [String: String] {
        do {
            let payload = try await EngineClient.call("archive", ["list", directory.path, "", root.path])
            guard let metadata = payload["metadata"] as? [String: Any] else { return [:] }
            return metadata.reduce(into: [String: String]()) { result, pair in
                if let text = pair.value as? String, !text.isEmpty { result[pair.key] = text }
            }
        } catch {
            return [:]
        }
    }

    private func extractionDirectory(for item: URL) async -> URL {
        let relative = item.path.replacingOccurrences(of: rootURL.path + "/", with: "")
        let size = (try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let modified = (try? item.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate?.timeIntervalSince1970) ?? 0
        let key = Self.sha256("\(relative)|\(size)|\(Int(modified))")
        return extractedURL.appendingPathComponent(key, isDirectory: true)
    }

    private func ensureExtracted(item: URL, listing: ArchiveListing, destination: URL) async throws -> [URL] {
        let marker = destination.appendingPathComponent(".complete")
        let rootPath = paths.root
        if FileManager.default.fileExists(atPath: marker.path) {
            let existing = listing.pages.map { destination.appendingPathComponent($0) }
            if existing.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) {
                return existing
            }
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let payload = try await EngineClient.call("archive", ["extract", item.path, destination.path, rootPath.path])
        guard let extracted = payload["pages"] as? [String] else {
            throw YKLocalSourceError.archive("The archive returned no page list.")
        }
        try Data("ok".utf8).write(to: marker, options: .atomic)
        let ordered: [String]
        if listing.kind == "epub" {
            ordered = listing.pages
        } else {
            ordered = extracted
        }
        let result = ordered.map { destination.appendingPathComponent($0) }.filter {
            FileManager.default.fileExists(atPath: $0.path)
        }
        guard !result.isEmpty else { throw YKLocalSourceError.archive("The chapter has no image pages.") }
        return result
    }

    // MARK: Scans

    private struct ChapterFile {
        var name: String
        var url: URL
        var isDirectory: Bool
        var modified: Date?
    }

    nonisolated private static func scanMangas(base: URL) throws -> [String] {
        let children = try FileManager.default.contentsOfDirectory(
            at: base, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles])
        return children.compactMap { child -> String? in
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true else { return nil }
            return child.lastPathComponent
        }.sorted { $0.compare($1, options: [.caseInsensitive, .numeric]) == .orderedAscending }
    }

    nonisolated private static func scanChapters(mangaDirectory: URL) throws -> [ChapterFile] {
        let children = try FileManager.default.contentsOfDirectory(
            at: mangaDirectory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey,
                                                             .contentModificationDateKey],
            options: [.skipsHiddenFiles])
        return children.compactMap { child -> ChapterFile? in
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey,
                                                             .contentModificationDateKey])
            guard values?.isSymbolicLink != true else { return nil }
            if values?.isDirectory == true {
                return ChapterFile(name: child.lastPathComponent, url: child, isDirectory: true,
                                   modified: values?.contentModificationDate)
            }
            guard chapterExtension(child.pathExtension) else { return nil }
            return ChapterFile(name: child.deletingPathExtension().lastPathComponent, url: child,
                               isDirectory: false, modified: values?.contentModificationDate)
        }
    }

    nonisolated private static func directoryImages(_ directory: URL) throws -> [URL] {
        let children = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles])
        return children.compactMap { child -> URL? in
            let values = try? child.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values?.isRegularFile == true, values?.isSymbolicLink != true,
                  imageExtension(child.pathExtension) else { return nil }
            return child
        }.sorted { $0.lastPathComponent.compare($1.lastPathComponent,
                                                options: [.caseInsensitive, .numeric]) == .orderedAscending }
    }

    // MARK: Copy

    nonisolated private static func copySecure(source: URL, destination: URL) throws {
        let root = source.standardizedFileURL
        let values = try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isSymbolicLink != true else { throw YKLocalSourceError.unsafePath(source.lastPathComponent) }
        if values.isDirectory == true {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            let children = try FileManager.default.contentsOfDirectory(
                at: source, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
                options: [.skipsHiddenFiles])
            var total = 0
            var count = 0
            for child in children {
                count += 1
                guard count <= YKBackupLimits.mangas else { throw YKLocalSourceError.tooLarge(source.lastPathComponent) }
                let childValues = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey,
                                                                    .fileSizeKey])
                guard childValues.isSymbolicLink != true else { continue }
                total += max(childValues.fileSize ?? 0, 0)
                guard total <= Int(YKBackupLimits.uncompressedBytes) else {
                    throw YKLocalSourceError.tooLarge(source.lastPathComponent)
                }
                try copySecure(source: child,
                               destination: destination.appendingPathComponent(child.lastPathComponent))
            }
        } else {
            guard source.standardizedFileURL.path.hasPrefix(root.path) else {
                throw YKLocalSourceError.unsafePath(source.lastPathComponent)
            }
            let size = values.fileSize ?? 0
            guard size > 0, size <= Int(YKBackupLimits.uncompressedBytes) else {
                throw YKLocalSourceError.tooLarge(source.lastPathComponent)
            }
            try FileManager.default.copyItem(at: source, to: destination)
        }
    }

    // MARK: Values

    nonisolated private static func sha256(_ text: String) -> String {
        var hash = SHA256()
        hash.update(data: Data(text.utf8))
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func uniqueDirectory(in parent: URL, name: String) -> URL {
        var candidate = parent.appendingPathComponent(name, isDirectory: true)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = parent.appendingPathComponent("\(name) \(index)", isDirectory: true)
            index += 1
        }
        return candidate
    }

    nonisolated private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    nonisolated private static func isSafeComponent(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\\")
            && !name.contains("\0") && !name.hasPrefix(".")
    }

    nonisolated private static func chapterExtension(_ value: String) -> Bool {
        ["zip", "cbz", "rar", "cbr", "epub"].contains(value.lowercased())
    }

    nonisolated private static func imageExtension(_ value: String) -> Bool {
        ["jpg", "jpeg", "png", "gif", "webp", "bmp", "avif", "heif", "heic", "jxl"].contains(value.lowercased())
    }

    nonisolated private static func chapterNumber(from name: String) -> Double {
        let pattern = #"(?i)(?:chapter|ch|volume|vol|episode|ep)?[\s._-]*([0-9]+(?:\.[0-9]+)?)"#
        guard let match = name.range(of: pattern, options: .regularExpression) else { return -1 }
        let token = name[match]
        let digits = token.range(of: #"[0-9]+(?:\.[0-9]+)?"#, options: .regularExpression)
            .map { String(token[$0]) }
        return digits.flatMap(Double.init) ?? -1
    }

    nonisolated private static func number(_ text: String?) -> Double? {
        guard let text, let value = Double(text.replacingOccurrences(of: ",", with: ".")),
              value.isFinite else { return nil }
        return value
    }

    nonisolated private static func parseDate(_ text: String) -> Date? {
        let formats = ["yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd", "yyyy/MM/dd",
                       "yyyy-MM", "yyyy"]
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    nonisolated private static func genres(_ text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        return text.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "/" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    nonisolated private static func nonEmpty(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated private static func directoryBytes(_ directory: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }
}

enum YKLocalSourceError: LocalizedError {
    case unsafePath(String)
    case unsupported(String)
    case tooLarge(String)
    case missing(String)
    case wrongSource(String)
    case archive(String)

    var errorDescription: String? {
        switch self {
        case .unsafePath(let name): "The name \(name) is not safe to import."
        case .unsupported(let name): "\(name) is not a supported folder or comic archive."
        case .tooLarge(let name): "\(name) is larger than this app imports."
        case .missing(let name): "The local chapter \(name) is gone."
        case .wrongSource(let id): "\(id) is not the local source."
        case .archive(let detail): detail
        }
    }
}
