import UIKit

extension Notification.Name {
    /// Private content may be shown now. The app lock controller posts this after a real
    /// Keychain-bound unlock, and when no lock or privacy cover blocks the screen. It never posts
    /// after a cancelled or failed authentication. SceneDelegate may drain its pending URLs here.
    static let ykAppUnlocked = Notification.Name("ykAppUnlocked")
}

/// App lock, the lock delay and the privacy cover. One instance, configured with the app's single context.
///
/// Parent wiring (SceneDelegate):
///   YKAppLockController.shared.start(context: context)
///   sceneWillResignActive  -> sceneWillDeactivate(windowScene)
///   sceneDidEnterBackground -> sceneDidEnterBackground(windowScene)
///   sceneWillEnterForeground -> sceneWillEnterForeground(windowScene)
///   sceneDidBecomeActive   -> sceneDidActivate(windowScene)
///   sceneDidDisconnect     -> sceneDidDisconnect(windowScene)
/// The controller also observes the matching `UIApplication` notifications, so a missed hook cannot
/// expose content. Both paths are idempotent.
///
/// iOS cannot block a screenshot; there is no `FLAG_SECURE` and no public secure-textfield hack is
/// used. The cover hides every app window in the scene from the app switcher and while the screen is
/// captured. The security screen states this limit.
@MainActor
final class YKAppLockController: NSObject {
    static let shared = YKAppLockController()

    private(set) var isLocked = false
    /// The separate privacy cover is visible. The lock screen always covers content too.
    private(set) var isPrivacyCovered = false

    /// True only when the app is active, unlocked and not covered. A pending deep link must wait
    /// while this is false.
    var isContentAvailable: Bool {
        didStart && state.isLocked == false && isPrivacyCovered == false && phase == .active
    }

    private enum Phase {
        case active
        case inactive
        case background
    }

    private var settings: YKSecuritySettings?
    private var secrets: YKAppLockSecretStore?
    private var state = YKLockState(isLocked: false)
    private var phase: Phase = .inactive
    private weak var activeScene: UIWindowScene?
    private var lastClosedAt: Date?
    private var didPromptForCurrentLock = false
    private var isAuthenticating = false
    private var didStart = false
    private var contentWasAvailable = false

    private var overlayWindow: UIWindow?
    private var overlayRoot: YKOverlayRootViewController?
    private var lockView: YKLockView?
    private var privacyView: YKPrivacyCoverView?
    private weak var previousKeyWindow: UIWindow?

    // MARK: Start

    /// Configures the controller. A second call with another context is ignored on purpose.
    func start(context: YKAppContext) {
        guard didStart == false else { return }
        didStart = true
        let settings = YKSecuritySettings(preferences: context.preferences)
        self.settings = settings
        self.secrets = YKAppLockSecretStore()
        state = YKLockState(isLocked: settings.appLock)
        isLocked = state.isLocked
        installObservers()
    }

    // MARK: Scene lifecycle

    func sceneDidActivate(_ scene: UIWindowScene) {
        guard didStart else { return }
        activeScene = scene
        phase = .active
        applyOverlay()
    }

    func sceneWillDeactivate(_ scene: UIWindowScene) {
        guard didStart else { return }
        activeScene = scene
        guard phase == .active else { return }
        phase = .inactive
        scene.windows.forEach { $0.endEditing(true) }
        // App lock follows Mihon: the idle delay is measured across the background, not a pause.
        // A lock that is already required keeps its overlay. Secure screen does the switcher cover.
        if state.isLocked { didPromptForCurrentLock = false }
        applyOverlay()
    }

    func sceneDidEnterBackground(_ scene: UIWindowScene) {
        guard didStart else { return }
        activeScene = scene
        guard phase != .background else { return }
        phase = .background
        scene.windows.forEach { $0.endEditing(true) }
        if let settings, settings.appLock, state.isLocked == false,
           settings.lockAfter != .never, settings.lockAfter != .immediately {
            lastClosedAt = Date()
        }
        applyOverlay()
    }

    func sceneWillEnterForeground(_ scene: UIWindowScene) {
        guard didStart else { return }
        activeScene = scene
        guard phase == .background else { return }
        phase = .inactive
        if let settings, settings.appLock, state.isLocked == false {
            let shouldLock = YKLockDelay.shouldLockOnForeground(
                lockAfterMinutes: settings.lockAfter.rawValue,
                lastClosedAt: lastClosedAt,
                now: Date()
            )
            if shouldLock { requireLock() }
        }
        lastClosedAt = nil
    }

    func sceneDidDisconnect(_ scene: UIWindowScene) {
        guard scene === activeScene else { return }
        hideOverlayWindow(restoreKey: false)
        overlayWindow = nil
        overlayRoot = nil
        lockView = nil
        privacyView = nil
        activeScene = nil
        phase = .inactive
    }

    /// Locks now. The next activation shows the lock screen and the system prompt.
    func lockNow() {
        guard settings?.appLock == true else { return }
        requireLock()
        applyOverlay()
    }

    // MARK: App lock configuration

    /// Enables app lock after a real device owner authentication: the Keychain token is written and
    /// then read, so the system prompt is the actual check. False means the owner cancelled.
    func setAppLockEnabled(_ enabled: Bool) async throws -> Bool {
        guard let settings, let secrets else { return false }
        guard settings.appLock != enabled else { return true }
        guard YKBiometry.canUseDeviceOwnerAuthentication else {
            throw YKAppLockError.ownerAuthenticationUnavailable
        }
        if enabled {
            guard try await secrets.prepareUnlockSecret(prompt: YKText("Turn on App Lock")) else { return false }
            settings.appLock = true
            state.resolve(.success)
            isLocked = false
            // Unlocking is not immediate proof of ownership for later changes; the next settings
            // change prompts again.
            applyOverlay()
            return true
        }
        guard try await secrets.removeAfterOwnerAuthentication(prompt: YKText("Turn off App Lock")) else { return false }
        settings.appLock = false
        state.resolve(.success)
        isLocked = false
        didPromptForCurrentLock = false
        applyOverlay()
        return true
    }

    /// Secure screen has no credential to protect; it applies at once.
    func setSecureScreenMode(_ mode: YKSecureScreenMode) {
        settings?.secureScreenMode = mode
        applyOverlay()
    }

    /// One-shot device owner authentication for another owner (for example a protected Settings
    /// change). It is keychain-bound: a successful Keychain read behind `.userPresence`, not a
    /// standalone Boolean.
    func authenticateOwner(reason: String) async -> Bool {
        guard let secrets else { return false }
        do {
            return try await secrets.authenticateOwner(prompt: reason)
        } catch {
            return false
        }
    }

    // MARK: Unlock

    private func requireLock() {
        state.requireUnlock()
        isLocked = true
        didPromptForCurrentLock = false
    }

    private func promptUnlock() async {
        guard state.isLocked, isAuthenticating == false, let secrets else { return }
        isAuthenticating = true
        lockView?.setBusy(true)
        defer {
            isAuthenticating = false
            lockView?.setBusy(false)
        }
        do {
            switch try await secrets.unlock(prompt: YKText("Unlock Youshiki")) {
            case .unlocked:
                finishUnlock()
            case .cancelled:
                state.resolve(.cancelled)
                isLocked = state.isLocked
                lockView?.setStatus(YKText("Unlock was cancelled. Try again."))
                UIAccessibility.post(
                    notification: .announcement,
                    argument: YKText("Unlock was cancelled. The app stays locked.")
                )
            case .missingSecret:
                await recoverMissingSecret()
            }
        } catch {
            state.resolve(.rejected)
            isLocked = state.isLocked
            lockView?.setStatus(message(for: error))
            UIAccessibility.post(notification: .announcement, argument: message(for: error))
        }
    }

    private func recoverMissingSecret() async {
        guard let settings, let secrets else { return }
        lockView?.setStatus(YKText("App lock has no stored secret. Use your iPhone passcode to turn it off."))
        do {
            guard try await secrets.recoverMissingSecret(prompt: YKText("Turn off App Lock")) else {
                lockView?.setStatus(YKText("Unlock was cancelled. The app stays locked."))
                return
            }
            settings.appLock = false
            finishUnlock()
            UIAccessibility.post(notification: .announcement, argument: YKText("App lock is off."))
        } catch {
            lockView?.setStatus(message(for: error))
            UIAccessibility.post(notification: .announcement, argument: message(for: error))
        }
    }

    private func finishUnlock() {
        state.resolve(.success)
        isLocked = false
        didPromptForCurrentLock = false
        lastClosedAt = nil
        lockView?.setStatus(nil)
        hideOverlayWindow(restoreKey: true)
        applyOverlay()
        UIAccessibility.post(notification: .announcement, argument: YKText("\(YKAppName.current) is unlocked."))
    }

    // MARK: Overlay

    /// ponytail: one overlay window for the active scene, which covers every app window in it. The
    /// app does not opt into multiple scenes (no UIApplicationSupportsMultipleScenes). If it does,
    /// create an overlay for each connected scene before showing any content.
    private func applyOverlay() {
        guard didStart, let settings, let scene = activeScene ?? foregroundScene() else { return }
        let captured = scene.screen.isCaptured
        let cover = YKSecureScreenMode.shouldCover(
            settings.secureScreenMode,
            incognito: settings.isIncognito,
            isCaptured: captured,
            isActive: phase == .active
        )
        isLocked = state.isLocked
        isPrivacyCovered = cover
        if state.isLocked {
            showLock(in: scene)
        } else if cover {
            showPrivacyCover(in: scene, captured: captured)
        } else {
            hideOverlayWindow(restoreKey: true)
        }
        updateContentAvailability()
    }

    /// Edge-triggered: one post per change from "hidden" to "private content may be shown".
    private func updateContentAvailability() {
        let available = isContentAvailable
        guard available != contentWasAvailable else { return }
        contentWasAvailable = available
        guard available else { return }
        NotificationCenter.default.post(name: .ykAppUnlocked, object: self)
    }

    private func showLock(in scene: UIWindowScene) {
        let window = ensureOverlayWindow(in: scene)
        let view: YKLockView
        if let lockView {
            view = lockView
            view.onUnlock = { [weak self] in
                Task { @MainActor in await self?.promptUnlockIfNeeded() }
            }
            view.setBusy(isAuthenticating)
        } else {
            let created = YKLockView()
            created.onUnlock = { [weak self] in
                Task { @MainActor in await self?.promptUnlockIfNeeded() }
            }
            lockView = created
            view = created
        }
        overlayRoot?.show(view)
        syncAppearance(window, in: scene)
        reveal(window, in: scene)
        if didPromptForCurrentLock == false, phase == .active {
            didPromptForCurrentLock = true
            view.setStatus(nil)
            view.focusForAccessibility()
            Task { @MainActor in await self.promptUnlock() }
        }
    }

    private func showPrivacyCover(in scene: UIWindowScene, captured: Bool) {
        let window = ensureOverlayWindow(in: scene)
        let view: YKPrivacyCoverView
        if let privacyView {
            view = privacyView
        } else {
            let created = YKPrivacyCoverView()
            privacyView = created
            view = created
        }
        view.setReason(captured ? .capture : .switching)
        overlayRoot?.show(view)
        syncAppearance(window, in: scene)
        reveal(window, in: scene)
    }

    private func promptUnlockIfNeeded() async {
        guard state.isLocked else { return }
        await promptUnlock()
    }

    private func ensureOverlayWindow(in scene: UIWindowScene) -> UIWindow {
        if let overlayWindow, overlayWindow.windowScene === scene { return overlayWindow }
        hideOverlayWindow(restoreKey: true)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        window.backgroundColor = .clear
        let root = YKOverlayRootViewController()
        window.rootViewController = root
        window.isHidden = true
        overlayWindow = window
        overlayRoot = root
        lockView = nil
        privacyView = nil
        activeScene = scene
        return window
    }

    /// The overlay is a separate window, so it must carry the app's palette and interface style.
    private func syncAppearance(_ window: UIWindow, in scene: UIWindowScene) {
        guard let appWindow = scene.windows.first(where: {
            $0 !== window && $0.windowLevel == .normal
        }) else { return }
        if window.overrideUserInterfaceStyle != appWindow.overrideUserInterfaceStyle {
            window.overrideUserInterfaceStyle = appWindow.overrideUserInterfaceStyle
        }
        window.tintColor = appWindow.tintColor
        window.traitOverrides[YKThemeTrait.self] = appWindow.traitCollection[YKThemeTrait.self]
        window.traitOverrides[YKTrueBlackTrait.self] = appWindow.traitCollection[YKTrueBlackTrait.self]
    }

    private func reveal(_ window: UIWindow, in scene: UIWindowScene) {
        if window.isHidden {
            previousKeyWindow = scene.keyWindow === window ? previousKeyWindow : scene.keyWindow
            window.isHidden = false
        }
        // While the app is active, the cover is the key window so VoiceOver and touches stay on it.
        if phase == .active, window.isKeyWindow == false {
            window.makeKey()
        }
    }

    private func hideOverlayWindow(restoreKey: Bool) {
        guard let window = overlayWindow else { return }
        overlayRoot?.clear()
        let wasKey = window.isKeyWindow
        window.isHidden = true
        if restoreKey, state.isLocked == false, wasKey,
           let previous = previousKeyWindow, previous.windowScene === window.windowScene {
            previous.makeKey()
        }
        previousKeyWindow = nil
    }

    private func message(for error: Error) -> String {
        if let appLock = error as? YKAppLockError, appLock == .ownerAuthenticationUnavailable {
            return YKText("Set an iPhone passcode first. iOS needs it for app lock and Face ID.")
        }
        return error.localizedDescription
    }

    private func foregroundScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? activeScene
    }

    // MARK: Observers

    private func installObservers() {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(preferencesChanged),
            name: .ykPreferencesChanged, object: nil
        )
        center.addObserver(
            self, selector: #selector(applicationWillResignActive),
            name: UIApplication.willResignActiveNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(applicationDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(applicationWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(applicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(captureChanged),
            name: UIScreen.capturedDidChangeNotification, object: nil
        )
    }

    @objc private func preferencesChanged() {
        guard didStart, let settings else { return }
        if settings.appLock == false {
            state.resolve(.success)
            isLocked = false
            didPromptForCurrentLock = false
            lastClosedAt = nil
        }
        applyOverlay()
    }

    @objc private func applicationWillResignActive() {
        if let scene = activeScene ?? foregroundScene() { sceneWillDeactivate(scene) }
    }

    @objc private func applicationDidEnterBackground() {
        if let scene = activeScene ?? foregroundScene() { sceneDidEnterBackground(scene) }
    }

    @objc private func applicationWillEnterForeground() {
        if let scene = activeScene ?? foregroundScene() { sceneWillEnterForeground(scene) }
    }

    @objc private func applicationDidBecomeActive() {
        if let scene = activeScene ?? foregroundScene() { sceneDidActivate(scene) }
    }

    /// Screen capture notifications are UIKit events; hop to the main actor from any posting thread.
    @objc private nonisolated func captureChanged() {
        Task { @MainActor [weak self] in
            self?.applyOverlay()
        }
    }
}
