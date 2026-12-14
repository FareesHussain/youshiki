import UIKit
import WebKit

/// A plain public web view for a source's own website. It injects nothing, so a login, paywall or
/// challenge stays exactly as the site serves it. The one script it runs only reads the page for the
/// two Cloudflare markers, so the help row can show.
///
/// In the default mode it shares no cookies with the engine. In `sharesCookies` mode, which the
/// Cloudflare resolver uses, it reports the cookies the page sets so the engine can send them too.
/// That is the Mihon path: the user solves the check, the cookie goes to the source client.
///
/// The chrome follows Mihon's web view screen. Back and forward sit in the app's own bar at the bottom,
/// because the top bar's back button leaves the screen. One trailing top-bar menu holds reload, share,
/// open in browser and clear cookies. A help row shows under the top bar while the page serves a check.
@MainActor
final class YKSourceWebViewController: YKViewController, WKNavigationDelegate {
    private let urlString: String
    private let pageTitle: String
    private let sharesCookies: Bool
    private let webView: WKWebView
    /// Reports the page's own cookies once, in `sharesCookies` mode.
    var onCookies: (@MainActor ([HTTPCookie]) -> Void)?

    private let contentHost = UIView()
    private let pageBar = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let stateHost = UIView()
    private var stateView: YKEmptyStateView?
    private let cloudflareHelp = YKWebHelpRow(
        text: YKText("Tap here for help with Cloudflare", key: "information_cloudflare_help"))
    private lazy var backButton = YKIconButton(
        symbol: "chevron.backward", label: YKText("Back", key: "action_webview_back"), identifier: "web.back"
    ) { [weak self] in
        self?.webView.goBack()
    }
    private lazy var forwardButton = YKIconButton(
        symbol: "chevron.forward", label: YKText("Forward", key: "action_webview_forward"), identifier: "web.forward"
    ) { [weak self] in
        self?.webView.goForward()
    }
    private var historyObservations: [NSKeyValueObservation] = []

    /// The markers that spot a check: Mihon's two, plus the Turnstile widget this app also meets.
    /// The probe only reads the page; it writes nothing.
    private static let challengeProbe = """
        (() => {
          const html = document.documentElement.outerHTML;
          return html.includes("window._cf_chl_opt")
            || html.includes("Ray ID is")
            || html.includes("cf-turnstile")
            || html.includes("challenges.cloudflare.com")
            || html.includes("Verify you are human")
            || html.includes("Just a moment");
        })()
        """

    init(urlString: String, title: String, sharesCookies: Bool = false) {
        self.urlString = urlString
        pageTitle = title
        self.sharesCookies = sharesCookies
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildPageBar()
        buildContent()
        installChrome()
        load()
    }

    // MARK: - Chrome

    private func installChrome() {
        installTopBar(YKTopBar(
            style: .pushed,
            title: pageTitle,
            actions: (sharesCookies ? [doneAction] : []) + [moreAction]
        ))
        // The resolver presents this screen, so back must dismiss as well as pop.
        topBar?.onBack = { [weak self] in self?.close() }
    }

    private var doneAction: YKTopBar.Action {
        // The check can pass before the page reloads; Done takes the cookie that is there.
        YKTopBar.Action(id: "web.done", symbol: "checkmark",
                        label: YKText("Done", key: "action_done")) { [weak self] in
            self?.collectCookies(force: true)
        }
    }

    private var moreAction: YKTopBar.Action {
        YKTopBar.Action(id: "web.more", symbol: "ellipsis",
                        label: YKText("More", key: "label_more")) { [weak self] in
            self?.showActions()
        }
    }

    private func showActions() {
        guard let anchor = actionButton("web.more") ?? topBar else { return }
        YKMenu.present([
            YKMenuItem(YKText("Refresh", key: "action_webview_refresh"),
                       icon: UIImage(systemName: "arrow.clockwise")) { [weak self] in
                self?.load()
            },
            YKMenuItem(YKText("Share", key: "action_share"),
                       icon: UIImage(systemName: "square.and.arrow.up")) { [weak self] in
                self?.share(anchor: anchor)
            },
            YKMenuItem(YKText("Open in browser", key: "action_open_in_browser"),
                       icon: UIImage(systemName: "safari")) { [weak self] in
                guard let self else { return }
                self.openInBrowser(self.currentURL)
            },
            YKMenuItem(YKText("Clear cookies", key: "pref_clear_cookies"),
                       icon: UIImage(systemName: "trash")) { [weak self] in
                self?.clearCookies()
            },
        ], from: anchor)
    }

    /// The top bar's button for `identifier`. The bar names it `topbar.<identifier>`.
    private func actionButton(_ identifier: String) -> UIView? {
        guard let bar = topBar else { return nil }
        var pending: [UIView] = [bar]
        while let view = pending.popLast() {
            if view.accessibilityIdentifier == "topbar.\(identifier)" { return view }
            pending.append(contentsOf: view.subviews)
        }
        return nil
    }

    /// Pops when pushed, dismisses when presented, as the Cloudflare resolver presents it.
    private func close() {
        if let navigation = navigationController, navigation.viewControllers.count > 1 {
            navigation.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    private func buildPageBar() {
        pageBar.backgroundColor = YKTokens.background
        pageBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pageBar)

        let hairline = UIView()
        hairline.backgroundColor = YKTokens.separator
        hairline.translatesAutoresizingMaskIntoConstraints = false
        pageBar.addSubview(hairline)

        let row = UIStackView(arrangedSubviews: [backButton, forwardButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm
        row.translatesAutoresizingMaskIntoConstraints = false
        pageBar.addSubview(row)

        NSLayoutConstraint.activate([
            pageBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pageBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pageBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hairline.topAnchor.constraint(equalTo: pageBar.topAnchor),
            hairline.leadingAnchor.constraint(equalTo: pageBar.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: pageBar.trailingAnchor),
            hairline.hairlineHeight(),
            row.topAnchor.constraint(equalTo: pageBar.topAnchor, constant: YKSpace.sm),
            row.leadingAnchor.constraint(equalTo: pageBar.leadingAnchor, constant: YKSpace.screen),
            row.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -YKSpace.sm),
        ])
    }

    private func buildContent() {
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.scrollView.disableOverscroll()
        primaryScrollView = webView.scrollView

        cloudflareHelp.isHidden = true
        cloudflareHelp.onTap = { [weak self] in
            self?.openInBrowser(URL(string: "https://mihon.app/docs/guides/troubleshooting/#cloudflare"))
        }
        let column = UIStackView(arrangedSubviews: [cloudflareHelp, webView])
        column.axis = .vertical
        column.translatesAutoresizingMaskIntoConstraints = false
        contentHost.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(column)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(spinner)

        stateHost.isHidden = true
        stateHost.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(stateHost)

        view.addSubview(contentHost)
        NSLayoutConstraint.activate([
            contentHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            contentHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentHost.bottomAnchor.constraint(equalTo: pageBar.topAnchor),
            column.topAnchor.constraint(equalTo: contentHost.topAnchor),
            column.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            column.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: contentHost.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: contentHost.centerYAnchor),
            stateHost.topAnchor.constraint(equalTo: contentHost.topAnchor),
            stateHost.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            stateHost.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            stateHost.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
        ])
        observeHistory()
    }

    // MARK: - Actions

    private var currentURL: URL? {
        webView.url ?? URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func share(anchor: UIView) {
        guard let url = currentURL else { return }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = anchor
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: anchor.bounds.midX, y: anchor.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true)
    }

    private func openInBrowser(_ url: URL?) {
        guard let url else { return }
        UIApplication.shared.open(url)
    }

    /// Clears the cookies the page's host set in this web view's data store. The engine keeps its own
    /// jar for the source client, so a shared check cookie stays until Settings clears that jar.
    private func clearCookies() {
        let host = webView.url?.host ?? URL(string: urlString)?.host ?? ""
        let store = webView.configuration.websiteDataStore.httpCookieStore
        store.getAllCookies { [weak self] cookies in
            let page = cookies.filter { Self.domain($0.domain, covers: host) }
            for cookie in page {
                store.delete(cookie)
            }
            self?.reportCleared(count: page.count)
        }
    }

    private func reportCleared(count: Int) {
        let message = count == 0
            ? YKText("This site has no cookies in the page.")
            : YKText("The page's cookies are gone. The source keeps its own cookies; clear them in Settings.")
        YKAlert.present(
            title: YKText("Clear cookies", key: "pref_clear_cookies"),
            message: message,
            actions: [YKAlertAction("OK")],
            from: view)
    }

    /// Back and forward follow the web view's own history and dim when the step is not there.
    private func observeHistory() {
        historyObservations = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] webView, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.setAvailable(webView.canGoBack, on: self.backButton)
                }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] webView, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.setAvailable(webView.canGoForward, on: self.forwardButton)
                }
            },
        ]
    }

    private func setAvailable(_ available: Bool, on button: YKIconButton) {
        button.isEnabled = available
        button.alpha = available ? 1 : 0.35
        button.accessibilityTraits = available ? .button : [.button, .notEnabled]
    }

    // MARK: - Loading

    private func load() {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host != nil else {
            showError(YKText("This source has no public website."))
            return
        }
        clearState()
        webView.isHidden = false
        spinner.startAnimating()
        // No cookie copy, header override or challenge script: the site's own page is shown as served.
        webView.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        // A new page is not the challenged one until its load finishes.
        cloudflareHelp.isHidden = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
        webView.isHidden = false
        // A solved check reloads the page, so a finished load is the moment to look for its cookie.
        if sharesCookies { collectCookies(force: false) }
        checkForChallenge()
    }

    /// Shows the Cloudflare help row when the page serves a check, as Mihon does.
    private func checkForChallenge() {
        guard !webView.isHidden else { return }
        webView.evaluateJavaScript(Self.challengeProbe) { [weak self] result, _ in
            self?.cloudflareHelp.isHidden = !(result as? Bool ?? false)
        }
    }

    // MARK: - Cookie sharing

    /// Hands the page's challenge cookies to the caller once. `force` reports an empty set too,
    /// which the Done action uses so the caller can say the check did not finish.
    private func collectCookies(force: Bool) {
        guard sharesCookies, onCookies != nil else { return }
        let host = URL(string: urlString)?.host ?? ""
        let store = webView.configuration.websiteDataStore.httpCookieStore
        store.getAllCookies { [weak self] cookies in
            let page = cookies.filter { cookie in
                YKCloudflare.cookieNames.contains(cookie.name) && Self.domain(cookie.domain, covers: host)
            }
            guard force || !page.isEmpty else { return }
            Task { @MainActor in
                guard let self, let handler = self.onCookies else { return }
                self.onCookies = nil
                handler(page)
            }
        }
    }

    /// A cookie domain covers the host when it is equal, or a suffix that starts a dot.
    private static func domain(_ domain: String, covers host: String) -> Bool {
        let value = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
        return host == value || host.hasSuffix("." + value)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        handle(error)
    }

    private func handle(_ error: Error) {
        spinner.stopAnimating()
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        showError(error.localizedDescription)
    }

    private func showError(_ message: String) {
        spinner.stopAnimating()
        cloudflareHelp.isHidden = true
        webView.isHidden = true
        clearState()
        stateHost.isHidden = false
        let state = YKEmptyStateView(
            symbol: "exclamationmark.triangle",
            title: YKText("The page did not load"),
            body: message,
            actionTitle: YKText("Retry", key: "action_retry")
        ) { [weak self] in
            self?.load()
        }
        state.translatesAutoresizingMaskIntoConstraints = false
        stateHost.addSubview(state)
        NSLayoutConstraint.activate([
            state.topAnchor.constraint(equalTo: stateHost.topAnchor),
            state.leadingAnchor.constraint(equalTo: stateHost.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: stateHost.trailingAnchor),
            state.bottomAnchor.constraint(equalTo: stateHost.bottomAnchor),
        ])
        stateView = state
    }

    private func clearState() {
        stateHost.isHidden = true
        stateView?.removeFromSuperview()
        stateView = nil
    }
}

// MARK: - Cloudflare help row

/// Mihon's Cloudflare help banner: one tappable band under the top bar that opens the guide.
/// It holds a 44 pt hit target, wraps its text and reads as one button to VoiceOver.
private final class YKWebHelpRow: UIControl {
    var onTap: (@MainActor () -> Void)?

    init(text: String) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.surface

        let icon = UIImageView(image: YKImage.named(
            "exclamationmark.triangle", configuration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)))
        icon.tintColor = YKTokens.accent
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)

        let label = UILabel()
        label.text = text
        label.font = YKFont.body(15, .medium)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textPrimary
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let chevron = UIImageView(image: YKImage.named(
            "chevron.right", configuration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)))
        chevron.tintColor = YKTokens.muted
        chevron.contentMode = .center
        chevron.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [icon, label, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.sm
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        let hairline = UIView()
        hairline.backgroundColor = YKTokens.separator
        hairline.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hairline)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.md),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.md),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.screen),
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: bottomAnchor),
            hairline.hairlineHeight(),
        ])

        isAccessibilityElement = true
        accessibilityLabel = text
        accessibilityTraits = [.button, .link]
        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }
}
