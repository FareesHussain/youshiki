import Foundation
import zlib

// Mihon v0.21.2 backup wire format: okio gzip wrapping a kotlinx.serialization
// protobuf message. This file is Foundation-only so the deterministic check can
// compile it on its own. No generated code and no external dependency.

enum YKBackupWireError: LocalizedError, Equatable {
    case jsonBackup
    case gzip(String)
    case malformed(String)
    case tooLarge(String)
    case missingField(String)
    case badValue(String)

    var errorDescription: String? {
        switch self {
        case .jsonBackup:
            "This file is a Mihon JSON backup. Youshiki reads and writes .tachibk backups only."
        case .gzip(let detail):
            "The backup is not valid gzip data. \(detail)"
        case .malformed(let detail):
            "The backup protobuf is damaged. \(detail)"
        case .tooLarge(let detail):
            "The backup exceeds a safety limit. \(detail)"
        case .missingField(let field):
            "The backup has no \(field)."
        case .badValue(let detail):
            "The backup holds an invalid value. \(detail)"
        }
    }
}

enum YKBackupLimits {
    static let compressedBytes = 64 * 1024 * 1024
    static let uncompressedBytes = 256 * 1024 * 1024
    static let mangas = 50_000
    static let chaptersPerManga = 200_000
    static let totalChapters = 1_000_000
    static let sources = 5_000
    static let categories = 10_000
    static let preferences = 100_000
    static let extensionStores = 1_000
    static let historyPerManga = 100_000
    static let trackingPerManga = 1_000
    static let stringBytes = 4 * 1024 * 1024
    static let memoBytes = 1024 * 1024
    static let protobufDepth = 16
    static let fieldsPerMessage = 2_000_000
    static let backupFilesKept = 4
}

// MARK: - Wire models

struct YKBackupDocument: Sendable, Equatable {
    var manga: [YKBackupManga] = []
    var categories: [YKBackupCategory] = []
    var sources: [YKBackupSource] = []
    var preferences: [YKBackupPreference] = []
    var sourcePreferences: [YKBackupSourcePreferences] = []
    var extensionStores: [YKBackupExtensionStore] = []
}

struct YKBackupManga: Sendable, Equatable {
    var source: Int64 = 0
    var url = ""
    var title = ""
    var artist: String?
    var author: String?
    var description: String?
    var genre: [String] = []
    var status = 0
    var thumbnailURL: String?
    var dateAdded: Int64 = 0
    var viewer = 0
    var chapters: [YKBackupChapter] = []
    var categories: [Int64] = []
    var tracking: [YKBackupTracking] = []
    var favorite = true
    var chapterFlags = 0
    var viewerFlags: Int?
    var history: [YKBackupHistory] = []
    var updateStrategy = 0
    var favoriteModifiedAt: Int64?
    var excludedScanlators: [String] = []
    var notes = ""
    var initialized = false
    var memo = Data("{}".utf8)
    var nextUpdate: Int64 = 0
}

struct YKBackupChapter: Sendable, Equatable {
    var url = ""
    var name = ""
    var scanlator: String?
    var read = false
    var bookmark = false
    var lastPageRead: Int64 = 0
    var dateFetch: Int64 = 0
    var dateUpload: Int64 = 0
    var chapterNumber: Float = 0
    var sourceOrder: Int64 = 0
    var memo = Data("{}".utf8)
    /// Unknown to Mihon (field 100). Keeps the real page count through our own round trip.
    var pageCount: Int64 = 0
}

struct YKBackupTracking: Sendable, Equatable {
    var syncID = 0
    var libraryID: Int64 = 0
    var mediaIDInt = 0
    var trackingURL = ""
    var title = ""
    var lastChapterRead: Float = 0
    var totalChapters = 0
    var score: Float = 0
    var status = 0
    var startedReadingDate: Int64 = 0
    var finishedReadingDate: Int64 = 0
    var privateFlag = false
    var mediaID: Int64 = 0
}

struct YKBackupHistory: Sendable, Equatable {
    var url = ""
    var lastRead: Int64 = 0
    var readDuration: Int64 = 0
    /// Unknown to Mihon (fields 100 and 101). Our own restore keeps the reader page.
    var page: Int64 = 0
    var pageCount: Int64 = 0
}

struct YKBackupCategory: Sendable, Equatable {
    var name = ""
    var order: Int64 = 0
    var id: Int64 = 0
    var flags: Int64 = 0
}

struct YKBackupSource: Sendable, Equatable {
    var name = ""
    var sourceID: Int64 = 0
    /// Unknown to Mihon (field 100). Keeps Youshiki package#index IDs stable
    /// through our own round trip without changing the public schema.
    var nativeSourceID: String?
}

struct YKBackupExtensionStore: Sendable, Equatable {
    var indexURL = ""
    var name = ""
    var badgeLabel: String?
    var signingKey = ""
    var contactWebsite = ""
    var contactDiscord: String?
    var isLegacy: Bool?
    var extensionListURL: String?
}

struct YKBackupPreference: Sendable, Equatable, Codable {
    var key = ""
    var value: YKBackupPreferenceValue = .string("")
}

enum YKBackupPreferenceValue: Sendable, Equatable, Codable {
    case int(Int32)
    case long(Int64)
    case float(Float)
    case string(String)
    case boolean(Bool)
    case stringSet([String])
}

struct YKBackupSourcePreferences: Sendable, Equatable, Codable {
    var sourceKey = ""
    var preferences: [YKBackupPreference] = []
}

// MARK: - Public codec

enum YKBackupWire {
    static let bundleIdentifier = "app.farees.youshiki"

    static func decodeFile(_ data: Data) throws -> YKBackupDocument {
        guard data.count <= YKBackupLimits.compressedBytes else {
            throw YKBackupWireError.tooLarge(
                "compressed backup is \(data.count) bytes, limit \(YKBackupLimits.compressedBytes)"
            )
        }
        let message: Data
        if data.count >= 2, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b {
            message = try gunzip(data)
        } else {
            let first = data.prefix(2)
            if first == Data([0x7b, 0x7d]) || first == Data([0x7b, 0x22]) || first == Data([0x7b, 0x0a]) {
                throw YKBackupWireError.jsonBackup
            }
            message = data
        }
        guard message.count <= YKBackupLimits.uncompressedBytes else {
            throw YKBackupWireError.tooLarge(
                "uncompressed backup is \(message.count) bytes, limit \(YKBackupLimits.uncompressedBytes)"
            )
        }
        return try decode(message)
    }

    static func encodeFile(_ document: YKBackupDocument) throws -> Data {
        let message = encode(document)
        guard message.count <= YKBackupLimits.uncompressedBytes else {
            throw YKBackupWireError.tooLarge("backup is too large to write")
        }
        let packed = try gzip(message)
        guard packed.count <= YKBackupLimits.compressedBytes else {
            throw YKBackupWireError.tooLarge("compressed backup is too large to write")
        }
        return packed
    }

    static func decode(_ data: Data) throws -> YKBackupDocument {
        let message = try PBMessage(data, depth: 0)
        var document = YKBackupDocument()
        document.manga = try message.messages(1, limit: YKBackupLimits.mangas, name: "manga")
            .map(decodeManga)
        document.categories = try message.messages(2, limit: YKBackupLimits.categories, name: "category")
            .map(decodeCategory)
        document.sources = try message.messages(101, limit: YKBackupLimits.sources, name: "source")
            .map(decodeSource)
        document.preferences = try message.messages(104, limit: YKBackupLimits.preferences, name: "preference")
            .map(decodePreference)
        document.sourcePreferences = try message.messages(105, limit: YKBackupLimits.sources, name: "source preference group")
            .map(decodeSourcePreferences)
        document.extensionStores = try message.messages(106, limit: YKBackupLimits.extensionStores, name: "extension store")
            .map(decodeExtensionStore)

        var totalChapters = 0
        for manga in document.manga {
            guard manga.chapters.count <= YKBackupLimits.chaptersPerManga else {
                throw YKBackupWireError.tooLarge("one manga holds too many chapters")
            }
            totalChapters += manga.chapters.count
            guard totalChapters <= YKBackupLimits.totalChapters else {
                throw YKBackupWireError.tooLarge("backup holds too many chapters")
            }
        }
        return document
    }

    static func encode(_ document: YKBackupDocument) -> Data {
        var writer = PBWriter()
        for manga in document.manga {
            writer.message(1) { encodeManga(manga, into: &$0) }
        }
        for category in document.categories {
            writer.message(2) { encodeCategory(category, into: &$0) }
        }
        for source in document.sources {
            writer.message(101) { encodeSource(source, into: &$0) }
        }
        for preference in document.preferences {
            writer.message(104) { encodePreference(preference, into: &$0) }
        }
        for group in document.sourcePreferences {
            writer.message(105) { encodeSourcePreferences(group, into: &$0) }
        }
        for store in document.extensionStores {
            writer.message(106) { encodeExtensionStore(store, into: &$0) }
        }
        return writer.data
    }

    // MARK: gzip

    static func gunzip(_ data: Data) throws -> Data {
        var stream = z_stream()
        // 15 + 32 accepts both gzip and zlib wrappers; we only call this for gzip.
        guard inflateInit2_(&stream, 15 + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw YKBackupWireError.gzip("inflateInit2 failed")
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        output.reserveCapacity(min(data.count * 2, 1 << 20))
        let chunk = 1 << 16
        var status = Z_OK
        try data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: Bytef.self).baseAddress else {
                throw YKBackupWireError.gzip("empty input")
            }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(raw.count)
            while true {
                var buffer = [UInt8](repeating: 0, count: chunk)
                status = buffer.withUnsafeMutableBufferPointer { out in
                    stream.next_out = out.baseAddress
                    stream.avail_out = uInt(chunk)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                guard status == Z_OK || status == Z_STREAM_END else {
                    throw YKBackupWireError.gzip("inflate returned \(status)")
                }
                let produced = chunk - Int(stream.avail_out)
                if produced > 0 {
                    output.append(buffer, count: produced)
                    guard output.count <= YKBackupLimits.uncompressedBytes else {
                        throw YKBackupWireError.tooLarge("uncompressed backup passes the limit")
                    }
                }
                if status == Z_STREAM_END { break }
                if stream.avail_in == 0 && produced == 0 {
                    throw YKBackupWireError.gzip("stream ended before the trailer")
                }
            }
            guard stream.avail_in == 0 else {
                throw YKBackupWireError.gzip("trailing bytes after the gzip stream")
            }
        }
        return output
    }

    static func gzip(_ data: Data) throws -> Data {
        var stream = z_stream()
        guard deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, 15 + 16, 8,
                            Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw YKBackupWireError.gzip("deflateInit2 failed")
        }
        defer { deflateEnd(&stream) }

        var output = Data()
        let chunk = 1 << 16
        try data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: Bytef.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(raw.count)
            repeat {
                var buffer = [UInt8](repeating: 0, count: chunk)
                let status = buffer.withUnsafeMutableBufferPointer { out in
                    stream.next_out = out.baseAddress
                    stream.avail_out = uInt(chunk)
                    return deflate(&stream, Z_FINISH)
                }
                guard status == Z_OK || status == Z_STREAM_END else {
                    throw YKBackupWireError.gzip("deflate returned \(status)")
                }
                output.append(buffer, count: chunk - Int(stream.avail_out))
                if output.count > YKBackupLimits.compressedBytes {
                    throw YKBackupWireError.tooLarge("compressed backup passes the limit")
                }
                if status == Z_STREAM_END { break }
            } while true
        }
        return output
    }

    // MARK: decode helpers

    private static func decodeManga(_ message: PBMessage) throws -> YKBackupManga {
        guard let source = message.varint(1) else {
            throw YKBackupWireError.missingField("manga source")
        }
        guard let url = message.string(2) else {
            throw YKBackupWireError.missingField("manga URL")
        }
        var manga = YKBackupManga(source: Int64(bitPattern: source), url: url)
        manga.title = message.string(3, default: "")
        manga.artist = message.string(4, default: nil)
        manga.author = message.string(5, default: nil)
        manga.description = message.string(6, default: nil)
        manga.genre = try message.strings(7)
        manga.status = message.int(8, default: 0)
        manga.thumbnailURL = message.string(9, default: nil)
        manga.dateAdded = message.long(13, default: 0)
        manga.viewer = message.int(14, default: 0)
        manga.chapters = try message.messages(16, limit: YKBackupLimits.chaptersPerManga, name: "chapter")
            .map(decodeChapter)
        manga.categories = message.longs(17)
        manga.tracking = try message.messages(18, limit: YKBackupLimits.trackingPerManga, name: "tracking")
            .map(decodeTracking)
        manga.favorite = message.bool(100, default: true)
        manga.chapterFlags = message.int(101, default: 0)
        manga.viewerFlags = message.intIfPresent(103)
        manga.history = try message.messages(104, limit: YKBackupLimits.historyPerManga, name: "history")
            .map(decodeHistory)
        manga.updateStrategy = message.int(105, default: 0)
        manga.favoriteModifiedAt = message.longIfPresent(107)
        manga.excludedScanlators = try message.strings(108)
        manga.notes = message.string(110, default: "")
        manga.initialized = message.bool(111, default: false)
        manga.memo = try message.bytes(112, maxBytes: YKBackupLimits.memoBytes) ?? Data("{}".utf8)
        manga.nextUpdate = message.long(113, default: 0)
        return manga
    }

    private static func decodeChapter(_ message: PBMessage) throws -> YKBackupChapter {
        guard let url = message.string(1) else {
            throw YKBackupWireError.missingField("chapter URL")
        }
        guard let name = message.string(2) else {
            throw YKBackupWireError.missingField("chapter name")
        }
        var chapter = YKBackupChapter(url: url, name: name)
        chapter.scanlator = message.string(3, default: nil)
        chapter.read = message.bool(4, default: false)
        chapter.bookmark = message.bool(5, default: false)
        chapter.lastPageRead = message.long(6, default: 0)
        chapter.dateFetch = message.long(7, default: 0)
        chapter.dateUpload = message.long(8, default: 0)
        chapter.chapterNumber = message.float(9, default: 0)
        chapter.sourceOrder = message.long(10, default: 0)
        chapter.memo = try message.bytes(13, maxBytes: YKBackupLimits.memoBytes) ?? Data("{}".utf8)
        chapter.pageCount = message.long(100, default: 0)
        return chapter
    }

    private static func decodeTracking(_ message: PBMessage) throws -> YKBackupTracking {
        var tracking = YKBackupTracking()
        tracking.syncID = message.int(1, default: 0)
        tracking.libraryID = message.long(2, default: 0)
        tracking.mediaIDInt = message.int(3, default: 0)
        tracking.trackingURL = message.string(4, default: "")
        tracking.title = message.string(5, default: "")
        tracking.lastChapterRead = message.float(6, default: 0)
        tracking.totalChapters = message.int(7, default: 0)
        tracking.score = message.float(8, default: 0)
        tracking.status = message.int(9, default: 0)
        tracking.startedReadingDate = message.long(10, default: 0)
        tracking.finishedReadingDate = message.long(11, default: 0)
        tracking.privateFlag = message.bool(12, default: false)
        tracking.mediaID = message.long(100, default: 0)
        return tracking
    }

    private static func decodeHistory(_ message: PBMessage) throws -> YKBackupHistory {
        guard let url = message.string(1) else {
            throw YKBackupWireError.missingField("history chapter URL")
        }
        return YKBackupHistory(
            url: url,
            lastRead: message.long(2, default: 0),
            readDuration: message.long(3, default: 0),
            page: message.long(100, default: 0),
            pageCount: message.long(101, default: 0)
        )
    }

    private static func decodeCategory(_ message: PBMessage) throws -> YKBackupCategory {
        guard let name = message.string(1) else {
            throw YKBackupWireError.missingField("category name")
        }
        return YKBackupCategory(
            name: name,
            order: message.long(2, default: 0),
            id: message.long(3, default: 0),
            flags: message.long(100, default: 0)
        )
    }

    private static func decodeSource(_ message: PBMessage) throws -> YKBackupSource {
        guard let id = message.varint(2) else {
            throw YKBackupWireError.missingField("source ID")
        }
        return YKBackupSource(
            name: message.string(1, default: ""),
            sourceID: Int64(bitPattern: id),
            nativeSourceID: message.string(100, default: nil)
        )
    }

    private static func decodePreference(_ message: PBMessage) throws -> YKBackupPreference {
        guard let key = message.string(1) else {
            throw YKBackupWireError.missingField("preference key")
        }
        guard let raw = message.message(2) else {
            throw YKBackupWireError.missingField("preference value")
        }
        return YKBackupPreference(key: key, value: try decodePreferenceValue(raw))
    }

    private static func decodePreferenceValue(_ message: PBMessage) throws -> YKBackupPreferenceValue {
        // kotlinx.serialization writes a sealed class property as:
        //   field 1 = fully qualified serializer name (discriminator)
        //   field 2 = one-field payload { field 1 = value }
        guard let type = message.string(1) else {
            throw YKBackupWireError.missingField("preference value type")
        }
        guard let payload = message.message(2) else {
            throw YKBackupWireError.missingField("preference value payload")
        }
        let name = type.split(separator: ".").last.map(String.init) ?? type
        switch name {
        case "IntPreferenceValue":
            return .int(Int32(truncatingIfNeeded: payload.varint(1) ?? 0))
        case "LongPreferenceValue":
            return .long(Int64(bitPattern: payload.varint(1) ?? 0))
        case "FloatPreferenceValue":
            return .float(Float(bitPattern: payload.rawFixed32(1) ?? 0))
        case "StringPreferenceValue":
            return .string(payload.string(1) ?? "")
        case "BooleanPreferenceValue":
            return .boolean((payload.varint(1) ?? 0) != 0)
        case "StringSetPreferenceValue":
            return .stringSet(try payload.strings(1))
        default:
            throw YKBackupWireError.badValue("unknown preference value type \(type)")
        }
    }

    private static func decodeSourcePreferences(_ message: PBMessage) throws -> YKBackupSourcePreferences {
        guard let key = message.string(1) else {
            throw YKBackupWireError.missingField("source preference key")
        }
        return YKBackupSourcePreferences(
            sourceKey: key,
            preferences: try message.messages(2, limit: YKBackupLimits.preferences, name: "source preference")
                .map(decodePreference)
        )
    }

    private static func decodeExtensionStore(_ message: PBMessage) throws -> YKBackupExtensionStore {
        guard let url = message.string(1) else {
            throw YKBackupWireError.missingField("extension store URL")
        }
        return YKBackupExtensionStore(
            indexURL: url,
            name: message.string(2, default: ""),
            badgeLabel: message.string(3, default: nil),
            signingKey: message.string(5, default: ""),
            contactWebsite: message.string(4, default: ""),
            contactDiscord: message.string(6, default: nil),
            isLegacy: message.boolIfPresent(7),
            extensionListURL: message.string(8, default: nil)
        )
    }

    // MARK: encode helpers

    private static func encodeManga(_ manga: YKBackupManga, into writer: inout PBWriter) {
        writer.int64(1, manga.source)
        writer.string(2, manga.url)
        writer.stringIfNotEmpty(3, manga.title)
        writer.string(4, manga.artist)
        writer.string(5, manga.author)
        writer.string(6, manga.description)
        for genre in manga.genre { writer.string(7, genre) }
        if manga.status != 0 { writer.int32(8, manga.status) }
        writer.string(9, manga.thumbnailURL)
        if manga.dateAdded != 0 { writer.int64(13, manga.dateAdded) }
        if manga.viewer != 0 { writer.int32(14, manga.viewer) }
        for chapter in manga.chapters {
            writer.message(16) { encodeChapter(chapter, into: &$0) }
        }
        for order in manga.categories { writer.int64(17, order) }
        for tracking in manga.tracking {
            writer.message(18) { encodeTracking(tracking, into: &$0) }
        }
        if !manga.favorite { writer.bool(100, false) }
        if manga.chapterFlags != 0 { writer.int32(101, manga.chapterFlags) }
        if let flags = manga.viewerFlags { writer.int32(103, flags) }
        for history in manga.history {
            writer.message(104) { encodeHistory(history, into: &$0) }
        }
        if manga.updateStrategy != 0 { writer.int32(105, manga.updateStrategy) }
        if let modified = manga.favoriteModifiedAt { writer.int64(107, modified) }
        for scanlator in manga.excludedScanlators { writer.string(108, scanlator) }
        writer.stringIfNotEmpty(110, manga.notes)
        if manga.initialized { writer.bool(111, true) }
        writer.bytes(112, manga.memo)
        if manga.nextUpdate != 0 { writer.int64(113, manga.nextUpdate) }
    }

    private static func encodeChapter(_ chapter: YKBackupChapter, into writer: inout PBWriter) {
        writer.string(1, chapter.url)
        writer.string(2, chapter.name)
        writer.string(3, chapter.scanlator)
        if chapter.read { writer.bool(4, true) }
        if chapter.bookmark { writer.bool(5, true) }
        if chapter.lastPageRead != 0 { writer.int64(6, chapter.lastPageRead) }
        if chapter.dateFetch != 0 { writer.int64(7, chapter.dateFetch) }
        if chapter.dateUpload != 0 { writer.int64(8, chapter.dateUpload) }
        if chapter.chapterNumber != 0 { writer.float(9, chapter.chapterNumber) }
        if chapter.sourceOrder != 0 { writer.int64(10, chapter.sourceOrder) }
        writer.bytes(13, chapter.memo)
        if chapter.pageCount != 0 { writer.int64(100, chapter.pageCount) }
    }

    private static func encodeTracking(_ tracking: YKBackupTracking, into writer: inout PBWriter) {
        writer.int32(1, tracking.syncID)
        if tracking.libraryID != 0 { writer.int64(2, tracking.libraryID) }
        if tracking.mediaIDInt != 0 { writer.int32(3, tracking.mediaIDInt) }
        writer.stringIfNotEmpty(4, tracking.trackingURL)
        writer.stringIfNotEmpty(5, tracking.title)
        if tracking.lastChapterRead != 0 { writer.float(6, tracking.lastChapterRead) }
        if tracking.totalChapters != 0 { writer.int32(7, tracking.totalChapters) }
        if tracking.score != 0 { writer.float(8, tracking.score) }
        if tracking.status != 0 { writer.int32(9, tracking.status) }
        if tracking.startedReadingDate != 0 { writer.int64(10, tracking.startedReadingDate) }
        if tracking.finishedReadingDate != 0 { writer.int64(11, tracking.finishedReadingDate) }
        if tracking.privateFlag { writer.bool(12, true) }
        if tracking.mediaID != 0 { writer.int64(100, tracking.mediaID) }
    }

    private static func encodeHistory(_ history: YKBackupHistory, into writer: inout PBWriter) {
        writer.string(1, history.url)
        writer.int64(2, history.lastRead)
        if history.readDuration != 0 { writer.int64(3, history.readDuration) }
        if history.page != 0 { writer.int64(100, history.page) }
        if history.pageCount != 0 { writer.int64(101, history.pageCount) }
    }

    private static func encodeCategory(_ category: YKBackupCategory, into writer: inout PBWriter) {
        writer.string(1, category.name)
        if category.order != 0 { writer.int64(2, category.order) }
        if category.id != 0 { writer.int64(3, category.id) }
        if category.flags != 0 { writer.int64(100, category.flags) }
    }

    private static func encodeSource(_ source: YKBackupSource, into writer: inout PBWriter) {
        writer.stringIfNotEmpty(1, source.name)
        writer.int64(2, source.sourceID)
        writer.string(100, source.nativeSourceID)
    }

    private static func encodePreference(_ preference: YKBackupPreference, into writer: inout PBWriter) {
        writer.string(1, preference.key)
        writer.message(2) { valueWriter in
            switch preference.value {
            case .int(let value):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.IntPreferenceValue")
                valueWriter.message(2) { $0.int32Field(1, value) }
            case .long(let value):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.LongPreferenceValue")
                valueWriter.message(2) { $0.int64Field(1, value) }
            case .float(let value):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.FloatPreferenceValue")
                valueWriter.message(2) { $0.floatField(1, value) }
            case .string(let value):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.StringPreferenceValue")
                valueWriter.message(2) { $0.stringField(1, value) }
            case .boolean(let value):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.BooleanPreferenceValue")
                valueWriter.message(2) { $0.boolField(1, value) }
            case .stringSet(let values):
                valueWriter.string(1, "eu.kanade.tachiyomi.data.backup.models.StringSetPreferenceValue")
                valueWriter.message(2) { setWriter in
                    for value in values { setWriter.stringField(1, value) }
                }
            }
        }
    }

    private static func encodeSourcePreferences(_ group: YKBackupSourcePreferences, into writer: inout PBWriter) {
        writer.string(1, group.sourceKey)
        for preference in group.preferences {
            writer.message(2) { encodePreference(preference, into: &$0) }
        }
    }

    private static func encodeExtensionStore(_ store: YKBackupExtensionStore, into writer: inout PBWriter) {
        writer.string(1, store.indexURL)
        writer.stringIfNotEmpty(2, store.name)
        writer.string(3, store.badgeLabel)
        writer.string(5, store.signingKey)
        writer.string(4, store.contactWebsite)
        writer.string(6, store.contactDiscord)
        if let legacy = store.isLegacy { writer.bool(7, legacy) }
        writer.string(8, store.extensionListURL)
    }
}

// MARK: - Protobuf bytes

private struct PBWriter {
    var data = Data()

    mutating func message(_ field: Int, _ body: (inout PBWriter) -> Void) {
        var nested = PBWriter()
        body(&nested)
        bytes(field, nested.data)
    }

    mutating func int64(_ field: Int, _ value: Int64) {
        key(field, 0)
        varint(UInt64(bitPattern: value))
    }

    mutating func int32(_ field: Int, _ value: Int) {
        int64(field, Int64(value))
    }

    mutating func bool(_ field: Int, _ value: Bool) {
        key(field, 0)
        varint(value ? 1 : 0)
    }

    mutating func float(_ field: Int, _ value: Float) {
        key(field, 5)
        var bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
    }

    mutating func string(_ field: Int, _ value: String?) {
        guard let value else { return }
        bytes(field, Data(value.utf8))
    }

    mutating func stringIfNotEmpty(_ field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        bytes(field, Data(value.utf8))
    }

    mutating func bytes(_ field: Int, _ value: Data) {
        key(field, 2)
        varint(UInt64(value.count))
        data.append(value)
    }

    // Names used only inside the preference payload closures.
    mutating func int64Field(_ field: Int, _ value: Int64) { int64(field, value) }
    mutating func int32Field(_ field: Int, _ value: Int32) { int64(field, Int64(value)) }
    mutating func floatField(_ field: Int, _ value: Float) { float(field, value) }
    mutating func stringField(_ field: Int, _ value: String) { bytes(field, Data(value.utf8)) }
    mutating func boolField(_ field: Int, _ value: Bool) { bool(field, value) }

    private mutating func key(_ field: Int, _ wire: Int) {
        varint(UInt64((field << 3) | wire))
    }

    private mutating func varint(_ value: UInt64) {
        var value = value
        while value >= 0x80 {
            data.append(UInt8(value & 0x7f) | 0x80)
            value >>= 7
        }
        data.append(UInt8(value))
    }
}

private struct PBMessage {
    private var fields: [Int: [PBValue]]

    init(_ data: Data, depth: Int) throws {
        guard depth <= YKBackupLimits.protobufDepth else {
            throw YKBackupWireError.malformed("message nesting passes the depth limit")
        }
        guard data.count <= YKBackupLimits.uncompressedBytes else {
            throw YKBackupWireError.tooLarge("one message passes the size limit")
        }
        var index = data.startIndex
        var parsed: [Int: [PBValue]] = [:]
        var count = 0
        while index < data.endIndex {
            let key = try PBMessage.varint(data, &index)
            let field = Int(key >> 3)
            let wire = Int(key & 7)
            guard field > 0 else {
                throw YKBackupWireError.malformed("field number 0 is not allowed")
            }
            switch wire {
            case 0:
                parsed[field, default: []].append(.varint(try PBMessage.varint(data, &index)))
            case 1:
                guard data.distance(from: index, to: data.endIndex) >= 8 else {
                    throw YKBackupWireError.malformed("truncated fixed64")
                }
                let end = data.index(index, offsetBy: 8)
                var bits: UInt64 = 0
                var shift: UInt64 = 0
                for byte in data[index..<end] {
                    bits |= UInt64(byte) << shift
                    shift += 8
                }
                parsed[field, default: []].append(.fixed64(bits))
                index = end
            case 2:
                let length = try PBMessage.varint(data, &index)
                guard length <= UInt64(YKBackupLimits.uncompressedBytes) else {
                    throw YKBackupWireError.tooLarge("field \(field) length passes the limit")
                }
                let remaining = data.distance(from: index, to: data.endIndex)
                guard length <= UInt64(remaining) else {
                    throw YKBackupWireError.malformed("field \(field) length overruns the message")
                }
                let end = data.index(index, offsetBy: Int(length))
                parsed[field, default: []].append(.bytes(data.subdata(in: index..<end)))
                index = end
            case 5:
                guard data.distance(from: index, to: data.endIndex) >= 4 else {
                    throw YKBackupWireError.malformed("truncated fixed32")
                }
                let end = data.index(index, offsetBy: 4)
                var bits: UInt32 = 0
                var shift: UInt32 = 0
                for byte in data[index..<end] {
                    bits |= UInt32(byte) << shift
                    shift += 8
                }
                parsed[field, default: []].append(.fixed32(bits))
                index = end
            default:
                throw YKBackupWireError.malformed("unsupported wire type \(wire)")
            }
            count += 1
            guard count <= YKBackupLimits.fieldsPerMessage else {
                throw YKBackupWireError.tooLarge("message holds too many fields")
            }
        }
        fields = parsed
    }

    private static func varint(_ data: Data, _ index: inout Data.Index) throws -> UInt64 {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        var bytes = 0
        while index < data.endIndex {
            let byte = data[index]
            index = data.index(after: index)
            bytes += 1
            guard bytes <= 10 else {
                throw YKBackupWireError.malformed("varint is longer than 10 bytes")
            }
            if bytes == 10 {
                guard byte <= 1 else {
                    throw YKBackupWireError.malformed("varint overflows 64 bits")
                }
            }
            value |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        throw YKBackupWireError.malformed("truncated varint")
    }

    // MARK: accessors

    func has(_ field: Int) -> Bool { fields[field]?.isEmpty == false }

    func varint(_ field: Int) -> UInt64? {
        guard case .varint(let value)? = fields[field]?.last else { return nil }
        return value
    }

    func int(_ field: Int, default fallback: Int) -> Int {
        guard let raw = varint(field) else { return fallback }
        return Int(Int32(truncatingIfNeeded: raw))
    }

    func intIfPresent(_ field: Int) -> Int? {
        guard let raw = varint(field) else { return nil }
        return Int(Int32(truncatingIfNeeded: raw))
    }

    func bool(_ field: Int, default fallback: Bool) -> Bool {
        guard let raw = varint(field) else { return fallback }
        return raw != 0
    }

    func boolIfPresent(_ field: Int) -> Bool? {
        guard let raw = varint(field) else { return nil }
        return raw != 0
    }

    func long(_ field: Int, default fallback: Int64) -> Int64 {
        guard let raw = varint(field) else { return fallback }
        return Int64(bitPattern: raw)
    }

    func longIfPresent(_ field: Int) -> Int64? {
        guard let raw = varint(field) else { return nil }
        return Int64(bitPattern: raw)
    }

    func float(_ field: Int, default fallback: Float) -> Float {
        guard let value = fixed32(field), value.isFinite else { return fallback }
        return value
    }

    func rawFixed32(_ field: Int) -> UInt32? {
        guard case .fixed32(let bits)? = fields[field]?.last else { return nil }
        return bits
    }

    func fixed32(_ field: Int) -> Float? {
        rawFixed32(field).map(Float.init(bitPattern:))
    }

    func fixed64(_ field: Int) -> UInt64? {
        guard case .fixed64(let bits)? = fields[field]?.last else { return nil }
        return bits
    }

    /// Invalid UTF-8 or a value past the string limit returns nil. A required field
    /// then fails as missing instead of silently becoming U+FFFD text.
    func string(_ field: Int) -> String? {
        guard case .bytes(let data)? = fields[field]?.last else { return nil }
        guard data.count <= YKBackupLimits.stringBytes else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func string(_ field: Int, default fallback: String) -> String {
        string(field) ?? fallback
    }

    func string(_ field: Int, default fallback: String?) -> String? {
        string(field) ?? fallback
    }

    func bytes(_ field: Int, maxBytes: Int) throws -> Data? {
        guard case .bytes(let data)? = fields[field]?.last else { return nil }
        guard data.count <= maxBytes else {
            throw YKBackupWireError.tooLarge("field \(field) passes \(maxBytes) bytes")
        }
        return data
    }

    func strings(_ field: Int) throws -> [String] {
        var result: [String] = []
        for value in fields[field] ?? [] {
            guard case .bytes(let data) = value else { continue }
            guard data.count <= YKBackupLimits.stringBytes else {
                throw YKBackupWireError.tooLarge("field \(field) passes the string limit")
            }
            guard let text = String(data: data, encoding: .utf8) else {
                throw YKBackupWireError.badValue("field \(field) holds invalid UTF-8")
            }
            result.append(text)
        }
        return result
    }

    func longs(_ field: Int) -> [Int64] {
        var result: [Int64] = []
        for value in fields[field] ?? [] {
            switch value {
            case .varint(let raw):
                result.append(Int64(bitPattern: raw))
            case .bytes(let data):
                // Accept packed encoding from other writers.
                var index = data.startIndex
                while index < data.endIndex,
                      let raw = try? PBMessage.varint(data, &index) {
                    result.append(Int64(bitPattern: raw))
                }
            default:
                break
            }
        }
        return result
    }

    func message(_ field: Int) -> PBMessage? {
        guard case .bytes(let data)? = fields[field]?.last else { return nil }
        return try? PBMessage(data, depth: 1)
    }

    func messages(_ field: Int, limit: Int, name: String) throws -> [PBMessage] {
        let values = fields[field] ?? []
        guard values.count <= limit else {
            throw YKBackupWireError.tooLarge("too many \(name) entries")
        }
        return try values.map { value in
            guard case .bytes(let data) = value else {
                throw YKBackupWireError.malformed("\(name) entry is not a message")
            }
            do {
                return try PBMessage(data, depth: 1)
            } catch {
                throw YKBackupWireError.malformed("\(name) entry: \(error.localizedDescription)")
            }
        }
    }
}

private enum PBValue {
    case varint(UInt64)
    case fixed64(UInt64)
    case bytes(Data)
    case fixed32(UInt32)

    var isFinite: Bool { true }
}

// MARK: - Credential policy

/// Source settings can contain passwords. A backup must classify them by the input
/// type the extension binds and by the key name. Unknown keys never become public
/// backup values.
enum YKBackupCredentialPolicy {
    /// Android `InputType` password variants: text password, visible password,
    /// web password, and number password.
    static func isPasswordInput(_ inputType: Int) -> Bool {
        let variation = inputType & 0x0000_0ff0
        if variation == 0x0000_0080 || variation == 0x0000_0090 || variation == 0x0000_00e0 {
            return true
        }
        return (inputType & 0x0000_000f) == 0x0000_0002 && variation == 0x0000_0010
    }

    static func isCredentialKey(_ key: String) -> Bool {
        let lower = key.lowercased()
        let fragments = ["password", "passwd", "passphrase", "secret", "token", "cookie",
                         "credential", "api_key", "apikey", "api-key", "private_key",
                         "private-key", "session", "auth", "login"]
        return fragments.contains { lower.contains($0) }
    }

    static func isCredential(key: String, inputType: Int?) -> Bool {
        if let inputType, isPasswordInput(inputType) { return true }
        return isCredentialKey(key)
    }

    static func isPrivateKey(_ key: String) -> Bool {
        key.hasPrefix("__PRIVATE_")
    }

    /// A source setting may enter a backup only when it is not private (or the owner
    /// asked for private values) and is never a credential.
    static func allowsSourcePreferenceExport(key: String, inputType: Int?, includePrivate: Bool) -> Bool {
        if !includePrivate, isPrivateKey(key) { return false }
        return !isCredential(key: key, inputType: inputType)
    }
}

// MARK: - CSV

enum YKBackupCSV {
    struct Row: Sendable, Equatable {
        var title: String?
        var author: String?
        var artist: String?
    }

    struct Options: Sendable, Equatable {
        var includeTitle = true
        var includeAuthor = true
        var includeArtist = true
    }

    static func encode(_ rows: [Row], options: Options) -> String {
        let body = rows.map { row -> String in
            var columns: [String] = []
            if options.includeTitle { columns.append(row.title ?? "") }
            if options.includeAuthor { columns.append(row.author ?? "") }
            if options.includeArtist { columns.append(row.artist ?? "") }
            return columns.map(field).joined(separator: ",")
        }.joined(separator: "\r\n")
        return body
    }

    static func field(_ value: String) -> String {
        guard !value.isEmpty else { return "" }
        guard value.contains(where: { $0 == "\r" || $0 == "\n" || $0 == "\"" || $0 == "," }) else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

// MARK: - Retention

enum YKBackupRetention {
    /// Keeps the newest `limit` names. The caller deletes the returned names.
    static func expired(_ names: [String], limit: Int = YKBackupLimits.backupFilesKept) -> [String] {
        guard limit >= 0 else { return [] }
        let sorted = names.sorted(by: >)
        guard sorted.count > limit else { return [] }
        return Array(sorted.dropFirst(limit))
    }
}
