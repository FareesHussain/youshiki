import Foundation

/// Reader UI strings. `YKText` resolves the Mihon resource table for the selected language and
/// falls back to the English text. Never use it for source data such as titles or chapter names.
@MainActor
func YKRText(_ english: String, key: String? = nil) -> String {
    YKText(english, key: key)
}

/// Plural text from the Mihon plural table. `key` is a real Mihon plural resource key.
@MainActor
func YKRPlural(_ key: String, count: Int) -> String {
    YKPlural(key, count: count)
}
