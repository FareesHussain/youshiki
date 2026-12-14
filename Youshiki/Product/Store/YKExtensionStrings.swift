import Foundation

/// Static extension UI text. Data such as extension names, package names, store names and URLs
/// is never passed through this table.
@MainActor
enum YKExtensionStrings {
    static var searchPlaceholder: String {
        YKText("Search name, source, URL or id, comma separated")
    }
    static var searchExtensions: String { YKText("Search extensions") }
    static var refreshExtensions: String { YKText("Refresh extensions", key: "action_refresh") }
    static var updates: String { YKText("Updates pending", key: "ext_updates_pending") }
    static var installed: String { YKText("Installed", key: "ext_installed") }
    static var notLoaded: String { YKText("Not loaded", key: "ext_not_loaded") }
    static var available: String { YKText("Available") }
    static var results: String { YKText("Results") }
    static var importing: String { YKText("Importing an APK") }
    static var updateAll: String { YKText("Update all", key: "ext_update_all") }
    static var update: String { YKText("Update", key: "ext_update") }
    static var install: String { YKText("Install", key: "ext_install") }
    static var trust: String { YKText("Trust", key: "ext_trust") }
    static var trusted: String { YKText("Trusted") }
    static var untrusted: String { YKText("Untrusted", key: "ext_untrusted") }
    static var updateAvailable: String { YKText("Update available", key: "ext_updates_pending") }
    static var chooseAPK: String { YKText("Choose APK file") }
    static var extensionStores: String { YKText("Extension stores", key: "extensionStores") }
    static var addStoreURL: String { YKText("Add store URL") }
    static var tryAgain: String { YKText("Try again") }
    static var retryStores: String { YKText("Retry stores") }
    static var refreshSources: String { YKText("Refresh sources") }
    static var cancel: String { YKText("Cancel", key: "action_cancel") }
    static var ok: String { YKText("OK", key: "action_ok") }
    static var add: String { YKText("Add", key: "action_add") }
    static var remove: String { YKText("Remove", key: "ext_remove") }
    static var removeExtension: String { YKText("Remove extension") }
    static var revokeTrust: String { YKText("Revoke trust") }
    static var trustSigner: String { YKText("Trust this signer") }
    static var trustAndInstall: String { YKText("Trust and install") }
    static var clearCookies: String { YKText("Clear cookies", key: "pref_clear_cookies") }
    static var clearingCookies: String { YKText("Clearing cookies…") }
    static var incognito: String { YKText("Incognito mode", key: "pref_incognito_mode") }
    static var cookies: String { YKText("Cookies") }
    static var enableAll: String { YKText("Enable all", key: "action_enable_all") }
    static var disableAll: String { YKText("Disable all", key: "action_disable_all") }
    static var sources: String { YKText("Sources") }
    static var options: String { YKText("Options") }
    static var extensionTitle: String { YKText("Extension") }
    static var extensionInfo: String { YKText("Extension info", key: "label_extension_info") }
    static var extensionUnavailable: String { YKText("Extension unavailable") }
    static var goBack: String { YKText("Go back") }
    static var noSources: String { YKText("No sources") }
    static var noSourcesBody: String { YKText("This extension loaded no source.") }
    static var notInstalled: String { YKText("This extension is not installed. It may have been removed.") }
    static var signerNotFetched: String { YKText("Signer not fetched yet") }
    static var noSigner: String { YKText("No signer") }
    static var notTrusted: String { YKText("Not trusted") }
    static var trustedBody: String {
        YKText("This package and signer are trusted. Revoking trust stops later updates until you trust it again.")
    }
    static var notTrustedBody: String {
        YKText("This package is installed but its signer is not trusted.")
    }
    static var apkSHA: String { YKText("APK SHA-256") }
    static var signer: String { YKText("Signer SHA-256") }
    static var version: String { YKText("Version", key: "ext_info_version") }
    static var language: String { YKText("Language", key: "ext_info_language") }
    static var warning: String { YKText("Warning", key: "ext_info_warning") }
    static var contentWarning: String { YKText("Content warning") }
    static var openStore: String { YKText("Open store website") }
    static var copySigner: String { YKText("Copy signer", key: "action_copy_to_clipboard") }
    static var signerCopied: String { YKText("Signer copied") }
    static var storeURLCopied: String { YKText("Store URL copied") }
    static var sourceSettings: String { YKText("Source settings", key: "source_settings") }
    static var sourceEnabled: String { YKText("Source enabled") }
    static var checked: String { YKText("Checked") }
    static var notCheckedYet: String { YKText("Not checked yet") }
    static var noStores: String { YKText("No extension stores") }
    static var noStoresBody: String {
        YKText("Add a store index URL to list available extensions. Extensions that are already installed stay installed.")
    }
    static var storeListUnavailable: String { YKText("The store list is unavailable") }
    static var storeListCannotBeRead: String { YKText("The extension store list cannot be read.") }
    static var storeMetadataNotSaved: String { YKText("The store metadata could not be saved.") }
    static var storeDidNotAnswer: String { YKText("The store did not answer.") }
    static var storeURLInvalid: String { YKText("The store URL is not valid.") }
    static var addStoreTitle: String { YKText("Add extension store", key: "extensionStoresScreen.addStore.title") }
    static var storeIndexURL: String { YKText("Store index URL", key: "extensionStoresScreen.addStoreInput.inputLabel") }
    static var checkStore: String { YKText("Check store") }
    static var checkingStore: String { YKText("Checking…", key: "extensionStoresScreen.addStore.processing") }
    static var readingStoreIndex: String { YKText("Reading the store index…") }
    static var storeAlreadyAdded: String {
        YKText("This extension store already exists", key: "extensionStoresScreen.addStore.alreadyExists")
    }
    static var invalidStoreURL: String { YKText("Enter an HTTP or HTTPS index URL.") }
    static var storeReviewNote: String {
        YKText("Every APK from this store must carry this key. Installing an extension still asks you to trust its package and signer.")
    }
    static var legacyRepository: String { YKText("Legacy repository layout.") }
    static var addStore: String { YKText("Add store") }
    static var refreshStores: String { YKText("Refresh stores") }
    static var removeStore: String { YKText("Remove store") }
    static var removeExtensionStore: String { YKText("Remove extension store", key: "extensionStoresScreen.deleteStore.title") }
    static var cannotOpenStoreWebsite: String { YKText("Cannot open the store website") }
    static var cannotOpenLink: String { YKText("Cannot open the link") }
    static var storeNotRemoved: String { YKText("The store was not removed") }
    static var installedStays: String {
        YKText("Installed extensions stay installed and library data is untouched.")
    }
    static var trustSheetTitle: String { YKText("Trust extension") }
    static var packageAndSigner: String { YKText("Package and signer") }
    static var aboutToInstall: String { YKText("About to install") }
    static var trustInstallBody: String {
        YKText("The APK is checked and ready to convert. It runs as trusted code with the app's permissions.")
    }
    static var trustUpdateBody: String {
        YKText("This update keeps the installed signer. No source settings or library data change.")
    }
    static var trustOnlyBody: String {
        YKText("The extension is on the device. Trust lets this app use its sources again.")
    }
    static var cannotTrust: String { YKText("Cannot trust this extension") }
    static var cannotTrustNoSigner: String {
        YKText("The installed APK has no SHA-256 signer fingerprint.")
    }
    static var apkNotInstalled: String { YKText("The APK was not installed") }
    static var extensionsDidNotUpdate: String { YKText("Some extensions did not update") }
    static var extensionNotRemoved: String { YKText("The extension was not removed") }
    static var extensionRemoved: String { YKText("Extension removed") }
    static var extensionRemovedFilesLeft: String { YKText("Extension removed with files left") }
    static var extensionsUnavailable: String { YKText("Extensions are unavailable") }
    static var noExtensionsAvailable: String { YKText("No extensions available") }
    static var noMatchInStores: String { YKText("No match in the stores") }
    static var noMatch: String { YKText("No extensions match") }
    static var noMatchBody: String { YKText("Try fewer comma-separated terms.") }
    static var storeReadFailure: String { YKText("Some stores could not be read") }
    static var storeFileError: String { YKText("Store file error") }
    static var sourceListNotRefreshed: String { YKText("The source list did not refresh") }
    static var extensionsUpdated: String { YKText("Extensions updated") }
    static var sourceError: String { YKText("Source error") }
    static var filtered: String { YKText("Filtered", key: "ext_filtered") }
    static var differentSigner: String { YKText("Different signer") }
    static var installedDifferentSigner: String { YKText("Installed with a different signer") }
    static var signerVerified: String { YKText("Signer verified") }
    static var builtForLibrary: String { YKText("Built for library") }
    static var thisAppRuns: String { YKText("This app runs 1.4 and 1.6.") }
    static var theAPKHasNoSigner: String { YKText("The APK has no signer") }
    static var installing: String { YKText("Installing", key: "ext_installing") }
    static var downloading: String { YKText("Downloading", key: "ext_downloading") }
    static var preparing: String { YKText("Preparing…") }
    static var checkingAPK: String { YKText("Checking the APK and its signer…") }
    static var converting: String { YKText("Converting and loading…") }

    static func versionLabel(_ value: String) -> String {
        value.isEmpty ? YKText("Version unknown") : "\(version) \(value)"
    }

    static func libraryLabel(_ value: String) -> String {
        "\(YKText("library")) \(value)"
    }

    static func sourceCount(_ count: Int) -> String {
        count == 1 ? YKText("1 source") : "\(count) \(YKText("sources"))"
    }

    static func extensionCount(_ count: Int) -> String {
        count == 1 ? YKText("1 extension") : "\(count) \(YKText("extensions"))"
    }

    static func clearedCookies(_ count: Int) -> String {
        count == 1 ? YKText("Cleared 1 cookie.") : "\(YKText("Cleared")) \(count) \(YKText("cookies."))"
    }

    static func language(_ codes: [String]) -> String {
        let values = Set(codes.filter { !$0.isEmpty })
        if values.isEmpty { return "" }
        if values.count > 1 || values.contains("all") { return YKText("All") }
        return YKLocalization.languageName(values.first!)
    }

    static func warning(_ warning: StoreExtension.Warning) -> String? {
        switch warning {
        case .safe: nil
        case .mixed: YKText("Mixed", key: "ext_content_warning_mixed")
        case .nsfw: YKText("18+", key: "ext_content_warning_nsfw")
        }
    }

    static func status(_ status: ExtensionStatus) -> String? {
        switch status {
        case .active: nil
        case .untrusted: untrusted
        case .unsigned: YKText("Unsigned")
        case .filtered: YKText("Filtered", key: "ext_filtered")
        case .unsupportedLibrary(let version): "\(builtForLibrary) \(version)"
        case .failed: YKText("Error")
        }
    }
}
