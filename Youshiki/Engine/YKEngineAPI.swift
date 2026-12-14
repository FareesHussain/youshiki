import CoreFoundation
import Foundation

/// The exact text-field constraints the extension binds to an editText preference.
/// `inputType` is the Android InputType value (for example 129 = text password).
struct YKSourcePreferenceInput: Codable, Hashable, Sendable {
    var bound: Bool
    var inputType: Int
    var hint: String
    var singleLine: Bool
    var text: String
    var error: String?
    var errorText: String?
}

struct YKSourcePreference: Codable, Hashable, Sendable {
    var key: String
    var type: String
    var title: String
    var summary: String
    var visible: Bool
    var enabled: Bool
    var value: YKValue
    var defaultValue: YKValue
    var entries: [String]
    var entryValues: [String]
    /// Present for editText preferences when the extension exposes a bind listener.
    var input: YKSourcePreferenceInput?
}

struct YKSourcePreferenceUpdate: Codable, Hashable, Sendable {
    var applied: [String]
    var rejected: [String]
    var preferences: [YKSourcePreference]
}

/// A package or source that failed to load while the other sources stayed healthy.
struct YKSourceFailure: Codable, Hashable, Sendable, Identifiable {
    var packageName: String
    /// Present when one source failed; nil when the whole package failed.
    var index: Int?
    /// `package#index` when one source failed.
    var sourceID: String?
    var message: String

    var id: String { sourceID ?? packageName }
}

struct YKSourceListing: Codable, Hashable, Sendable {
    var sources: [YKSource]
    var failures: [YKSourceFailure]
}

/// The stored network profile after a write. Java takes the new value on the next launch.
struct YKNetworkConfiguration: Codable, Hashable, Sendable {
    var userAgent: String
    var effectiveUserAgent: String
    var dohProvider: Int
    var defaultUserAgent: String
    var restartRequired: Bool
}

enum YKEngineError: LocalizedError {
    case malformed(method: String, detail: String)

    var errorDescription: String? {
        switch self {
        case .malformed(let method, let detail):
            "The source engine returned bad data from \(method). \(detail)"
        }
    }
}

/// Typed access to the Java engine. Every product call awaits the one prepared work
/// root before it runs, so a saved manga opens on a cold launch without a visit to Browse.
enum YKEngineAPI {
    // MARK: Lifecycle

    /// Establishes the work root and lists the sources once. Concurrent calls share
    /// one preparation task; a cancelled screen never cancels the shared work.
    static func prepare(paths: AppPaths) async throws {
        _ = try await gate.prepare(paths: paths)
    }

    /// Lists the installed sources and refreshes the cached source metadata.
    static func sources(paths: AppPaths) async throws -> [YKSource] {
        try await gate.refresh(paths: paths).sources
    }

    /// The same refresh plus the packages and sources that failed to load. Browse
    /// and Extensions show these rows instead of claiming every source is healthy.
    static func sourceListing(paths: AppPaths) async throws -> YKSourceListing {
        try await gate.refresh(paths: paths)
    }

    /// The listing this session already prepared, or one engine load when it has none. A tab switch
    /// or a foreground return takes this path; only an extension change asks for `sourceListing`.
    static func cachedSourceListing(paths: AppPaths) async throws -> YKSourceListing {
        try await gate.prepare(paths: paths)
    }

    /// An install or a removal changes the set, so the next call enumerates again.
    static func invalidateSourceCache() {
        Task { await gate.invalidate() }
    }

    // MARK: Catalogue

    static func popular(sourceID: String, page: Int) async throws -> YKCatalogue {
        try Task.checkCancellation()
        let sources = try await gate.ensure().sources
        let payload = try await EngineClient.call("popular", [sourceID, String(max(page, 1))])
        try Task.checkCancellation()
        return try decodeCatalogue(payload, method: "popular", sourceID: sourceID, sources: sources)
    }

    static func latest(sourceID: String, page: Int,
                       deadline: TimeInterval = YoushikiPolicy.engineCallSeconds) async throws -> YKCatalogue {
        try Task.checkCancellation()
        let sources = try await gate.ensure().sources
        let payload = try await EngineClient.call("latest", [sourceID, String(max(page, 1))],
                                                  deadline: deadline)
        try Task.checkCancellation()
        return try decodeCatalogue(payload, method: "latest", sourceID: sourceID, sources: sources)
    }

    static func search(sourceID: String, query: String, page: Int,
                       filters: [YKFilter] = []) async throws -> YKCatalogue {
        try Task.checkCancellation()
        let sources = try await gate.ensure().sources
        let filtersJSON = try encodeFilters(filters)
        let payload = try await EngineClient.call("search", [sourceID, query, String(max(page, 1)), filtersJSON])
        try Task.checkCancellation()
        return try decodeCatalogue(payload, method: "search", sourceID: sourceID, sources: sources)
    }

    static func filters(sourceID: String) async throws -> [YKFilter] {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let payload = try await EngineClient.call("filters", [sourceID])
        try Task.checkCancellation()
        guard let nodes = payload["filters"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "filters", detail: "The filters array is missing.")
        }
        return try nodes.map { try decodeFilter($0) }
    }

    // MARK: Details

    static func details(sourceID: String, mangaURL: String) async throws -> YKManga {
        try Task.checkCancellation()
        guard !mangaURL.isEmpty else {
            throw YKEngineError.malformed(method: "details", detail: "A manga URL is required.")
        }
        let sources = try await gate.ensure().sources
        let payload = try await EngineClient.call("details", [sourceID, mangaURL])
        try Task.checkCancellation()
        guard let object = payload["manga"] as? [String: Any] else {
            throw YKEngineError.malformed(method: "details", detail: "The manga object is missing.")
        }
        var manga = try decodeManga(object, sourceID: sourceID,
                                    source: source(sourceID, in: sources), fallbackURL: mangaURL)
        // Keep the identity the caller already stores. The engine may normalize an
        // absolute legacy URL to a source-relative one; the library key must not move.
        manga.url = mangaURL
        return manga
    }

    static func chapters(sourceID: String, mangaURL: String) async throws -> [YKChapter] {
        try Task.checkCancellation()
        guard !mangaURL.isEmpty else {
            throw YKEngineError.malformed(method: "chapters", detail: "A manga URL is required.")
        }
        _ = try await gate.ensure()
        let payload = try await EngineClient.call("chapters", [sourceID, mangaURL])
        try Task.checkCancellation()
        guard let list = payload["chapters"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "chapters", detail: "The chapters array is missing.")
        }
        // Use the caller's manga identity, not the engine's normalized echo, so saved
        // chapters keep the key of the library entry they belong to.
        return try list.map { try decodeChapter($0, sourceID: sourceID, mangaURL: mangaURL) }
    }

    /// The engine rebuilds the chapter for the extension. It needs the name, number and date too:
    /// Kavita builds its page request from them, not from the url alone.
    static func pages(sourceID: String, chapter: YKChapter) async throws -> [YKPage] {
        let body: [String: Any] = [
            "url": chapter.url,
            "name": chapter.name,
            "chapterNumber": chapter.number,
            "scanlator": chapter.scanlator ?? "",
            "dateUpload": (chapter.uploadedAt?.timeIntervalSince1970 ?? 0) * 1000,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data("{}".utf8)
        let json = String(decoding: data, as: UTF8.self)
        return try await pages(sourceID: sourceID, chapterURL: json)
    }

    static func pages(sourceID: String, chapterURL: String) async throws -> [YKPage] {
        try Task.checkCancellation()
        guard !chapterURL.isEmpty else {
            throw YKEngineError.malformed(method: "pages", detail: "A chapter URL is required.")
        }
        _ = try await gate.ensure()
        let payload = try await EngineClient.call("pages", [sourceID, chapterURL])
        try Task.checkCancellation()
        guard let list = payload["pages"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "pages", detail: "The pages array is missing.")
        }
        return try list.map { page in
            guard let index = page["index"] as? Int else {
                throw YKEngineError.malformed(method: "pages", detail: "A page has no index.")
            }
            guard let pageURL = page["pageUrl"] as? String, !pageURL.isEmpty else {
                throw YKEngineError.malformed(method: "pages", detail: "Page \(index) has no URL.")
            }
            return YKPage(index: index, pageURL: pageURL)
        }
    }

    /// Keeps source credentials inside the JVM client. Only a same-origin response crosses JNI.
    static func sourceRequest(sourceID: String, url: URL, method: String, body: Data?) async throws -> (data: Data, status: Int) {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let text: String
        if let body {
            guard let decoded = String(data: body, encoding: .utf8) else {
                throw YKEngineError.malformed(method: "sourceRequest", detail: "The request body is not UTF-8.")
            }
            text = decoded
        } else {
            text = ""
        }
        let payload = try await EngineClient.call("sourceRequest", [sourceID, method, url.absoluteString, text])
        try Task.checkCancellation()
        guard let status = payload["status"] as? Int, (100...599).contains(status),
              let response = payload["body"] as? String else {
            throw YKEngineError.malformed(method: "sourceRequest", detail: "The server response is incomplete.")
        }
        return (Data(response.utf8), status)
    }

    // MARK: Source preferences

    static func sourcePreferences(sourceID: String) async throws -> [YKSourcePreference] {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let payload = try await EngineClient.call("preferences", [sourceID])
        try Task.checkCancellation()
        guard let list = payload["preferences"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "preferences", detail: "The preferences array is missing.")
        }
        return try list.map { try decodeSourcePreference($0) }
    }

    static func setSourcePreferences(sourceID: String, values: [String: YKValue]) async throws -> YKSourcePreferenceUpdate {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let body: [String: Any] = ["values": values.mapValues(rawValue)]
        let json = try jsonText(body, method: "setPreferences")
        let payload = try await EngineClient.call("setPreferences", [sourceID, json])
        try Task.checkCancellation()
        guard let applied = payload["applied"] as? [String],
              let rejected = payload["rejected"] as? [String],
              let list = payload["preferences"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "setPreferences", detail: "The applied, rejected or preferences array is missing.")
        }
        let preferences = try list.map { try decodeSourcePreference($0) }
        return YKSourcePreferenceUpdate(applied: applied, rejected: rejected, preferences: preferences)
    }

    /// Writes the complete network profile (`Runtime/network.json`). Both values are
    /// required, so native and Java never drift. A missing `restartRequired` means false.
    /// The running client keeps its old profile; the next runtime construction uses the new one.
    static func configureNetwork(paths: AppPaths, userAgent: String, dohProvider: Int) async throws -> YKNetworkConfiguration {
        try Task.checkCancellation()
        let json = try jsonText(["userAgent": userAgent, "dohProvider": dohProvider],
                                method: "configureNetwork")
        let payload = try await EngineClient.call("configureNetwork", [paths.root.path, json])
        try Task.checkCancellation()
        guard let storedUserAgent = payload["userAgent"] as? String,
              let effective = payload["effectiveUserAgent"] as? String,
              let provider = payload["dohProvider"] as? Int,
              let defaultUserAgent = payload["defaultUserAgent"] as? String else {
            throw YKEngineError.malformed(method: "configureNetwork", detail: "The network profile is incomplete.")
        }
        return YKNetworkConfiguration(userAgent: storedUserAgent, effectiveUserAgent: effective,
                                      dohProvider: provider, defaultUserAgent: defaultUserAgent,
                                      restartRequired: payload["restartRequired"] as? Bool ?? false)
    }

    /// Clears source cookies. An empty `sourceID` clears every source. The Java side
    /// returns `{"cleared":N}`; a missing count is an error, not zero.
    static func clearCookies(sourceID: String) async throws -> Int {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let payload = try await EngineClient.call("clearCookies", [sourceID])
        try Task.checkCancellation()
        guard let cleared = payload["cleared"] as? Int else {
            throw YKEngineError.malformed(method: "clearCookies", detail: "The cleared count is missing.")
        }
        return cleared
    }

    /// Writes one browser cookie into the shared jar. The app calls it after the user solves a
    /// Cloudflare check in the system WebView, so the source client sends the same cookie.
    static func putCookie(url: String, name: String, value: String, domain: String,
                          path: String, secure: Bool) async throws -> Bool {
        try Task.checkCancellation()
        _ = try await gate.ensure()
        let payload = try await EngineClient.call(
            "putCookie", [url, name, value, domain, path, secure ? "1" : "0"])
        return payload["stored"] as? Bool ?? false
    }

    // MARK: Decode

    private static func decodeCatalogue(_ payload: [String: Any], method: String,
                                        sourceID: String, sources: [YKSource]) throws -> YKCatalogue {
        guard let hasNextPage = payload["hasNextPage"] as? Bool else {
            throw YKEngineError.malformed(method: method, detail: "hasNextPage is missing.")
        }
        guard let list = payload["mangas"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: method, detail: "The mangas array is missing.")
        }
        let matchedSource = source(sourceID, in: sources)
        let mangas = try list.map { try decodeManga($0, sourceID: sourceID, source: matchedSource) }
        return YKCatalogue(mangas: mangas, hasNextPage: hasNextPage)
    }

    private static func decodeManga(_ object: [String: Any], sourceID: String,
                                    source: YKSource?, fallbackURL: String? = nil) throws -> YKManga {
        let responseURL = (object["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard let url = responseURL ?? fallbackURL, !url.isEmpty else {
            throw YKEngineError.malformed(method: "manga", detail: "A manga has no URL.")
        }
        guard let title = object["title"] as? String else {
            throw YKEngineError.malformed(method: "manga", detail: "\(url) has no title.")
        }
        let genres = (object["genre"] as? String ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return YKManga(sourceID: sourceID, url: url, title: title,
                       author: text(object["author"]), artist: text(object["artist"]),
                       thumbnailURL: text(object["thumbnailUrl"]), description: text(object["description"]),
                       genres: genres, status: object["status"] as? Int ?? 0,
                       sourceName: source?.name, stableSourceID: source?.stableID)
    }

    private static func decodeChapter(_ object: [String: Any], sourceID: String,
                                      mangaURL: String) throws -> YKChapter {
        guard let url = object["url"] as? String, !url.isEmpty else {
            throw YKEngineError.malformed(method: "chapters", detail: "A chapter has no URL.")
        }
        let rawNumber = (object["chapterNumber"] as? NSNumber)?.doubleValue ?? -1
        let number = rawNumber.isFinite ? rawNumber : -1
        let uploadedAt: Date?
        if let millis = (object["dateUpload"] as? NSNumber)?.doubleValue, millis > 0, millis.isFinite {
            uploadedAt = Date(timeIntervalSince1970: millis / 1_000)
        } else {
            uploadedAt = nil
        }
        return YKChapter(sourceID: sourceID, mangaURL: mangaURL, url: url,
                         name: object["name"] as? String ?? "", number: number,
                         uploadedAt: uploadedAt, scanlator: text(object["scanlator"]))
    }

    private static func decodeFilter(_ object: [String: Any]) throws -> YKFilter {
        guard let index = object["index"] as? Int,
              let type = object["type"] as? String,
              let name = object["name"] as? String else {
            throw YKEngineError.malformed(method: "filters", detail: "A filter node has no index, type or name.")
        }
        let known = ["header", "separator", "text", "check", "triState", "select", "sort", "group"]
        guard known.contains(type) else {
            throw YKEngineError.malformed(method: "filters", detail: "Unknown filter type \(type).")
        }
        let state = object["state"].map(decodeValue) ?? .null
        let values = object["values"] as? [String] ?? []
        let children = try (object["children"] as? [[String: Any]] ?? []).map { try decodeFilter($0) }
        return YKFilter(index: index, type: type, name: name, state: state, values: values, children: children)
    }

    private static func decodeValue(_ raw: Any) -> YKValue {
        if raw is NSNull { return .null }
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            let type = String(cString: number.objCType)
            if type == "d" || type == "f" {
                return .double(number.doubleValue)
            }
            return .int(number.intValue)
        }
        if let string = raw as? String { return .string(string) }
        if let list = raw as? [Any] { return .array(list.map(decodeValue)) }
        if let dictionary = raw as? [String: Any] {
            return .object(dictionary.mapValues(decodeValue))
        }
        return .null
    }

    private static func decodeSources(_ payload: [String: Any]) throws -> [YKSource] {
        guard let list = payload["sources"] as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "listSources", detail: "The sources array is missing.")
        }
        return try list.map { object in
            guard let id = object["sourceId"] as? String, !id.isEmpty else {
                throw YKEngineError.malformed(method: "listSources", detail: "A source has no sourceId.")
            }
            guard let packageName = object["package"] as? String, !packageName.isEmpty else {
                throw YKEngineError.malformed(method: "listSources", detail: "Source \(id) has no package.")
            }
            return YKSource(id: id, stableID: object["stableId"] as? String ?? "",
                            packageName: packageName, name: object["name"] as? String ?? "",
                            language: object["lang"] as? String ?? "",
                            baseURL: object["baseUrl"] as? String ?? "",
                            supportsLatest: object["supportsLatest"] as? Bool ?? false)
        }
    }

    private static func decodeSourceFailures(_ payload: [String: Any]) throws -> [YKSourceFailure] {
        guard let raw = payload["failures"] else { return [] }
        guard let list = raw as? [[String: Any]] else {
            throw YKEngineError.malformed(method: "listSources", detail: "The failures value is not an array.")
        }
        return try list.map { object in
            guard let package = object["package"] as? String, !package.isEmpty,
                  let message = object["error"] as? String else {
                throw YKEngineError.malformed(method: "listSources", detail: "A source failure is incomplete.")
            }
            return YKSourceFailure(packageName: package,
                                   index: object["index"] as? Int,
                                   sourceID: object["sourceId"] as? String,
                                   message: message)
        }
    }

    private static func encodeFilters(_ filters: [YKFilter]) throws -> String {
        guard !filters.isEmpty else { return "" }
        return try jsonText(filters.map(filterObject), method: "search")
    }

    private static func jsonText(_ object: Any, method: String) throws -> String {
        do {
            let data = try JSONSerialization.data(withJSONObject: object)
            guard let text = String(data: data, encoding: .utf8) else {
                throw YKEngineError.malformed(method: method, detail: "The values are not UTF-8.")
            }
            return text
        } catch let error as YKEngineError {
            throw error
        } catch {
            throw YKEngineError.malformed(method: method, detail: error.localizedDescription)
        }
    }

    private static func decodeSourcePreference(_ object: [String: Any]) throws -> YKSourcePreference {
        guard let key = object["key"] as? String,
              let type = object["type"] as? String,
              let title = object["title"] as? String,
              let summary = object["summary"] as? String,
              let visible = object["visible"] as? Bool,
              let enabled = object["enabled"] as? Bool,
              let entries = object["entries"] as? [String],
              let entryValues = object["entryValues"] as? [String] else {
            throw YKEngineError.malformed(method: "preferences", detail: "A preference item is incomplete.")
        }
        let input: YKSourcePreferenceInput?
        if let rawInput = object["input"] {
            guard let dictionary = rawInput as? [String: Any] else {
                throw YKEngineError.malformed(method: "preferences", detail: "The input value is not an object.")
            }
            input = YKSourcePreferenceInput(
                bound: dictionary["bound"] as? Bool ?? false,
                inputType: dictionary["inputType"] as? Int ?? 0,
                hint: dictionary["hint"] as? String ?? "",
                singleLine: dictionary["singleLine"] as? Bool ?? false,
                text: dictionary["text"] as? String ?? "",
                error: dictionary["error"] as? String,
                errorText: dictionary["errorText"] as? String)
        } else {
            input = nil
        }
        return YKSourcePreference(key: key, type: type, title: title, summary: summary,
                                  visible: visible, enabled: enabled,
                                  value: object["value"].map(decodeValue) ?? .null,
                                  defaultValue: object["defaultValue"].map(decodeValue) ?? .null,
                                  entries: entries, entryValues: entryValues, input: input)
    }

    private static func filterObject(_ filter: YKFilter) -> [String: Any] {
        ["index": filter.index,
         "type": filter.type,
         "name": filter.name,
         "state": rawValue(filter.state),
         "values": filter.values,
         "children": filter.children.map(filterObject)]
    }

    private static func rawValue(_ value: YKValue) -> Any {
        switch value {
        case .null: return NSNull()
        case .bool(let value): return value
        case .int(let value): return value
        case .double(let value): return value
        case .string(let value): return value
        case .array(let value): return value.map(rawValue)
        case .object(let value): return value.mapValues(rawValue)
        }
    }

    private static func text(_ raw: Any?) -> String? {
        guard let value = raw as? String, !value.isEmpty else { return nil }
        return value
    }

    private static func source(_ sourceID: String, in sources: [YKSource]) -> YKSource? {
        sources.first { $0.id == sourceID }
    }

    // MARK: Preparation

    private static let gate = EngineGate()

    private static func loadSources(paths: AppPaths) async throws -> YKSourceListing {
        let installed = try await YKExtensionEngine.installed(paths: paths)
        try await MainActor.run {
            try YKExtensionTrust.migratePriorInstalls(installed, paths: paths)
            try YKExtensionSettings.saveContentWarningPolicy(preferences: YKPreferences(), paths: paths)
        }
        let payload = try await EngineClient.call("listSources", [paths.root.path])
        return YKSourceListing(sources: try decodeSources(payload),
                               failures: try decodeSourceFailures(payload))
    }

    /// One preparation per root. The Java facade has one current work root, and the
    /// app owns one data folder, so the last successful root is the active root.
    private actor EngineGate {
        private var configuredPaths: AppPaths?
        private var root: String?
        private var listing = YKSourceListing(sources: [], failures: [])
        private var pending: (root: String, task: Task<YKSourceListing, Error>)?
        private var failure: Error?

        func prepare(paths: AppPaths) async throws -> YKSourceListing {
            let key = paths.root.path
            configuredPaths = paths
            if root == key { return listing }
            if let pending {
                let result = try await pending.task.value
                if pending.root == key { return result }
            }
            return try await start(paths: paths, coalesce: true)
        }

        func invalidate() {
            root = nil
        }

        func refresh(paths: AppPaths) async throws -> YKSourceListing {
            let key = paths.root.path
            configuredPaths = paths
            if let pending {
                let result = try await pending.task.value
                if pending.root == key { return result }
            }
            return try await start(paths: paths, coalesce: false)
        }

        /// Every typed operation calls this. A configured root wins; without one,
        /// the standard app root is prepared, so a cold screen never depends on a
        /// separate prewarm task.
        func ensure() async throws -> YKSourceListing {
            if root != nil { return listing }
            if let pending {
                let result = try await pending.task.value
                root = pending.root
                listing = result
                self.pending = nil
                return result
            }
            do {
                return try await start(paths: configuredPaths ?? AppPaths.standard(), coalesce: true)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                failure = error
                throw error
            }
        }

        private func start(paths: AppPaths, coalesce: Bool) async throws -> YKSourceListing {
            let key = paths.root.path
            if coalesce, let pending, pending.root == key {
                return try await pending.task.value
            }
            let task = Task.detached(priority: .userInitiated) {
                try await YKEngineAPI.loadSources(paths: paths)
            }
            pending = (key, task)
            do {
                let result = try await task.value
                root = key
                listing = result
                pending = nil
                failure = nil
                return result
            } catch is CancellationError {
                // The caller was cancelled, not the shared task. Keep it for the next waiter.
                throw CancellationError()
            } catch {
                pending = nil
                failure = error
                throw error
            }
        }
    }
}
