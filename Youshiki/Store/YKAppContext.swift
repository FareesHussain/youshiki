import CoreFoundation
import Foundation
import MMKV
import OSLog

extension Notification.Name {
    static let ykLibraryChanged = Notification.Name("ykLibraryChanged")
    static let ykReadingChanged = Notification.Name("ykReadingChanged")
    static let ykPreferencesChanged = Notification.Name("ykPreferencesChanged")
    static let ykDownloadsChanged = Notification.Name("ykDownloadsChanged")
    static let ykExtensionsChanged = Notification.Name("ykExtensionsChanged")
}

private let ykPreferenceLogger = Logger(subsystem: "app.farees.youshiki", category: "preferences")

/// Copies a damaged store aside, then lets MMKV discard it. The session keeps
/// reading `UserDefaults`, so one bad file does not hide every setting at once.
private final class YKPreferenceRecoveryHandler: NSObject, MMKVHandler {
    private let root: URL
    private let mmapID: String
    private(set) var foundDamage = false

    init(root: URL, mmapID: String) {
        self.root = root
        self.mmapID = mmapID
    }

    @objc func onMMKVCRCCheckFail(_ mmapID: String!) -> MMKVRecoverStrategic {
        recover(mmapID)
    }

    @objc func onMMKVFileLengthError(_ mmapID: String!) -> MMKVRecoverStrategic {
        recover(mmapID)
    }

    private func recover(_ failedID: String?) -> MMKVRecoverStrategic {
        guard failedID == mmapID else { return .onErrorDiscard }
        foundDamage = true
        let source = root.appendingPathComponent(mmapID)
        guard FileManager.default.fileExists(atPath: source.path) else { return .onErrorDiscard }
        let epoch = Int(Date().timeIntervalSince1970)
        let destination = root.appendingPathComponent("\(mmapID).corrupt-\(epoch)")
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            ykPreferenceLogger.error("Copied a damaged preference store to \(destination.lastPathComponent, privacy: .public).")
        } catch {
            ykPreferenceLogger.error("Could not copy a damaged preference store: \(error.localizedDescription, privacy: .public).")
        }
        return .onErrorDiscard
    }
}

/// One store for the process. MMKV returns the same instance for one mmapID, so the
/// ad-hoc `YKPreferences` constructors all reach this file.
@MainActor
private enum YKPreferenceStore {
    static let mmapID = "preferences"
    static let root: URL = {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        let root = base.appendingPathComponent("Youshiki/Preferences", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }()

    private(set) static var isDegraded = false
    private static var installed = false
    private static var recoveryHandler: YKPreferenceRecoveryHandler?
    static var store: MMKV?

    static func prepare() {
        guard !installed else { return }
        installed = true
        let handler = YKPreferenceRecoveryHandler(root: root, mmapID: mmapID)
        recoveryHandler = handler
        _ = MMKV.initialize(rootDir: root.path, logLevel: .warning, handler: handler)
        guard let opened = MMKV(mmapID: mmapID, rootPath: root.path), !handler.foundDamage else {
            isDegraded = true
            ykPreferenceLogger.error("The preference store is unavailable. Reads use UserDefaults and writes are dropped.")
            return
        }
        store = opened
    }
}

/// App preferences. Values live in one MMKV store under Application Support; the
/// `UserDefaults` registration domain stays the read-only fallback for an absent
/// key. Every app key lives under `yk.`; callers pass the short key. Credentials
/// never belong here.
@MainActor
final class YKPreferences {
    private static let namespace = "yk."
    private static let migrationMarker = "meta.migrated_from_userdefaults.v1"
    private static let maximumKeyLength = YoushikiPolicy.preferenceKeyMaximumLength
    private static let maximumStringBytes = YoushikiPolicy.preferenceStringMaximumBytes
    private static let forbiddenFragments = [
        "password", "passcode", "secret", "token", "credential",
        "private_key", "api_key", "apikey", "biometric",
        "app_lock", "lock_delay", "authentication", "authorization",
    ]
    /// Authentication and internal security state never travel in a public backup.
    private static let forbiddenPrefixes = ["security.", "security_"]
    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    /// The latest instance. Every initializer sets it, so the ad-hoc constructors
    /// in `YKDownloadManager`, `YKEngineAPI` and `YKAppContext` share one store.
    @MainActor static private(set) var current: YKPreferences?

    /// Engine calls run off the main actor. This mirror changes on every write.
    nonisolated(unsafe) private static var verboseLogging = false
    nonisolated static var isVerboseLoggingEnabled: Bool { verboseLogging }

    private let defaults: UserDefaults
    private let store: MMKV?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        YKPreferenceStore.prepare()
        store = YKPreferenceStore.isDegraded ? nil : YKPreferenceStore.store
        Self.current = self
        copySavedValuesIfNeeded()
        Self.verboseLogging = bool("verbose_logging")
        #if DEBUG
        Self.checkTaggedFormat()
        #endif
    }

    func bool(_ key: String, default value: Bool = false) -> Bool {
        read(key, default: value) {
            if case .bool(let flag) = $0 { flag } else { nil }
        }
    }

    func int(_ key: String, default value: Int = 0) -> Int {
        read(key, default: value) {
            if case .int(let number) = $0 { number } else { nil }
        }
    }

    func double(_ key: String, default value: Double = 0) -> Double {
        read(key, default: value) {
            if case .double(let number) = $0 { number } else { nil }
        }
    }

    func string(_ key: String, default value: String = "") -> String {
        read(key, default: value) {
            if case .string(let text) = $0 { text } else { nil }
        }
    }

    /// Set-valued keys use native string arrays, the same shape as a Mihon `StringSet`.
    func strings(_ key: String, default value: [String] = []) -> [String] {
        let full = fullKey(key)
        if let store = store, store.contains(key: full) {
            guard let stored = Self.storedValue(store.string(forKey: full)),
                  case .array(let list) = stored else { return value }
            var result: [String] = []
            result.reserveCapacity(list.count)
            for item in list {
                guard case .string(let text) = item else { return value }
                result.append(text)
            }
            return result
        }
        return defaults.stringArray(forKey: full) ?? value
    }

    func set(_ value: Bool, for key: String) { write(.bool(value), key: key) }
    func set(_ value: Int, for key: String) { write(.int(value), key: key) }
    func set(_ value: Double, for key: String) { write(.double(value), key: key) }
    func set(_ value: String, for key: String) { write(.string(value), key: key) }
    func set(_ value: [String], for key: String) { write(.array(value.map(YKValue.string)), key: key) }

    /// Public app values for backup. Keys are returned without the `yk.` prefix.
    func values() -> [String: YKValue] {
        var result: [String: YKValue] = [:]
        if let store = store {
            for case let full as String in store.allKeys() {
                guard full.hasPrefix(Self.namespace), full != Self.migrationMarker else { continue }
                let key = String(full.dropFirst(Self.namespace.count))
                guard Self.isRestorableKey(key) else { continue }
                if let value = Self.storedValue(store.string(forKey: full)) { result[key] = value }
            }
        } else {
            for (full, raw) in defaults.dictionaryRepresentation() {
                guard full.hasPrefix(Self.namespace) else { continue }
                let key = String(full.dropFirst(Self.namespace.count))
                guard Self.isRestorableKey(key) else { continue }
                if let value = Self.value(raw) { result[key] = value }
            }
        }
        return result
    }

    /// Public app values only. The whole input is checked before any write. A key
    /// whose stored tagged type differs from the incoming type is rejected.
    func restore(_ values: [String: YKValue]) throws {
        guard let store = store else {
            ykPreferenceLogger.error("The preference store is unavailable. Dropped a restore.")
            throw YKPreferencesError.storeUnavailable
        }
        var accepted: [(String, YKValue)] = []
        for (key, value) in values {
            guard Self.isRestorableKey(key) else { continue }
            guard let sanitized = Self.sanitized(value) else {
                throw YKPreferencesError.invalidValue(key)
            }
            guard Self.validNetworkPreference(key: key, value: sanitized) else {
                throw YKPreferencesError.invalidValue(key)
            }
            let full = fullKey(key)
            if let existing = store.string(forKey: full), let tag = existing.first,
               tag != Self.tag(of: sanitized) {
                throw YKPreferencesError.typeMismatch(key)
            }
            accepted.append((key, sanitized))
        }
        for (key, value) in accepted {
            Self.persist(value, to: store, key: fullKey(key))
        }
        if !accepted.isEmpty {
            Self.verboseLogging = bool("verbose_logging")
            NotificationCenter.default.post(name: .ykPreferencesChanged, object: nil)
        }
    }

    // MARK: Storage

    private func read<T>(_ key: String, default value: T, _ extract: (YKValue) -> T?) -> T {
        let full = fullKey(key)
        if let store = store, store.contains(key: full) {
            guard let stored = Self.storedValue(store.string(forKey: full)) else { return value }
            return extract(stored) ?? value
        }
        return (defaults.object(forKey: full) as? T) ?? value
    }

    private func write(_ value: YKValue, key: String) {
        let full = fullKey(key)
        guard let store = store else {
            ykPreferenceLogger.error("The preference store is unavailable. Dropped a write to \(full, privacy: .public).")
            return
        }
        let existing: YKValue?
        if store.contains(key: full) {
            existing = Self.storedValue(store.string(forKey: full))
        } else if let raw = defaults.object(forKey: full) {
            existing = Self.value(raw)
        } else {
            existing = nil
        }
        guard existing != value else { return }
        guard Self.persist(value, to: store, key: full) else { return }
        if full == Self.namespace + "verbose_logging", case .bool(let flag) = value {
            Self.verboseLogging = flag
        }
        NotificationCenter.default.post(name: .ykPreferencesChanged, object: nil)
    }

    /// One copy from the saved `UserDefaults` domain. The marker makes it
    /// idempotent; a crash before the marker resumes on the keys the store lacks.
    private func copySavedValuesIfNeeded() {
        guard let store = store, !store.contains(key: Self.migrationMarker) else { return }
        let domain = Bundle.main.bundleIdentifier ?? "app.farees.youshiki"
        let saved = defaults.persistentDomain(forName: domain) ?? [:]
        var copied = 0
        var skipped = 0
        for (full, raw) in saved {
            guard full.hasPrefix(Self.namespace), !store.contains(key: full) else { continue }
            guard let value = Self.value(raw), let text = Self.encoded(value), store.set(text, forKey: full) else {
                skipped += 1
                continue
            }
            copied += 1
        }
        _ = store.set("1", forKey: Self.migrationMarker)
        ykPreferenceLogger.info("Preference copy from UserDefaults: \(copied) copied, \(skipped) skipped.")
    }

    private func fullKey(_ key: String) -> String {
        key.hasPrefix(Self.namespace) ? key : Self.namespace + key
    }

    // MARK: Tagged format

    // ponytail: One tagged string per key. To change a tag, add a new one and keep
    // the old reader for one version, or stored values stop reading after an update.
    private static func encoded(_ value: YKValue) -> String? {
        switch value {
        case .bool(let flag): return tagged("b", flag)
        case .int(let number): return tagged("i", number)
        case .double(let number): return tagged("d", number)
        case .string(let text): return tagged("s", text)
        case .array(let list):
            var strings: [String] = []
            strings.reserveCapacity(list.count)
            for item in list {
                guard case .string(let text) = item else { return nil }
                strings.append(text)
            }
            return tagged("a", strings)
        case .null, .object:
            return nil
        }
    }

    private static func tagged<T: Encodable>(_ prefix: String, _ value: T) -> String? {
        guard let data = try? encoder.encode(value),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return prefix + text
    }

    private static func storedValue(_ text: String?) -> YKValue? {
        guard let text, let tag = text.first else { return nil }
        let payload = Data(text.utf8.dropFirst())
        switch tag {
        case "b": return decode(Bool.self, payload).map(YKValue.bool)
        case "i": return decode(Int.self, payload).map(YKValue.int)
        case "d": return decode(Double.self, payload).map(YKValue.double)
        case "s": return decode(String.self, payload).map(YKValue.string)
        case "a":
            guard let strings = decode([String].self, payload) else { return nil }
            return .array(strings.map(YKValue.string))
        default:
            return nil
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) -> T? {
        try? decoder.decode(type, from: data)
    }

    private static func tag(of value: YKValue) -> Character? {
        switch value {
        case .bool: return "b"
        case .int: return "i"
        case .double: return "d"
        case .string: return "s"
        case .array: return "a"
        case .null, .object: return nil
        }
    }

    @discardableResult
    private static func persist(_ value: YKValue, to store: MMKV, key: String) -> Bool {
        guard let text = encoded(value) else {
            ykPreferenceLogger.error("Could not encode the preference \(key, privacy: .public).")
            return false
        }
        guard store.set(text, forKey: key) else {
            ykPreferenceLogger.error("Could not write the preference \(key, privacy: .public).")
            return false
        }
        return true
    }

    #if DEBUG
    /// Runs on every debug launch. It fails an assert when a tag stops round-tripping.
    private static func checkTaggedFormat() {
        let samples: [YKValue] = [
            .bool(true),
            .int(-42),
            .double(0.5),
            .string("a\nb"),
            .array(["x", "y"].map(YKValue.string)),
        ]
        for sample in samples {
            assert(storedValue(encoded(sample)) == sample)
        }
        assert(storedValue("q1") == nil)
        assert(storedValue("i\"x\"") == nil)
    }
    #endif

    // MARK: Backup safety

    private static func isRestorableKey(_ key: String) -> Bool {
        guard !key.isEmpty, !key.hasPrefix(namespace), key.count <= maximumKeyLength,
              key.range(of: #"^[A-Za-z0-9][A-Za-z0-9_.-]*$"#, options: .regularExpression) != nil else {
            return false
        }
        let lower = key.lowercased()
        guard !lower.hasPrefix("__") else { return false }
        guard !forbiddenPrefixes.contains(where: { lower.hasPrefix($0) }) else { return false }
        return !forbiddenFragments.contains { lower.contains($0) }
    }

    private static func value(_ raw: Any) -> YKValue? {
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            let type = String(cString: number.objCType)
            if type == "d" || type == "f" { return .double(number.doubleValue) }
            return .int(number.intValue)
        }
        if let string = raw as? String { return .string(string) }
        if let list = raw as? [String] { return .array(list.map(YKValue.string)) }
        return nil
    }

    private static func sanitized(_ value: YKValue) -> YKValue? {
        switch value {
        case .bool, .int:
            return value
        case .double(let number):
            return number.isFinite ? value : nil
        case .string(let string):
            return safe(string) ? value : nil
        case .array(let list):
            guard list.count <= YoushikiPolicy.preferenceArrayMaximumElements else { return nil }
            var strings: [String] = []
            for item in list {
                guard case .string(let string) = item, safe(string) else { return nil }
                strings.append(string)
            }
            return .array(strings.map(YKValue.string))
        case .null, .object:
            return nil
        }
    }

    private static func safe(_ string: String) -> Bool {
        string.utf8.count <= maximumStringBytes && !string.contains("\0")
    }

    /// The engine rejects these before writing `Runtime/network.json`. Reject the whole
    /// restore first, so a bad backup cannot leave preferences and engine values apart.
    private static func validNetworkPreference(key: String, value: YKValue) -> Bool {
        switch key {
        case "doh_provider":
            guard case .int(let provider) = value else { return false }
            return provider == -1 || (1...12).contains(provider)
        case "default_user_agent":
            guard case .string(let agent) = value else { return false }
            // OkHttp accepts an empty value (default marker), tab and visible ASCII.
            return agent.unicodeScalars.allSatisfy {
                $0.value == 0x09 || (0x20..<0x7F).contains($0.value)
            }
        default:
            return true
        }
    }
}

enum YKPreferencesError: LocalizedError {
    case invalidValue(String)
    case typeMismatch(String)
    case storeUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidValue(let key): "The backup value for \(key) is not safe."
        case .typeMismatch(let key): "The backup value for \(key) has a different type."
        case .storeUnavailable: "The preference store is not available."
        }
    }
}

/// One app context for every product screen. Created once by `AppDelegate`.
@MainActor
final class YKAppContext {
    let paths: AppPaths
    let library: LibraryStore
    let reading: YKReadingStore
    let preferences: YKPreferences
    let images: YKImageLoader
    let downloads: YKDownloadManager

    lazy var updater = YKLibraryUpdater(context: self)
    lazy var tracking = YKTrackingService(context: self)
    lazy var backup = YKBackupService(context: self)
    lazy var localSource = YKLocalSourceService(context: self)

    init(paths: AppPaths) {
        self.paths = paths
        library = LibraryStore(url: paths.library)
        reading = YKReadingStore(paths: paths)
        preferences = YKPreferences()
        images = YKImageLoader(paths: paths)
        downloads = YKDownloadManager(paths: paths)
    }
}
