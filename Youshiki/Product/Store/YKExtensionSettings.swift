import Foundation

/// Source settings shared by Browse, migration and extension details. The keys are Mihon's own
/// preference names; `YKPreferences` adds the `yk.` namespace. Sets use native `[String]` values.
@MainActor
enum YKExtensionSettings {
    static let disabledSourcesKey = "hidden_catalogues"
    static let pinnedSourcesKey = "pinned_catalogues"
    static let incognitoExtensionsKey = "incognito_extensions"
    static let languagesKey = "source_languages"

    static func disabledSourceIDs(_ preferences: YKPreferences) -> Set<String> {
        Set(preferences.strings(disabledSourcesKey, default: []))
    }

    static func pinnedSourceIDs(_ preferences: YKPreferences) -> Set<String> {
        Set(preferences.strings(pinnedSourcesKey, default: []))
    }

    /// Mihon's first-run set: every language, English, and the device language.
    static let defaultLanguages: [String] = {
        var values = ["all", "en"]
        let device = Locale.current.language.languageCode?.identifier ?? "en"
        if !values.contains(device) { values.append(device) }
        return values
    }()

    static func enabledLanguages(_ preferences: YKPreferences) -> Set<String> {
        Set(preferences.strings(languagesKey, default: defaultLanguages))
    }

    static func isLanguageEnabled(_ code: String, preferences: YKPreferences) -> Bool {
        enabledLanguages(preferences).contains(code)
    }

    /// An extension shows when one of its source languages is on. An extension with no language always shows.
    static func isLanguageVisible(_ codes: [String], preferences: YKPreferences) -> Bool {
        let declared = Set(codes.filter { !$0.isEmpty })
        guard !declared.isEmpty else { return true }
        return !declared.isDisjoint(with: enabledLanguages(preferences))
    }

    static func setLanguage(_ code: String, enabled: Bool, preferences: YKPreferences) {
        var languages = enabledLanguages(preferences)
        if enabled { languages.insert(code) } else { languages.remove(code) }
        setLanguages(languages, preferences: preferences)
    }

    static func incognitoPackages(_ preferences: YKPreferences) -> Set<String> {
        Set(preferences.strings(incognitoExtensionsKey, default: []))
    }

    static func isEnabled(_ source: YKSource, preferences: YKPreferences) -> Bool {
        !disabledSourceIDs(preferences).contains(source.id)
    }

    static func isSourceEnabled(id: String, preferences: YKPreferences) -> Bool {
        !disabledSourceIDs(preferences).contains(id)
    }

    static func isPinned(id: String, preferences: YKPreferences) -> Bool {
        pinnedSourceIDs(preferences).contains(id)
    }

    static func isIncognito(packageName: String, preferences: YKPreferences) -> Bool {
        incognitoPackages(preferences).contains(packageName)
    }

    static func setSource(id: String, enabled: Bool, preferences: YKPreferences) {
        var disabled = disabledSourceIDs(preferences)
        if enabled { disabled.remove(id) } else { disabled.insert(id) }
        write(disabled, key: disabledSourcesKey, preferences: preferences)
    }

    static func setPinned(id: String, _ pinned: Bool, preferences: YKPreferences) {
        var pinnedIDs = pinnedSourceIDs(preferences)
        if pinned { pinnedIDs.insert(id) } else { pinnedIDs.remove(id) }
        write(pinnedIDs, key: pinnedSourcesKey, preferences: preferences)
    }

    static func setIncognito(packageName: String, _ incognito: Bool, preferences: YKPreferences) {
        var packages = incognitoPackages(preferences)
        if incognito { packages.insert(packageName) } else { packages.remove(packageName) }
        write(packages, key: incognitoExtensionsKey, preferences: preferences)
    }

    static func setLanguages(_ languages: Set<String>, preferences: YKPreferences) {
        write(languages, key: languagesKey, preferences: preferences)
    }

    static func saveContentWarningPolicy(
        preferences: YKPreferences, paths: AppPaths,
        allowed: [String]? = nil, applyToInstalled: Bool? = nil
    ) throws {
        let values = allowed ?? preferences.strings("enabled_content_warnings", default: ["SAFE", "MIXED", "NSFW"])
        guard Set(values).isSubset(of: ["SAFE", "MIXED", "NSFW"]) else {
            throw ExtensionIndexError.malformed("The content warning selection is not supported.")
        }
        let payload: [String: Any] = [
            "allowed": values.sorted(),
            "applyToInstalled": applyToInstalled ?? preferences.bool("apply_content_warnings_to_installed", default: true),
        ]
        let document: [String: Any] = ["schemaVersion": 1, "payload": payload]
        let data = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        let file = paths.root.appendingPathComponent("source-policy.json")
        if FileManager.default.fileExists(atPath: file.path), try Data(contentsOf: file) == data { return }
        try data.write(to: file, options: .atomic)
    }

    private static func write(_ values: Set<String>, key: String, preferences: YKPreferences) {
        preferences.set(values.sorted(), for: key)
        NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil)
    }
}
