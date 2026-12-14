import Foundation
import zlib

// Runnable check. Build it on the Mac with:
//   xcrun swiftc -D DEBUG -lz \
//     Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
//     Youshiki/Store/JSONFile.swift Youshiki/Store/ExtensionIndex.swift \
//     Youshiki/Store/ExtensionStore.swift tests/ExtensionStoreCheck.swift \
//     -o /tmp/extension-store-check && /tmp/extension-store-check
//
// It covers the untrusted store index boundary, explicit package+signer trust, update signer
// matching and the comma query rules. It does not run the app or the engine.

extension Notification.Name {
    static let ykExtensionsChanged = Notification.Name("ykExtensionsChanged")
}

@main
struct ExtensionStoreCheck {
    static func main() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        // MARK: Comma query

        let query = ExtensionQuery(" alpha , 42 ")
        expect(query.terms == ["alpha", "42"], "terms trim and drop one comma")
        expect(query.matches(name: "Alpha Source", sourceNames: [], sourceURLs: [], sourceIDs: []),
               "name match")
        expect(query.matches(name: "Other", sourceNames: ["Alpha"], sourceURLs: [], sourceIDs: []),
               "source name match")
        expect(query.matches(name: "Other", sourceNames: [], sourceURLs: ["https://alpha.example"],
                             sourceIDs: []), "source URL match")
        expect(query.matches(name: "Other", sourceNames: [], sourceURLs: [], sourceIDs: ["42"]),
               "numeric source id match")
        expect(!query.matches(name: "Other", sourceNames: [], sourceURLs: [], sourceIDs: ["421"]),
               "a numeric id must match exactly")
        expect(ExtensionQuery(" , ").matches(name: "Anything", sourceNames: [], sourceURLs: [],
                                             sourceIDs: []), "blank query matches all")
        expect(ExtensionQuery("alpha, beta").matches(name: "Beta Reader", sourceNames: [], sourceURLs: [],
                                                     sourceIDs: []), "terms are ORed")

        // MARK: Trust boundary

        let signerA = String(repeating: "a", count: 64)
        let signerB = String(repeating: "b", count: 64)
        let trust = [ExtensionTrustEntry(packageName: "com.example.one", signer: signerA,
                                         trustedAt: Date(), origin: "owner")]
        expect(ExtensionTrustPolicy.isTrusted(trust, packageName: "com.example.one", signer: signerA),
               "same package and signer is trusted")
        expect(!ExtensionTrustPolicy.isTrusted(trust, packageName: "com.example.one", signer: signerB),
               "a changed signer is not trusted")
        expect(!ExtensionTrustPolicy.isTrusted(trust, packageName: "com.example.two", signer: signerA),
               "the same signer in another package is not trusted")
        expect(!ExtensionTrustPolicy.isTrusted(trust, packageName: "com.example.one", signer: "not-a-hash"),
               "a malformed signer is never trusted")

        // MARK: Update rules

        let store = ExtensionStoreRecord(
            indexURL: "https://store.example/index.pb", name: "Store", badgeLabel: "S",
            signingKey: signerA, contactWebsite: "https://store.example", contactDiscord: nil,
            isLegacy: false, extensionListURL: nil, resolvedIndexURL: nil,
            lastCheckedAt: nil, lastError: nil)
        let installed = InstalledExtension(
            packageName: "com.example.one", versionName: "1.6.1", versionCode: 10,
            libraryVersion: "1.6", signer: signerA, factory: nil,
            apkPath: "Extensions/com.example.one/10/extension.apk",
            jarPath: "Extensions/com.example.one/10/extension.jar",
            apkSHA256: String(repeating: "c", count: 64), sources: [])
        func listing(code: Int64, library: String, signer: String = signerA) -> ExtensionListing {
            ExtensionListing(store: ExtensionStoreRecord(
                indexURL: store.indexURL, name: store.name, badgeLabel: "S", signingKey: signer,
                contactWebsite: "", contactDiscord: nil, isLegacy: false, extensionListURL: nil,
                resolvedIndexURL: nil, lastCheckedAt: nil, lastError: nil),
                entry: StoreExtension(
                    name: "One", packageName: installed.packageName, libraryVersion: library,
                    versionName: "1.6.\(code)", versionCode: code, warning: .safe,
                    apkURL: URL(string: "https://store.example/one.apk"),
                    iconURL: nil, sources: []))
        }
        expect(ExtensionUpdatePolicy.update(for: installed, in: [listing(code: 11, library: "1.6")]) != nil,
               "a newer version code from the matching signer updates")
        expect(ExtensionUpdatePolicy.update(for: installed, in: [listing(code: 11, library: "1.6", signer: signerB)])
               == nil, "a different signer is never an update")
        expect(ExtensionUpdatePolicy.update(for: installed, in: [listing(code: 10, library: "1.7")]) != nil,
               "a newer extension library is an update")
        expect(ExtensionUpdatePolicy.update(for: installed, in: [listing(code: 9, library: "1.4")]) == nil,
               "an older listing is not an update")

        // MARK: Store index protobuf

        let sourceFields = intField(1, 42)
            + bytesField(2, Array("Alpha".utf8))
            + bytesField(3, Array("en".utf8))
            + bytesField(4, Array("https://alpha.example".utf8))
        let resources = bytesField(1, Array("https://store.example/one.apk".utf8))
            + bytesField(2, Array("https://store.example/one.png".utf8))
        var entryFields: [UInt8] = []
        entryFields += bytesField(1, Array("One".utf8))
        entryFields += bytesField(2, Array("com.example.one".utf8))
        entryFields += bytesField(3, resources)
        entryFields += bytesField(4, Array("1.6".utf8))
        entryFields += intField(5, 12)
        entryFields += bytesField(6, Array("1.6.12".utf8))
        entryFields += intField(7, 2)
        entryFields += bytesField(8, sourceFields)
        let listFields = bytesField(1, entryFields)
        let contact = bytesField(1, Array("https://store.example".utf8))
        let top = bytesField(1, Array("Test Store".utf8))
            + bytesField(2, Array("TS".utf8))
            + bytesField(3, Array(signerA.uppercased().utf8))
            + bytesField(4, contact)
            + bytesField(101, listFields)
        let index = try ExtensionIndex.decode(Data(top))
        expect(index.name == "Test Store" && index.badge == "TS", "store identity")
        expect(index.signingKeyFingerprint == signerA, "signer normalises to lowercase")
        expect(index.contact.website == "https://store.example", "store contact")
        expect(index.extensions.count == 1, "one extension")
        guard let one = index.extensions.first else { preconditionFailure("missing extension") }
        expect(one.packageName == "com.example.one" && one.versionCode == 12, "extension identity")
        expect(one.warning == StoreExtension.Warning.mixed, "content warning")
        expect(one.sources.first?.id == "42" && one.sources.first?.homeURL == "https://alpha.example",
               "source id and home URL")
        expect(one.apkURL?.absoluteString == "https://store.example/one.apk", "APK URL")

        // MARK: Malformed and hostile input

        func rejects(_ data: Data, _ message: String) {
            do {
                _ = try ExtensionIndex.decode(data)
                preconditionFailure(message)
            } catch {}
        }
        rejects(Data(top.dropLast()), "a truncated field must throw")
        rejects(Data([0x1f, 0x8b]) + Data(repeating: 0x41, count: 64), "bad gzip must throw")
        rejects(Data("{ \"name\": ".utf8), "bad JSON must throw")
        rejects(Data([0x0a, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x02]),
                "an overflowing varint must throw")
        let badPackageEntry = bytesField(1, Array("Bad".utf8))
            + bytesField(2, Array("../escape".utf8))
            + bytesField(3, resources)
            + bytesField(4, Array("1.6".utf8))
            + intField(5, 12)
            + bytesField(6, Array("1.6.12".utf8))
        var badStore: [UInt8] = []
        badStore += bytesField(1, Array("T".utf8))
        badStore += bytesField(2, Array("T".utf8))
        badStore += bytesField(3, Array(signerA.utf8))
        badStore += bytesField(101, bytesField(1, badPackageEntry))
        rejects(Data(badStore), "a package name outside [A-Za-z0-9._] must throw")
        var overrun: [UInt8] = []
        overrun += bytesField(1, Array("T".utf8))
        overrun += bytesField(2, Array("T".utf8))
        overrun += bytesField(3, Array(signerA.utf8))
        overrun += [0x82, 0x06, 0xff, 0x7f]
        rejects(Data(overrun), "a field length past the message must throw")

        // A gzip stream whose output passes the 8 MiB cap must throw before it fills memory.
        let bomb = try gzipBomb(bytes: 12 * 1024 * 1024)
        rejects(bomb, "decompression must stop at the index limit")

        // MARK: Engine payload

        do {
            _ = try ExtensionPayload.installedList(from: [:])
            preconditionFailure("missing extensions array must throw")
        } catch {}
        do {
            _ = try ExtensionPayload.inspection(from: ["package": "com.example.one"])
            preconditionFailure("inspection without signer must throw")
        } catch {}

        // MARK: Store registry and trust file

        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("youshiki-extension-check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = AppPaths(root: root, caches: root.appendingPathComponent("Caches"))

        let registry = ExtensionStoreRegistry(root: root)
        let seeded = try registry.loadOrSeed()
        expect(seeded.count == 1 && seeded[0].indexURL == ExtensionStore.indexURL.absoluteString,
               "Keiyoushi is seeded once")
        expect(try registry.remove(indexURL: seeded[0].indexURL).isEmpty, "store removal")
        expect(try registry.loadOrSeed().isEmpty, "a removed store is not seeded again")
        do {
            _ = try registry.upsert(ExtensionStoreRecord(
                indexURL: "https://store.example/index.pb", name: "Bad", badgeLabel: "",
                signingKey: "nope", contactWebsite: "", contactDiscord: nil, isLegacy: false,
                extensionListURL: nil, resolvedIndexURL: nil, lastCheckedAt: nil, lastError: nil))
            preconditionFailure("a malformed store signer must be rejected")
        } catch {}
        try Data("not json".utf8).write(to: registry.file.url)
        do {
            _ = try registry.loadOrSeed()
            preconditionFailure("a corrupt store file must throw")
        } catch {}
        expect(try Data(contentsOf: registry.file.url) == Data("not json".utf8),
               "a corrupt store file is not replaced silently")

        let priorInstall = InstalledExtension(
            packageName: "com.example.one", versionName: "1.6.1", versionCode: 10,
            libraryVersion: "1.6", signer: signerA, factory: nil,
            apkPath: "Extensions/com.example.one/10/extension.apk",
            jarPath: "Extensions/com.example.one/10/extension.jar",
            apkSHA256: String(repeating: "c", count: 64), sources: [])
        try await MainActor.run {
            try YKExtensionTrust.migratePriorInstalls([priorInstall], paths: paths)
            expect(try YKExtensionTrust.isTrusted(packageName: priorInstall.packageName,
                                                  signer: signerA, paths: paths),
                   "a prior install is trusted once")
            try YKExtensionTrust.revokeAll(paths: paths)
            expect(try YKExtensionTrust.entries(paths: paths).isEmpty, "revoke all")
            try YKExtensionTrust.migratePriorInstalls([priorInstall], paths: paths)
            expect(try YKExtensionTrust.entries(paths: paths).isEmpty,
                   "revocation persists; a later launch does not silently trust again")
        }

        print("extension store and trust checks passed")
    }

    // MARK: Protobuf test writer

    static func varint(_ value: UInt64) -> [UInt8] {
        var value = value
        var bytes: [UInt8] = []
        repeat {
            var byte = UInt8(value & 0x7f)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            bytes.append(byte)
        } while value != 0
        return bytes
    }

    static func key(_ field: Int, wire: Int) -> [UInt8] {
        varint(UInt64(field << 3 | wire))
    }

    static func intField(_ field: Int, _ value: UInt64) -> [UInt8] {
        key(field, wire: 0) + varint(value)
    }

    static func bytesField(_ field: Int, _ bytes: [UInt8]) -> [UInt8] {
        key(field, wire: 2) + varint(UInt64(bytes.count)) + bytes
    }

    /// Builds a real gzip stream without Foundation's compressor API.
    static func gzipBomb(bytes: Int) throws -> Data {
        var stream = z_stream()
        guard deflateInit2_(&stream, Z_BEST_SPEED, Z_DEFLATED, 15 + 16, 8,
                            Z_DEFAULT_STRATEGY, ZLIB_VERSION,
                            Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ExtensionIndexError.gzip("deflate init failed")
        }
        defer { deflateEnd(&stream) }
        var output = Data()
        var input = [UInt8](repeating: 0, count: 1 << 20)
        var remaining = bytes
        while remaining > 0 {
            let count = min(remaining, input.count)
            input.withUnsafeMutableBufferPointer { inBuffer in
                stream.next_in = inBuffer.baseAddress
                stream.avail_in = uInt(count)
                while stream.avail_in > 0 {
                    var chunk = [UInt8](repeating: 0, count: 1 << 16)
                    let produced = chunk.withUnsafeMutableBufferPointer { outBuffer -> Int in
                        stream.next_out = outBuffer.baseAddress
                        stream.avail_out = uInt(outBuffer.count)
                        _ = deflate(&stream, Z_NO_FLUSH)
                        return outBuffer.count - Int(stream.avail_out)
                    }
                    output.append(chunk, count: produced)
                }
            }
            remaining -= count
        }
        while true {
            var chunk = [UInt8](repeating: 0, count: 1 << 16)
            let produced = chunk.withUnsafeMutableBufferPointer { buffer -> Int in
                stream.next_out = buffer.baseAddress
                stream.avail_out = uInt(buffer.count)
                _ = deflate(&stream, Z_FINISH)
                return buffer.count - Int(stream.avail_out)
            }
            output.append(chunk, count: produced)
            if produced == 0 { break }
        }
        return output
    }
}
