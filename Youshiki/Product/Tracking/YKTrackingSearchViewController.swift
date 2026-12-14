import UIKit

/// Provider title search and bind. Enhanced services never appear here: they bind from the manga.
@MainActor
final class YKTrackingSearchViewController: YKSheetController {
    private let context: YKAppContext
    private let manga: YKManga
    private let kind: YKTrackerID
    private var service: YKTrackingService { context.tracking }

    var onBound: (@MainActor (YKTrack) -> Void)?

    private let searchField = YKTrackingField(placeholder: YKTrackerText.searchHint)
    private let resultsStack = UIStackView()
    private let statusLabel = YKTrackingBodyLabel("")
    private let errorLabel = YKTrackingErrorLabel()
    private let footer = UIStackView()
    private var trackButton: YKTrackingButton?
    private var privateButton: YKTrackingButton?
    private var results: [YKTrackSearchResult] = []
    private var selected: YKTrackSearchResult?
    private var isSearching = false

    init(context: YKAppContext, manga: YKManga, kind: YKTrackerID) {
        self.context = context
        self.manga = manga
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
        detent = .full
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let title = UILabel()
        title.text = "\(kind.name) — \(YKTrackerText.addTracking)"
        title.font = YKFont.title(20, .semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = YKTokens.text
        title.numberOfLines = 2
        title.accessibilityTraits = .header
        stack.addArrangedSubview(title)

        let searchRow = UIStackView(arrangedSubviews: [searchField, searchButton()])
        searchRow.axis = .horizontal
        searchRow.alignment = .center
        searchRow.spacing = YKSpace.sm
        stack.addArrangedSubview(searchRow)

        resultsStack.axis = .vertical
        resultsStack.spacing = YKSpace.sm
        stack.addArrangedSubview(resultsStack)
        statusLabel.text = YKText("Enter a title or the provider id.")
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(errorLabel)

        searchField.returnKeyType = .search
        searchField.addTarget(self, action: #selector(runSearch), for: .editingDidEndOnExit)
        searchField.addTarget(self, action: #selector(runSearch), for: .primaryActionTriggered)

        let track = YKTrackingButton(title: YKTrackerText.track, role: .filled) { [weak self] in
            self?.bind(isPrivate: false)
        }
        trackButton = track
        footer.axis = .horizontal
        footer.spacing = YKSpace.sm
        footer.addArrangedSubview(track)
        if kind.supportsPrivateTracking {
            let privateButton = YKTrackingButton(title: YKTrackerText.privateOn) { [weak self] in
                self?.bind(isPrivate: true)
            }
            self.privateButton = privateButton
            footer.addArrangedSubview(privateButton)
        }
        setFooter([footer])
        updateSelection()
    }

    private func searchButton() -> UIView {
        let button = YKTrackingButton(title: YKText("Search")) { [weak self] in
            self?.runSearch()
        }
        return button
    }

    @objc private func runSearch() {
        let query = (searchField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !isSearching else { return }
        isSearching = true
        errorLabel.isHidden = true
        statusLabel.isHidden = false
        statusLabel.text = YKText("Searching…")
        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        Task {
            defer { isSearching = false }
            do {
                let found = try await service.search(kind: kind, query: query)
                results = found
                selected = nil
                rebuild()
            } catch {
                results = []
                selected = nil
                errorLabel.text = error.localizedDescription
                errorLabel.isHidden = false
                rebuild()
            }
        }
    }

    private func rebuild() {
        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        statusLabel.isHidden = !results.isEmpty || !errorLabel.isHidden
        if results.isEmpty {
            statusLabel.text = errorLabel.isHidden ? YKTrackerText.noResults : ""
            return
        }
        for result in results {
            let row = YKTrackingSearchRow(result: result)
            row.onTap = { [weak self, weak row] in
                guard let self, let row else { return }
                self.searchField.resignFirstResponder()
                self.selected = result
                self.resultsStack.arrangedSubviews.compactMap { $0 as? YKTrackingSearchRow }
                    .forEach { $0.isChosen = ($0 === row) }
                self.updateSelection()
            }
            resultsStack.addArrangedSubview(row)
        }
        updateSelection()
    }

    private func updateSelection() {
        let enabled = selected != nil
        trackButton?.isEnabled = enabled
        privateButton?.isEnabled = enabled
        trackButton?.alpha = enabled ? 1 : 0.5
        privateButton?.alpha = enabled ? 1 : 0.5
    }

    private func bind(isPrivate: Bool) {
        guard let selected, !isSearching else { return }
        isSearching = true
        trackButton?.isEnabled = false
        privateButton?.isEnabled = false
        errorLabel.isHidden = true
        Task {
            defer {
                isSearching = false
                updateSelection()
            }
            do {
                let track = try await service.bind(
                    kind: kind, result: selected, manga: manga, isPrivate: isPrivate)
                onBound?(track)
                dismissSheet()
            } catch {
                errorLabel.text = error.localizedDescription
                errorLabel.isHidden = false
            }
        }
    }
}

@MainActor
private final class YKTrackingSearchRow: UIControl {
    var onTap: (@MainActor () -> Void)?
    var isChosen = false {
        didSet { refresh() }
    }

    private let titleLabel = UILabel()
    private let detailLabel = UILabel()

    init(result: YKTrackSearchResult) {
        super.init(frame: .zero)
        layer.cornerRadius = YKRadius.control
        layer.borderWidth = 1
        layer.borderColor = YKTokens.border.cgColor
        backgroundColor = YKTokens.surface

        titleLabel.text = result.title
        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.text
        titleLabel.numberOfLines = 2
        let people = result.authors.joined(separator: ", ")
        var details: [String] = []
        if !people.isEmpty { details.append(people) }
        if result.totalChapters > 0 {
            details.append(YKPlural("manga_num_chapters", count: result.totalChapters))
        }
        if result.score > 0 { details.append("★ \(String(format: "%.2f", result.score))") }
        detailLabel.text = details.joined(separator: " · ")
        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.muted
        detailLabel.numberOfLines = 2
        detailLabel.isHidden = details.isEmpty

        let texts = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false
        texts.translatesAutoresizingMaskIntoConstraints = false
        addSubview(texts)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            texts.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            texts.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.md),
            texts.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            texts.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = result.title
        accessibilityValue = details.joined(separator: ", ")
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func refresh() {
        backgroundColor = isChosen ? YKTokens.accentSoft : YKTokens.surface
        layer.borderColor = (isChosen ? YKTokens.accent : YKTokens.border).cgColor
        accessibilityTraits = isChosen ? [.button, .selected] : [.button]
    }

    @objc private func tapped() { onTap?() }
}
