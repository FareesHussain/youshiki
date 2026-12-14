import UIKit
import WebKit

// MARK: - About

/// About is the real app identity: name, client version, then Changelogs, Help, Contact Us,
/// Help translate and Licenses. Every row either pushes an app screen or opens a real page.
/// The version row carries no chevron: it opens nothing.
@MainActor
final class YKAboutViewController: YKViewController {
    private let listView = YKSettingsListView()

    /// The context stays in the signature: one navigation path builds every peer screen.
    init(context: YKAppContext) {
        _ = context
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
        installTopBar(YKTopBar(style: .pushed, title: YKText("About")))

        let identity = YKSettingsSectionView(title: nil)
        identity.add(identityCard())
        identity.add(versionRow())

        identity.add(makeRow(
            symbol: "list.bullet.rectangle", title: YKText("Changelogs"),
            subtitle: YKText("Mihon release notes"), identifier: "about.changelogs"
        ) { [weak self] in
            self?.open("https://github.com/mihonapp/mihon/releases")
        })
        identity.add(makeRow(
            symbol: "questionmark.circle", title: YKText("Help"),
            subtitle: YKText("Troubleshooting guide"), identifier: "about.help"
        ) { [weak self] in
            guard let self, let url = Self.helpURL else { return }
            let help = YKHelpViewController(url: url, title: YKText("Help"))
            self.navigationController?.pushViewController(help, animated: true)
        })
        identity.add(makeRow(
            symbol: "bubble.left.and.bubble.right", title: YKText("Contact Us"),
            subtitle: YKText("Mihon Discord"), identifier: "about.contact"
        ) { [weak self] in self?.showContact() })
        identity.add(makeRow(
            symbol: "globe", title: YKText("Help translate"),
            subtitle: YKText("Mihon string tables"), identifier: "about.translate"
        ) { [weak self] in self?.showTranslate() })
        identity.add(makeRow(
            symbol: "doc.text", title: YKText("Licenses"),
            subtitle: nil, identifier: "about.licenses"
        ) { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(YKLicensesViewController(), animated: true)
        })
        listView.addSection(identity)

        let more = YKSettingsSectionView(title: YKText("This build"))
        more.add(YKSettingInfoView(YKText("Build date: \(Self.buildDate)")))
        more.add(makeRow(
            symbol: "arrow.triangle.2.circlepath", title: YKText("Check for updates"),
            subtitle: nil, identifier: "about.updates"
        ) { [weak self] in self?.showUpdateInfo() })
        more.add(makeRow(
            symbol: "hand.raised", title: YKText("Privacy"), subtitle: nil,
            identifier: "about.privacy"
        ) { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(YKPrivacyViewController(), animated: true)
        })
        more.add(makeRow(symbol: "globe", title: "mihon.app", subtitle: nil, identifier: "about.website") {
            [weak self] in self?.open("https://mihon.app")
        })
        more.add(makeRow(symbol: "chevron.left.forwardslash.chevron.right", title: "GitHub", subtitle: nil,
                          identifier: "about.github") {
            [weak self] in self?.open("https://github.com/mihonapp")
        })
        more.add(YKSettingInfoView(YKText("\(YKAppName.current) is a private iOS port of the Mihon v0.21.2 behavior. Mihon source is Apache 2.0. The Catppuccin palette is MIT. No content, source data or owner data ships in the app.")))
        listView.addSection(more)
    }

    /// The client version shows its value and no chevron: it opens nothing.
    private func versionRow() -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.control
        card.layer.cornerCurve = .continuous
        card.accessibilityIdentifier = "about.version"

        let name = UILabel()
        name.text = YKText("Client version")
        name.font = YKFont.body(16, .medium)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = YKTokens.textPrimary
        name.numberOfLines = 0

        let value = UILabel()
        value.text = Self.versionLine
        value.font = YKFont.caption(13)
        value.adjustsFontForContentSizeCategory = true
        value.textColor = YKTokens.textSecondary
        value.textAlignment = .right
        value.numberOfLines = 0
        value.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [name, value])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.md
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.base),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.base),
        ])
        card.isAccessibilityElement = true
        card.accessibilityTraits = .staticText
        card.accessibilityLabel = "\(name.text ?? ""), \(value.text ?? "")"
        return card
    }

    private func identityCard() -> UIView {
        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.card
        card.layer.cornerCurve = .continuous

        let name = UILabel()
        name.text = Self.appName
        name.font = YKFont.title(30, .bold, maximumPointSize: 42)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = YKTokens.textPrimary
        name.numberOfLines = 0

        let tagline = UILabel()
        tagline.text = YKText("A private reading app for iOS.")
        tagline.font = YKFont.caption(13)
        tagline.adjustsFontForContentSizeCategory = true
        tagline.textColor = YKTokens.textSecondary
        tagline.numberOfLines = 0

        let column = UIStackView(arrangedSubviews: [name, tagline])
        column.axis = .vertical
        column.spacing = YKSpace.xs
        column.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.lg),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.lg),
        ])
        card.isAccessibilityElement = true
        card.accessibilityTraits = .header
        card.accessibilityLabel = "\(Self.appName). \(tagline.text ?? "")"
        return card
    }

    private static var appName: String {
        (Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String)
            ?? (Bundle.main.infoDictionary?["CFBundleName"] as? String)
            ?? YKAppName.current
    }

    private static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let name = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(name) (\(build))"
    }

    private static var buildDate: String {
        let date = Bundle.main.executableURL.flatMap { url -> Date? in
            (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        return date.map { YKSettingDisplay.formattedDate($0, pattern: "yyyy-MM-dd HH:mm") } ?? "—"
    }

    static let helpURL = URL(string: "https://mihon.app/docs/guides/troubleshooting/")

    private func makeRow(
        symbol: String, title: String, subtitle: String?, identifier: String,
        action: @escaping @MainActor () -> Void
    ) -> YKSettingRow {
        let row = YKSettingRow(
            symbol: symbol, title: title, subtitle: subtitle, accessory: .chevron, identifier: identifier
        )
        row.onActivate = action
        return row
    }

    private func showContact() {
        YKAlert.present(
            title: YKText("Contact Us"),
            message: YKText("\(YKAppName.current) has no support inbox. The Mihon project runs the guides and the Discord server, and this build follows its behavior."),
            actions: [
                YKAlertAction(YKText("Open Discord")) { [weak self] in self?.open("https://discord.gg/mihon") },
                YKAlertAction(YKText("Cancel"), style: .cancel),
            ],
            from: view
        )
    }

    private func showTranslate() {
        YKAlert.present(
            title: YKText("Help translate"),
            message: YKText("This build ships the Mihon string tables in \(YKLocalization.availableLanguages.count) languages. A wrong word comes from those tables, so report it in the Mihon project rather than here."),
            actions: [
                YKAlertAction(YKText("Open the Mihon project")) { [weak self] in
                    self?.open("https://github.com/mihonapp")
                },
                YKAlertAction(YKText("Cancel"), style: .cancel),
            ],
            from: view
        )
    }

    private func showUpdateInfo() {
        let bundleID = Bundle.main.bundleIdentifier ?? "—"
        let sheet = YKInfoSheet(
            title: YKText("Check for updates"),
            message: YKText("This private iOS build updates through Xcode or TestFlight. The Mihon release feed ships Android APKs, and an iOS app cannot install them."),
            details: [
                (YKText("Client version"), Self.versionLine),
                (YKText("Bundle"), bundleID),
            ]
        )
        YKSheetController.present(sheet, from: self)
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Share

/// The Share row. The system share sheet gets one text item that names the app, because this build
/// has no App Store page and no public link to pass.
@MainActor
enum YKShare {
    static func app(from presenter: UIViewController) {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        let text = YKText("\(YKAppName.current). A private manga reader for iOS. Version \(version) (\(build)).")
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = presenter.view
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        presenter.present(sheet, animated: true)
    }
}

// MARK: - Help

/// Help is one in-app web view. The close control sits in the app's own top bar, so nothing floats
/// over the page text. One trailing action opens the same page in the system browser.
@MainActor
final class YKHelpViewController: YKViewController, WKNavigationDelegate {
    private let webView: WKWebView
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let status = YKSettingInfoView("")
    private let url: URL

    init(url: URL, title: String) {
        self.url = url
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(
            style: .pushed,
            title: title ?? YKText("Help"),
            actions: [YKTopBar.Action(
                id: "help.browser", symbol: "safari", label: YKText("Open in browser")
            ) { [weak self] in
                guard let self else { return }
                UIApplication.shared.open(self.url)
            }]
        ))

        webView.navigationDelegate = self
        webView.scrollView.disableOverscroll()
        webView.allowsBackForwardNavigationGestures = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        primaryScrollView = webView.scrollView

        status.isHidden = true
        status.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(status)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),
            status.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        spinner.startAnimating()
        webView.load(URLRequest(url: url))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        webView.scrollView.disableOverscroll()
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
        status.isHidden = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        handle(error)
    }

    private func handle(_ error: Error) {
        spinner.stopAnimating()
        // A redirect and a stopped load cancel the previous request. They are not a page failure.
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        status.setError(YKText("The page did not load. Check the network and try again."))
        status.isHidden = false
    }
}

// MARK: - Support

@MainActor
final class YKSupportViewController: YKViewController {
    private let listView = YKSettingsListView()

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
        installTopBar(YKTopBar(style: .pushed, title: YKText("Support Us")))

        let intro = YKSettingsSectionView(title: nil)
        intro.add(YKSettingInfoView(YKText("Mihon is free and open source. These links support the Mihon project and its contributors. Youshiki has no account, donation or telemetry service of its own.")))
        listView.addSection(intro)

        let links = YKSettingsSectionView(title: YKText("Mihon"))
        links.add(makeRow(symbol: "heart", title: "Patreon", identifier: "support.patreon") { [weak self] in
            self?.open("https://patreon.com/mihon/membership")
        })
        links.add(makeRow(symbol: "hands.sparkles", title: "Open Collective", identifier: "support.opencollective") { [weak self] in
            self?.open("https://opencollective.com/mihon/contribute")
        })
        links.add(makeRow(symbol: "bubble.left.and.bubble.right", title: "Discord", identifier: "support.discord") { [weak self] in
            self?.open("https://discord.gg/mihon")
        })
        listView.addSection(links)
    }

    private func makeRow(symbol: String, title: String, identifier: String,
                         action: @escaping @MainActor () -> Void) -> YKSettingRow {
        let row = YKSettingRow(symbol: symbol, title: title, subtitle: nil, accessory: .chevron, identifier: identifier)
        row.onActivate = action
        return row
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Privacy

@MainActor
final class YKPrivacyViewController: YKViewController {
    private let listView = YKSettingsListView()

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
        installTopBar(YKTopBar(style: .pushed, title: YKText("Privacy")))

        let statements: [(String, String)] = [
            (YKText("On this device"), YKText("Library entries, chapter progress, history, categories, notes, downloads and settings stay in the app container. Cached images live in the Caches folder and can be cleared without touching downloads.")),
            (YKText("Network"), YKText("Requests go only to the sources and extension stores you install, the tracker services you connect, and a help link you open. Youshiki has no telemetry, analytics, crash reporting or advertising.")),
            (YKText("Credentials"), YKText("Tracker tokens and passwords live in the iOS Keychain. They are never written to preferences, exports or backups. Source cookies live in the engine runtime.")),
            (YKText("Backups and CSV"), YKText("A backup is written only when you start one or when the automatic interval runs. Private settings and credentials are excluded. A CSV export contains only the columns you choose.")),
            (YKText("Screen capture"), YKText("iOS does not let an app block screenshots or screen recording. App lock and the privacy cover protect the app when it leaves the foreground. The system capture surface stays outside app control.")),
            (YKText("AI and accounts"), YKText("The app has no AI service and no Youshiki account. Mihon support links open in the system browser and carry no app data.")),
        ]
        for (title, body) in statements {
            let section = YKSettingsSectionView(title: title)
            section.add(YKSettingInfoView(body))
            listView.addSection(section)
        }
    }
}
