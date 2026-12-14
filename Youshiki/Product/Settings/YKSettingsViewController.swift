import UIKit

/// Settings root: ten groups in Mihon order, with the real About version line.
@MainActor
final class YKSettingsViewController: YKViewController {
    private let context: YKAppContext
    private let listView = YKSettingsListView()
    private var aboutRow: YKSettingRow?

    init(context: YKAppContext) {
        self.context = context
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
            title: YKText("All settings"),
            actions: [
                .init(id: "search", symbol: "magnifyingglass", label: YKText("Search settings")) { [weak self] in
                    guard let self else { return }
                    self.navigationController?.pushViewController(YKSettingsSearchViewController(context: self.context), animated: true)
                },
            ]
        ))

        let section = YKSettingsSectionView(title: nil)
        for group in YKSettingsGroup.allCases {
            let row = YKSettingRow(
                symbol: group.symbol,
                title: YKText(group.title),
                subtitle: nil,
                accessory: .value,
                identifier: "settings.group.\(group.rawValue)"
            )
            row.setDetail(YKText(group.subtitle))
            row.onActivate = { [weak self] in
                guard let self else { return }
                YKSettingsNavigation.push(.group(group), from: self, context: self.context)
            }
            if group == .about {
                aboutRow = row
            }
            section.add(row)
        }
        listView.addSection(section)
        refreshVersion()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshVersion()
    }

    private func refreshVersion() {
        let info = Bundle.main.infoDictionary
        let name = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        aboutRow?.setDetail("\(YKAppName.current) \(name) (\(build))")
    }
}

/// Settings search over titles and subtitles. It shows at most ten matches with the group
/// breadcrumb, and pushes the group that owns the match. Hidden and information rows do not appear.
@MainActor
final class YKSettingsSearchViewController: YKViewController, UITextFieldDelegate {
    private let context: YKAppContext
    private let field: YKSearchFieldView
    private let listView = YKSettingsListView()
    private let entries: [YKSettingsSearchEntry]

    init(context: YKAppContext) {
        self.context = context
        field = YKSearchFieldView(placeholder: YKText("Search settings"))
        entries = YKSettingsCatalog.searchEntries(context: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        installTopBar(YKTopBar(style: .pushed, title: YKText("Search settings")))

        field.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(field)
        listView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listView)
        primaryScrollView = listView.scrollView
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.sm),
            field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: YKSpace.screen),
            field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -YKSpace.screen),

            listView.topAnchor.constraint(equalTo: field.bottomAnchor, constant: YKSpace.sm),
            listView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        field.onChange = { [weak self] text in self?.apply(text) }
        field.onSubmit = { [weak self] in self?.view.endEditing(true) }
        apply("")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        field.focus()
    }

    private func apply(_ raw: String) {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        listView.reset()
        guard !query.isEmpty else {
            addInfo(YKText("Search titles and subtitles across every settings group."))
            return
        }
        let lower = query.lowercased()
        let matches = entries.filter { entry in
            let fields = [
                entry.title, YKText(entry.title),
                entry.subtitle ?? "", YKText(entry.subtitle ?? ""),
                entry.path,
            ] + entry.keywords
            return fields.contains { $0.lowercased().contains(lower) }
        }
        guard !matches.isEmpty else {
            addInfo(YKText("No settings match “\(raw)”."))
            return
        }
        let section = YKSettingsSectionView(title: nil)
        for entry in matches.prefix(10) {
            let subtitleParts = [entry.path, YKOptionalText(entry.subtitle)].compactMap { $0 }
            let row = YKSettingRow(
                symbol: "arrow.turn.down.right",
                title: YKText(entry.title),
                subtitle: subtitleParts.joined(separator: " · "),
                accessory: .chevron,
                identifier: "search.result"
            )
            row.onActivate = { [weak self] in
                guard let self else { return }
                YKSettingsNavigation.push(entry.destination, from: self, context: self.context)
            }
            section.add(row)
        }
        listView.addSection(section)
    }

    private func addInfo(_ text: String) {
        let section = YKSettingsSectionView(title: nil)
        section.add(YKSettingInfoView(text))
        listView.addSection(section)
    }
}
