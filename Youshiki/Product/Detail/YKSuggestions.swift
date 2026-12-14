import Foundation

/// Suggestions for the open title, the way Komikku builds them.
///
/// Komikku asks an extension for related titles when the extension implements it, and always asks
/// by search: the title and its words become source searches, and their results are the
/// suggestions. This app runs Mihon 1.6 extensions, which have no related API, so the search path
/// is the only one and it works for every source.
enum YKSuggestions {
    /// Komikku `stripKeywordForRelatedMangas`: split on spaces and punctuation, drop number-only
    /// tokens and single characters, lowercase.
    static func keywords(title: String, originalTitle: String?) -> [String] {
        var words: [String] = []
        func add(_ word: String) {
            let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            guard !words.contains(where: { $0.lowercased() == trimmed.lowercased() }) else { return }
            words.append(trimmed)
        }
        add(title)
        let original = originalTitle ?? ""
        if !original.isEmpty, original.lowercased() != title.lowercased() { add(original) }
        for text in [title, original] {
            for token in split(text) where !words.contains(where: { $0.lowercased() == token }) {
                add(token)
            }
        }
        return words
    }

    private static func split(_ text: String) -> [String] {
        let separators = CharacterSet(charactersIn:
            "!~#$%^&*+_|/\\,?:;'“”‘’\"<>(){}[]。・～：—！？、―«»《》〘〙【】「」｜")
            .union(.whitespacesAndNewlines)
        let wholeNumbers = CharacterSet.decimalDigits
        return text.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count > 1 }
            .filter { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-.")).rangeOfCharacter(
                from: wholeNumbers.inverted) != nil }
    }

    /// Up to this many searches run for one title. Komikku runs one per word; the phone engine
    /// needs a ceiling, and the title words beyond this add little.
    static let searchLimit = 4

    /// Searches the source with the title and its words. Returns the suggestions in Komikku order:
    /// the title's own results first, then the words, with the open title and every repeat removed.
    static func load(sourceID: String, title: String, originalTitle: String?,
                     currentURL: String) async -> [YKManga] {
        let words = Array(keywords(title: title, originalTitle: originalTitle).prefix(searchLimit))
        guard !words.isEmpty else { return [] }
        let filters = (try? await YKEngineAPI.filters(sourceID: sourceID)) ?? []
        var found: [(keyword: String, mangas: [YKManga])] = []
        await withTaskGroup(of: (Int, [YKManga]).self) { group in
            for (index, word) in words.enumerated() {
                group.addTask {
                    let page = (try? await YKEngineAPI.search(
                        sourceID: sourceID, query: word, page: 1, filters: filters))?.mangas ?? []
                    return (index, page)
                }
            }
            for await (index, mangas) in group {
                found.append((words[index], mangas))
            }
        }
        found.sort { $0.keyword.lowercased() < $1.keyword.lowercased() }
        found.sort { lhs, rhs in
            // Komikku puts the exact title first, then the original title, then the rest.
            func rank(_ keyword: String) -> Int {
                if keyword.lowercased() == title.lowercased() { return 0 }
                if let originalTitle, keyword.lowercased() == originalTitle.lowercased() { return 1 }
                return 2
            }
            return rank(lhs.keyword) < rank(rhs.keyword)
        }
        var seenURLs: Set<String> = [currentURL]
        var result: [YKManga] = []
        for group in found {
            for manga in group.mangas where seenURLs.insert(manga.url).inserted {
                result.append(manga)
            }
        }
        return result
    }
}
