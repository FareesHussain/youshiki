import Foundation

/// Uses the selected app language without changing source titles or other user data.
@MainActor
enum YKLocalization {
    private static var loadedLanguage = "\u{0}"
    private static var loadedBundle = Bundle.main
    private static var argumentCounts: [String: Int] = {
        guard let url = Bundle.main.url(forResource: "MihonPluralArguments", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let values = try? PropertyListDecoder().decode([String: Int].self, from: data) else { return [:] }
        return values
    }()

    /// Set once at launch. Keeps the text helpers usable in host checks, which do not link the store.
    static var languageProvider: (() -> String)?

    static var language: String {
        if let languageProvider { return languageProvider() }
        return UserDefaults.standard.string(forKey: "yk.app_language") ?? ""
    }
    static var locale: Locale { language.isEmpty ? .autoupdatingCurrent : Locale(identifier: language) }
    static var isRightToLeft: Bool { locale.language.characterDirection == .rightToLeft }
    static var availableLanguages: [String] { Bundle.main.localizations.filter { $0 != "Base" }.sorted() }

    static func languageName(_ code: String) -> String {
        let native = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
        let current = locale.localizedString(forIdentifier: code) ?? code
        return native == current ? native : "\(native) · \(current)"
    }

    static func text(_ english: String, key: String? = nil) -> String {
        bundle.localizedString(forKey: key ?? english, value: english, table: "Mihon")
    }

    static func plural(_ key: String, count: Int, arguments: [String]? = nil) -> String {
        let values = arguments ?? [count.formatted(.number.grouping(.never).locale(locale))]
        guard let required = argumentCounts[key], values.count >= required else {
            return text("The text format is not valid.")
        }
        let format = bundle.localizedString(forKey: key, value: key, table: "Mihon")
        let parameters: [any CVarArg] = [count] + values.map { $0 as NSString }
        return String(format: format, locale: locale, arguments: parameters)
    }

    private static var bundle: Bundle {
        let selected = language
        if selected != loadedLanguage {
            let code = selected.isEmpty ? (Bundle.main.preferredLocalizations.first ?? "en") : selected
            let choices = [code, String(code.split(separator: "-").first ?? "en"), "en"]
            loadedBundle = choices.lazy.compactMap {
                Bundle.main.path(forResource: $0, ofType: "lproj").flatMap(Bundle.init(path:))
            }.first ?? .main
            loadedLanguage = selected
        }
        return loadedBundle
    }
}

@MainActor
func YKText(_ english: String, key: String? = nil) -> String {
    YKLocalization.text(english, key: key)
}

@MainActor
func YKPlural(_ key: String, count: Int, arguments: [String]? = nil) -> String {
    YKLocalization.plural(key, count: count, arguments: arguments)
}
