import UIKit
import UserNotifications


@main
final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private(set) var context: YKAppContext?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        YKConfigureEngine(Int32(YoushikiPolicy.engineHeapMiB), Int32(YoushikiPolicy.engineStackKiB))
        YKDefaultRegistry.install()
        UISlider.appearance().thumbTintColor = YKTokens.accent
        UNUserNotificationCenter.current().delegate = self
        if let paths = try? AppPaths.standard() {
            #if DEBUG
            YKLaunchSignposts.beginContext()
            #endif
            let context = YKAppContext(paths: paths)
            #if DEBUG
            YKLaunchSignposts.endContext()
            #endif
            self.context = context
            YKCrashNote.markLaunch(context: context)
            YKLocalization.languageProvider = { context.preferences.string("app_language") }
            YKBackgroundTasks.register(context: context)
            YKAppLockController.shared.start(context: context)
            EngineClient.setImageConcurrency(context.preferences.int("download_parallel_page_limit", default: 5))
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-YKShowOnboarding")
            || ProcessInfo.processInfo.environment["YK_SHOW_ONBOARDING"] == "1" {
            for delay in [2.0, 4.0, 6.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard let scene = UIApplication.shared.connectedScenes
                        .compactMap({ $0 as? UIWindowScene }).first,
                          let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController,
                          root.presentedViewController == nil,
                          root.viewIfLoaded?.window != nil,
                          let context = self.context else { return }
                    root.present(YKOnboardingFlowViewController(context: context), animated: true)
                }
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-YKShowMigrationSearch")
            || ProcessInfo.processInfo.environment["YK_SHOW_MIGRATION_SEARCH"] == "1" {
            for delay in [2.0, 4.0, 6.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard let scene = UIApplication.shared.connectedScenes
                        .compactMap({ $0 as? UIWindowScene }).first,
                          let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController,
                          root.presentedViewController == nil,
                          root.viewIfLoaded?.window != nil else { return }
                    let sheet = YKMigrationSearchSheet(
                        title: "One Piece",
                        sourceIDs: ["eu.kanade.tachiyomi.extension.en.weebcentral#0"])
                    YKSheetController.present(sheet, from: root)
                }
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-YKShowCrashNote")
            || ProcessInfo.processInfo.environment["YK_SHOW_CRASH"] == "1" {
            context?.preferences.set(true, for: YKCrashNote.pendingKey)
        }
        if ProcessInfo.processInfo.arguments.contains("-YoushikiNotificationRoute") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                YKNotificationRouter.shared.route("downloads", key: "debug-route")
            }
        }
        #endif
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let destination = response.notification.request.content.userInfo["destination"] as? String else { return }
        let key = response.notification.request.identifier + "@" + String(response.notification.date.timeIntervalSince1970)
        // UIKit is committing its own transaction and state-restoration archive when the
        // response arrives. Record the destination only, then navigate after that commit.
        await MainActor.run {
            YKNotificationRouter.shared.route(destination, key: key)
        }
    }

}

/// Carries a notification tap from the delegate to the live scene without touching UIKit
/// inside the response callback.
@MainActor
final class YKNotificationRouter {
    static let shared = YKNotificationRouter()

    weak var scene: SceneDelegate?

    func route(_ destination: String, key: String) {
        scene?.queueNotification(destination, key: key)
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var context: YKAppContext?
    private var displayedLanguage = ""
    private enum Destination: Equatable { case store(URL), updates, downloads }
    private var pendingNavigation: [Destination] = []
    private var isResolvingNavigation = false
    private var lastNotificationKey: String?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.tintColor = YKTokens.accent
        let context = (UIApplication.shared.delegate as? AppDelegate)?.context
        self.context = context
        displayedLanguage = YKLocalization.language
        window.semanticContentAttribute = YKLocalization.isRightToLeft ? .forceRightToLeft : .forceLeftToRight
        if ProcessInfo.processInfo.arguments.contains("-YoushikiProbe") {
            window.rootViewController = RuntimeProbeViewController()
        } else if let context {
            window.rootViewController = YKAppShellViewController(context: context)
        } else {
            window.rootViewController = MissingStorageViewController()
        }
        window.makeKeyAndVisible()
        self.window = window
        YKNotificationRouter.shared.scene = self
        if let context, !(window.rootViewController is RuntimeProbeViewController) {
            Task { await YKSourceReconnect.launch(context: context) }
            // Boot the engine while the library paints. The first detail, search or source list then
            // skips the JVM start, which owns most of that wait on a cold launch.
            Task.detached(priority: .background) {
                _ = try? await YKEngineAPI.cachedSourceListing(paths: context.paths)
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: .ykPreferencesChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(drainNavigation), name: .ykAppUnlocked, object: nil)
        receiveStoreLinks(connectionOptions.urlContexts.map(\.url))
        if let response = connectionOptions.notificationResponse,
           let destination = response.notification.request.content.userInfo["destination"] as? String {
            queueNotification(
                destination,
                key: response.notification.request.identifier + "@" + String(response.notification.date.timeIntervalSince1970))
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-YoushikiParityCheck"), let context {
            Task {
                let report = await YKParityProbe.run(context: context)
                do {
                    let documents = try FileManager.default.url(
                        for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                    try report.write(
                        to: documents.appendingPathComponent("parity-probe.txt"), atomically: true, encoding: .utf8)
                    UIAccessibility.post(notification: .announcement, argument: "Parity check finished")
                    print("YOUSHIKI_PARITY_CHECK_DONE")
                } catch {
                    UIAccessibility.post(notification: .announcement, argument: "The parity check report could not save.")
                    print("YOUSHIKI_PARITY_CHECK_REPORT_FAILED")
                }
            }
        }
        #endif
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        YKAppLockController.shared.sceneDidActivate(windowScene)
        if let context { YKBackgroundTasks.foreground(context: context) }
        drainNavigation()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        YKAppLockController.shared.sceneWillDeactivate(windowScene)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        YKAppLockController.shared.sceneDidEnterBackground(windowScene)
        if let context { YKBackgroundTasks.enterBackground(context: context) }
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        YKAppLockController.shared.sceneWillEnterForeground(windowScene)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        YKAppLockController.shared.sceneDidDisconnect(windowScene)
        NotificationCenter.default.removeObserver(self)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        receiveStoreLinks(URLContexts.map(\.url))
    }

    private func receiveStoreLinks(_ urls: [URL]) {
        for url in urls where YKExtensionDeepLink.storeIndexURL(from: url) != nil {
            let destination = Destination.store(url)
            if !pendingNavigation.contains(destination) { pendingNavigation.append(destination) }
        }
        drainNavigation()
    }

    func queueNotification(_ value: String, key: String) {
        guard lastNotificationKey != key else { return }
        let destination: Destination
        switch value {
        case "updates": destination = .updates
        case "downloads": destination = .downloads
        default: return
        }
        lastNotificationKey = key
        if !pendingNavigation.contains(destination) { pendingNavigation.append(destination) }
        // Navigate after the current main-queue block, never inside the response delivery
        // or a UIKit state-restoration commit.
        DispatchQueue.main.async { [weak self] in self?.drainNavigation() }
    }

    @objc private func drainNavigation() {
        guard !isResolvingNavigation, YKAppLockController.shared.isContentAvailable,
              let context, let shell = window?.rootViewController as? YKTabShell,
              !pendingNavigation.isEmpty else { return }
        let navigation = shell.selectedNavigationController
        if let transition = navigation.transitionCoordinator,
           transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.drainNavigation() }) {
            return
        }
        if navigation.presentedViewController != nil {
            isResolvingNavigation = true
            let alert = YKAlert.present(
                title: YKText("Open the requested screen?"),
                message: YKText("This closes the current screen. Unsaved changes will be lost."),
                actions: [
                    YKAlertAction(YKText("Cancel"), style: .cancel) { [weak self] in
                        guard let self else { return }
                        pendingNavigation.removeFirst()
                        isResolvingNavigation = false
                        drainNavigation()
                    },
                    YKAlertAction(YKText("Open"), style: .destructive) { [weak self, weak navigation] in
                        guard let self, let navigation else { return }
                        guard YKAppLockController.shared.isContentAvailable else {
                            isResolvingNavigation = false
                            return
                        }
                        navigation.dismiss(animated: !YKMotion.reduceMotion) { [weak self] in
                            self?.isResolvingNavigation = false
                            self?.drainNavigation()
                        }
                    },
                ], from: navigation.view)
            if alert == nil { isResolvingNavigation = false }
            return
        }
        switch pendingNavigation.removeFirst() {
        case .store(let url):
            if let screen = YKExtensionDeepLink.viewController(for: url, context: context) {
                navigation.pushViewController(screen, animated: !YKMotion.reduceMotion)
            }
        case .updates:
            shell.navigationController(at: 1).popToRootViewController(animated: false)
            shell.select(1)
        case .downloads:
            shell.navigationController(at: 4).popToRootViewController(animated: false)
            shell.select(4)
            shell.selectedNavigationController.pushViewController(
                YKDownloadsViewController(context: context), animated: !YKMotion.reduceMotion)
        }
        if let transition = shell.selectedNavigationController.transitionCoordinator,
           transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.drainNavigation() }) {
            return
        }
        drainNavigation()
    }

    @objc private func preferencesChanged() {
        guard let context, let window, !(window.rootViewController is RuntimeProbeViewController) else { return }
        EngineClient.setImageConcurrency(context.preferences.int("download_parallel_page_limit", default: 5))
        let language = YKLocalization.language
        guard language != displayedLanguage else { return }
        displayedLanguage = language
        window.endEditing(true)
        window.semanticContentAttribute = YKLocalization.isRightToLeft ? .forceRightToLeft : .forceLeftToRight
        window.rootViewController = YKAppShellViewController(context: context)
    }
}

/// Gate 0 add-on: proves native HTTPS, gzip and protobuf decoding without the JVM.
#if DEBUG
private enum StoreProbe {
    static func summary() async -> String {
        guard ProcessInfo.processInfo.arguments.contains("-YoushikiStoreCheck") else { return "" }
        let started = Date()
        do {
            let index = try await ExtensionStore.fetch()
            let seconds = String(format: "%.2f", Date().timeIntervalSince(started))
            let sources = index.extensions.reduce(0) { $0 + $1.sources.count }
            let libraries = Set(index.extensions.map(\.libraryVersion)).sorted()
            let sample = index.extensions.first { $0.packageName.hasSuffix(".komga") }
            return """
            NATIVE STORE PASS (\(seconds) s)
            store: \(index.name) [\(index.badge)] fingerprint \(index.signingKeyFingerprint.prefix(16))…
            extensions: \(index.extensions.count), sources: \(sources), library versions: \(libraries.joined(separator: ","))
            sample: \(sample?.name ?? "-") \(sample?.versionName ?? "") lib \(sample?.libraryVersion ?? "") code \(sample?.versionCode ?? 0)
            """
        } catch {
            return "NATIVE STORE FAIL: \(error.localizedDescription)"
        }
    }
}
#endif

/// Shown when Application Support cannot be created. It never fakes an empty library.
final class MissingStorageViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YKTokens.background
        let label = UILabel()
        label.text = "\(YKAppName.current) cannot open its data folder. Restart the app, then free some storage."
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = YKTokens.text
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
        ])
    }
}

/// Gate 0 diagnostic surface. This is not the product UI.
final class RuntimeProbeViewController: UIViewController {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusLabel = UILabel()
    private let runButton = UIButton(type: .system)
    private let textView = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        configureViews()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-YoushikiProbe") {
            runProbe()
        }
        #endif
    }

    private func configureViews() {
        titleLabel.text = "Runtime probe"
        titleLabel.font = .preferredFont(forTextStyle: .largeTitle)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits = .header

        subtitleLabel.text = "Checks the embedded JVM, a separate writable JAR, threads, ZIP and HTTPS on this device. Not the manga reader."
        subtitleLabel.font = .preferredFont(forTextStyle: .subheadline)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        subtitleLabel.adjustsFontForContentSizeCategory = true

        statusLabel.text = "Not run yet"
        statusLabel.font = .preferredFont(forTextStyle: .headline)
        statusLabel.numberOfLines = 0
        statusLabel.adjustsFontForContentSizeCategory = true

        runButton.setTitle("Run runtime check", for: .normal)
        runButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        runButton.titleLabel?.adjustsFontForContentSizeCategory = true
        runButton.addTarget(self, action: #selector(runProbe), for: .touchUpInside)
        runButton.accessibilityHint = "Starts the embedded Java runtime probe"

        textView.isEditable = false
        textView.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
            for: .monospacedSystemFont(ofSize: 13, weight: .regular)
        )
        textView.adjustsFontForContentSizeCategory = true
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        textView.layer.borderColor = UIColor.separator.cgColor
        textView.layer.borderWidth = 1
        textView.layer.cornerRadius = 12
        textView.disableOverscroll()

        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel, statusLabel, runButton, textView])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            runButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    @objc private func runProbe() {
        runButton.isEnabled = false
        statusLabel.text = "Running…"
        textView.text = ""
        UIAccessibility.post(notification: .announcement, argument: "Runtime check started")

        Task.detached(priority: .userInitiated) {
            let started = Date()
            let report: String
            do {
                report = try YKJavaRuntime.runProbe()
            } catch {
                report = "NATIVE FAILURE: \(error.localizedDescription)"
            }
            let elapsed = Date().timeIntervalSince(started)

            let stamp = ISO8601DateFormatter().string(from: Date())
            var store = ""
            var engine = ""
            #if DEBUG
            store = await StoreProbe.summary()
            engine = await EngineProbe.summary()
            #endif
            var body = "Youshiki runtime probe\n\(stamp)\nnative elapsed: \(String(format: "%.2f", elapsed)) s\n\n\(report)\n\(store)\n\(engine)\n"
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let url = documents.appendingPathComponent("runtime-probe.txt")
            do {
                try body.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                body += "\nREPORT SAVE FAILED: \(error.localizedDescription)"
            }
            #if DEBUG
            print("YOUSHIKI_PROBE_REPORT_BEGIN\n\(body)\nYOUSHIKI_PROBE_REPORT_END")
            #endif
            let displayBody = body

            await MainActor.run {
                self.textView.text = displayBody
                self.statusLabel.text = report.hasPrefix("NATIVE FAILURE") || report.contains("FAIL") ? "Probe reported failures" : "Probe completed"
                self.runButton.isEnabled = true
                UIAccessibility.post(notification: .screenChanged, argument: self.statusLabel)
            }
        }
    }
}
