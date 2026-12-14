import BackgroundTasks
import Foundation
import UIKit
import OSLog

/// Real BGTaskScheduler entry points. No `BGContinuedProcessingTask` and no Live Activity:
/// downloads continue only inside a bounded background assertion, then pause and persist.
/// The parent adds the three identifiers to `BGTaskSchedulerPermittedIdentifiers`
/// and the `fetch`/`processing` `UIBackgroundModes`.
@MainActor
enum YKBackgroundTasks {
    nonisolated static let refreshIdentifier = "app.farees.youshiki.refresh"
    nonisolated static let downloadsIdentifier = "app.farees.youshiki.downloads"
    nonisolated static let backupIdentifier = "app.farees.youshiki.backup"

    private enum Kind: Sendable, Equatable {
        case refresh, downloads, backup

        var identifier: String {
            switch self {
            case .refresh: YKBackgroundTasks.refreshIdentifier
            case .downloads: YKBackgroundTasks.downloadsIdentifier
            case .backup: YKBackgroundTasks.backupIdentifier
            }
        }
    }

    private static var context: YKAppContext?
    private static var registered = false
    private static var running: [String: BGOnce] = [:]
    private static var handledLaunchCache = false
    private static let logger = Logger(subsystem: "app.farees.youshiki", category: "background")

    /// Call once in `AppDelegate.didFinishLaunchingWithOptions`, before launch returns.
    static func register(context: YKAppContext) {
        guard !registered else { return }
        registered = true
        self.context = context

        let scheduler = BGTaskScheduler.shared
        _ = scheduler.register(forTaskWithIdentifier: refreshIdentifier, using: .main) { task in
            MainActor.assumeIsolated { handle(task, kind: .refresh) }
        }
        _ = scheduler.register(forTaskWithIdentifier: downloadsIdentifier, using: .main) { task in
            MainActor.assumeIsolated { handle(task, kind: .downloads) }
        }
        _ = scheduler.register(forTaskWithIdentifier: backupIdentifier, using: .main) { task in
            MainActor.assumeIsolated { handle(task, kind: .backup) }
        }
    }

    /// Requests the next runs from real preferences and pending work. Failures are not hidden as success.
    static func schedule(context: YKAppContext) {
        let scheduler = BGTaskScheduler.shared
        let preferences = context.preferences

        scheduler.cancel(taskRequestWithIdentifier: refreshIdentifier)
        let refreshHours = preferences.int("pref_library_update_interval_key", default: 0)
        if refreshHours > 0 {
            let request = BGAppRefreshTaskRequest(identifier: refreshIdentifier)
            request.earliestBeginDate = Date(timeIntervalSinceNow: TimeInterval(refreshHours) * 3_600)
            try? scheduler.submit(request)
        }

        scheduler.cancel(taskRequestWithIdentifier: downloadsIdentifier)
        if context.downloads.hasPendingWork {
            let request = BGProcessingTaskRequest(identifier: downloadsIdentifier)
            request.requiresNetworkConnectivity = true
            request.requiresExternalPower = false
            request.earliestBeginDate = Date(timeIntervalSinceNow: 60)
            try? scheduler.submit(request)
        }

        scheduler.cancel(taskRequestWithIdentifier: backupIdentifier)
        let backup = YKBackupService(context: context)
        if let next = backup.nextScheduledDate() {
            let request = BGProcessingTaskRequest(identifier: backupIdentifier)
            request.requiresNetworkConnectivity = false
            request.requiresExternalPower = false
            request.earliestBeginDate = next
            try? scheduler.submit(request)
        }
    }

    /// Foreground work only reconciles downloads and reschedules. It never starts a library network update.
    static func foreground(context: YKAppContext) {
        Task { @MainActor in
            if !handledLaunchCache {
                handledLaunchCache = true
                if context.preferences.bool("auto_clear_chapter_cache") {
                    do {
                        try await context.images.clearCache(kind: .page)
                        YKReaderPageSource.clearPageListCache(paths: context.paths)
                    } catch {
                        logger.error("The launch cache clear failed. Downloaded chapters stay unchanged.")
                    }
                }
            }
            await context.downloads.foreground()
            schedule(context: context)
            do {
                try await context.tracking.flush()
            } catch {
                logger.error("Tracking sync needs a retry. The queue keeps the pending changes.")
            }
        }
    }

    /// Keeps the app alive for a short, balanced assertion. At the end the queue pauses and persists.
    static func enterBackground(context: YKAppContext) {
        schedule(context: context)
        guard context.downloads.hasPendingWork else { return }

        let assertion = AssertionFinisher()
        let identifier = UIApplication.shared.beginBackgroundTask(withName: "app.farees.youshiki.downloads") {
            // Expiry runs on the main thread. Persist, stop, and end the assertion without waiting.
            context.downloads.pauseForSuspensionNow()
            assertion.end()
        }
        guard identifier != .invalid else { return }
        assertion.identifier = identifier

        Task { @MainActor in
            let drained = await context.downloads.runForBackgroundAssertion(
                seconds: YKDownloadLimits.backgroundAssertionSeconds)
            if !drained {
                context.downloads.pauseForSuspensionNow()
            }
            assertion.end()
        }
    }

    // MARK: Launch handling

    private static func handle(_ task: BGTask, kind: Kind) {
        guard let context else {
            task.setTaskCompleted(success: false)
            return
        }
        // BGTaskScheduler requests are one-shot. Backup reschedules after it writes the new timestamp.
        if kind != .backup { schedule(context: context) }

        let once = BGOnce(task: task)
        running[kind.identifier] = once
        once.onFinish = { running[kind.identifier] = nil }
        task.expirationHandler = { once.expire() }

        let work = Task { @MainActor in
            let success = await run(kind: kind, context: context)
            schedule(context: context)
            once.finish(success: success)
        }
        once.attach(work)
    }

    private static func run(kind: Kind, context: YKAppContext) async -> Bool {
        switch kind {
        case .downloads:
            return await context.downloads.runBackground()
        case .refresh:
            guard !context.updater.isRunning else { return false }
            do {
                try await context.updater.update(mangaIDs: nil, manual: false)
                // The update is done, so its new-chapter jobs may start now (unless the user paused).
                await context.downloads.foreground()
                return true
            } catch {
                return false
            }
        case .backup:
            do {
                _ = try await YKBackupService(context: context).runAutomaticBackupIfDue()
                return true
            } catch {
                return false
            }
        }
    }
}

/// Calls `setTaskCompleted` exactly once, even when expiry and normal completion race.
private final class BGOnce: @unchecked Sendable {
    private let lock = NSLock()
    private let task: BGTask
    private var work: Task<Void, Never>?
    private var finished = false
    private var finishHandler: (@MainActor () -> Void)?

    init(task: BGTask) {
        self.task = task
    }

    var onFinish: (@MainActor () -> Void)? {
        get {
            lock.lock(); defer { lock.unlock() }
            return finishHandler
        }
        set {
            lock.lock(); finishHandler = newValue; lock.unlock()
        }
    }

    func attach(_ work: Task<Void, Never>) {
        lock.lock()
        if finished {
            lock.unlock()
            work.cancel()
            return
        }
        self.work = work
        lock.unlock()
    }

    func finish(success: Bool) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        let work = self.work
        self.work = nil
        let handler = finishHandler
        lock.unlock()

        work?.cancel()
        task.setTaskCompleted(success: success)
        if let handler {
            Task { @MainActor in handler() }
        }
    }

    func expire() {
        finish(success: false)
    }
}

/// Ends one UIKit background assertion once.
@MainActor
private final class AssertionFinisher {
    var identifier: UIBackgroundTaskIdentifier = .invalid
    private var ended = false

    func end() {
        guard !ended, identifier != .invalid else { return }
        ended = true
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
