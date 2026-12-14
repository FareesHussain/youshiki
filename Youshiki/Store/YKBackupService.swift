import Foundation

// Backup create, preview and merge restore for Mihon v0.21.2 `.tachibk` files.
// The wire codec lives in Product/Backup/YKBackupWire.swift. One restore runs at a
// time, every file is decoded and validated before owner data changes, and an
// interrupted restore resumes from a durable journal.

struct YKBackupOptions: Codable, Sendable, Equatable {
    var libraryEntries = true
    var categories = true
    var chapters = true
    var tracking = true
    var history = true
    var readEntries = true
    var appSettings = true
    var extensionStores = true
    var sourceSettings = true
    var privateSettings = false

    static let automatic = YKBackupOptions()

    func canCreate() -> Bool {
        libraryEntries || categories || appSettings || extensionStores || sourceSettings
    }
}

struct YKRestoreOptions: Codable, Sendable, Equatable {
    var libraryEntries = true
    var categories = true
    var appSettings = true
    var extensionStores = true
    var sourceSettings = true
    /// Mihon has no restore toggle for private values. Youshiki keeps them out unless
    /// the owner asks for them.
    var includePrivateSettings = false

    static let all = YKRestoreOptions()

    func canRestore() -> Bool {
        libraryEntries || categories || appSettings || extensionStores || sourceSettings
    }
}

struct YKBackupResult: Sendable, Equatable {
    let url: URL
    let bytes: Int64
    let mangas: Int
    let chapters: Int
    let history: Int
    let tracking: Int
    let categories: Int
    let sources: Int
    let preferences: Int
    let sourcePreferences: Int
    let extensionStores: Int
    var warnings: [String] = []
    var automatic = false
}

struct YKBackupPreview: Sendable, Equatable {
    let url: URL
    let fileBytes: Int64
    let libraryEntries: Int
    let readEntries: Int
    let chapters: Int
    let history: Int
    let tracking: Int
    let categories: Int
    let sources: [YKBackupSourceInfo]
    let missingSources: [String]
    let missingTrackers: [String]
    let preferences: Int
    let privatePreferences: Int
    let sourcePreferences: Int
    let extensionStores: Int
    var warnings: [String] = []
}

struct YKBackupSourceInfo: Sendable, Equatable, Hashable {
    let sourceID: Int64
    let name: String
}

struct YKRestoreResult: Sendable, Equatable {
    let mangas: Int
    let chapters: Int
    let history: Int
    let tracking: Int
    let categories: Int
    let preferencesApplied: Int
    let sourcePreferencesApplied: Int
    let extensionStores: Int
    var missingSources: [String] = []
    var missingTrackers: [String] = []
    var warnings: [String] = []
}

struct YKBackupFile: Sendable, Equatable, Identifiable {
    let url: URL
    let bytes: Int64
    let createdAt: Date
    let automatic: Bool

    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

struct YKStorageSummary: Sendable, Equatable {
    let libraryBytes: Int64
    let localSourceBytes: Int64
    let downloadBytes: Int64
    let backupBytes: Int64
    let cacheBytes: Int64
    let freeBytes: Int64
}

struct YKCSVOptions: Sendable, Equatable {
    var includeTitle = true
    var includeAuthor = true
    var includeArtist = true
}

struct YKFileResult: Sendable, Equatable {
    let url: URL
    let bytes: Int64
    let rows: Int
}

enum YKBackupError: LocalizedError {
    case restoreInProgress
    case emptyOptions
    case sourceListUnavailable
    case fileTooLarge(Int64)
    case recoveryPending(String)
    case createFailed(String)

    var errorDescription: String? {
        switch self {
        case .restoreInProgress:
            "A restore is already running. Wait for it to finish."
        case .emptyOptions:
            "Select at least one item to include."
        case .sourceListUnavailable:
            "The source engine is not ready. Try again in a moment."
        case .fileTooLarge(let bytes):
            "The backup is \(bytes) bytes. This app reads backups up to \(YKBackupLimits.compressedBytes) bytes."
        case .recoveryPending(let detail):
            "The last restore did not finish. \(detail)"
        case .createFailed(let detail):
            "The backup could not be written. \(detail)"
        }
    }
}

@MainActor
final class YKBackupService {
    private let context: YKAppContext
    private let paths: AppPaths
    private static var restoreActive = false

    init(context: YKAppContext) {
        self.context = context
        paths = context.paths
        // Older builds retained missing-source settings here. They cannot be classified
        // safely, so remove the whole folder instead of re-exporting opaque credentials.
        try? FileManager.default.removeItem(at: paths.root
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent("PendingSourcePreferences", isDirectory: true))
    }

    // MARK: Paths

    private var backupDirectory: URL { paths.root.appendingPathComponent("Backups", isDirectory: true) }
    private var localSourceDirectory: URL {
        paths.root.appendingPathComponent(YKLocalSource.baseDirectoryName, isDirectory: true)
    }

    // MARK: Create

    func create(options: YKBackupOptions = YKBackupOptions()) async throws -> YKBackupResult {
        try await create(options: options, automatic: false)
    }

    private func create(options: YKBackupOptions, automatic: Bool) async throws -> YKBackupResult {
        guard options.canCreate() else { throw YKBackupError.emptyOptions }
        _ = try? await recoverInterruptedRestore()

        var warnings: [String] = []
        let reading = try await context.reading.snapshot()
        let library = try await context.library.entries()
        let installed: [YKSource]
        do {
            installed = try await YKEngineAPI.sources(paths: paths)
        } catch {
            installed = []
            warnings.append("The source list is not available. Source names come from saved metadata.")
        }

        var sourcePreferences: [YKBackupSourcePreferences] = []
        if options.sourceSettings {
            sourcePreferences = await exportSourcePreferences(installed: installed,
                                                              includePrivate: options.privateSettings,
                                                              warnings: &warnings)
        }
        var stores: [YKBackupExtensionStore] = []
        if options.extensionStores {
            do {
                let records = try ExtensionStoreRegistry(root: paths.root).loadOrSeed()
                stores = records.map(Self.backupStore)
            } catch {
                warnings.append("The extension store list could not be read: \(error.localizedDescription)")
            }
        }

        let units = Self.makeUnits(reading: reading, library: library, installed: installed,
                                   options: options,
                                   preferences: options.appSettings ? context.preferences.values() : [:],
                                   sourcePreferences: sourcePreferences, stores: stores,
                                   warnings: warnings)
        let document = try await Task.detached(priority: .utility) {
            try Self.document(from: units)
        }.value
        let hasContent = !document.manga.isEmpty || !document.categories.isEmpty
            || !document.preferences.isEmpty || !document.sourcePreferences.isEmpty
            || !document.extensionStores.isEmpty
        guard hasContent else { throw YKBackupError.emptyOptions }

        let data = try await Task.detached(priority: .utility) {
            try YKBackupWire.encodeFile(document)
        }.value

        let url = try await writeBackup(data, automatic: automatic)
        // Read the written file back before reporting success. A bad file is deleted.
        do {
            let check = try await Task.detached(priority: .utility) {
                try YKBackupWire.decodeFile(Data(contentsOf: url))
            }.value
            guard check.manga.count == document.manga.count else {
                throw YKBackupError.createFailed("The written backup holds a different entry count.")
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }

        if automatic {
            pruneAutomaticBackups()
            context.preferences.set(Int(Date().timeIntervalSince1970 * 1000), for: "last_auto_backup_timestamp")
        }

        return YKBackupResult(
            url: url, bytes: Int64(data.count), mangas: document.manga.count,
            chapters: document.manga.reduce(0) { $0 + $1.chapters.count },
            history: document.manga.reduce(0) { $0 + $1.history.count },
            tracking: document.manga.reduce(0) { $0 + $1.tracking.count },
            categories: document.categories.count, sources: document.sources.count,
            preferences: document.preferences.count, sourcePreferences: document.sourcePreferences.count,
            extensionStores: document.extensionStores.count, warnings: warnings, automatic: automatic
        )
    }

    func runAutomaticBackupIfDue() async throws -> YKBackupResult? {
        let interval = context.preferences.int("backup_interval", default: 12)
        guard interval > 0 else { return nil }
        let last = context.preferences.int("last_auto_backup_timestamp", default: 0)
        let now = Date().timeIntervalSince1970 * 1000
        guard last <= 0 || now - Double(last) >= Double(interval) * 3_600_000 else { return nil }
        return try await runAutomaticBackup()
    }

    func runAutomaticBackup() async throws -> YKBackupResult {
        try await create(options: .automatic)
    }

    func nextScheduledDate() -> Date? {
        let interval = context.preferences.int("backup_interval", default: 12)
        guard interval > 0 else { return nil }
        let last = context.preferences.int("last_auto_backup_timestamp", default: 0)
        let base = last > 0 ? Date(timeIntervalSince1970: Double(last) / 1000) : Date()
        return base.addingTimeInterval(Double(interval) * 3_600)
    }

    // MARK: Preview

    func preview(fileURL: URL) async throws -> YKBackupPreview {
        let values = try fileValues(fileURL)
        let installed = try? await YKEngineAPI.sources(paths: paths)
        var warnings = values.warnings
        if installed == nil {
            warnings.append("Sources cannot be checked until the engine is ready.")
        }
        let missingSources = Self.missingSources(in: values.document, installed: installed)
        let missingTrackers = await Self.missingTrackers(in: values.document)

        let favorites = values.document.manga.filter(\.favorite)
        let read = values.document.manga.filter { !$0.favorite }
        let privateCount = values.document.preferences.filter { Self.isPrivate($0.key) }.count
            + values.document.sourcePreferences.reduce(0) { total, group in
                total + group.preferences.filter { Self.isPrivate($0.key) }.count
            }
        return YKBackupPreview(
            url: fileURL, fileBytes: values.bytes,
            libraryEntries: favorites.count, readEntries: read.count,
            chapters: values.document.manga.reduce(0) { $0 + $1.chapters.count },
            history: values.document.manga.reduce(0) { $0 + $1.history.count },
            tracking: values.document.manga.reduce(0) { $0 + $1.tracking.count },
            categories: values.document.categories.count,
            sources: values.document.sources.map {
                YKBackupSourceInfo(sourceID: $0.sourceID, name: Self.sourceName($0))
            }.sorted { $0.sourceID < $1.sourceID },
            missingSources: missingSources,
            missingTrackers: missingTrackers,
            preferences: values.document.preferences.count,
            privatePreferences: privateCount,
            sourcePreferences: values.document.sourcePreferences.count,
            extensionStores: values.document.extensionStores.count,
            warnings: warnings
        )
    }

    // MARK: Restore

    func restore(fileURL: URL, options: YKRestoreOptions = .all) async throws -> YKRestoreResult {
        guard options.canRestore() else { throw YKBackupError.emptyOptions }
        guard !Self.restoreActive else { throw YKBackupError.restoreInProgress }
        Self.restoreActive = true
        defer { Self.restoreActive = false }

        if FileManager.default.fileExists(atPath: journalURL.path) {
            _ = try? await recoverInterruptedRestoreLocked()
            if FileManager.default.fileExists(atPath: journalURL.path) {
                throw YKBackupError.recoveryPending("The previous restore still has a journal. Open Settings and retry.")
            }
        }

        let values = try fileValues(fileURL)
        let installed = try await installedSourcesForRestore()
        var warnings = values.warnings
        if installed == nil {
            warnings.append("The source list is not available. Saved sources become stubs.")
        }
        let plan = Self.makeRestorePlan(document: values.document, installed: installed ?? [],
                                        options: options,
                                        existingCategories: (try? await context.reading.snapshot().categories) ?? [])
        let journal = YKRestoreJournal(backupPath: fileURL.path, options: options,
                                       startedAt: Date(), mangas: plan.state.mangas.count,
                                       chapters: plan.chapters)
        try writeJournal(journal)
        do {
            let result = try await apply(plan: plan, document: values.document, options: options,
                                         installed: installed ?? [], warnings: warnings)
            try? FileManager.default.removeItem(at: journalURL)
            return result
        } catch {
            // The journal stays so the next launch or restore can replay the idempotent merge.
            throw error
        }
    }

    func recoverInterruptedRestore() async throws -> YKRestoreResult? {
        guard !Self.restoreActive else { return nil }
        Self.restoreActive = true
        defer { Self.restoreActive = false }
        return try await recoverInterruptedRestoreLocked()
    }

    private func recoverInterruptedRestoreLocked() async throws -> YKRestoreResult? {
        guard let data = try? Data(contentsOf: journalURL) else { return nil }
        let journal: YKRestoreJournal
        do {
            journal = try JSONDecoder().decode(YKRestoreJournal.self, from: data)
        } catch {
            try? FileManager.default.removeItem(at: journalURL)
            return nil
        }
        let fileURL = URL(fileURLWithPath: journal.backupPath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            try? FileManager.default.removeItem(at: journalURL)
            throw YKBackupError.recoveryPending(
                "The backup file of the interrupted restore is gone, so the remaining rows cannot be applied. The data already merged stays."
            )
        }
        let values = try fileValues(fileURL)
        let installed = try? await YKEngineAPI.sources(paths: paths)
        let plan = Self.makeRestorePlan(document: values.document, installed: installed ?? [],
                                        options: journal.options,
                                        existingCategories: (try? await context.reading.snapshot().categories) ?? [])
        let result = try await apply(plan: plan, document: values.document, options: journal.options,
                                     installed: installed ?? [], warnings: values.warnings)
        try? FileManager.default.removeItem(at: journalURL)
        return result
    }

    private func apply(plan: YKRestorePlan, document: YKBackupDocument,
                       options: YKRestoreOptions, installed: [YKSource],
                       warnings: [String]) async throws -> YKRestoreResult {
        var warnings = warnings
        if options.libraryEntries {
            try await context.reading.merge(plan.state)
            NotificationCenter.default.post(name: .ykReadingChanged, object: nil)

            var entries: [LibraryEntry] = []
            for manga in plan.state.mangas.values where plan.favoriteIDs.contains(manga.id) {
                let existing = try await context.library.entry(id: manga.id)
                let chapters = plan.state.chapters[manga.id] ?? []
                let unread = chapters.reduce(0) { total, chapter in
                    plan.state.progress[chapter.id]?.isRead == true ? total : total + 1
                }
                let latest = plan.state.history.filter { $0.manga.id == manga.id }.max { $0.lastReadAt < $1.lastReadAt }
                let status = Self.libraryStatus(manga.status)
                entries.append(LibraryEntry(
                    sourceID: manga.sourceID, mangaURL: manga.url, title: manga.title,
                    author: manga.author, thumbnailURL: manga.thumbnailURL, status: status,
                    lastReadChapterURL: latest?.chapter.url,
                    lastReadAt: latest?.lastReadAt,
                    unreadCount: unread,
                    addedAt: existing?.addedAt ?? plan.addedDates[manga.id] ?? Date()
                ))
            }
            for entry in entries { try await context.library.upsert(entry) }
            if !entries.isEmpty { NotificationCenter.default.post(name: .ykLibraryChanged, object: nil) }
        }

        var preferencesApplied = 0
        if options.appSettings {
            let restored = try restorePreferences(document.preferences, storedCategories: plan.categoriesByBackupID,
                                                  includePrivate: options.includePrivateSettings,
                                                  warnings: &warnings)
            preferencesApplied = restored
            if restored > 0 {
                warnings.append("\(restored) app settings merged.")
                do {
                    try YKExtensionSettings.saveContentWarningPolicy(preferences: context.preferences,
                                                                     paths: paths)
                } catch {
                    warnings.append("The content warning policy was not applied: \(error.localizedDescription)")
                }
                let userAgent = context.preferences.string("default_user_agent", default: "")
                let doh = context.preferences.int("doh_provider", default: -1)
                do {
                    let configuration = try await YKEngineAPI.configureNetwork(paths: paths, userAgent: userAgent,
                                                                               dohProvider: doh)
                    if configuration.restartRequired {
                        warnings.append("Network settings are saved; they apply on the next launch.")
                    }
                } catch {
                    warnings.append("Network settings were not saved: \(error.localizedDescription)")
                }
            }
        }

        var sourceApplied = 0
        if options.sourceSettings {
            let outcome = await restoreSourcePreferences(document.sourcePreferences,
                                                         installed: installed,
                                                         includePrivate: options.includePrivateSettings)
            sourceApplied = outcome.applied
            warnings.append(contentsOf: outcome.warnings)
        }

        var storeCount = 0
        if options.extensionStores {
            let outcome = restoreExtensionStores(document.extensionStores)
            storeCount = outcome.applied
            warnings.append(contentsOf: outcome.warnings)
            if outcome.applied > 0 { NotificationCenter.default.post(name: .ykExtensionsChanged, object: nil) }
        }

        let missingSources = Self.missingSources(in: document, installed: installed)
        let missingTrackers = await Self.missingTrackers(in: document)
        return YKRestoreResult(
            mangas: plan.state.mangas.count,
            chapters: plan.chapters,
            history: plan.state.history.count,
            tracking: plan.state.tracks.count,
            categories: options.categories ? plan.state.categories.count : 0,
            preferencesApplied: preferencesApplied,
            sourcePreferencesApplied: sourceApplied,
            extensionStores: storeCount,
            missingSources: missingSources,
            missingTrackers: missingTrackers,
            warnings: warnings
        )
    }

    // MARK: Preferences restore

    private func restorePreferences(_ incoming: [YKBackupPreference],
                                    storedCategories: [Int64: YKCategory],
                                    includePrivate: Bool,
                                    warnings: inout [String]) throws -> Int {
        var values: [String: YKValue] = [:]
        let current = context.preferences.values()
        for preference in incoming {
            if !includePrivate, Self.isPrivate(preference.key) { continue }
            if preference.key.hasPrefix("__APP_STATE_") { continue }
            if preference.key.hasPrefix("backup_source_preferences_") { continue }
            if !includePrivate, Self.looksSecret(preference.key) { continue }
            let key = preference.key
            var value = Self.value(preference.value)
            if key == "default_category", case .int(let number) = value {
                if number <= 0 { value = .string("-1") }
                else if let category = storedCategories[Int64(number)] { value = .string(category.id) }
                else { continue }
            } else if Self.categoryPreferenceKeys.contains(key), case .array(let items) = value {
                let restoredIDs = Set(storedCategories.values.map(\.id))
                let mapped = items.compactMap { item -> YKValue? in
                    guard case .string(let text) = item else { return nil }
                    if let number = Int64(text) { return storedCategories[number].map { .string($0.id) } }
                    return restoredIDs.contains(text) ? .string(text) : nil
                }
                guard items.isEmpty || mapped.count == items.count else {
                    warnings.append("Setting \(key) kept its current categories because the backup has an unknown category.")
                    continue
                }
                value = .array(mapped)
            }
            if let existing = current[key], !Self.sameShape(existing, value) {
                warnings.append("Setting \(key) has a different type and was kept.")
                continue
            }
            values[key] = value
        }
        guard !values.isEmpty else { return 0 }
        do {
            try context.preferences.restore(values)
            return values.count
        } catch {
            warnings.append("Some app settings could not merge: \(error.localizedDescription)")
            return 0
        }
    }

    nonisolated private static let categoryPreferenceKeys: Set<String> = [
        "library_update_categories", "library_update_categories_exclude",
        "remove_exclude_categories", "download_new_categories", "download_new_categories_exclude",
    ]

    // MARK: Source preferences

    private func exportSourcePreferences(installed: [YKSource], includePrivate: Bool,
                                         warnings: inout [String]) async -> [YKBackupSourcePreferences] {
        var groups: [YKBackupSourcePreferences] = []
        for source in installed {
            let stable = source.stableID.isEmpty ? source.id : source.stableID
            do {
                let preferences = try await YKEngineAPI.sourcePreferences(sourceID: source.id)
                let values = preferences.compactMap { preference -> YKBackupPreference? in
                    guard YKBackupCredentialPolicy.allowsSourcePreferenceExport(
                        key: preference.key, inputType: preference.input?.inputType,
                        includePrivate: includePrivate) else { return nil }
                    guard let value = Self.preferenceValue(preference.value) else { return nil }
                    return YKBackupPreference(key: preference.key, value: value)
                }
                if !values.isEmpty {
                    groups.append(YKBackupSourcePreferences(sourceKey: "source_\(stable)", preferences: values))
                }
            } catch {
                warnings.append("Settings for \(source.name) could not be read.")
            }
        }
        return groups
    }

    private func restoreSourcePreferences(_ groups: [YKBackupSourcePreferences],
                                          installed: [YKSource],
                                          includePrivate: Bool) async -> (applied: Int, warnings: [String]) {
        var applied = 0
        var warnings: [String] = []
        for group in groups {
            guard group.sourceKey.hasPrefix("source_") else {
                warnings.append("A source settings group has no source key.")
                continue
            }
            let stable = String(group.sourceKey.dropFirst("source_".count))
            guard let source = installed.first(where: { $0.stableID == stable || $0.id == stable }) else {
                warnings.append("Source \(stable) is not installed. Its settings are not applied until the source is installed.")
                continue
            }
            // The live model is the only trustworthy classifier for opaque keys and
            // password input types. Without it, the group is deferred, never guessed.
            guard let model = try? await YKEngineAPI.sourcePreferences(sourceID: source.id) else {
                warnings.append("Settings for \(source.name) were not applied: the source model is unavailable.")
                continue
            }
            // ponytail: A backup omits credentials. Restore account-capable source settings by hand to keep the server/key pair intact.
            if model.contains(where: { YKBackupCredentialPolicy.isCredential(key: $0.key, inputType: $0.input?.inputType) }) {
                warnings.append("\(source.name) has account settings. Restore its source settings by hand to keep credentials on their server.")
                continue
            }
            var inputTypes: [String: Int?] = [:]
            for preference in model { inputTypes[preference.key] = preference.input?.inputType }
            var values: [String: YKValue] = [:]
            var skipped = 0
            for preference in group.preferences {
                guard let inputType = inputTypes[preference.key] else {
                    skipped += 1
                    continue
                }
                let key = preference.key
                let privateKey = YKBackupCredentialPolicy.isPrivateKey(key)
                let credential = YKBackupCredentialPolicy.isCredential(key: key, inputType: inputType)
                if credential || (!includePrivate && privateKey) {
                    skipped += 1
                    continue
                }
                values[key] = Self.value(preference.value)
            }
            if skipped > 0 {
                warnings.append("\(source.name) kept \(skipped) unknown or private settings out of the restore.")
            }
            guard !values.isEmpty else { continue }
            do {
                let update = try await YKEngineAPI.setSourcePreferences(sourceID: source.id, values: values)
                applied += update.applied.count
                if !update.rejected.isEmpty {
                    warnings.append("\(source.name) rejected \(update.rejected.count) settings.")
                }
            } catch {
                warnings.append("Settings for \(source.name) could not merge: \(error.localizedDescription)")
            }
        }
        return (applied, warnings)
    }

    // MARK: Extension stores

    private func restoreExtensionStores(_ stores: [YKBackupExtensionStore]) -> (applied: Int, warnings: [String]) {
        guard !stores.isEmpty else { return (0, []) }
        let registry = ExtensionStoreRegistry(root: paths.root)
        var applied = 0
        var warnings: [String] = []
        for store in stores {
            let record = ExtensionStoreRecord(
                indexURL: store.indexURL,
                name: store.name.isEmpty ? store.indexURL : store.name,
                badgeLabel: store.badgeLabel ?? (store.name.isEmpty ? store.indexURL : store.name),
                signingKey: store.signingKey,
                contactWebsite: store.contactWebsite,
                contactDiscord: store.contactDiscord,
                isLegacy: store.isLegacy ?? true,
                extensionListURL: store.extensionListURL,
                resolvedIndexURL: store.indexURL,
                lastCheckedAt: nil, lastError: nil
            )
            do {
                _ = try registry.upsert(record)
                applied += 1
            } catch {
                warnings.append("Extension store \(store.name) was not added: \(error.localizedDescription)")
            }
        }
        return (applied, warnings)
    }

    // MARK: CSV

    func exportCSV(options: YKCSVOptions = YKCSVOptions()) async throws -> YKFileResult {
        let entries = try await context.library.sortedEntries()
        let reading = try await context.reading.snapshot()
        let rows = entries.map { entry -> YKBackupCSV.Row in
            let manga = reading.mangas[entry.id]
            return YKBackupCSV.Row(title: entry.title,
                                   author: manga?.author ?? entry.author,
                                   artist: manga?.artist)
        }
        let csv = YKBackupCSV.encode(rows, options: .init(includeTitle: options.includeTitle,
                                                          includeAuthor: options.includeAuthor,
                                                          includeArtist: options.includeArtist))
        let directory = paths.caches.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = Self.uniqueURL(in: directory, base: "youshiki_\(Self.stamp())", extension: "csv")
        let data = Data(csv.utf8)
        try data.write(to: url, options: .atomic)
        return YKFileResult(url: url, bytes: Int64(data.count), rows: rows.count)
    }

    // MARK: Files and storage

    func backupFiles() throws -> [YKBackupFile] {
        guard FileManager.default.fileExists(atPath: backupDirectory.path) else { return [] }
        let names = try FileManager.default.contentsOfDirectory(atPath: backupDirectory.path)
        return try names.filter { $0.hasSuffix(".tachibk") }.compactMap { name -> YKBackupFile? in
            let url = backupDirectory.appendingPathComponent(name)
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
            guard values.isRegularFile == true else { return nil }
            return YKBackupFile(url: url, bytes: Int64(values.fileSize ?? 0),
                                createdAt: values.contentModificationDate ?? Date(),
                                automatic: !name.contains("-manual"))
        }.sorted { $0.createdAt > $1.createdAt }
    }

    func storageSummary() async throws -> YKStorageSummary {
        let library = Self.bytes([paths.root.appendingPathComponent("library.json"),
                                  paths.root.appendingPathComponent("reading.json")])
        let local = Self.directoryBytes(localSourceDirectory)
        let downloads = Self.directoryBytes(paths.root.appendingPathComponent("Downloads", isDirectory: true))
        let backups = Self.directoryBytes(backupDirectory)
        let cache = Self.directoryBytes(paths.caches)
        let free = (try? paths.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        return YKStorageSummary(libraryBytes: library, localSourceBytes: local,
                                downloadBytes: downloads, backupBytes: backups,
                                cacheBytes: cache, freeBytes: free)
    }

    // MARK: Journal

    private var journalURL: URL { backupDirectory.appendingPathComponent("restore-journal.json") }

    private func writeJournal(_ journal: YKRestoreJournal) throws {
        try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(journal)
        try data.write(to: journalURL, options: .atomic)
    }

    // MARK: Files

    private struct FileValues {
        let document: YKBackupDocument
        let bytes: Int64
        var warnings: [String]
    }

    private func fileValues(_ fileURL: URL) throws -> FileValues {
        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values.fileSize ?? 0)
        guard size <= Int64(YKBackupLimits.compressedBytes) else { throw YKBackupError.fileTooLarge(size) }
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let document = try YKBackupWire.decodeFile(data)
        let checked = Self.validate(document)
        return FileValues(document: document, bytes: Int64(data.count), warnings: checked)
    }

    private func writeBackup(_ data: Data, automatic: Bool) async throws -> URL {
        try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let suffix = automatic ? "" : "-manual"
        let url = Self.uniqueURL(in: backupDirectory,
                                 base: "\(YKBackupWire.bundleIdentifier)_\(Self.stamp())\(suffix)",
                                 extension: "tachibk")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw YKBackupError.createFailed(error.localizedDescription)
        }
    }

    private func pruneAutomaticBackups() {
        guard let files = try? backupFiles() else { return }
        let automatic = files.filter(\.automatic).map(\.name)
        let expired = Set(YKBackupRetention.expired(automatic))
        for file in files where expired.contains(file.name) {
            try? FileManager.default.removeItem(at: file.url)
        }
    }

    // MARK: Source list

    private func installedSourcesForRestore() async throws -> [YKSource]? {
        do { return try await YKEngineAPI.sources(paths: paths) } catch { return nil }
    }

    // MARK: Static planning

    private struct Units {
        var reading: YKReadingState
        var library: [LibraryEntry]
        var installed: [YKSource]
        var options: YKBackupOptions
        var preferences: [String: YKValue]
        var sourcePreferences: [YKBackupSourcePreferences]
        var stores: [YKBackupExtensionStore]
        var warnings: [String]
    }

    nonisolated private static func makeUnits(reading: YKReadingState, library: [LibraryEntry], installed: [YKSource],
                                  options: YKBackupOptions, preferences: [String: YKValue],
                                  sourcePreferences: [YKBackupSourcePreferences],
                                  stores: [YKBackupExtensionStore], warnings: [String]) -> Units {
        Units(reading: reading, library: library, installed: installed, options: options,
              preferences: preferences,
              sourcePreferences: sourcePreferences, stores: stores, warnings: warnings)
    }

    nonisolated private static func document(from units: Units) throws -> YKBackupDocument {
        var document = YKBackupDocument()
        let libraryIDs = Set(units.library.map(\.id))
        var sourceNames: [String: String] = [:]
        var sourceStable: [String: String] = [:]
        for source in units.installed {
            sourceNames[source.id] = source.name
            sourceStable[source.id] = source.stableID
        }

        var mangas: [YKBackupManga] = []
        var usedSources: [Int64: YKBackupSource] = [:]
        var categoryOrderByID: [String: Int64] = [:]
        var categoryRows: [YKBackupCategory] = []

        if units.options.categories {
            for (index, category) in units.reading.categories.enumerated() {
                let order = Int64(category.order >= 0 ? category.order : index)
                categoryOrderByID[category.id] = order
                categoryRows.append(YKBackupCategory(
                    name: category.name, order: order, id: order + 1,
                    flags: categoryFlags(sort: category.sort, ascending: category.ascending)
                ))
            }
            categoryRows.sort { $0.order < $1.order }
            document.categories = categoryRows
        }

        let mangaIDs = Set(units.reading.mangas.keys).union(libraryIDs)
        for mangaID in mangaIDs.sorted() {
            guard let stored = units.reading.mangas[mangaID] else { continue }
            let inLibrary = libraryIDs.contains(mangaID)
            if !inLibrary, !units.options.readEntries { continue }
            if !units.options.libraryEntries { continue }
            let sourceID = stored.stableSourceID.flatMap(Int64.init) ?? numericSourceID(stored.sourceID)
            let sourceName = sourceNames[stored.sourceID] ?? stored.sourceName ?? "Source \(sourceID)"
            usedSources[sourceID] = YKBackupSource(name: sourceName, sourceID: sourceID,
                                                   nativeSourceID: stored.sourceID)
            let chapters = units.reading.chapters[mangaID] ?? []
            if chapters.count > YKBackupLimits.chaptersPerManga { continue }
            let meta = units.reading.mangaOptions[mangaID] ?? [:]
            var backup = YKBackupManga(
                source: sourceID, url: stored.url, title: stored.title,
                artist: stored.artist, author: stored.author, description: stored.description,
                genre: stored.genres, status: clampStatus(stored.status),
                thumbnailURL: stored.thumbnailURL,
                dateAdded: libraryAddedAt(units.library, id: mangaID),
                viewer: 0,
                favorite: inLibrary
            )
            backup.chapterFlags = meta["chapterFlags"]?.intValue ?? chapterFlags(from: meta)
            if let flags = meta["viewerFlags"]?.intValue {
                backup.viewerFlags = clampInt(flags)
                backup.viewer = clampInt(flags) & 0x00000007
            }
            backup.updateStrategy = min(max(meta["updateStrategy"]?.intValue ?? 0, 0), 1)
            backup.favoriteModifiedAt = meta["favoriteModifiedAt"]?.intValue.map(Int64.init)
            if let text = meta["nextUpdate"]?.stringValue, let date = Self.parseISODate(text) {
                backup.nextUpdate = millis(date)
            } else {
                backup.nextUpdate = meta["nextUpdate"]?.intValue.map(Int64.init) ?? 0
            }
            backup.initialized = meta["initialized"]?.boolValue ?? false
            if let memo = meta["memo"]?.stringValue { backup.memo = memoData(memo) }
            backup.excludedScanlators = meta["excludedScanlators"]?.stringArrayValue ?? []
            backup.notes = units.reading.notes[mangaID] ?? ""
            backup.categories = (units.reading.categoryIDs[mangaID] ?? []).compactMap { categoryOrderByID[$0] }
            let chapterMeta = chapterMetadata(meta)
            if units.options.chapters {
                backup.chapters = chapters.map { chapter in
                    let progress = units.reading.progress[chapter.id]
                    let extra = chapterMeta[chapter.url]
                    return YKBackupChapter(
                        url: chapter.url, name: chapter.name, scanlator: chapter.scanlator,
                        read: progress?.isRead ?? false, bookmark: progress?.isBookmarked ?? false,
                        lastPageRead: Int64(max(progress?.page ?? 0, 0)),
                        dateFetch: extra?.dateFetch ?? 0,
                        dateUpload: millis(chapter.uploadedAt),
                        chapterNumber: Float(chapter.number.isFinite ? chapter.number : 0),
                        sourceOrder: extra?.sourceOrder ?? 0,
                        memo: extra?.memo.map(memoData) ?? Data("{}".utf8),
                        pageCount: Int64(max(progress?.pageCount ?? 0, 0))
                    )
                }
            }
            if units.options.history {
                let rows = units.reading.history.filter { $0.manga.id == mangaID }
                backup.history = rows.map { entry in
                    let progress = units.reading.progress[entry.chapter.id]
                    let seconds = progress?.secondsRead ?? 0
                    return YKBackupHistory(
                        url: entry.chapter.url,
                        lastRead: millis(entry.lastReadAt),
                        readDuration: Int64(max(seconds, 0) * 1000),
                        page: Int64(max(progress?.page ?? entry.page, 0)),
                        pageCount: Int64(max(progress?.pageCount ?? entry.pageCount, 0))
                    )
                }
            }
            if units.options.tracking {
                let tracks = units.reading.tracks.values.filter { $0.mangaID == mangaID }
                backup.tracking = tracks.map { track in
                    YKBackupTracking(
                        syncID: track.trackerID, libraryID: track.libraryID ?? 0,
                        mediaIDInt: track.remoteID >= 0 && track.remoteID <= Int64(Int32.max) ? Int(track.remoteID) : 0,
                        trackingURL: track.remoteURL, title: track.title,
                        lastChapterRead: Float(track.lastChapterRead),
                        totalChapters: track.totalChapters, score: Float(track.score),
                        status: track.status,
                        startedReadingDate: millis(track.startDate),
                        finishedReadingDate: millis(track.finishDate),
                        privateFlag: track.isPrivate, mediaID: track.remoteID
                    )
                }
            }
            mangas.append(backup)
        }
        mangas.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        document.manga = mangas
        document.sources = usedSources.values.sorted { $0.sourceID < $1.sourceID }
        if units.options.appSettings {
            document.preferences = units.preferences
                .filter { $0.key != "last_auto_backup_timestamp" }
                .filter { !$0.key.hasPrefix("backup_source_preferences_") }
                .filter { units.options.privateSettings || !isPrivate($0.key) }
                .filter { units.options.privateSettings || !looksSecret($0.key) }
                .sorted { $0.key < $1.key }
                .compactMap { key, value in
                    if key == "default_category", case .string(let id) = value {
                        if let order = categoryOrderByID[id] { return preference(key: key, value: .int(Int(order + 1))) }
                        if id == "-1" || id == "0" { return preference(key: key, value: .int(id == "-1" ? -1 : 0)) }
                        return nil
                    }
                    if categoryPreferenceKeys.contains(key), case .array(let values) = value {
                        let mapped = values.compactMap { item -> YKValue? in
                            guard case .string(let id) = item, let order = categoryOrderByID[id] else { return nil }
                            return .string(String(order + 1))
                        }
                        guard mapped.count == values.count else { return nil }
                        return preference(key: key, value: .array(mapped))
                    }
                    return preference(key: key, value: value)
                }
        }
        if units.options.sourceSettings {
            document.sourcePreferences = units.sourcePreferences
        }
        if units.options.extensionStores {
            document.extensionStores = units.stores
        }
        return document
    }

    private struct YKRestorePlan {
        var state: YKReadingState
        var favoriteIDs: Set<String>
        var addedDates: [String: Date]
        var chapters: Int
        var categoriesByBackupID: [Int64: YKCategory]
    }

    nonisolated private static func makeRestorePlan(document: YKBackupDocument, installed: [YKSource],
                                        options: YKRestoreOptions,
                                        existingCategories: [YKCategory] = []) -> YKRestorePlan {
        var plan = YKRestorePlan(state: YKReadingState(), favoriteIDs: [], addedDates: [:],
                                 chapters: 0, categoriesByBackupID: [:])
        var categoriesByName: [String: YKCategory] = [:]
        for category in existingCategories { categoriesByName[category.name] = category }
        var categoriesByOrder: [Int64: YKCategory] = [:]
        if options.categories {
            for category in document.categories {
                let row: YKCategory
                if let existing = categoriesByName[category.name] {
                    row = existing
                } else {
                    row = YKCategory(id: UUID().uuidString, name: category.name,
                                     order: Int(category.order), sort: sortName(category.flags),
                                     ascending: ascending(category.flags))
                    plan.state.categories.append(row)
                    categoriesByName[category.name] = row
                }
                categoriesByOrder[category.order] = row
                plan.categoriesByBackupID[category.id] = row
            }
        }

        guard options.libraryEntries else { return plan }
        var sourceByBackupID: [Int64: (id: String, name: String, stable: String)] = [:]
        for source in document.sources {
            let resolved = resolveSource(source, installed: installed)
            sourceByBackupID[source.sourceID] = resolved
        }

        for backup in document.manga {
            let source = sourceByBackupID[backup.source]
                ?? resolveSource(YKBackupSource(name: "", sourceID: backup.source, nativeSourceID: nil),
                                 installed: installed)
            guard !backup.url.isEmpty else { continue }
            let manga = YKManga(
                sourceID: source.id, url: backup.url,
                title: backup.title.isEmpty ? backup.url : backup.title,
                author: backup.author, artist: backup.artist,
                thumbnailURL: backup.thumbnailURL, description: backup.description,
                genres: backup.genre, status: clampStatus(backup.status),
                sourceName: source.name, stableSourceID: source.stable
            )
            plan.state.mangas[manga.id] = manga
            if backup.favorite {
                plan.favoriteIDs.insert(manga.id)
                plan.addedDates[manga.id] = backup.dateAdded > 0
                    ? Date(timeIntervalSince1970: Double(backup.dateAdded) / 1000) : Date()
            }
            var chapters: [YKChapter] = []
            var chapterByURL: [String: YKChapter] = [:]
            for row in backup.chapters {
                guard !row.url.isEmpty else { continue }
                let number = row.chapterNumber.isFinite ? Double(row.chapterNumber) : -1
                let chapter = YKChapter(
                    sourceID: source.id, mangaURL: backup.url, url: row.url,
                    name: row.name.isEmpty ? row.url : row.name,
                    number: number >= -1 ? number : -1,
                    uploadedAt: row.dateUpload > 0 ? Date(timeIntervalSince1970: Double(row.dateUpload) / 1000) : nil,
                    scanlator: row.scanlator
                )
                chapters.append(chapter)
                chapterByURL[row.url] = chapter
            }
            plan.chapters += chapters.count
            plan.state.chapters[manga.id] = chapters

            var mangaOptions: [String: YKValue] = [:]
            if let flags = backup.viewerFlags {
                mangaOptions["viewerFlags"] = .int(flags)
                let mode = flags & 0x00000007
                if (1...5).contains(mode) { mangaOptions["reader.mode"] = .int(mode) }
            }
            mangaOptions["chapterFlags"] = .int(backup.chapterFlags)
            let chapterOptions = Self.chapterOptionValues(backup.chapterFlags)
            for (key, value) in chapterOptions where mangaOptions[key] == nil { mangaOptions[key] = value }
            mangaOptions["updateStrategy"] = .int(backup.updateStrategy)
            if let modified = backup.favoriteModifiedAt { mangaOptions["favoriteModifiedAt"] = .int(Int(modified)) }
            if backup.nextUpdate != 0 {
                mangaOptions["nextUpdate"] = .string(Self.isoString(Date(
                    timeIntervalSince1970: Double(backup.nextUpdate) / 1000)))
            }
            if backup.initialized { mangaOptions["initialized"] = .bool(true) }
            if let memo = String(data: backup.memo, encoding: .utf8) { mangaOptions["memo"] = .string(memo) }
            if !backup.excludedScanlators.isEmpty {
                mangaOptions["excludedScanlators"] = .array(backup.excludedScanlators.map(YKValue.string))
            }
            let chapterMeta = Dictionary(uniqueKeysWithValues: backup.chapters.map { row in
                (row.url, YKValue.object([
                    "dateFetch": .int(Int(row.dateFetch)),
                    "sourceOrder": .int(Int(row.sourceOrder)),
                    "memo": .string(String(data: row.memo, encoding: .utf8) ?? ""),
                ]))
            })
            if !chapterMeta.isEmpty { mangaOptions["backupChapters"] = .object(chapterMeta) }
            plan.state.mangaOptions[manga.id] = mangaOptions
            if !backup.notes.isEmpty { plan.state.notes[manga.id] = backup.notes }

            for row in backup.history {
                guard let chapter = chapterByURL[row.url] else { continue }
                let readAt = row.lastRead > 0
                    ? Date(timeIntervalSince1970: Double(row.lastRead) / 1000) : Date()
                let pageCount = row.pageCount > 0
                    ? min(Int(row.pageCount), Int(Int32.max))
                    : max(Int(row.page) + 1, 0)
                let page = pageCount > 0
                    ? min(max(Int(row.page), 0), pageCount - 1) : 0
                plan.state.history.append(YKHistoryEntry(manga: manga, chapter: chapter,
                                                         lastReadAt: readAt, page: page,
                                                         pageCount: pageCount))
                var progress = plan.state.progress[chapter.id] ?? YKChapterProgress()
                progress.page = max(progress.page, page)
                progress.pageCount = max(progress.pageCount, pageCount)
                progress.lastReadAt = max(progress.lastReadAt ?? readAt, readAt)
                progress.secondsRead = max(progress.secondsRead, Double(row.readDuration) / 1000)
                plan.state.progress[chapter.id] = progress
            }
            for row in backup.chapters {
                guard let chapter = chapterByURL[row.url] else { continue }
                var progress = plan.state.progress[chapter.id] ?? YKChapterProgress()
                let lastPage = min(max(row.lastPageRead, 0), Int64(Int32.max))
                let page = Int(lastPage)
                let pageCount = row.pageCount > 0
                    ? Int(min(row.pageCount, Int64(Int32.max)))
                    : (page > 0 ? page + 1 : 0)
                progress.page = min(max(progress.page, page), max(pageCount - 1, 0))
                progress.pageCount = max(progress.pageCount, pageCount)
                progress.isRead = progress.isRead || row.read
                progress.isBookmarked = progress.isBookmarked || row.bookmark
                plan.state.progress[chapter.id] = progress
            }

            if options.categories, !backup.categories.isEmpty {
                let ids = backup.categories.compactMap { categoriesByOrder[$0]?.id }
                if !ids.isEmpty { plan.state.categoryIDs[manga.id] = Array(Set(ids)).sorted() }
            }

            for track in backup.tracking {
                guard let kind = YKTrackerID(rawValue: track.syncID) else { continue }
                let id = YKTrack.identifier(mangaID: manga.id, tracker: kind)
                plan.state.tracks[id] = YKTrack(
                    id: id, mangaID: manga.id, trackerID: track.syncID,
                    remoteID: track.mediaID != 0 ? track.mediaID : Int64(track.mediaIDInt),
                    libraryID: track.libraryID == 0 ? nil : track.libraryID,
                    title: track.title, lastChapterRead: Double(track.lastChapterRead),
                    totalChapters: track.totalChapters, status: track.status,
                    score: Double(track.score), remoteURL: track.trackingURL,
                    startDate: track.startedReadingDate > 0
                        ? Date(timeIntervalSince1970: Double(track.startedReadingDate) / 1000) : nil,
                    finishDate: track.finishedReadingDate > 0
                        ? Date(timeIntervalSince1970: Double(track.finishedReadingDate) / 1000) : nil,
                    isPrivate: track.privateFlag, updatedAt: .distantPast
                )
            }
            if !backup.history.isEmpty {
                plan.state.history.sort { $0.lastReadAt > $1.lastReadAt }
                if plan.state.history.count > YoushikiPolicy.historyEntryLimit {
                    plan.state.history.removeLast(plan.state.history.count - YoushikiPolicy.historyEntryLimit)
                }
            }
        }
        plan.state.history = plan.state.history.sorted { $0.lastReadAt > $1.lastReadAt }
        if plan.state.history.count > YoushikiPolicy.historyEntryLimit {
            plan.state.history.removeLast(plan.state.history.count - YoushikiPolicy.historyEntryLimit)
        }
        return plan
    }

    // MARK: Validation

    nonisolated private static func validate(_ document: YKBackupDocument) -> [String] {
        var warnings: [String] = []
        if document.manga.count > YKBackupLimits.mangas {
            warnings.append("The backup holds more than \(YKBackupLimits.mangas) manga rows.")
        }
        var chapters = 0
        for manga in document.manga {
            chapters += manga.chapters.count
            if manga.url.isEmpty { warnings.append("A manga row has no URL.") }
            if manga.source < 0 { warnings.append("A manga row has a negative source ID.") }
            if !(-1...6).contains(manga.status) {
                warnings.append("A manga row has status \(manga.status); it becomes unknown.")
            }
            for chapter in manga.chapters where chapter.url.isEmpty {
                warnings.append("A chapter row in \(manga.title) has no URL.")
            }
        }
        if chapters > YKBackupLimits.totalChapters {
            warnings.append("The backup holds more than \(YKBackupLimits.totalChapters) chapters.")
        }
        return warnings
    }

    // MARK: Mapping helpers

    nonisolated private static func resolveSource(_ source: YKBackupSource,
                                      installed: [YKSource]) -> (id: String, name: String, stable: String) {
        if let native = source.nativeSourceID,
           let match = installed.first(where: { $0.id == native }) {
            return (match.id, match.name, match.stableID.isEmpty ? String(source.sourceID) : match.stableID)
        }
        let stable = String(source.sourceID)
        if let match = installed.first(where: { $0.stableID == stable }) {
            return (match.id, match.name, stable)
        }
        if source.sourceID == 0 {
            return (YKLocalSource.sourceID, YKLocalSource.name, YKLocalSource.stableID)
        }
        return ("stub#\(stable)", source.name.isEmpty ? "Missing source \(stable)" : source.name, stable)
    }

    nonisolated private static func missingSources(in document: YKBackupDocument, installed: [YKSource]?) -> [String] {
        guard let installed else { return [] }
        return document.sources.compactMap { source -> String? in
            if source.sourceID == 0 { return nil }
            if let native = source.nativeSourceID, installed.contains(where: { $0.id == native }) { return nil }
            if installed.contains(where: { $0.stableID == String(source.sourceID) }) { return nil }
            return sourceName(source)
        }.sorted()
    }

    nonisolated private static func missingTrackers(in document: YKBackupDocument) async -> [String] {
        var ids = Set<Int>()
        for manga in document.manga { for track in manga.tracking { ids.insert(track.syncID) } }
        var missing: [String] = []
        for id in ids.sorted() {
            guard let kind = YKTrackerID(rawValue: id) else {
                missing.append("Tracker \(id)")
                continue
            }
            if await YKTrackerSession(kind: kind).isConnected() == false {
                missing.append(kind.name)
            }
        }
        return missing
    }

    nonisolated private static func sourceName(_ source: YKBackupSource) -> String {
        if !source.name.isEmpty, Int64(source.name) == nil { return source.name }
        return "Source \(source.sourceID)"
    }

    nonisolated private static func numericSourceID(_ id: String) -> Int64 {
        if id == YKLocalSource.sourceID { return 0 }
        if let stable = Int64(id) { return stable }
        // FNV-1a over the package#index identity. The native field keeps our own
        // round trip exact; Mihon sees a stable stub instead of a lost row.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return Int64(hash & 0x7fff_ffff_ffff_ffff)
    }

    nonisolated private static func millis(_ date: Date?) -> Int64 {
        guard let date, date.timeIntervalSince1970.isFinite, date.timeIntervalSince1970 > 0 else { return 0 }
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    nonisolated private static func libraryAddedAt(_ entries: [LibraryEntry], id: String) -> Int64 {
        guard let entry = entries.first(where: { $0.id == id }) else { return 0 }
        return millis(entry.addedAt)
    }

    nonisolated private static func clampStatus(_ status: Int) -> Int {
        (0...6).contains(status) ? status : 0
    }

    nonisolated private static func clampInt(_ value: Int) -> Int {
        min(max(value, 0), Int(Int32.max))
    }

    nonisolated private static func libraryStatus(_ status: Int) -> LibraryEntry.Status {
        switch status {
        case 2: .completed
        case 6: .onHold
        case 5: .dropped
        case 0: .planToRead
        default: .reading
        }
    }

    nonisolated private static func categoryFlags(sort: String?, ascending: Bool?) -> Int64 {
        var flags: Int64 = 0
        switch sort?.lowercased() {
        case "lastread", "last_read": flags = 4
        case "lastupdate", "last_manga_update": flags = 8
        case "unreadcount", "unread_count": flags = 12
        case "totalchapters", "total_chapters": flags = 16
        case "latestchapter", "latest_chapter": flags = 20
        case "chapterfetchdate", "chapter_fetch_date": flags = 24
        case "dateadded", "date_added": flags = 28
        case "trackermean", "tracker_mean": flags = 32
        case "random": flags = 60
        default: flags = 0
        }
        if ascending == true { flags |= 0x40 }
        return flags
    }

    nonisolated private static func sortName(_ flags: Int64) -> String {
        switch flags & 0x3c {
        case 4: "lastRead"
        case 8: "lastUpdate"
        case 12: "unreadCount"
        case 16: "totalChapters"
        case 20: "latestChapter"
        case 24: "chapterFetchDate"
        case 28: "dateAdded"
        case 32: "trackerMean"
        case 60: "random"
        default: "alphabetical"
        }
    }

    nonisolated private static func ascending(_ flags: Int64) -> Bool { flags & 0x40 != 0 }

    nonisolated private static func chapterOptionValues(_ flags: Int) -> [String: YKValue] {
        guard flags != 0 else { return [:] }
        var result: [String: YKValue] = [:]
        switch flags & 0x00000006 {
        case 0x00000002: result["chapters.filter.unread"] = .int(2)
        case 0x00000004: result["chapters.filter.unread"] = .int(1)
        default: break
        }
        switch flags & 0x00000018 {
        case 0x00000008: result["chapters.filter.downloaded"] = .int(1)
        case 0x00000010: result["chapters.filter.downloaded"] = .int(2)
        default: break
        }
        switch flags & 0x00000060 {
        case 0x00000020: result["chapters.filter.bookmarked"] = .int(1)
        case 0x00000040: result["chapters.filter.bookmarked"] = .int(2)
        default: break
        }
        switch flags & 0x00000300 {
        case 0x00000100: result["chapters.sort"] = .int(1)
        case 0x00000200: result["chapters.sort"] = .int(2)
        case 0x00000300: result["chapters.sort"] = .int(3)
        default: result["chapters.sort"] = .int(0)
        }
        result["chapters.sort.ascending"] = .bool(flags & 0x00000001 != 0)
        if flags & 0x00100000 != 0 { result["chapters.display"] = .int(1) }
        return result
    }

    nonisolated private static func chapterFlags(from options: [String: YKValue]) -> Int {
        var flags = 0
        switch options["chapters.filter.unread"]?.intValue {
        case 1: flags |= 0x00000004
        case 2: flags |= 0x00000002
        default: break
        }
        switch options["chapters.filter.downloaded"]?.intValue {
        case 1: flags |= 0x00000008
        case 2: flags |= 0x00000010
        default: break
        }
        switch options["chapters.filter.bookmarked"]?.intValue {
        case 1: flags |= 0x00000020
        case 2: flags |= 0x00000040
        default: break
        }
        switch options["chapters.sort"]?.intValue {
        case 1: flags |= 0x00000100
        case 2: flags |= 0x00000200
        case 3: flags |= 0x00000300
        default: break
        }
        if options["chapters.sort.ascending"]?.boolValue == true { flags |= 0x00000001 }
        if options["chapters.display"]?.intValue == 1 { flags |= 0x00100000 }
        return flags
    }

    nonisolated private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    nonisolated private static func parseISODate(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withFullDate]
        return formatter.date(from: text)
    }

    private struct ChapterMeta {
        var dateFetch: Int64
        var sourceOrder: Int64
        var memo: String?
    }

    nonisolated private static func chapterMetadata(_ options: [String: YKValue]) -> [String: ChapterMeta] {
        guard case .object(let object)? = options["backupChapters"] else { return [:] }
        var result: [String: ChapterMeta] = [:]
        for (url, value) in object {
            guard case .object(let fields) = value else { continue }
            result[url] = ChapterMeta(
                dateFetch: Int64(fields["dateFetch"]?.intValue ?? 0),
                sourceOrder: Int64(fields["sourceOrder"]?.intValue ?? 0),
                memo: fields["memo"]?.stringValue
            )
        }
        return result
    }

    nonisolated private static func memoData(_ string: String) -> Data {
        Data(string.utf8)
    }

    nonisolated private static func preference(key: String, value: YKValue) -> YKBackupPreference? {
        switch value {
        case .bool(let flag): return YKBackupPreference(key: key, value: .boolean(flag))
        case .int(let number):
            if number >= Int(Int32.min), number <= Int(Int32.max) {
                return YKBackupPreference(key: key, value: .int(Int32(number)))
            }
            return YKBackupPreference(key: key, value: .long(Int64(number)))
        case .double(let number):
            guard number.isFinite else { return nil }
            return YKBackupPreference(key: key, value: .float(Float(number)))
        case .string(let text): return YKBackupPreference(key: key, value: .string(text))
        case .array(let list):
            let values = list.compactMap { item -> String? in
                if case .string(let text) = item { return text }
                return nil
            }
            return YKBackupPreference(key: key, value: .stringSet(values))
        case .null, .object: return nil
        }
    }

    nonisolated private static func preferenceValue(_ value: YKValue) -> YKBackupPreferenceValue? {
        switch value {
        case .bool(let flag): return .boolean(flag)
        case .int(let number):
            if number >= Int(Int32.min), number <= Int(Int32.max) {
                return .int(Int32(number))
            }
            return .long(Int64(number))
        case .double(let number):
            guard number.isFinite else { return nil }
            return .float(Float(number))
        case .string(let text): return .string(text)
        case .array(let list):
            let values = list.compactMap { item -> String? in
                if case .string(let text) = item { return text }
                return nil
            }
            return .stringSet(values)
        case .null, .object: return nil
        }
    }

    nonisolated private static func value(_ value: YKBackupPreferenceValue) -> YKValue {
        switch value {
        case .int(let number): .int(Int(number))
        case .long(let number): .int(Int(number))
        case .float(let number): .double(number.isFinite ? Double(number) : 0)
        case .string(let text): .string(text)
        case .boolean(let flag): .bool(flag)
        case .stringSet(let values): .array(values.map(YKValue.string))
        }
    }

    nonisolated private static func sameShape(_ left: YKValue, _ right: YKValue) -> Bool {
        switch (left, right) {
        case (.bool, .bool), (.int, .int), (.double, .double), (.string, .string), (.array, .array):
            true
        default:
            false
        }
    }

    nonisolated private static func isPrivate(_ key: String) -> Bool {
        key.hasPrefix("__PRIVATE_")
    }

    nonisolated private static func looksSecret(_ key: String) -> Bool {
        if YKBackupCredentialPolicy.isCredentialKey(key) { return true }
        let lower = key.lowercased()
        return ["passcode", "biometric", "credential"].contains { lower.contains($0) }
    }

    nonisolated private static func backupStore(_ record: ExtensionStoreRecord) -> YKBackupExtensionStore {
        YKBackupExtensionStore(
            indexURL: record.indexURL, name: record.name,
            badgeLabel: record.badgeLabel.isEmpty ? nil : record.badgeLabel,
            signingKey: record.signingKey, contactWebsite: record.contactWebsite,
            contactDiscord: record.contactDiscord, isLegacy: record.isLegacy,
            extensionListURL: record.extensionListURL
        )
    }

    nonisolated private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter.string(from: Date())
    }

    nonisolated private static func uniqueURL(in directory: URL, base: String, extension ext: String) -> URL {
        var url = directory.appendingPathComponent("\(base).\(ext)")
        var suffix = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(base)-\(suffix).\(ext)")
            suffix += 1
        }
        return url
    }

    nonisolated private static func bytes(_ urls: [URL]) -> Int64 {
        urls.reduce(0) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + Int64(size)
        }
    }

    nonisolated private static func directoryBytes(_ directory: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }
}

#if DEBUG
extension YKBackupService {
    /// Run through -YoushikiParityCheck. Uses one temporary reading store, never owner preferences.
    static func runMergeCheck() async throws {
        var manga = YKBackupManga(source: 1, url: "/restore-check", title: "Restore check")
        manga.tracking = [YKBackupTracking(syncID: 1, trackingURL: "https://old.invalid/10",
            title: "Restore check", lastChapterRead: 9, status: 1, mediaID: 10)]
        let document = YKBackupDocument(manga: [manga], categories: [
            YKBackupCategory(name: "First", order: 0, id: 1),
            YKBackupCategory(name: "Second", order: 1, id: 2),
        ])
        let plan = makeRestorePlan(document: document, installed: [], options: .all)
        precondition(plan.categoriesByBackupID[1]?.name == "First", "category order cannot overwrite category ID 1")
        precondition(plan.categoriesByBackupID[2]?.name == "Second", "category ID 2 stays distinct")
        let first = plan.categoriesByBackupID[1]!
        let second = plan.categoriesByBackupID[2]!
        let units = makeUnits(reading: plan.state, library: [], installed: [], options: .automatic,
            preferences: [
                "default_category": .string(first.id),
                "library_update_categories": .array([.string(first.id), .string(second.id)]),
            ], sourcePreferences: [], stores: [], warnings: [])
        let exported = try Self.document(from: units)
        precondition(exported.preferences.first { $0.key == "default_category" }?.value == .int(1),
                     "default category exports its backup ID")
        guard case .stringSet(let categoryIDs)? = exported.preferences.first(where: { $0.key == "library_update_categories" })?.value else {
            preconditionFailure("category preference export")
        }
        precondition(Set(categoryIDs) == ["1", "2"], "category filters export backup IDs, not UUIDs")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("backup-merge-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = YKReadingStore(paths: AppPaths(root: root, caches: root.appendingPathComponent("Caches")))
        var current = plan.state.tracks.values.first!
        current.remoteID = 200
        current.remoteURL = "https://current.invalid/200"
        current.status = 2
        current.score = 8
        current.lastChapterRead = 4
        current.updatedAt = Date(timeIntervalSince1970: 1_000)
        var before = plan.state
        before.tracks[current.id] = current
        try await store.merge(before)
        try await store.merge(plan.state)
        let after = try await store.snapshot().tracks[current.id]
        precondition(after?.remoteID == 200 && after?.remoteURL == current.remoteURL,
                     "an older backup cannot rebind a current tracker")
        precondition(after?.status == 2 && after?.score == 8 && after?.lastChapterRead == 9,
                     "restore keeps current fields and raises only progress")
    }
}
#endif

// MARK: - Journal and small value helpers

private struct YKRestoreJournal: Codable {
    let backupPath: String
    let options: YKRestoreOptions
    let startedAt: Date
    let mangas: Int
    let chapters: Int
}
