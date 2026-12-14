import BackgroundTasks
import OSLog
import UIKit

/// Sanitized diagnostics. Counts, sizes, app identity and sanitized error text only.
/// No titles, URLs, cookies, credentials or user identifiers enter the report.
@MainActor
enum YKDiagnosticsReport {
    static func make(paths: AppPaths) async -> String {
        var lines: [String] = []
        lines.append("YOUSHIKI DIAGNOSTICS")
        lines.append("Generated: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("")
        lines.append("APP")
        let info = Bundle.main.infoDictionary
        lines.append("Version: \(info?["CFBundleShortVersionString"] as? String ?? "—")")
        lines.append("Build: \(info?["CFBundleVersion"] as? String ?? "—")")
        lines.append("Bundle: \(Bundle.main.bundleIdentifier ?? "—")")
        lines.append("iOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Device: \(UIDevice.current.model)")
        lines.append("Physical memory: \(YKSettingDisplay.bytes(Int64(ProcessInfo.processInfo.physicalMemory)))")
        lines.append("")
        lines.append("STORAGE")
        lines.append("Root: \(paths.root.path)")
        lines.append("Caches: \(paths.caches.path)")
        for (name, url) in files(paths: paths) {
            lines.append("\(name): \(YKSettingDisplay.bytes(size(of: url)))")
        }
        if let capacity = volumeCapacity(paths.root) {
            lines.append("Volume capacity: \(YKSettingDisplay.bytes(capacity))")
        }
        lines.append("")
        lines.append("ENGINE")
        do {
            let sources = try await YKEngineAPI.sources(paths: paths)
            lines.append("Sources: \(sources.count)")
        } catch {
            lines.append("Sources: FAIL \(safe(error))")
        }
        do {
            let reply = try await EngineClient.call("listExtensions", [paths.root.path])
            let extensions = reply["extensions"] as? [[String: Any]] ?? []
            lines.append("Installed extensions: \(extensions.count)")
        } catch {
            lines.append("Installed extensions: FAIL \(safe(error))")
        }
        do {
            let store = try await ExtensionStore.fetch()
            lines.append("Extension store: \(store.name) (\(store.extensions.count) listings)")
        } catch {
            lines.append("Extension store: FAIL \(safe(error))")
        }
        lines.append("")
        lines.append("BACKGROUND")
        let work = await YKDiagnosticsWork.make(paths: paths)
        lines.append(work.downloads)
        lines.append(work.update)
        lines.append(work.tasks)
        lines.append("")
        lines.append("BACKUP FORMAT")
        lines.append(YKDiagnosticsWork.backupFormat(paths: paths))
        lines.append("")
        lines.append("NATIVE ENGINE TIMINGS")
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let position = store.position(date: Date().addingTimeInterval(-15 * 60))
            let entries = try store.getEntries(at: position, matching: NSPredicate(
                format: "subsystem == %@ AND category == %@", "app.farees.youshiki", "engine"))
            var count = 0
            // ponytail: Export at most 200 entries from 15 minutes. Use Console for a longer trace.
            for case let entry as OSLogEntryLog in entries {
                guard entry.composedMessage.hasPrefix("Engine operation ") else { continue }
                lines.append("\(entry.date.formatted(.iso8601)) \(entry.composedMessage)")
                count += 1
                if count == 200 { break }
            }
            if count == 0 { lines.append("No timing entries. Enable verbose logging and repeat the action.") }
        } catch {
            lines.append("The system log is not available for this process.")
        }
        lines.append("Request data and JVM-internal debug logs are not included.")
        return lines.joined(separator: "\n")
    }

    static func make(context: YKAppContext) async -> String {
        var lines = await make(paths: context.paths).components(separatedBy: "\n")
        lines.append("")
        lines.append("LOCAL DATA")
        let libraryCount = (try? await context.library.entries().count) ?? -1
        lines.append("Library entries: \(libraryCount)")
        if let state = try? await context.reading.snapshot() {
            lines.append("Saved mangas: \(state.mangas.count)")
            lines.append("Chapter lists: \(state.chapters.count)")
            lines.append("Progress records: \(state.progress.count)")
            lines.append("History entries: \(state.history.count)")
            lines.append("Update entries: \(state.updates.count)")
            lines.append("Categories: \(state.categories.count)")
            lines.append("Notes: \(state.notes.count)")
        } else {
            lines.append("Reading state: FAIL unreadable")
        }
        if let jobs = try? await context.downloads.jobs() {
            let complete = jobs.filter { $0.status == .complete }.count
            let failed = jobs.filter { $0.status == .failed }.count
            lines.append("Download jobs: \(jobs.count) (\(complete) complete, \(failed) failed)")
        } else {
            lines.append("Download jobs: FAIL unreadable")
        }
        let cache = (try? await context.images.cacheBytes(kind: nil)) ?? -1
        lines.append("Image cache: \(YKSettingDisplay.bytes(cache))")
        lines.append("Preferences: \(context.preferences.values().count)")
        if let summary = try? await YKBackupService(context: context).storageSummary() {
            lines.append("Library bytes: \(summary.libraryBytes)")
            lines.append("Local source bytes: \(summary.localSourceBytes)")
            lines.append("Download bytes: \(summary.downloadBytes)")
            lines.append("Backup bytes: \(summary.backupBytes)")
            lines.append("Cache bytes: \(summary.cacheBytes)")
        }
        return lines.joined(separator: "\n")
    }

    private static func files(paths: AppPaths) -> [(String, URL)] {
        [
            ("library.json", paths.library),
            ("reading.json", paths.root.appendingPathComponent("reading.json")),
            ("downloads.json", paths.downloads),
            ("settings.json", paths.settings),
            ("extensions.json", paths.extensionsIndex),
            ("Extensions", paths.extensions),
            ("Downloads", paths.root.appendingPathComponent("Downloads", isDirectory: true)),
            ("Backups", paths.root.appendingPathComponent("Backups", isDirectory: true)),
            ("Caches", paths.caches),
        ]
    }

    private static func size(of url: URL) -> Int64 {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return 0 }
        guard isDirectory.boolValue else {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let child as URL in enumerator {
            let values = try? child.resourceValues(forKeys: Set(keys))
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }

    private static func volumeCapacity(_ url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey]),
              let capacity = values.volumeTotalCapacity else { return nil }
        return Int64(capacity)
    }

    private static func safe(_ error: Error) -> String {
        var text = error.localizedDescription
        for marker in ["http://", "https://", "token", "cookie", "authorization", "password"] {
            if let range = text.range(of: marker, options: .caseInsensitive) {
                text = String(text[..<range.lowerBound]) + "[removed]"
            }
        }
        text = text.replacingOccurrences(of: "\n", with: " ")
        return String(text.prefix(240))
    }
}

// MARK: - Background work

/// Files that the background rows read. Read-only and `Sendable` so the parse runs off the main actor.
private struct YKDiagnosticsQueueFile: Sendable {
    var found = false
    var readable = false
    var total = 0
    var counts: [String: Int] = [:]
    var paused = false
}

private struct YKDiagnosticsUpdateFile: Sendable {
    var found = false
    var readable = false
    var runs = 0
    var finishedAt: Date?
    var finishedText: String?
    var manual = false
    var cancelled = false
    var newChapters = 0
    var failures = 0
}

private struct YKDiagnosticsWorkFiles: Sendable {
    var queue = YKDiagnosticsQueueFile()
    var report = YKDiagnosticsUpdateFile()
}

/// Read-only view of the work that runs outside this screen. The app has no WorkManager:
/// the download queue and the library update are its jobs, and the system holds the rest.
/// Nothing here writes, and no call goes on the network.
@MainActor
private enum YKDiagnosticsWork {
    struct Snapshot: Sendable {
        var downloads = ""
        var update = ""
        var tasks = ""
    }

    static func make(paths: AppPaths) async -> Snapshot {
        // The update start time is a preference, so read it on the main actor first.
        let lastStarted = YKPreferences.current?.double("library_update_last_timestamp") ?? 0
        let files = await Task.detached(priority: .utility) { readFiles(paths) }.value
        var snapshot = Snapshot()
        snapshot.downloads = downloadLines(files.queue)
        snapshot.update = updateLines(lastStarted: lastStarted, report: files.report)
        snapshot.tasks = await taskLines()
        return snapshot
    }

    private nonisolated static func readFiles(_ paths: AppPaths) -> YKDiagnosticsWorkFiles {
        var files = YKDiagnosticsWorkFiles()
        files.queue = queueFile(paths.downloads)
        files.report = reportFile(paths.root.appendingPathComponent("library-update.json"))
        return files
    }

    private nonisolated static func queueFile(_ url: URL) -> YKDiagnosticsQueueFile {
        var result = YKDiagnosticsQueueFile()
        guard let data = try? Data(contentsOf: url) else { return result }
        result.found = true
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let payload = root["payload"] as? [String: Any] else { return result }
        result.readable = true
        result.paused = payload["isPaused"] as? Bool ?? false
        for job in payload["jobs"] as? [[String: Any]] ?? [] {
            result.total += 1
            result.counts[job["state"] as? String ?? "unknown", default: 0] += 1
        }
        return result
    }

    private nonisolated static func reportFile(_ url: URL) -> YKDiagnosticsUpdateFile {
        var result = YKDiagnosticsUpdateFile()
        guard let data = try? Data(contentsOf: url) else { return result }
        result.found = true
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let payload = root["payload"] as? [String: Any],
              let runs = payload["runs"] as? [[String: Any]] else { return result }
        result.readable = true
        result.runs = runs.count
        guard let last = runs.last else { return result }
        result.manual = last["manual"] as? Bool ?? false
        result.cancelled = last["cancelled"] as? Bool ?? false
        result.newChapters = last["newChapterCount"] as? Int ?? 0
        result.failures = (last["failures"] as? [Any])?.count ?? 0
        result.finishedText = last["finishedAt"] as? String
        if let text = result.finishedText {
            result.finishedAt = ISO8601DateFormatter().date(from: text)
        }
        return result
    }

    private static func downloadLines(_ queue: YKDiagnosticsQueueFile) -> String {
        guard queue.found else { return YKText("No download queue file yet.") }
        guard queue.readable else { return YKText("The download queue file is unreadable.") }
        guard queue.total > 0 else { return YKText("The queue is empty.") }
        var lines = [YKText("Jobs: \(queue.total)")]
        for state in [YKDownloadJob.State.queued, .downloading, .paused, .failed, .complete] {
            lines.append("\(state.rawValue.capitalized): \(queue.counts[state.rawValue] ?? 0)")
        }
        lines.append(queue.paused ? YKText("Queue: paused") : YKText("Queue: running"))
        return lines.joined(separator: "\n")
    }

    private static func updateLines(lastStarted: Double, report: YKDiagnosticsUpdateFile) -> String {
        var lines: [String] = []
        if lastStarted > 0 {
            let date = Date(timeIntervalSince1970: lastStarted)
            lines.append(YKText("Last started: \(date.formatted(date: .abbreviated, time: .shortened))"))
        } else {
            lines.append(YKText("Last started: never"))
        }
        guard report.found else {
            lines.append(YKText("No update report yet."))
            return lines.joined(separator: "\n")
        }
        guard report.readable else {
            lines.append(YKText("The update report is unreadable."))
            return lines.joined(separator: "\n")
        }
        guard report.runs > 0 else {
            lines.append(YKText("The update report holds no run."))
            return lines.joined(separator: "\n")
        }
        if let date = report.finishedAt {
            lines.append(YKText("Last finished: \(date.formatted(date: .abbreviated, time: .shortened))"))
        } else if let text = report.finishedText {
            lines.append(YKText("Last finished: \(text)"))
        }
        let trigger = report.manual ? "manual" : "automatic"
        lines.append(YKText("Trigger: \(trigger)"))
        lines.append(YKText("New chapters: \(report.newChapters)"))
        lines.append(YKText("Failed titles: \(report.failures)"))
        if report.cancelled { lines.append(YKText("Cancelled: yes")) }
        lines.append(YKText("Stored runs: \(report.runs)"))
        return lines.joined(separator: "\n")
    }

    private static func taskLines() async -> String {
        let requests: [(String, Date?)] = await withCheckedContinuation { continuation in
            BGTaskScheduler.shared.getPendingTaskRequests { list in
                continuation.resume(returning: list.map { ($0.identifier, $0.earliestBeginDate) })
            }
        }
        guard !requests.isEmpty else {
            return YKText("The system holds no background request for this app.")
        }
        var lines = [YKText("Requests held by the system: \(requests.count)")]
        for request in requests {
            if let date = request.1 {
                lines.append("\(request.0) · \(date.formatted(date: .abbreviated, time: .shortened))")
            } else {
                lines.append(request.0)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The backup has no self-describing schema, so this lists the facts the codec uses.
    /// Update the field line when the field numbers in `YKBackupWire` change.
    static func backupFormat(paths: AppPaths) -> String {
        let compressed = YKSettingDisplay.bytes(Int64(YKBackupLimits.compressedBytes))
        let uncompressed = YKSettingDisplay.bytes(Int64(YKBackupLimits.uncompressedBytes))
        var lines: [String] = [
            YKText("Wire format: gzip wrapping protobuf, the Mihon 0.21.2 .tachibk layout."),
            YKText("Schema version: the file has no version field."),
            YKText("Top-level fields: 1 manga, 2 category, 101 source, 104 preference, 105 source preference group, 106 extension store."),
            YKText("Limits: \(compressed) compressed, \(uncompressed) uncompressed, \(YKBackupLimits.backupFilesKept) automatic files kept."),
        ]
        let directory = paths.root.appendingPathComponent("Backups", isDirectory: true)
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys)))?.filter { $0.pathExtension == "tachibk" } ?? []
        let newest = files.compactMap { url -> (URL, Int64, Date)? in
            guard let values = try? url.resourceValues(forKeys: keys),
                  let size = values.fileSize,
                  let date = values.contentModificationDate else { return nil }
            return (url, Int64(size), date)
        }.max { $0.2 < $1.2 }
        if let newest {
            let name = newest.0.lastPathComponent
            let size = YKSettingDisplay.bytes(newest.1)
            let date = newest.2.formatted(date: .abbreviated, time: .shortened)
            lines.append(YKText("Newest file: \(name) · \(size) · \(date)"))
        } else {
            lines.append(YKText("No backup file yet."))
        }
        return lines.joined(separator: "\n")
    }
}

/// Debug information screen. It keeps `init(paths:)` so the old Gate 0 entry still works.
@MainActor
final class YKDiagnosticsViewController: YKViewController {
    private let paths: AppPaths
    private let listView = YKSettingsListView()
    private let statusLabel = UILabel()
    private let filesLabel = UILabel()
    private let probeLabel = UILabel()
    private let downloadsLabel = UILabel()
    private let updateLabel = UILabel()
    private let tasksLabel = UILabel()
    private let backupLabel = UILabel()
    private var running = false

    init(paths: AppPaths) {
        self.paths = paths
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        listView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listView)
        NSLayoutConstraint.activate([
            listView.topAnchor.constraint(equalTo: view.topAnchor),
            listView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        primaryScrollView = listView.scrollView
        installTopBar(YKTopBar(
            style: .pushed,
            title: YKText("Debug information"),
            actions: [
                .init(id: "share", symbol: "square.and.arrow.up", label: YKText("Export diagnostics")) { [weak self] in
                    self?.shareReport()
                },
            ]
        ))

        configure(label: statusLabel, text: YKText("Reading engine state…"))
        configure(label: filesLabel, text: YKText("Measuring files…"))
        configure(label: probeLabel, text: YKText("Not run yet."))
        configure(label: downloadsLabel, text: YKText("Reading the download queue…"))
        configure(label: updateLabel, text: YKText("Reading the update report…"))
        configure(label: tasksLabel, text: YKText("Reading the background requests…"))
        configure(label: backupLabel, text: YKText("Reading the backup format…"))
        probeLabel.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
            for: .monospacedSystemFont(ofSize: 12, weight: .regular)
        )

        let build = YKSettingsSectionView(title: YKText("Build"))
        build.add(YKSettingInfoView(buildText()))
        build.add(YKSettingInfoView(YKText("No continuous log file is kept. The runtime probe and engine replies are the live evidence. The exported report has counts, sizes and sanitized errors only.")))
        listView.addSection(build)

        let engine = YKSettingsSectionView(title: YKText("Engine"))
        engine.add(card(statusLabel))
        let run = YKSettingRow(
            symbol: "play.circle", title: YKText("Run runtime check"),
            subtitle: YKText("Creates the JVM and runs the payload probe"),
            accessory: .chevron, identifier: "diagnostics.run"
        )
        run.onActivate = { [weak self] in self?.runProbe() }
        engine.add(run)
        engine.add(card(probeLabel))
        listView.addSection(engine)

        let background = YKSettingsSectionView(title: YKText("Background work"))
        background.add(YKSettingInfoView(YKText("The app has no WorkManager. These rows list the download queue, the library update job and the background requests the system holds. A running update shows its start time only. Its progress is not saved.")))
        background.add(card(downloadsLabel))
        background.add(card(updateLabel))
        background.add(card(tasksLabel))
        listView.addSection(background)

        let backup = YKSettingsSectionView(title: YKText("Backup format"))
        backup.add(card(backupLabel))
        backup.add(YKSettingInfoView(YKText("These facts come from the backup codec. The app reads and writes .tachibk files and keeps no separate schema file.")))
        listView.addSection(backup)

        let files = YKSettingsSectionView(title: YKText("Files"))
        files.add(card(filesLabel))
        files.add(YKSettingInfoView(YKText("Root: \(paths.root.path)")))
        files.add(YKSettingInfoView(YKText("Caches: \(paths.caches.path)")))
        listView.addSection(files)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    private func card(_ label: UILabel) -> UIView {
        let host = UIView()
        host.backgroundColor = YKTokens.surface
        host.layer.cornerRadius = YKRadius.control
        host.layer.cornerCurve = .continuous
        host.layer.borderWidth = 1
        host.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        label.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: host.topAnchor, constant: YKSpace.md),
            label.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: YKSpace.base),
            label.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -YKSpace.base),
            label.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -YKSpace.md),
        ])
        return host
    }

    private func configure(label: UILabel, text: String) {
        label.text = text
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
    }

    private func buildText() -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        let bundle = Bundle.main.bundleIdentifier ?? "—"
        return YKText("\(YKAppName.current) \(version) (\(build))\niOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n\(UIDevice.current.model)\n\(bundle)")
    }

    private func refresh() {
        filesLabel.text = fileSummary()
        backupLabel.text = YKDiagnosticsWork.backupFormat(paths: paths)
        loadBackgroundWork()
        Task { @MainActor [weak self] in
            guard let self else { return }
            var lines: [String] = []
            do {
                let sources = try await YKEngineAPI.sources(paths: self.paths)
                lines.append(YKText("Sources: \(sources.count)"))
            } catch {
                lines.append(YKText("Sources: FAIL \(error.localizedDescription)"))
            }
            if let reply = try? await EngineClient.call("listExtensions", [self.paths.root.path]),
               let list = reply["extensions"] as? [[String: Any]] {
                lines.append(YKText("Installed extensions: \(list.count)"))
            } else {
                lines.append(YKText("Installed extensions: engine did not answer"))
            }
            // The hidden set is a preference, so this screen reads it without the library model.
            // A report of "the tab does not hide" then shows whether the write landed.
            let hidden = YKPreferences.current?.strings("hidden_categories") ?? []
            lines.append(YKText("Hidden library tabs: \(hidden.count)"))
            if !hidden.isEmpty {
                lines.append(YKText(hidden.joined(separator: ", ")))
            }
            if let store = try? await ExtensionStore.fetch() {
                lines.append(YKText("Store: \(store.name), \(store.extensions.count) listings"))
            } else {
                lines.append(YKText("Store: unreachable"))
            }
            self.statusLabel.text = lines.joined(separator: "\n")
        }
    }

    private func loadBackgroundWork() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let work = await YKDiagnosticsWork.make(paths: self.paths)
            self.downloadsLabel.text = work.downloads
            self.updateLabel.text = work.update
            self.tasksLabel.text = work.tasks
        }
    }

    private func fileSummary() -> String {
        let entries: [(String, URL)] = [
            ("library.json", paths.library),
            ("reading.json", paths.root.appendingPathComponent("reading.json")),
            ("downloads.json", paths.downloads),
            ("Extensions", paths.extensions),
            ("Downloads", paths.root.appendingPathComponent("Downloads", isDirectory: true)),
            ("Backups", paths.root.appendingPathComponent("Backups", isDirectory: true)),
            ("Caches", paths.caches),
        ]
        return entries.map { name, url in
            "\(name): \(YKSettingDisplay.bytes(directoryBytes(url)))"
        }.joined(separator: "\n")
    }

    private func directoryBytes(_ url: URL) -> Int64 {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return 0 }
        if !isDirectory.boolValue {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        }
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
        ) else { return 0 }
        var total: Int64 = 0
        for case let child as URL in enumerator {
            let values = try? child.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }

    private func runProbe() {
        guard !running else { return }
        running = true
        probeLabel.text = YKText("Running the runtime probe…")
        Task { @MainActor [weak self] in
            guard let self else { return }
            let text: String
            do {
                text = try await Task.detached(priority: .userInitiated) {
                    try YKJavaRuntime.runProbe()
                }.value
            } catch {
                text = YKText("NATIVE FAILURE: \(error.localizedDescription)")
            }
            self.probeLabel.text = text
            self.running = false
            UIAccessibility.post(notification: .screenChanged, argument: self.probeLabel)
        }
    }

    private func shareReport() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let report = await YKDiagnosticsReport.make(paths: self.paths)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd-HH-mm"
            let url = self.paths.caches.appendingPathComponent("youshiki-diagnostics-\(formatter.string(from: Date())).txt")
            do {
                try report.write(to: url, atomically: true, encoding: .utf8)
                let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                share.popoverPresentationController?.sourceView = self.view
                share.popoverPresentationController?.sourceRect = CGRect(
                    x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                self.present(share, animated: true)
            } catch {
                self.probeLabel.text = error.localizedDescription
            }
        }
    }
}
