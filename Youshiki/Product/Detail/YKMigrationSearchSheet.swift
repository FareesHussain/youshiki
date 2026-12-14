import UIKit

/// Mihon `MigrateSourceSearchScreen`: a manual query against the migration target sources for one
/// title, then a pick. The sheet returns the picked `YKManga` through `onResult`.
@MainActor
final class YKMigrationSearchSheet: YKResultSheetController<YKManga>, UITextFieldDelegate {
    private let titleText: String
    private let sourceIDs: [String]
    private let field = UITextField()
    private let status = UILabel()
    private let resultsStack = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var searchTask: Task<Void, Never>?
    private var results: [YKManga] = []

    init(title: String, sourceIDs: [String]) {
        self.titleText = title
        self.sourceIDs = sourceIDs
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .full

        let heading = UILabel()
        heading.text = YKText("Search", key: "action_search")
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        stack.addArrangedSubview(heading)

        let subtitle = UILabel()
        subtitle.text = titleText
        subtitle.font = YKFont.body(14)
        subtitle.textColor = YKTokens.textSecondary
        subtitle.numberOfLines = 2
        stack.addArrangedSubview(subtitle)

        field.text = titleText
        field.placeholder = YKText("Search", key: "action_search")
        field.font = YKFont.body(16)
        field.textColor = YKTokens.textPrimary
        field.tintColor = YKTokens.accent
        field.returnKeyType = .search
        field.delegate = self
        field.clearButtonMode = .whileEditing
        field.backgroundColor = YKTokens.surface
        field.layer.cornerRadius = YKRadius.control
        field.layer.cornerCurve = .continuous
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: YKSpace.md, height: 1))
        field.leftViewMode = .always
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 44).isActive = true
        field.accessibilityLabel = YKText("Search", key: "action_search")
        stack.addArrangedSubview(field)

        let search = YKSettingsButton(title: YKText("Search", key: "action_search"), emphasis: .filled)
        search.addAction(UIAction { [weak self] _ in self?.runSearch() }, for: .touchUpInside)
        stack.addArrangedSubview(search)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true
        status.font = YKFont.body(13)
        status.textColor = YKTokens.textSecondary
        status.numberOfLines = 0
        status.isHidden = true
        let statusRow = UIStackView(arrangedSubviews: [status, spinner, UIView()])
        statusRow.axis = .horizontal
        statusRow.spacing = YKSpace.sm
        statusRow.alignment = .center
        stack.addArrangedSubview(statusRow)

        resultsStack.axis = .vertical
        resultsStack.spacing = YKSpace.xs
        stack.addArrangedSubview(resultsStack)

        let cancel = YKSettingsButton(title: YKText("Cancel", key: "action_cancel"), emphasis: .plain)
        cancel.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([cancel])
    }

    // MARK: - Search

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        runSearch()
        return true
    }

    private func runSearch() {
        let query = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !sourceIDs.isEmpty else { return }
        searchTask?.cancel()
        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        results = []
        status.isHidden = false
        status.text = YKText("Searching…")
        spinner.startAnimating()
        let sources = sourceIDs
        searchTask = Task { [weak self] in
            var found: [YKManga] = []
            for sourceID in sources {
                guard !Task.isCancelled else { return }
                guard let catalogue = try? await YKEngineAPI.search(
                    sourceID: sourceID, query: query, page: 1) else { continue }
                for manga in catalogue.mangas where !found.contains(where: { $0.id == manga.id }) {
                    found.append(manga)
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.spinner.stopAnimating()
            self.results = found
            self.renderResults()
        }
    }

    private func renderResults() {
        guard !results.isEmpty else {
            status.isHidden = false
            status.text = YKText("No results found.", key: "no_results_found")
            return
        }
        let found = results
        status.isHidden = false
        status.text = found.count == 1
            ? YKText("1 result")
            : "\(found.count) " + YKText("results")
        for manga in found {
            let detail = [manga.sourceName, manga.author].compactMap { $0 }.joined(separator: " · ")
            let row = YKChoiceRow(kind: .radio, title: manga.title, description: detail)
            row.addAction(UIAction { [weak self] _ in self?.finish(manga) }, for: .touchUpInside)
            resultsStack.addArrangedSubview(row)
        }
    }
}
