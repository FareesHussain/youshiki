import Foundation

/// Runnable preference catalog check:
/// `xcrun swiftc Youshiki/Product/Settings/YKSettingsModel.swift tests/PreferencesBehaviorCheck.swift -o /tmp/preferences-check && /tmp/preferences-check`
/// It checks keys, defaults, bounds, dependency rules and the CSV choice rule. No app target, no test framework.
@main
struct PreferencesBehaviorCheck {
    @MainActor
    static func main() {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        // Keys and defaults
        let entries = YKSettingsDefaults.values
        let keys = entries.map(\.key)
        expect(Set(keys).count == keys.count, "duplicate preference key")
        expect(Set(keys).count >= 60, "catalog is unexpectedly small: \(keys.count)")
        for key in keys {
            expect(!key.hasPrefix("yk."), "keys are passed without the yk. prefix: \(key)")
            expect(!key.isEmpty && key.count <= 128, "bad key: \(key)")
        }

        func value(_ key: String) -> YKDefaultValue? {
            entries.first { $0.key == key }?.value
        }
        expect(value(YKPref.readingMode) == .int(2), "default reader mode must be RTL")
        expect(value(YKPref.cropBorders) == .bool(false), "default crop borders")
        expect(value(YKPref.themeMode) == .string("DARK"), "owner default theme mode")
        expect(value(YKPref.appTheme) == .string("CATPPUCCIN"), "owner default palette")
        expect(value(YKPref.verticalNavigator) == .strings(["4"]), "owner default is WEBTOON")
        expect(value(YKPref.downloadNewChapters) == .bool(true), "owner default download_new")
        expect(value(YKPref.removeAfterReadSlots) == .int(2), "owner default remove slots")
        expect(value(YKPref.chapterNameHash) == .bool(true), "owner default chapter hash")
        expect(value(YKPref.updateRestrictions) == .strings(["wifi"]), "update restriction default")
        expect(value(YKPref.updateMangaRestrictions) == .strings([
            "manga_fully_read", "manga_ongoing", "manga_started", "manga_outside_release_period",
        ]), "smart update restriction constants")
        expect(value(YKPref.contentWarnings) == .strings(["SAFE", "MIXED", "NSFW"]), "content warning default")
        expect(value(YKPref.backupInterval) == .int(12), "backup interval default")
        expect(value(YKPref.lastAutoBackup) == .int(0), "last backup default")

        // Options
        expect(YKSettingOptions.themes.count == 15, "all 15 Mihon themes")
        expect(Set(YKSettingOptions.themes.map(\.id)).count == 15, "theme ids unique")
        expect(YKSettingOptions.themes.first?.id == "DEFAULT", "theme order starts at DEFAULT")
        expect(YKSettingOptions.themes.last?.id == "MONOCHROME", "theme order ends at MONOCHROME")
        expect(YKSettingOptions.themeModes.map(\.id) == ["SYSTEM", "LIGHT", "DARK"], "theme mode values")
        expect(YKSettingOptions.tabletModes.map(\.id) == ["AUTOMATIC", "ALWAYS", "LANDSCAPE", "NEVER"],
               "tablet mode values")
        expect(YKSettingOptions.dateFormats.map(\.id) == [
            "", "MM/dd/yy", "dd/MM/yy", "yyyy-MM-dd", "dd MMM yyyy", "MMM dd, yyyy",
        ], "date format values")
        expect(YKSettingOptions.readingModes.map(\.id) == ["1", "2", "3", "4", "5"], "reading mode flags")
        expect(YKSettingOptions.orientations.map(\.id) == ["0", "8", "16", "24", "32", "40", "48"],
               "orientation flags, with Default first as Mihon has it")
        expect(YKSettingOptions.dohProviders.count == 13, "DoH providers including disabled")
        expect(YKSettingOptions.flashModes.map(\.id) == ["BLACK", "WHITE", "WHITE_BLACK"], "flash modes")
        expect(YKSettingOptions.smartUpdateRestrictions.map(\.id) == [
            "manga_fully_read", "manga_started", "manga_ongoing", "manga_outside_release_period",
        ], "smart update ids")
        expect(YKSettingOptions.title(YKSettingOptions.themes, for: "NORD") == "Nord", "option lookup")
        expect(YKSettingOptions.title(YKSettingOptions.themes, for: "UNKNOWN") == "UNKNOWN",
               "unknown option keeps its raw value")

        // Bounds
        expect(YKSettingValidation.webtoonPadding(0), "padding 0")
        expect(YKSettingValidation.webtoonPadding(25), "padding 25")
        expect(!YKSettingValidation.webtoonPadding(26), "padding 26 rejected")
        expect(YKSettingValidation.brightness(-75), "brightness -75")
        expect(YKSettingValidation.brightness(100), "brightness 100")
        expect(!YKSettingValidation.brightness(101), "brightness 101 rejected")
        expect(YKSettingValidation.colorFilterMode(0) && YKSettingValidation.colorFilterMode(5),
               "blend modes 0...5")
        expect(!YKSettingValidation.colorFilterMode(6), "blend mode 6 rejected")
        expect(YKSettingValidation.flashDuration(100) && YKSettingValidation.flashDuration(1500),
               "flash duration ends")
        expect(!YKSettingValidation.flashDuration(150), "flash duration on a 100 ms step only")
        expect(YKSettingValidation.flashInterval(1) && YKSettingValidation.flashInterval(10),
               "flash interval ends")
        expect(!YKSettingValidation.flashInterval(11), "flash interval 11 rejected")
        expect(YKSettingValidation.parallelSources(1) && YKSettingValidation.parallelSources(10),
               "source concurrency ends")
        expect(!YKSettingValidation.parallelSources(11), "source concurrency 11 rejected")
        expect(YKSettingValidation.parallelPages(1) && YKSettingValidation.parallelPages(15),
               "page concurrency ends")
        expect(!YKSettingValidation.parallelPages(16), "page concurrency 16 rejected")
        expect(YKSettingValidation.verticalNavigatorHeight(65)
               && YKSettingValidation.verticalNavigatorHeight(100), "navigator height ends")
        expect(!YKSettingValidation.verticalNavigatorHeight(64), "navigator height 64 rejected")

        // Dependency rules
        let disjoint = YKSettingValidation.categorySelection(included: ["a", "b"], excluded: ["c"])
        expect(disjoint, "disjoint category sets")
        expect(!YKSettingValidation.categorySelection(included: ["a"], excluded: ["a"]),
               "same category in both sets is rejected")
        expect(!YKSettingValidation.categorySelection(included: ["a", "a"], excluded: []),
               "duplicate include is rejected")
        expect(!YKSettingValidation.categorySelection(included: [""], excluded: []), "empty id is rejected")

        // User agent at the HTTP header trust boundary
        expect(YKSettingValidation.userAgent("Mozilla/5.0 (iPhone)"), "normal UA")
        expect(YKSettingValidation.userAgent(""), "empty UA resets to the pinned default")
        expect(YKSettingValidation.userAgent("Mozilla\tSafari"), "tab is an allowed header character")
        expect(!YKSettingValidation.userAgent("Mozilla\r\nX-Test: 1"), "CRLF rejected")
        expect(!YKSettingValidation.userAgent("Mozilla\u{0000}"), "NUL rejected")
        expect(!YKSettingValidation.userAgent("Mozilla/5.0 (iPhone) 日本語"), "non-ASCII rejected")

        // CSV choice rule
        var csv = YKCSVChoice()
        expect(csv.resolved.title && csv.resolved.author && csv.resolved.artist, "all columns by default")
        csv.title = false
        expect(!csv.resolved.title && !csv.resolved.author && !csv.resolved.artist, "title off clears author and artist")
        expect(!csv.isExportable, "nothing to export when title is off")
        csv.title = true
        csv.author = false
        expect(csv.resolved.title && !csv.resolved.author && csv.resolved.artist, "author is independent")
        expect(csv.isExportable, "title is enough to export")

        // Date samples and byte formatting must not be empty
        for option in YKSettingOptions.dateFormats {
            expect(!YKSettingDisplay.dateSample(option.id).isEmpty, "date sample for \(option.id)")
        }
        expect(!YKSettingDisplay.bytes(0).isEmpty, "byte label")
        expect(YKSettingDisplay.categorySelection(included: [], excluded: [], names: [:]) == "All categories",
               "empty category selection means all")
        expect(YKSettingDisplay.defaultCategory("-1", names: [:]) == "Default category",
               "default category label")

        // Registered defaults: one namespace, and a saved value wins
        let suiteName = "youshiki-preferences-check-\(UUID().uuidString)"
        guard let suite = UserDefaults(suiteName: suiteName) else { preconditionFailure("UserDefaults suite") }
        defer { suite.removePersistentDomain(forName: suiteName) }
        YKDefaultRegistry.install(suite)
        expect(suite.string(forKey: "yk.pref_app_theme") == "CATPPUCCIN", "registered theme default")
        expect(suite.object(forKey: "yk.pref_vertical_navigator") as? [String] == ["4"],
               "registered navigator set")
        suite.set("NORD", forKey: "yk.pref_app_theme")
        YKDefaultRegistry.install(suite)
        expect(suite.string(forKey: "yk.pref_app_theme") == "NORD", "register must not overwrite a saved value")
        for key in YKDefaultRegistry.values.keys {
            expect(key.hasPrefix("yk."), "registered keys use the namespace: \(key)")
        }

        print("PreferencesBehaviorCheck PASS: \(keys.count) keys, \(YKDefaultRegistry.values.count) registered values")
    }
}
