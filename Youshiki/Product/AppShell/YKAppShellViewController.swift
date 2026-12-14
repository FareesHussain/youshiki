import UIKit

#if DEBUG
import os

/// Launch spans for Instruments and Console, Debug only. Each span reports once, in
/// milliseconds. The log holds only the span name and its duration.
@MainActor
enum YKLaunchSignposts {
    private static let signposter = OSSignposter(subsystem: "app.farees.youshiki", category: "launch")
    private static let logger = Logger(subsystem: "app.farees.youshiki", category: "launch")

    private struct Span {
        let state: OSSignpostIntervalState
        let start: ContinuousClock.Instant

        var milliseconds: Double {
            let duration = start.duration(to: ContinuousClock.now)
            return Double(duration.components.seconds) * 1_000
                + Double(duration.components.attoseconds) / 1_000_000_000_000_000
        }
    }

    private static var appContext: Span?
    private static var build: Span?
    private static var layout: Span?
    private static var contextMilliseconds: Double?

    /// Started and ended by the app delegate around `YKAppContext` creation.
    static func beginContext() {
        appContext = Span(state: signposter.beginInterval("app-context"), start: ContinuousClock.now)
    }

    static func endContext() {
        guard let span = appContext else { return }
        appContext = nil
        signposter.endInterval("app-context", span.state)
        let milliseconds = span.milliseconds
        contextMilliseconds = milliseconds
        logger.debug("launch app-context \(milliseconds, format: .fixed(precision: 1)) ms")
    }

    /// Covers the five context-bound tab roots that `init` builds.
    static func beginBuild() {
        build = Span(state: signposter.beginInterval("shell-build"), start: ContinuousClock.now)
    }

    static func endBuild() {
        guard let span = build else { return }
        build = nil
        signposter.endInterval("shell-build", span.state)
        let milliseconds = span.milliseconds
        logger.debug("launch shell-build \(milliseconds, format: .fixed(precision: 1)) ms")
    }

    /// Covers `viewDidLoad` and the first layout pass.
    static func beginLayout() {
        layout = Span(state: signposter.beginInterval("first-layout"), start: ContinuousClock.now)
    }

    static func endLayout() {
        guard let span = layout else { return }
        layout = nil
        signposter.endInterval("first-layout", span.state)
        let milliseconds = span.milliseconds
        logger.debug("launch first-layout \(milliseconds, format: .fixed(precision: 1)) ms")
        if let context = contextMilliseconds {
            logger.debug("first-frame ms=\(milliseconds, format: .fixed(precision: 1)) context=\(context, format: .fixed(precision: 1))")
            print("YK first-frame ms=\(milliseconds) context=\(context)")
        } else {
            logger.debug("first-frame ms=\(milliseconds, format: .fixed(precision: 1)) context=unknown")
            print("YK first-frame ms=\(milliseconds) context=unknown")
        }
    }
}
#endif

/// The app shell: five tabs (Library, Updates, History, Browse, More), each an independent navigation stack
/// with the system bar hidden. The app's own bottom bar shows on a tab root only, follows an interactive pop,
/// and a re-tap on the open tab pops to its root, then runs the root's contextual action or scrolls it to the top.
///
/// The shell also owns the app-wide appearance: it writes the theme, mode, truth-black and tablet mode into the
/// window traits, so every `YKTokens` color re-resolves with no reload and no restart.
final class YKAppShellViewController: YKTabShell {
    private let context: YKAppContext
    /// A `last_tab` write runs from a tab change. The shell's own observer has nothing new to apply then.
    private var isWritingLastTab = false
    private var didCheckOnboarding = false
    private var didCheckCrashNote = false

    init(context: YKAppContext) {
        #if DEBUG
        YKLaunchSignposts.beginBuild()
        #endif
        self.context = context
        let preferences = context.preferences
        let visible = YKTabConfig.visibleIDs(
            stored: preferences.strings(YKPref.visibleTabIDs),
            allIDs: YKTabConfig.allIDs,
            required: YKTabConfig.requiredIDs)
        let defaultTab = preferences.string(YKPref.defaultTab, default: YKTabConfig.lastOpened)
        let lastTab = preferences.string(YKPref.lastTab, default: YKTabConfig.library)
        let requested = defaultTab == YKTabConfig.lastOpened ? lastTab : defaultTab
        var initialIndex = YKTabConfig.allIDs.firstIndex(of: requested) ?? 0
        if !visible.contains(YKTabConfig.allIDs[initialIndex]) { initialIndex = 0 }
        let library = YKLibraryViewController(context: context)
        let updates = YKUpdatesViewController(context: context)
        let history = YKHistoryViewController(context: context)
        let browse = YKBrowseViewController(context: context)
        let more = YKMoreViewController(context: context)
        super.init(tabs: [
            .init(
                id: YKTabConfig.library, title: YKText("Library", key: "label_library"), symbol: "MihonLibrary",
                selectedSymbol: "MihonLibrarySelected", root: library),
            .init(id: YKTabConfig.updates, title: YKText("Updates", key: "label_recent_updates"), symbol: "MihonUpdates", selectedSymbol: "MihonUpdatesSelected", root: updates),
            .init(id: YKTabConfig.history, title: YKText("History", key: "history"), symbol: "MihonHistory", selectedSymbol: "MihonHistorySelected", root: history),
            .init(id: YKTabConfig.browse, title: YKText("Browse", key: "browse"), symbol: "MihonBrowse", selectedSymbol: "MihonBrowseSelected", root: browse),
            .init(id: YKTabConfig.more, title: YKText("More", key: "label_more"), symbol: "MihonMore", selectedSymbol: "MihonMoreSelected", root: more),
        ], selectedIndex: initialIndex)
        onTabSelected = { [weak self] index in
            guard let self, YKTabConfig.allIDs.indices.contains(index) else { return }
            let id = YKTabConfig.allIDs[index]
            guard self.context.preferences.string(YKPref.lastTab) != id else { return }
            self.isWritingLastTab = true
            self.context.preferences.set(id, for: YKPref.lastTab)
            self.isWritingLastTab = false
        }
        // The Library empty state offers one real action: jump to the Browse tab to add a source.
        library.onBrowseSources = { [weak self] in self?.select(TabIndex.browse) }
        #if DEBUG
        YKLaunchSignposts.endBuild()
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        #if DEBUG
        YKLaunchSignposts.beginLayout()
        #endif
        super.viewDidLoad()
        applyTabConfiguration()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(preferencesChanged), name: .ykPreferencesChanged, object: nil)
    }

    #if DEBUG
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        YKLaunchSignposts.endLayout()
    }
    #endif

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyAppearance()
        refreshBadges()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The window exists for sure here, so the first frame never shows the wrong palette.
        applyAppearance()
        YKCrashNote.markLive(context: context)
        presentCrashNoteIfNeeded()
        presentOnboardingIfNeeded()
    }

    /// One note after a launch that died before its first frame, then the flag clears.
    private func presentCrashNoteIfNeeded() {
        guard !didCheckCrashNote else { return }
        didCheckCrashNote = true
        guard context.preferences.bool(YKCrashNote.pendingKey) else { return }
        context.preferences.set(false, for: YKCrashNote.pendingKey)
        let note = YKCrashNoteViewController { [weak self] in
            self?.dismiss(animated: true)
        }
        present(note, animated: true)
    }

    /// A fresh install runs Mihon's four-step setup once. The owner's library is never empty, so an
    /// upgrade never sees it; Advanced › Onboarding guide opens the same flow again.
    private func presentOnboardingIfNeeded() {
        guard !didCheckOnboarding else { return }
        didCheckOnboarding = true
        guard !context.preferences.bool(YKOnboardingFlowViewController.completedKey) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let library = (try? await self.context.library.entries()) ?? []
            guard library.isEmpty, self.presentedViewController == nil else { return }
            let flow = YKOnboardingFlowViewController(
                context: self.context,
                onRestoreBackup: { [weak self] in self?.openBackupFromOnboarding() })
            self.present(flow, animated: true)
        }
    }

    /// The guides step asks for the restore screen. It comes back in its own stack, over the shell.
    private func openBackupFromOnboarding() {
        let backup = YKBackupViewController(context: context)
        let nav = YKNavigationController(rootViewController: backup)
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        // `tablet_ui_mode = LANDSCAPE` depends on the new window orientation.
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.applyAppearance() }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Appearance

    private func applyAppearance() {
        guard let window = view.window else { return }
        let preferences = context.preferences
        let theme = YKAppearance.theme(
            preferences.string(YKAppearance.themeKey, default: YKAppearance.defaultTheme.rawValue))
        let mode = YKAppearance.mode(
            preferences.string(YKAppearance.modeKey, default: YKAppearance.defaultMode.rawValue))
        YKAppearance.apply(
            theme: theme, mode: mode,
            trueBlack: preferences.bool(YKAppearance.trueBlackKey), to: window)
        YKLayout.apply(YKLayout.mode(preferences.string(YKLayout.key)), to: window)
        setNeedsStatusBarAppearanceUpdate()
    }

    // MARK: - Badges

    /// Same counters as Mihon: unseen library updates and installed extension updates.
    /// Another screen increments them through `YKPreferences`; this shell only reads.
    private func refreshBadges() {
        let preferences = context.preferences
        let showUpdates = preferences.bool(ShellKey.showUpdatesCount, default: true)
        let unseen = max(0, preferences.int(ShellKey.unseenUpdates))
        let updates = showUpdates ? unseen : 0
        setBadge(updates, at: TabIndex.updates, accessibilityValue: updates > 0 ? YKPlural("notification_chapters_generic", count: updates) : nil)
        let extensions = max(0, preferences.int(ShellKey.extensionUpdates))
        setBadge(extensions, at: TabIndex.browse, accessibilityValue: extensions > 0
            ? YKPlural("update_check_notification_ext_updates", count: extensions) : nil)
    }

    @objc private func preferencesChanged() {
        guard !isWritingLastTab else { return }
        applyAppearance()
        applyTabConfiguration()
        refreshBadges()
    }

    // MARK: - Tabs

    /// Reads the saved order, visibility and label choice, then updates the bar only.
    /// The tab navigation stacks do not move.
    private func applyTabConfiguration() {
        let preferences = context.preferences
        let stored = preferences.strings(YKPref.visibleTabIDs)
        setTabConfiguration(
            order: YKTabConfig.rowOrder(
                stored: stored, allIDs: YKTabConfig.allIDs, required: YKTabConfig.requiredIDs),
            visible: YKTabConfig.visibleIDs(
                stored: stored, allIDs: YKTabConfig.allIDs, required: YKTabConfig.requiredIDs),
            showsLabels: preferences.bool(YKPref.tabLabels, default: true))
    }

    /// The tab order in `init`. The bottom bar and these indices must not drift apart.
    /// `YKTabConfig.allIDs` has the same order.
    private enum TabIndex {
        static let library = 0
        static let updates = 1
        static let history = 2
        static let browse = 3
        static let more = 4
    }

    private enum ShellKey {
        /// Mihon `LibraryPreferences.newShowUpdatesCount`.
        static let showUpdatesCount = "library_show_updates_count"
        /// Mihon `LibraryPreferences.newUpdatesCount`. Internal state, not a user setting.
        static let unseenUpdates = "library_unseen_updates_count"
        /// Mihon `SourcePreferences.extensionUpdatesCount`. Internal state, not a user setting.
        static let extensionUpdates = "ext_updates_count"
    }
}
