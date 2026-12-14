import UIKit

/// The real app-language list. `YKText` reads the chosen language table; the parent rebuilds
/// only the UI roots after this screen closes, keeping the same context and data.
@MainActor
final class YKLanguageViewController: YKViewController {
    private let context: YKAppContext
    private let listView = YKSettingsListView()
    private var rows: [(code: String, row: YKChoiceRow)] = []
    private var pending: String?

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
        installTopBar(YKTopBar(style: .pushed, title: YKText("App language")))

        let section = YKSettingsSectionView(title: YKText("Language"))
        let current = YKLocalization.language
        let codes = YKLocalization.availableLanguages
        let all = [""] + (codes.isEmpty ? ["en"] : codes)
        for code in all {
            let title = code.isEmpty ? YKText("System") : YKLocalization.languageName(code)
            let row = YKChoiceRow(kind: .radio, title: title)
            row.isSelected = code == current
            row.addAction(UIAction { [weak self] _ in self?.choose(code) }, for: .valueChanged)
            rows.append((code, row))
            section.add(row)
        }
        listView.addSection(section)
        let info = YKSettingInfoView(YKText("App text uses the native Mihon translations. Source titles, authors and chapter names never change. The list shows only languages installed in this build."))
        let infoSection = YKSettingsSectionView(title: nil)
        infoSection.add(info)
        listView.addSection(infoSection)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard let code = pending else { return }
        pending = nil
        context.preferences.set(code, for: YKPref.language)
    }

    private func choose(_ code: String) {
        guard code != YKLocalization.language else { return }
        pending = code
        // Exclusive selection before the pop, so a cancelled interactive pop cannot leave two rows selected.
        for entry in rows { entry.row.isSelected = entry.code == code }
        navigationController?.popViewController(animated: true)
    }
}
