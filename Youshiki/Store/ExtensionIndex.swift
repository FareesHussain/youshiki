import Foundation
import zlib

/// One extension listed by an extension store.
struct StoreExtension: Sendable, Hashable, Identifiable {
    enum Warning: Int, Codable, Sendable, CaseIterable {
        case safe = 1
        case mixed = 2
        case nsfw = 3

        /// A short pill label. A safe extension needs no label.
        var label: String? {
            switch self {
            case .safe: nil
            case .mixed: "Mixed"
            case .nsfw: "18+"
            }
        }
    }

    struct Source: Sendable, Hashable {
        var id: String
        var name: String
        var language: String
        var homeURL: String
    }

    var name: String
    var packageName: String
    /// Extension library version the APK was built against, for example `1.6`.
    var libraryVersion: String
    var versionName: String
    var versionCode: Int64
    var warning: Warning
    var apkURL: URL?
    var iconURL: URL?
    var sources: [Source]

    var id: String { packageName }

    var libraryVersionValue: Double? { Double(libraryVersion) }

    var languageLabel: String { StoreExtension.languageLabel(sources.map(\.language)) }

    /// `en`, `all`, or the uppercased code when the system has no name.
    static func languageLabel(_ languages: [String]) -> String {
        let codes = Set(languages.filter { !$0.isEmpty })
        if codes.isEmpty { return "" }
        if codes.count > 1 { return "All" }
        let code = codes.first!
        if code == "all" { return "All" }
        return Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code.uppercased()
    }
}

/// The decoded store index (`index.pb`, a gzip protobuf message, or its JSON form).
struct ExtensionIndex: Sendable {
    struct Contact: Sendable, Hashable {
        var website: String
        var discord: String?
    }

    var name: String
    var badge: String
    /// SHA-256 of the store signing certificate, lowercase hex.
    var signingKeyFingerprint: String
    var contact: Contact
    var extensionListURL: URL?
    var extensions: [StoreExtension]
}

enum ExtensionIndexError: LocalizedError {
    case gzip(String)
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .gzip(let detail): "Cannot decompress the store index. \(detail)"
        case .malformed(let detail): "Cannot read the store index. \(detail)"
        }
    }
}

enum ExtensionIndexLimits {
    static let bytes = YoushikiPolicy.engineResponseLimitBytes
    static let fields = 100_000
    static let extensions = 5_000
    static let sources = 500
    static let textBytes = 2_048
}

extension ExtensionIndex {
    /// Parses the Keiyoushi `index.pb` payload. The file is a gzip stream or JSON object that
    /// holds a protobuf message. Every bound throws instead of truncating silently.
    static func decode(_ data: Data) throws -> ExtensionIndex {
        guard !data.isEmpty else { throw ExtensionIndexError.malformed("The response is empty.") }
        guard data.count <= ExtensionIndexLimits.bytes else {
            throw ExtensionIndexError.malformed("The response is larger than \(ExtensionIndexLimits.bytes) bytes.")
        }
        let message = data.starts(with: [0x1f, 0x8b]) ? try gunzip(data) : data
        guard message.count <= ExtensionIndexLimits.bytes else {
            throw ExtensionIndexError.malformed("The index is larger than \(ExtensionIndexLimits.bytes) bytes.")
        }
        if firstNonSpace(message) == UInt8(ascii: "{") {
            return try decodeJSON(message)
        }
        return try decodeProto(message)
    }

    /// Parses a separate extension list document (`{ "extensions": [...] }` or a protobuf list).
    static func decodeExtensionList(_ data: Data) throws -> [StoreExtension] {
        guard !data.isEmpty else { throw ExtensionIndexError.malformed("The extension list is empty.") }
        guard data.count <= ExtensionIndexLimits.bytes else {
            throw ExtensionIndexError.malformed("The extension list is too large.")
        }
        let message = data.starts(with: [0x1f, 0x8b]) ? try gunzip(data) : data
        if firstNonSpace(message) == UInt8(ascii: "{") {
            let list = try JSONDecoder().decode(JSONExtensionList.self, from: message)
            return try list.extensions.map { try $0.storeExtension() }
        }
        let entries = try ProtobufReader(message).fields()[1] ?? []
        return try entries.map { try storeExtension(fromProto: try ProtobufReader($0.data).fields()) }
    }

    /// A legacy JSON repo descriptor (`repo.json`). `indexV2` points to a modern store index.
    static func legacyDescriptor(_ data: Data) throws -> (name: String, badge: String, website: String,
                                                        signingKey: String, indexV2: URL?)? {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let meta = root["meta"] as? [String: Any] else { return nil }
        let name = try requiredText(meta["name"] as? String, field: "meta.name")
        let website = try boundedText(meta["website"] as? String, field: "meta.website", required: true) ?? ""
        let key = try requiredText(meta["signingKeyFingerprint"] as? String, field: "meta.signingKeyFingerprint")
        let badge = (try boundedText(meta["shortName"] as? String, field: "meta.shortName", required: false)) ?? name
        let indexV2 = try httpURL(root["index_v2"] as? String, field: "index_v2")
        return (name, badge, website, try normalizedSigner(key), indexV2)
    }

    /// Legacy `index.min.json`: an array of extensions relative to the repository base URL.
    static func decodeLegacyExtensions(_ data: Data, baseURL: URL) throws -> [StoreExtension] {
        guard !data.isEmpty, data.count <= ExtensionIndexLimits.bytes else {
            throw ExtensionIndexError.malformed("The legacy extension list is empty or too large.")
        }
        let entries = try JSONDecoder().decode([JSONLegacyExtension].self, from: data)
        guard entries.count <= ExtensionIndexLimits.extensions else {
            throw ExtensionIndexError.malformed("More than \(ExtensionIndexLimits.extensions) extensions.")
        }
        return try entries.map { try $0.storeExtension(baseURL: baseURL) }
    }

    /// Inflates a gzip stream with a hard output cap. `windowBits` 47 accepts gzip and zlib wrappers.
    static func gunzip(_ data: Data) throws -> Data {
        var stream = z_stream()
        guard inflateInit2_(&stream, 15 + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ExtensionIndexError.gzip("The decompressor did not start.")
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        output.reserveCapacity(min(data.count * 8, ExtensionIndexLimits.bytes))
        let chunk = 1 << 16
        var buffer = [UInt8](repeating: 0, count: chunk)
        var status = Z_OK
        try data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: Bytef.self).baseAddress else {
                throw ExtensionIndexError.gzip("The response is empty.")
            }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(raw.count)
            while status != Z_STREAM_END {
                let before = stream.avail_in
                let produced = try buffer.withUnsafeMutableBufferPointer { out -> Int in
                    stream.next_out = out.baseAddress
                    stream.avail_out = uInt(chunk)
                    status = inflate(&stream, Z_NO_FLUSH)
                    guard status == Z_OK || status == Z_STREAM_END else {
                        throw ExtensionIndexError.gzip("The stream is corrupt (\(status)).")
                    }
                    return chunk - Int(stream.avail_out)
                }
                if produced > 0 {
                    guard output.count <= ExtensionIndexLimits.bytes - produced else {
                        throw ExtensionIndexError.gzip("The index expands past \(ExtensionIndexLimits.bytes) bytes.")
                    }
                    output.append(buffer, count: produced)
                }
                if status != Z_STREAM_END, produced == 0, before == stream.avail_in {
                    throw ExtensionIndexError.gzip("The stream stopped early.")
                }
            }
            guard stream.avail_in == 0 else {
                throw ExtensionIndexError.gzip("The stream has trailing data.")
            }
        }
        guard !output.isEmpty else { throw ExtensionIndexError.gzip("The stream holds no data.") }
        return output
    }

    // MARK: Protobuf

    private static func decodeProto(_ message: Data) throws -> ExtensionIndex {
        let top = try ProtobufReader(message).fields()
        let contactFields = try top[4]?.first.map { try ProtobufReader($0.data).fields() } ?? [:]
        let contact = Contact(
            website: try boundedText(contactFields[1]?.first?.text, field: "contact.website", required: false) ?? "",
            discord: try boundedText(contactFields[2]?.first?.text, field: "contact.discord", required: false)
        )
        let entries = try top[101]?.first.map { try ProtobufReader($0.data).fields()[1] ?? [] } ?? []
        guard entries.count <= ExtensionIndexLimits.extensions else {
            throw ExtensionIndexError.malformed("More than \(ExtensionIndexLimits.extensions) extensions.")
        }
        let extensions = try entries.map { try storeExtension(fromProto: try ProtobufReader($0.data).fields()) }
        let name = try requiredText(top[1]?.first?.text, field: "name")
        let badge = try boundedText(top[2]?.first?.text, field: "badge", required: false) ?? name
        let signer = try requiredSigner(top[3]?.first?.text)
        return ExtensionIndex(
            name: name,
            badge: badge,
            signingKeyFingerprint: signer,
            contact: contact,
            extensionListURL: try httpURL(top[102]?.first?.text, field: "extensionListUrl"),
            extensions: extensions
        )
    }

    private static func storeExtension(fromProto fields: [Int: [ProtobufField]]) throws -> StoreExtension {
        let resources = try fields[3]?.first.map { try ProtobufReader($0.data).fields() } ?? [:]
        let sources = try (fields[8] ?? []).map { raw -> StoreExtension.Source in
            let source = try ProtobufReader(raw.data).fields()
            guard let id = source[1]?.first?.integer, id >= 0 else {
                throw ExtensionIndexError.malformed("A source has no id.")
            }
            return StoreExtension.Source(
                id: String(id),
                name: try requiredText(source[2]?.first?.text, field: "source.name"),
                language: try boundedText(source[3]?.first?.text, field: "source.language", required: false) ?? "",
                homeURL: try boundedText(source[4]?.first?.text, field: "source.homeUrl", required: false) ?? ""
            )
        }
        try validateSources(sources)
        let warningValue = fields[7]?.first?.integer ?? 1
        return try validated(
            name: requiredText(fields[1]?.first?.text, field: "extension.name"),
            packageName: requiredText(fields[2]?.first?.text, field: "extension.packageName"),
            libraryVersion: requiredText(fields[4]?.first?.text, field: "extension.extensionLib"),
            versionName: requiredText(fields[6]?.first?.text, field: "extension.versionName"),
            versionCode: fields[5]?.first?.integer ?? 0,
            warning: StoreExtension.Warning(rawValue: Int(warningValue)) ?? .safe,
            apkURL: httpURL(resources[1]?.first?.text, field: "extension.resources.apkUrl"),
            iconURL: httpURL(resources[2]?.first?.text, field: "extension.resources.iconUrl"),
            sources: sources
        )
    }

    // MARK: JSON

    private static func decodeJSON(_ message: Data) throws -> ExtensionIndex {
        let store: JSONStore
        do {
            store = try JSONDecoder().decode(JSONStore.self, from: message)
        } catch let error as ExtensionIndexError {
            throw error
        } catch {
            throw ExtensionIndexError.malformed("The JSON is not a store index. \(error.localizedDescription)")
        }
        let name = try requiredText(store.name?.value, field: "name")
        let signer = try requiredSigner(store.signingKey?.value)
        let extensions = try store.extensionList?.extensions.map { try $0.storeExtension() } ?? []
        guard extensions.count <= ExtensionIndexLimits.extensions else {
            throw ExtensionIndexError.malformed("More than \(ExtensionIndexLimits.extensions) extensions.")
        }
        return ExtensionIndex(
            name: name,
            badge: try boundedText(store.badgeLabel?.value, field: "badgeLabel", required: false) ?? name,
            signingKeyFingerprint: signer,
            contact: Contact(
                website: try boundedText(store.contact?.website?.value, field: "contact.website", required: false) ?? "",
                discord: try boundedText(store.contact?.discord?.value, field: "contact.discord", required: false)
            ),
            extensionListURL: try httpURL(store.extensionListUrl?.value, field: "extensionListUrl"),
            extensions: extensions
        )
    }

    // MARK: Validation

    fileprivate static func validated(name: String?, packageName: String?, libraryVersion: String?,
                                  versionName: String?, versionCode: Int64, warning: StoreExtension.Warning,
                                  apkURL: URL?, iconURL: URL?, sources: [StoreExtension.Source]) throws -> StoreExtension {
        let name = try requiredText(name, field: "extension.name")
        let packageName = try requiredText(packageName, field: "extension.packageName")
        guard packageName.range(of: #"^[A-Za-z0-9._]+$"#, options: .regularExpression) != nil else {
            throw ExtensionIndexError.malformed("Invalid package name: \(packageName)")
        }
        let libraryVersion = try requiredText(libraryVersion, field: "extension.extensionLib")
        guard Double(libraryVersion) != nil else {
            throw ExtensionIndexError.malformed("Extension \(packageName) has a bad library version.")
        }
        let versionName = try requiredText(versionName, field: "extension.versionName")
        guard versionCode > 0 else {
            throw ExtensionIndexError.malformed("Extension \(packageName) has no version code.")
        }
        guard let apkURL else {
            throw ExtensionIndexError.malformed("Extension \(packageName) has no APK URL.")
        }
        return StoreExtension(
            name: name, packageName: packageName, libraryVersion: libraryVersion, versionName: versionName,
            versionCode: versionCode, warning: warning, apkURL: apkURL, iconURL: iconURL, sources: sources
        )
    }

    private static func validateSources(_ sources: [StoreExtension.Source]) throws {
        guard sources.count <= ExtensionIndexLimits.sources else {
            throw ExtensionIndexError.malformed("An extension has more than \(ExtensionIndexLimits.sources) sources.")
        }
    }

    fileprivate static func requiredText(_ value: String?, field: String) throws -> String {
        guard let text = try boundedText(value, field: field, required: true) else {
            throw ExtensionIndexError.malformed("\(field) is missing.")
        }
        return text
    }

    fileprivate static func boundedText(_ value: String?, field: String, required: Bool) throws -> String? {
        guard let value else { return nil }
        guard value.utf8.count <= ExtensionIndexLimits.textBytes else {
            throw ExtensionIndexError.malformed("\(field) is too long.")
        }
        if required, value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ExtensionIndexError.malformed("\(field) is empty.")
        }
        return value
    }

    private static func requiredSigner(_ value: String?) throws -> String {
        try normalizedSigner(requiredText(value, field: "signingKey"))
    }

    fileprivate static func normalizedSigner(_ value: String) throws -> String {
        let signer = value.lowercased()
        guard signer.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil else {
            throw ExtensionIndexError.malformed("The store signing key is not a SHA-256 fingerprint.")
        }
        return signer
    }

    fileprivate static func httpURL(_ value: String?, field: String) throws -> URL? {
        guard let value, !value.isEmpty else { return nil }
        guard value.utf8.count <= ExtensionIndexLimits.textBytes,
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else {
            throw ExtensionIndexError.malformed("\(field) is not an HTTP URL.")
        }
        return url
    }

    private static func firstNonSpace(_ data: Data) -> UInt8? {
        data.first { ![0x20, 0x09, 0x0a, 0x0d].contains($0) }
    }
}

// MARK: - JSON shapes

private struct JSONText: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            value = text
        } else if let number = try? container.decode(Int64.self) {
            value = String(number)
        } else {
            throw ExtensionIndexError.malformed("A text field is not text or a number.")
        }
    }
}

private struct JSONWarning: Decodable {
    let warning: StoreExtension.Warning

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            warning = StoreExtension.Warning(rawValue: number) ?? .safe
        } else if let text = try? container.decode(String.self) {
            switch text.uppercased() {
            case "MIXED", "CONTENT_WARNING_MIXED": warning = .mixed
            case "NSFW", "CONTENT_WARNING_NSFW": warning = .nsfw
            default: warning = .safe
            }
        } else {
            warning = .safe
        }
    }
}

private struct JSONStore: Decodable {
    struct Contact: Decodable {
        let website: JSONText?
        let discord: JSONText?
    }

    let name: JSONText?
    let badgeLabel: JSONText?
    let signingKey: JSONText?
    let contact: Contact?
    let extensionList: JSONExtensionList?
    let extensionListUrl: JSONText?
}

private struct JSONExtensionList: Decodable {
    let extensions: [JSONExtension]
}

private struct JSONExtension: Decodable {
    struct Resources: Decodable {
        let apkUrl: JSONText?
        let iconUrl: JSONText?
    }

    struct Source: Decodable {
        let id: JSONText?
        let name: JSONText?
        let language: JSONText?
        let homeUrl: JSONText?
    }

    let name: JSONText?
    let packageName: JSONText?
    let resources: Resources?
    let extensionLib: JSONText?
    let versionCode: Int64?
    let versionName: JSONText?
    let contentWarning: JSONWarning?
    let sources: [Source]?

    func storeExtension() throws -> StoreExtension {
        let sources = try (sources ?? []).map { source -> StoreExtension.Source in
            let id = Int64(source.id?.value ?? "0") ?? 0
            guard id >= 0 else { throw ExtensionIndexError.malformed("A source has a bad id.") }
            return StoreExtension.Source(
                id: String(id),
                name: try ExtensionIndex.requiredText(source.name?.value, field: "source.name"),
                language: try ExtensionIndex.boundedText(source.language?.value, field: "source.language",
                                                         required: false) ?? "",
                homeURL: try ExtensionIndex.boundedText(source.homeUrl?.value, field: "source.homeUrl",
                                                        required: false) ?? ""
            )
        }
        guard sources.count <= ExtensionIndexLimits.sources else {
            throw ExtensionIndexError.malformed("An extension has too many sources.")
        }
        return try ExtensionIndex.validated(
            name: name?.value,
            packageName: packageName?.value,
            libraryVersion: extensionLib?.value,
            versionName: versionName?.value,
            versionCode: versionCode ?? 0,
            warning: contentWarning?.warning ?? .safe,
            apkURL: ExtensionIndex.httpURL(resources?.apkUrl?.value, field: "extension.resources.apkUrl"),
            iconURL: ExtensionIndex.httpURL(resources?.iconUrl?.value, field: "extension.resources.iconUrl"),
            sources: sources
        )
    }
}

private struct JSONLegacyExtension: Decodable {
    struct Source: Decodable {
        let id: Int64?
        let lang: String?
        let name: String?
        let baseUrl: String?
    }

    let name: String
    let pkg: String
    let apk: String
    let lang: String?
    let code: Int64
    let version: String
    let nsfw: Int?
    let sources: [Source]?

    func storeExtension(baseURL: URL) throws -> StoreExtension {
        guard let apkURL = URL(string: baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            + "/apk/" + apk) else {
            throw ExtensionIndexError.malformed("A legacy extension has a bad APK name.")
        }
        guard let iconURL = URL(string: baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            + "/icon/" + pkg + ".png") else {
            throw ExtensionIndexError.malformed("A legacy extension has a bad icon name.")
        }
        let library = version.contains(".") ? String(version[..<version.lastIndex(of: ".")!]) : version
        let mapped = try (sources ?? []).map { source in
            StoreExtension.Source(
                id: String(source.id ?? 0),
                name: try ExtensionIndex.requiredText(source.name, field: "source.name"),
                language: source.lang ?? "",
                homeURL: source.baseUrl ?? ""
            )
        }
        let effective = mapped.isEmpty
            ? [StoreExtension.Source(id: "0", name: name, language: lang ?? "", homeURL: "")]
            : mapped
        let displayName = name.hasPrefix("Tachiyomi: ")
            ? String(name.dropFirst("Tachiyomi: ".count))
            : name
        return try ExtensionIndex.validated(
            name: displayName,
            packageName: pkg,
            libraryVersion: library,
            versionName: version,
            versionCode: code,
            warning: nsfw == 1 ? .nsfw : .safe,
            apkURL: ExtensionIndex.httpURL(apkURL.absoluteString, field: "apk"),
            iconURL: ExtensionIndex.httpURL(iconURL.absoluteString, field: "icon"),
            sources: effective
        )
    }
}

// MARK: - Protobuf wire format

private enum ProtobufField {
    case integer(UInt64)
    case bytes(Data)

    var integer: Int64? {
        guard case .integer(let value) = self, value <= UInt64(Int64.max) else { return nil }
        return Int64(value)
    }
    var data: Data { if case .bytes(let value) = self { value } else { Data() } }
    var text: String? {
        guard case .bytes(let value) = self else { return nil }
        return String(data: value, encoding: .utf8)
    }
}

private struct ProtobufReader {
    private let bytes: Data

    init(_ data: Data) { bytes = data }

    func fields() throws -> [Int: [ProtobufField]] {
        var result: [Int: [ProtobufField]] = [:]
        var index = 0
        var fieldCount = 0
        while index < bytes.count {
            fieldCount += 1
            guard fieldCount <= ExtensionIndexLimits.fields else {
                throw ExtensionIndexError.malformed("Too many protobuf fields.")
            }
            let key = try varint(&index)
            let field = Int(key >> 3)
            guard field > 0 else { throw ExtensionIndexError.malformed("A protobuf field has number zero.") }
            switch key & 7 {
            case 0:
                result[field, default: []].append(.integer(try varint(&index)))
            case 2:
                let rawLength = try varint(&index)
                guard rawLength <= UInt64(bytes.count - index) else {
                    throw ExtensionIndexError.malformed("Field \(field) overruns the message.")
                }
                let length = Int(rawLength)
                let start = bytes.startIndex + index
                result[field, default: []].append(.bytes(bytes.subdata(in: start..<start + length)))
                index += length
            case 5:
                guard index + 4 <= bytes.count else { throw ExtensionIndexError.malformed("Truncated fixed32.") }
                index += 4
            case 1:
                guard index + 8 <= bytes.count else { throw ExtensionIndexError.malformed("Truncated fixed64.") }
                index += 8
            default:
                throw ExtensionIndexError.malformed("Unsupported wire type \(key & 7).")
            }
        }
        return result
    }

    private func varint(_ index: inout Int) throws -> UInt64 {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count {
            let byte = bytes[bytes.startIndex + index]
            index += 1
            guard shift < 64 else { throw ExtensionIndexError.malformed("The varint overflows.") }
            if shift == 63, byte > 1 {
                throw ExtensionIndexError.malformed("The varint overflows.")
            }
            value |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        throw ExtensionIndexError.malformed("Truncated varint.")
    }
}
