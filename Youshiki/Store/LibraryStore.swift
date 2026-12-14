import Foundation

struct LibraryEntry: Codable, Sendable, Hashable, Identifiable {
    enum Status: String, Codable, Sendable, CaseIterable {
        case reading, completed, onHold, dropped, planToRead
    }

    let sourceID: String
    /// Source-relative manga URL. The full URL is built by the engine.
    let mangaURL: String
    var title: String
    var author: String?
    var thumbnailURL: String?
    var status: Status
    var lastReadChapterURL: String?
    var lastReadAt: Date?
    var unreadCount: Int
    let addedAt: Date

    var id: String { sourceID + "\u{1F}" + mangaURL }
}

/// Owner of `library.json`. One in-actor cache holds the decoded entries. The file stamp
/// (modification date and size) keeps a write made through another instance visible on
/// the next read, so a backup restore is never hidden by a stale cache.
actor LibraryStore {
    private let file: JSONFile<[LibraryEntry]>
    private var cachedEntries: [LibraryEntry]?
    private var cachedStamp: FileStamp?

    private struct FileStamp: Equatable {
        let modificationDate: Date?
        let size: Int?
    }

    init(url: URL) {
        file = JSONFile(url: url, schemaVersion: 1)
    }

    func entries() throws -> [LibraryEntry] {
        let stamp = currentStamp()
        if let cachedEntries, stamp == cachedStamp { return cachedEntries }
        let items = try file.load() ?? []
        cachedEntries = items
        cachedStamp = stamp
        return items
    }

    /// Most recently read first, then most recently added.
    func sortedEntries() throws -> [LibraryEntry] {
        try entries().sorted {
            switch ($0.lastReadAt, $1.lastReadAt) {
            case let (left?, right?): left > right
            case (.some, .none): true
            case (.none, .some): false
            case (.none, .none): $0.addedAt > $1.addedAt
            }
        }
    }

    func entry(id: String) throws -> LibraryEntry? {
        try entries().first { $0.id == id }
    }

    @discardableResult
    func upsert(_ entry: LibraryEntry) throws -> LibraryEntry {
        var items = try entries()
        if let index = items.firstIndex(where: { $0.id == entry.id }) {
            items[index] = entry
        } else {
            guard items.count < YoushikiPolicy.libraryEntryLimit else {
                throw LibraryStoreError.limitReached(YoushikiPolicy.libraryEntryLimit)
            }
            items.append(entry)
        }
        try save(items)
        return entry
    }

    func remove(id: String) throws {
        var items = try entries()
        items.removeAll { $0.id == id }
        try save(items)
    }

    /// Adds the entry when absent, removes it when present. The read and the write
    /// are one actor call, so overlapping taps cannot both see "absent".
    /// Returns true when the entry is now in the library.
    @discardableResult
    func toggle(_ entry: LibraryEntry) throws -> Bool {
        if try self.entry(id: entry.id) == nil {
            try upsert(entry)
            return true
        }
        try remove(id: entry.id)
        return false
    }

    // MARK: File

    private func save(_ items: [LibraryEntry]) throws {
        do {
            try file.save(items)
        } catch {
            // The file keeps the previous entries. Drop the cache so the next read
            // takes the disk copy, never the failed value.
            cachedEntries = nil
            cachedStamp = nil
            throw error
        }
        cachedEntries = items
        cachedStamp = currentStamp()
    }

    /// Metadata only, never the file body. A write by any instance changes the date or
    /// the size, so the next read reloads.
    private func currentStamp() -> FileStamp {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.url.path) else {
            return FileStamp(modificationDate: nil, size: nil)
        }
        return FileStamp(modificationDate: attributes[.modificationDate] as? Date,
                         size: attributes[.size] as? Int)
    }
}

enum LibraryStoreError: LocalizedError {
    case limitReached(Int)

    var errorDescription: String? {
        switch self {
        case .limitReached(let limit): "The library holds \(limit) entries. Remove one before you add another."
        }
    }
}
