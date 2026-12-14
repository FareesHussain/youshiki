import Foundation

/// Runnable storage check: run scripts/check-storage.sh.
@main
struct StorageCheck {
    static func main() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        let violations = YoushikiPolicy.selfCheck()
        expect(violations.isEmpty, "policy: \(violations)")

        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("youshiki-storage-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        struct Payload: Codable, Sendable, Equatable { var value: Int }
        let file = JSONFile<Payload>(url: root.appendingPathComponent("state.json"), schemaVersion: 1)
        let absent = try file.load()
        expect(absent == nil, "absent file must load as nil")

        try file.save(Payload(value: 1))
        let first = try file.load()
        expect(first == Payload(value: 1), "round trip")

        try file.save(Payload(value: 2))
        let previous = try file.loadBackup()
        expect(previous == Payload(value: 1), "backup holds previous copy")

        try Data("not json".utf8).write(to: file.url)
        do {
            _ = try file.load()
            preconditionFailure("corrupt file must throw")
        } catch JSONFileError.corrupt {}

        let recovered = try file.loadBackup()
        expect(recovered == Payload(value: 1), "backup readable after damage")

        let newer = JSONFile<Payload>(url: root.appendingPathComponent("newer.json"), schemaVersion: 1)
        try Data(#"{"schemaVersion":9,"payload":{"value":3}}"#.utf8).write(to: newer.url)
        do {
            _ = try newer.load()
            preconditionFailure("newer schema must throw")
        } catch JSONFileError.newerSchema(let found, let supported) {
            expect(found == 9 && supported == 1, "schema numbers")
        }

        let library = LibraryStore(url: root.appendingPathComponent("library.json"))
        let old = LibraryEntry(sourceID: "s1", mangaURL: "/a", title: "A", author: nil, thumbnailURL: nil,
                               status: .reading, lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 0,
                               addedAt: Date(timeIntervalSince1970: 100))
        try await library.upsert(old)

        let other = LibraryEntry(sourceID: "s1", mangaURL: "/b", title: "B", author: nil, thumbnailURL: nil,
                                 status: .reading, lastReadChapterURL: nil, lastReadAt: nil, unreadCount: 0,
                                 addedAt: Date(timeIntervalSince1970: 200))
        try await library.upsert(other)

        let twoEntries = try await library.entries()
        expect(twoEntries.count == 2, "two entries")

        var read = other
        read.lastReadAt = Date(timeIntervalSince1970: 300)
        try await library.upsert(read)
        let replaced = try await library.entries()
        expect(replaced.count == 2, "duplicate must replace")

        let sorted = try await library.sortedEntries()
        expect(sorted.first?.mangaURL == "/b", "read entry sorts first")

        try await library.remove(id: old.id)
        let afterRemoval = try await library.entries()
        expect(afterRemoval.count == 1, "removal")

        let reopened = LibraryStore(url: root.appendingPathComponent("library.json"))
        let reloaded = try await reopened.entries()
        expect(reloaded.first?.title == "B", "persisted across stores")

        // A retained store must see a write made through another store.
        let owner = LibraryStore(url: root.appendingPathComponent("library.json"))
        _ = try await owner.entries()
        let second = LibraryStore(url: root.appendingPathComponent("library.json"))
        let arrived = LibraryEntry(sourceID: "s1", mangaURL: "/onepiece", title: "One Piece", author: nil,
                                   thumbnailURL: nil, status: .reading, lastReadChapterURL: nil,
                                   lastReadAt: nil, unreadCount: 0,
                                   addedAt: Date(timeIntervalSince1970: 400))
        try await second.upsert(arrived)
        let seenByOwner = try await owner.entries()
        expect(seenByOwner.contains(arrived), "a retained store must see a write from another store")

        expect((try await second.toggle(arrived)) == false, "toggle removes a present entry")
        expect((try await second.toggle(arrived)) == true, "toggle adds an absent entry")
        let afterToggle = try await LibraryStore(url: root.appendingPathComponent("library.json")).entries()
        expect(afterToggle.count == 2, "toggle keeps one entry")

        // A failed write keeps the prior file content and the prior entries.
        let blockedDirectory = root.appendingPathComponent("blocked", isDirectory: true)
        let blockedFile = blockedDirectory.appendingPathComponent("library.json")
        let blocked = LibraryStore(url: blockedFile)
        try await blocked.upsert(old)
        let before = try Data(contentsOf: blockedFile)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: blockedDirectory.path)
        var writeFailed = false
        do {
            try await blocked.upsert(arrived)
        } catch {
            writeFailed = true
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blockedDirectory.path)
        expect(writeFailed, "a write to a read-only directory must fail (run as a normal user, not root)")
        let after = try Data(contentsOf: blockedFile)
        expect(after == before, "failed write keeps the prior file content")
        let blockedReread = try await LibraryStore(url: blockedFile).entries()
        expect(blockedReread.count == 1 && blockedReread.first?.title == "A", "failed write keeps the prior entry")

        // A write must not replace an unreadable file. The bytes stay for recovery.
        let corruptDirectory = root.appendingPathComponent("corrupt", isDirectory: true)
        let corruptFile = corruptDirectory.appendingPathComponent("library.json")
        try FileManager.default.createDirectory(at: corruptDirectory, withIntermediateDirectories: true)
        let corruptBytes = Data("not json".utf8)
        try corruptBytes.write(to: corruptFile)
        var corruptWriteFailed = false
        do {
            try await LibraryStore(url: corruptFile).upsert(old)
        } catch {
            corruptWriteFailed = true
        }
        expect(corruptWriteFailed, "a write over an unreadable file must fail")
        expect((try Data(contentsOf: corruptFile)) == corruptBytes, "unreadable file content is kept")

        print("PASS storage: policy, json file, backup, schema guard, library sort, replace, stale owner, failed write")
    }
}
