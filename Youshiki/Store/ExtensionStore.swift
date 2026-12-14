import Foundation

enum ExtensionStoreError: LocalizedError {
    case badStatus(Int)
    case notHTTP
    case tooLarge
    case emptyResponse
    case noIndex
    case badURL(String)
    case duplicateStore(String)
    case unknownChapterFile

    var errorDescription: String? {
        switch self {
        case .badStatus(let code): "The extension store answered with HTTP \(code)."
        case .notHTTP: "The extension store did not answer over HTTP."
        case .tooLarge: "The extension store response is too large."
        case .emptyResponse: "The extension store returned no data."
        case .noIndex: "The URL does not hold an extension store index."
        case .badURL(let detail): "The store URL is not valid. \(detail)"
        case .duplicateStore(let url): "This store is already added: \(url)"
        case .unknownChapterFile: "The copied file is not an APK."
        }
    }
}

/// One store the owner added. The JSON file keeps the last good metadata when a refresh fails.
struct ExtensionStoreRecord: Codable, Sendable, Hashable, Identifiable {
    static let schemaVersion = 1
    static let fileName = "extension-stores.json"

    var indexURL: String
    var name: String
    var badgeLabel: String
    var signingKey: String
    var contactWebsite: String
    var contactDiscord: String?
    var isLegacy: Bool
    var extensionListURL: String?
    /// The URL that is actually fetched. A legacy `repo.json` can point to a modern index.
    var resolvedIndexURL: String?
    var lastCheckedAt: Date?
    var lastError: String?

    var id: String { indexURL }
    var url: URL? { URL(string: indexURL) }
    var resolvedURL: URL? { URL(string: resolvedIndexURL ?? indexURL) }
    var badge: String { badgeLabel.isEmpty ? name : badgeLabel }
    var hasSigningKey: Bool { !signingKey.isEmpty }
    var websiteURL: URL? { ExtensionStoreRecord.httpURL(contactWebsite) }
    var discordURL: URL? { contactDiscord.flatMap(ExtensionStoreRecord.httpURL) }

    /// Keiyoushi is the store this owner already selected. It is seeded once, then it is a normal row.
    static var defaultStoreURL: URL {
        ExtensionStore.indexURL
    }

    static func keiyoushi() -> ExtensionStoreRecord {
        let url = defaultStoreURL.absoluteString
        return ExtensionStoreRecord(
            indexURL: url, name: "Keiyoushi", badgeLabel: "Keiyoushi", signingKey: "",
            contactWebsite: "https://keiyoushi.github.io/", contactDiscord: nil, isLegacy: false,
            extensionListURL: nil, resolvedIndexURL: url, lastCheckedAt: nil, lastError: nil
        )
    }

    init(indexURL: String, name: String, badgeLabel: String, signingKey: String, contactWebsite: String,
         contactDiscord: String?, isLegacy: Bool, extensionListURL: String?, resolvedIndexURL: String?,
         lastCheckedAt: Date?, lastError: String?) {
        self.indexURL = indexURL
        self.name = name
        self.badgeLabel = badgeLabel
        self.signingKey = signingKey
        self.contactWebsite = contactWebsite
        self.contactDiscord = contactDiscord
        self.isLegacy = isLegacy
        self.extensionListURL = extensionListURL
        self.resolvedIndexURL = resolvedIndexURL
        self.lastCheckedAt = lastCheckedAt
        self.lastError = lastError
    }

    func applying(_ index: ExtensionIndex, resolved: URL) -> ExtensionStoreRecord {
        var copy = self
        copy.name = index.name
        copy.badgeLabel = index.badge
        copy.signingKey = index.signingKeyFingerprint
        copy.contactWebsite = index.contact.website
        copy.contactDiscord = index.contact.discord
        copy.isLegacy = false
        copy.extensionListURL = index.extensionListURL?.absoluteString
        copy.resolvedIndexURL = resolved.absoluteString
        copy.lastCheckedAt = Date()
        copy.lastError = nil
        return copy
    }

    func failed(_ message: String) -> ExtensionStoreRecord {
        var copy = self
        copy.lastError = message
        return copy
    }

    static func httpURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }
}

/// A listing and the store whose key must sign the APK.
struct ExtensionListing: Sendable, Hashable, Identifiable {
    var store: ExtensionStoreRecord
    var entry: StoreExtension

    var id: String { store.indexURL + "\u{1F}" + entry.packageName + "\u{1F}" + String(entry.versionCode) }
}

/// The extension list of one store, fetched together with its metadata.
struct FetchedExtensionStore: Sendable {
    var record: ExtensionStoreRecord
    var extensions: [StoreExtension]
}

// MARK: - Trust

struct ExtensionTrustEntry: Codable, Sendable, Hashable {
    var packageName: String
    var signer: String
    var trustedAt: Date
    /// `owner` for an explicit trust action, `priorInstall` for an extension installed before trust existed.
    var origin: String
}

enum ExtensionTrustPolicy {
    /// Exact package and signer. A new version signed with the same key stays trusted. A changed key does not.
    static func isTrusted(_ entries: [ExtensionTrustEntry], packageName: String, signer: String) -> Bool {
        guard let signer = normalized(signer) else { return false }
        return entries.contains {
            $0.packageName == packageName && normalized($0.signer) == signer
        }
    }

    static func normalized(_ signer: String) -> String? {
        let lower = signer.lowercased()
        guard lower.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil else { return nil }
        return lower
    }
}

/// Explicit package plus signer trust. The file lives in Application Support, so it survives a restart
/// and a signed reinstall. A corrupted file throws; it is never replaced with an empty trust set silently.
@MainActor
enum YKExtensionTrust {
    static let schemaVersion = 1
    static let fileName = "extension-trust.json"

    static func fileURL(paths: AppPaths) -> URL {
        paths.root.appendingPathComponent(fileName)
    }

    static func entries(paths: AppPaths) throws -> [ExtensionTrustEntry] {
        try file(paths).load() ?? []
    }

    static func isTrusted(packageName: String, signer: String, paths: AppPaths) throws -> Bool {
        ExtensionTrustPolicy.isTrusted(try entries(paths: paths), packageName: packageName, signer: signer)
    }

    static func trust(packageName: String, signer: String, paths: AppPaths) throws {
        guard let signer = ExtensionTrustPolicy.normalized(signer) else {
            throw ExtensionIndexError.malformed("The signer is not a SHA-256 fingerprint.")
        }
        var current = try entries(paths: paths).filter { $0.packageName != packageName }
        current.append(ExtensionTrustEntry(
            packageName: packageName, signer: signer, trustedAt: Date(), origin: "owner"))
        try save(current, paths: paths)
        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
    }

    static func revoke(packageName: String, paths: AppPaths) throws {
        let current = try entries(paths: paths)
        let next = current.filter { $0.packageName != packageName }
        guard next.count != current.count else { return }
        try save(next, paths: paths)
        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
    }

    static func revokeAll(paths: AppPaths) throws {
        let current = try entries(paths: paths)
        guard !current.isEmpty else { return }
        try save([], paths: paths)
        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
    }

    /// Extensions installed before this build had no explicit trust record. Keep them working once,
    /// and only when no trust file exists yet. Every later signer change needs an explicit action.
    static func migratePriorInstalls(_ installed: [InstalledExtension], paths: AppPaths) throws {
        let fileURL = fileURL(paths: paths)
        guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let existingPackages = Set(try entries(paths: paths).map(\.packageName))
        let entries = installed.compactMap { extensionItem -> ExtensionTrustEntry? in
            guard !existingPackages.contains(extensionItem.packageName),
                  let signer = ExtensionTrustPolicy.normalized(extensionItem.signer) else { return nil }
            return ExtensionTrustEntry(packageName: extensionItem.packageName, signer: signer,
                                       trustedAt: Date(), origin: "priorInstall")
        }
        guard !entries.isEmpty else { return }
        try save(entries, paths: paths)
    }

    private static func save(_ entries: [ExtensionTrustEntry], paths: AppPaths) throws {
        try file(paths).save(entries)
    }

    private static func file(_ paths: AppPaths) -> JSONFile<[ExtensionTrustEntry]> {
        JSONFile(url: fileURL(paths: paths), schemaVersion: schemaVersion)
    }
}

// MARK: - Store records file

struct ExtensionStoreRegistry: Sendable {
    let file: JSONFile<[ExtensionStoreRecord]>

    init(root: URL) {
        file = JSONFile(url: root.appendingPathComponent(ExtensionStoreRecord.fileName),
                        schemaVersion: ExtensionStoreRecord.schemaVersion)
    }

    /// Reads the saved records. An absent file seeds Keiyoushi once and stores it, so its removal sticks.
    func loadOrSeed() throws -> [ExtensionStoreRecord] {
        if let saved = try file.load() { return saved }
        let seeded = [ExtensionStoreRecord.keiyoushi()]
        try save(seeded)
        return seeded
    }

    func save(_ records: [ExtensionStoreRecord]) throws {
        try file.save(records)
    }

    /// Adds a store or replaces the record at the same index URL. Backup restore and the store
    /// screen both use this one write path. The index URL stays the identity.
    func upsert(_ record: ExtensionStoreRecord) throws -> [ExtensionStoreRecord] {
        guard ExtensionStoreRecord.httpURL(record.indexURL) != nil,
              !record.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ExtensionStoreError.badURL(record.indexURL)
        }
        var cleaned = record
        if !cleaned.signingKey.isEmpty {
            guard let signer = ExtensionTrustPolicy.normalized(cleaned.signingKey) else {
                throw ExtensionStoreError.badURL("The signing key is not a SHA-256 fingerprint.")
            }
            cleaned.signingKey = signer
        }
        var records = try loadOrSeed()
        if let index = records.firstIndex(where: { $0.indexURL == cleaned.indexURL }) {
            records[index] = cleaned
        } else {
            records.append(cleaned)
        }
        try save(records)
        return records
    }

    func remove(indexURL: String) throws -> [ExtensionStoreRecord] {
        var records = try loadOrSeed()
        records.removeAll { $0.indexURL == indexURL }
        try save(records)
        return records
    }
}

// MARK: - Store client

enum ExtensionStore {
    static let indexURL = URL(string: "https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb")!
    private static let userAgent = "Youshiki/1"

    /// Keiyoushi's index, for callers that only need the default store.
    static func fetch() async throws -> ExtensionIndex {
        let fetched = try await fetchStore(indexURL)
        return ExtensionIndex(
            name: fetched.record.name,
            badge: fetched.record.badgeLabel,
            signingKeyFingerprint: fetched.record.signingKey,
            contact: ExtensionIndex.Contact(website: fetched.record.contactWebsite,
                                            discord: fetched.record.contactDiscord),
            extensionListURL: fetched.record.extensionListURL.flatMap(URL.init(string:)),
            extensions: fetched.extensions
        )
    }

    /// Fetches and inspects one store. No code loads here.
    static func fetchStore(_ url: URL) async throws -> FetchedExtensionStore {
        let raw = try await fetchDocument(url)
        let document = raw.starts(with: [0x1f, 0x8b]) ? try ExtensionIndex.gunzip(raw) : raw
        guard !document.isEmpty else { throw ExtensionStoreError.emptyResponse }

        if isJSON(document), let legacy = try? ExtensionIndex.legacyDescriptor(document) {
            if let indexV2 = legacy.indexV2 {
                let modernRaw = try await fetchDocument(indexV2)
                let modernDocument = modernRaw.starts(with: [0x1f, 0x8b])
                    ? try ExtensionIndex.gunzip(modernRaw) : modernRaw
                let index = try ExtensionIndex.decode(modernDocument)
                var record = seedRecord(indexURL: url)
                record = record.applying(index, resolved: indexV2)
                let extensions = try await listedExtensions(index: index, record: record)
                return FetchedExtensionStore(record: record, extensions: extensions)
            }
            var record = seedRecord(indexURL: url)
            record.name = legacy.name
            record.badgeLabel = legacy.badge
            record.contactWebsite = legacy.website
            record.signingKey = legacy.signingKey
            record.isLegacy = true
            record.lastCheckedAt = Date()
            record.lastError = nil
            record.resolvedIndexURL = url.absoluteString
            let extensions = try await legacyExtensions(record: record)
            return FetchedExtensionStore(record: record, extensions: extensions)
        }

        let index = try ExtensionIndex.decode(document)
        var record = seedRecord(indexURL: url)
        record = record.applying(index, resolved: url)
        let extensions = try await listedExtensions(index: index, record: record)
        return FetchedExtensionStore(record: record, extensions: extensions)
    }

    /// Refreshes the listings for a saved record. The last good metadata stays when this throws.
    static func listings(for record: ExtensionStoreRecord) async throws -> [StoreExtension] {
        if record.isLegacy {
            return try await legacyExtensions(record: record)
        }
        guard let url = record.resolvedURL else { throw ExtensionStoreError.badURL(record.indexURL) }
        let raw = try await fetchDocument(url)
        let document = raw.starts(with: [0x1f, 0x8b]) ? try ExtensionIndex.gunzip(raw) : raw
        let index = try ExtensionIndex.decode(document)
        return try await listedExtensions(index: index, record: record)
    }

    static func fetchDocument(_ url: URL) async throws -> Data {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else {
            throw ExtensionStoreError.badURL(url.absoluteString)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData,
                                 timeoutInterval: YoushikiPolicy.readTimeout)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw ExtensionStoreError.notHTTP }
        guard (200..<300).contains(http.statusCode) else {
            throw ExtensionStoreError.badStatus(http.statusCode)
        }
        if let finalURL = http.url {
            let finalScheme = finalURL.scheme?.lowercased()
            guard finalScheme == "https" || finalScheme == "http" else {
                throw ExtensionStoreError.notHTTP
            }
            if scheme == "https", finalScheme != "https" {
                throw ExtensionStoreError.notHTTP
            }
        }
        var data = Data()
        data.reserveCapacity(min(http.expectedContentLength > 0 ? Int(http.expectedContentLength) : 65_536,
                                 ExtensionIndexLimits.bytes))
        for try await byte in bytes {
            data.append(byte)
            guard data.count <= ExtensionIndexLimits.bytes else { throw ExtensionStoreError.tooLarge }
        }
        guard !data.isEmpty else { throw ExtensionStoreError.emptyResponse }
        return data
    }

    private static func listedExtensions(index: ExtensionIndex,
                                         record: ExtensionStoreRecord) async throws -> [StoreExtension] {
        guard let listURL = index.extensionListURL else { return index.extensions }
        let raw = try await fetchDocument(listURL)
        return try ExtensionIndex.decodeExtensionList(raw)
    }

    /// Legacy `index.min.json` beside `repo.json`. APK and icon paths are relative to that base.
    private static func legacyExtensions(record: ExtensionStoreRecord) async throws -> [StoreExtension] {
        guard let base = record.resolvedURL ?? record.url else {
            throw ExtensionStoreError.badURL(record.indexURL)
        }
        let text = base.absoluteString.hasSuffix("/repo.json")
            ? String(base.absoluteString.dropLast("/repo.json".count))
            : base.absoluteString
        guard var components = URLComponents(string: text) else {
            throw ExtensionStoreError.badURL(text)
        }
        components.path += "/index.min.json"
        guard let listURL = components.url else { throw ExtensionStoreError.badURL(text) }
        let raw = try await fetchDocument(listURL)
        return try ExtensionIndex.decodeLegacyExtensions(raw, baseURL: base.deletingLastPathComponent())
    }

    private static func seedRecord(indexURL: URL) -> ExtensionStoreRecord {
        ExtensionStoreRecord(
            indexURL: indexURL.absoluteString, name: indexURL.host ?? "Extension store", badgeLabel: "",
            signingKey: "", contactWebsite: "", contactDiscord: nil, isLegacy: false,
            extensionListURL: nil, resolvedIndexURL: indexURL.absoluteString,
            lastCheckedAt: nil, lastError: nil
        )
    }

    private static func isJSON(_ data: Data) -> Bool {
        data.first { ![0x20, 0x09, 0x0a, 0x0d].contains($0) } == UInt8(ascii: "{")
    }
}

// MARK: - Installed extensions

enum ExtensionStatus: Sendable, Hashable {
    case active
    case untrusted
    case unsigned
    case filtered
    case unsupportedLibrary(String)
    case failed(String)

    var label: String? {
        switch self {
        case .active: nil
        case .untrusted: "Untrusted"
        case .unsigned: "Unsigned"
        case .filtered: "Filtered"
        case .unsupportedLibrary(let version): "Library \(version) unsupported"
        case .failed: "Error"
        }
    }

    var isActive: Bool {
        if case .active = self { return true }
        return false
    }
}

struct InstalledExtension: Sendable, Hashable, Identifiable {
    struct Source: Sendable, Hashable {
        var index: Int
        var name: String
        var language: String
        var baseURL: String
        var supportsLatest: Bool

        func sourceID(packageName: String) -> String { "\(packageName)#\(index)" }
    }

    var packageName: String
    var versionName: String
    var versionCode: Int64
    var libraryVersion: String?
    var signer: String
    var factory: String?
    var apkPath: String
    var jarPath: String
    var apkSHA256: String
    var sources: [Source]

    var id: String { packageName }
    var libraryVersionValue: Double? { libraryVersion.flatMap(Double.init) }
    var languageLabel: String { StoreExtension.languageLabel(sources.map(\.language)) }

    var libraryVersionSupported: Bool {
        guard let value = libraryVersionValue else { return false }
        return YoushikiPolicy.supportedLibraryVersions.contains(value)
    }

    func status(trust: [ExtensionTrustEntry], root: URL?) -> ExtensionStatus {
        guard !signer.isEmpty else { return .unsigned }
        guard libraryVersionSupported else { return .unsupportedLibrary(libraryVersion ?? "unknown") }
        guard ExtensionTrustPolicy.isTrusted(trust, packageName: packageName, signer: signer) else {
            return .untrusted
        }
        if let root {
            let apk = root.appendingPathComponent(apkPath)
            let jar = root.appendingPathComponent(jarPath)
            if !FileManager.default.fileExists(atPath: apk.path)
                || !FileManager.default.fileExists(atPath: jar.path) {
                return .failed("The extension files are missing. Remove and install it again.")
            }
        }
        return .active
    }

    func listing(in listings: [ExtensionListing]) -> ExtensionListing? {
        listings.filter { $0.entry.packageName == packageName }.max { left, right in
            left.entry.versionCode < right.entry.versionCode
        }
    }

    func displayName(in listings: [ExtensionListing]) -> String {
        listing(in: listings)?.entry.name ?? packageName
    }

    func store(in listings: [ExtensionListing], stores: [ExtensionStoreRecord]) -> ExtensionStoreRecord? {
        if let keyed = listings.first(where: {
            $0.entry.packageName == packageName
                && $0.store.signingKey.caseInsensitiveCompare(signer) == .orderedSame
        })?.store {
            return keyed
        }
        return stores.first { $0.signingKey.caseInsensitiveCompare(signer) == .orderedSame }
    }
}

struct ExtensionInspection: Sendable, Hashable {
    var packageName: String
    var name: String
    var versionName: String
    var versionCode: Int64
    var libraryVersion: String
    var signer: String
    var warning: StoreExtension.Warning
    var apkSHA256: String

    var libraryVersionSupported: Bool {
        guard let value = Double(libraryVersion) else { return false }
        return YoushikiPolicy.supportedLibraryVersions.contains(value)
    }
}

enum ExtensionPayloadError: LocalizedError {
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .malformed(let detail): "The engine returned bad extension data. \(detail)"
        }
    }
}

/// Decodes the engine JSON shapes without trusting the payload.
enum ExtensionPayload {
    static func installedList(from payload: [String: Any]) throws -> [InstalledExtension] {
        guard let raw = payload["extensions"] as? [[String: Any]] else {
            throw ExtensionPayloadError.malformed("The extensions array is missing.")
        }
        guard raw.count <= YoushikiPolicy.maximumExtensionCount else {
            throw ExtensionPayloadError.malformed("More than \(YoushikiPolicy.maximumExtensionCount) extensions.")
        }
        return try raw.map(installed(from:))
    }

    static func installed(from object: [String: Any]) throws -> InstalledExtension {
        let packageName = try text(object["package"], field: "package")
        guard packageName.range(of: #"^[A-Za-z0-9._]+$"#, options: .regularExpression) != nil else {
            throw ExtensionPayloadError.malformed("Invalid package name.")
        }
        let sources = try (object["sources"] as? [[String: Any]] ?? []).map { raw -> InstalledExtension.Source in
            let index = (raw["index"] as? NSNumber)?.intValue ?? -1
            guard index >= 0, index <= ExtensionIndexLimits.sources else {
                throw ExtensionPayloadError.malformed("A source has a bad index.")
            }
            return InstalledExtension.Source(
                index: index,
                name: try text(raw["name"], field: "source.name"),
                language: raw["lang"] as? String ?? "",
                baseURL: raw["baseUrl"] as? String ?? "",
                supportsLatest: raw["supportsLatest"] as? Bool ?? false
            )
        }
        guard sources.count <= ExtensionIndexLimits.sources else {
            throw ExtensionPayloadError.malformed("Too many sources.")
        }
        return InstalledExtension(
            packageName: packageName,
            versionName: object["versionName"] as? String ?? "",
            versionCode: int64(object["versionCode"]),
            libraryVersion: (object["libVersion"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            signer: try signer(object["signer"]),
            factory: object["factory"] as? String,
            apkPath: object["apk"] as? String ?? "",
            jarPath: object["jar"] as? String ?? "",
            apkSHA256: object["apkSha256"] as? String ?? "",
            sources: sources
        )
    }

    static func inspection(from payload: [String: Any]) throws -> ExtensionInspection {
        let warning: StoreExtension.Warning
        switch String(describing: payload["contentWarning"] ?? "") {
        case "2", "MIXED": warning = .mixed
        case "3", "NSFW": warning = .nsfw
        default: warning = .safe
        }
        let sha = payload["apkSha256"] as? String ?? ""
        guard sha.range(of: #"^[0-9a-fA-F]{64}$"#, options: .regularExpression) != nil else {
            throw ExtensionPayloadError.malformed("The APK SHA-256 is missing.")
        }
        return ExtensionInspection(
            packageName: try text(payload["package"], field: "package"),
            name: payload["name"] as? String ?? "",
            versionName: payload["versionName"] as? String ?? "",
            versionCode: int64(payload["versionCode"]),
            libraryVersion: payload["libraryVersion"] as? String ?? "",
            signer: try signer(payload["signer"]),
            warning: warning,
            apkSHA256: sha.lowercased()
        )
    }

    private static func text(_ value: Any?, field: String) throws -> String {
        guard let text = value as? String, !text.isEmpty, text.utf8.count <= ExtensionIndexLimits.textBytes else {
            throw ExtensionPayloadError.malformed("\(field) is missing or too long.")
        }
        return text
    }

    private static func signer(_ value: Any?) throws -> String {
        guard let raw = value as? String, let signer = ExtensionTrustPolicy.normalized(raw) else {
            throw ExtensionPayloadError.malformed("The signer is not a SHA-256 fingerprint.")
        }
        return signer
    }

    private static func int64(_ value: Any?) -> Int64 {
        (value as? NSNumber)?.int64Value ?? 0
    }
}

// MARK: - Update and search rules

enum ExtensionUpdatePolicy {
    /// Updates come only from a store whose key matches the installed signer.
    static func listing(for installed: InstalledExtension, in listings: [ExtensionListing]) -> ExtensionListing? {
        let matching = listings.filter {
            $0.entry.packageName == installed.packageName
                && $0.store.signingKey.caseInsensitiveCompare(installed.signer) == .orderedSame
        }
        guard var best = matching.first else { return nil }
        for candidate in matching.dropFirst() where isNewer(candidate.entry, than: best.entry) {
            best = candidate
        }
        return best
    }

    static func update(for installed: InstalledExtension, in listings: [ExtensionListing]) -> ExtensionListing? {
        guard let listing = listing(for: installed, in: listings) else { return nil }
        let newerCode = listing.entry.versionCode > installed.versionCode
        let newerLibrary = (listing.entry.libraryVersionValue ?? 0) > (installed.libraryVersionValue ?? 0)
        return newerCode || newerLibrary ? listing : nil
    }

    private static func isNewer(_ left: StoreExtension, than right: StoreExtension) -> Bool {
        if left.versionCode != right.versionCode { return left.versionCode > right.versionCode }
        return (left.libraryVersionValue ?? 0) > (right.libraryVersionValue ?? 0)
    }
}

/// Mihon's comma query: every comma-separated term can match the name, a source name, a source URL,
/// or a source id. The terms are ORed.
struct ExtensionQuery: Sendable {
    let terms: [String]

    init(_ raw: String) {
        terms = raw.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var isEmpty: Bool { terms.isEmpty }

    func matches(name: String, sourceNames: [String], sourceURLs: [String], sourceIDs: [String]) -> Bool {
        guard !terms.isEmpty else { return true }
        let numericIDs = sourceIDs.compactMap(Int64.init)
        return terms.contains { term in
            if name.range(of: term, options: .caseInsensitive) != nil { return true }
            if sourceNames.contains(where: { $0.range(of: term, options: .caseInsensitive) != nil }) {
                return true
            }
            if sourceURLs.contains(where: { $0.range(of: term, options: .caseInsensitive) != nil }) {
                return true
            }
            if let id = Int64(term), numericIDs.contains(id) { return true }
            return false
        }
    }
}
