import UIKit

// MARK: - Value helpers

/// Typed reads used by the source filter tree and source preference editors. A wrong shape
/// returns nil; the call site shows a real error instead of inventing a default.
extension YKValue {
    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value) where value.rounded() == value: return Int(value)
        default: return nil
        }
    }

    var stringArrayValue: [String]? {
        guard case .array(let values) = self else { return nil }
        return values.compactMap { value in
            if case .string(let text) = value { return text }
            return nil
        }
    }

    var sortValue: (index: Int, ascending: Bool)? {
        guard case .object(let object) = self,
              let index = object["index"]?.intValue,
              let ascending = object["ascending"]?.boolValue else { return nil }
        return (index, ascending)
    }
}

// MARK: - Row content

/// The row shared by global search and the catalogue List mode.
@MainActor
final class YKMangaRowView: UIView {
    private let cover = UIImageView()
    private let placeholder = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevron = UIImageView()
    private var imageTask: Task<Void, Never>?
    private var request: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        cover.backgroundColor = YKTokens.surface
        cover.layer.cornerRadius = 6
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.contentMode = .scaleAspectFill
        cover.isAccessibilityElement = false

        placeholder.image = UIImage(
            systemName: "book.closed",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        )
        placeholder.tintColor = YKTokens.faint
        placeholder.contentMode = .center
        placeholder.backgroundColor = YKTokens.surface
        placeholder.isAccessibilityElement = false

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0

        chevron.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        )
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center
        chevron.isAccessibilityElement = false

        let column = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        column.axis = .vertical
        column.spacing = 2

        for view in [cover, placeholder, column, chevron] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.centerYAnchor.constraint(equalTo: centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 44),
            cover.heightAnchor.constraint(equalToConstant: 56),
            placeholder.topAnchor.constraint(equalTo: cover.topAnchor),
            placeholder.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            placeholder.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            placeholder.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            column.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
            column.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 8),
            column.centerYAnchor.constraint(equalTo: centerYAnchor),
            column.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
            chevron.leadingAnchor.constraint(greaterThanOrEqualTo: column.trailingAnchor, constant: 8),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 18),
            chevron.heightAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(manga: YKManga, imageLoader: YKImageLoader) {
        titleLabel.text = manga.title
        subtitleLabel.text = Self.subtitle(for: manga)
        subtitleLabel.isHidden = subtitleLabel.text == nil

        imageTask?.cancel()
        let request = manga.sourceID + "\u{1F}" + manga.url
        self.request = request
        cover.image = nil
        placeholder.isHidden = false

        guard let thumbnail = manga.thumbnailURL, !thumbnail.isEmpty else { return }
        imageTask = Task { [weak self] in
            guard let self else { return }
            let image = try? await imageLoader.image(sourceID: manga.sourceID, url: thumbnail)
            guard !Task.isCancelled, self.request == request else { return }
            self.cover.image = image
            self.placeholder.isHidden = image != nil
        }
    }

    func cancelImageLoad() {
        imageTask?.cancel()
        imageTask = nil
        request = nil
    }

    /// Real fields only. An absent author and unknown status leave the subtitle empty.
    static func subtitle(for manga: YKManga) -> String? {
        if let author = manga.author, !author.isEmpty { return author }
        switch manga.status {
        case 1: return YKText("Ongoing", key: "ongoing")
        case 2: return YKText("Completed", key: "completed")
        case 3: return YKText("Licensed", key: "licensed")
        case 4: return YKText("Publishing finished", key: "publishing_finished")
        case 5: return YKText("Cancelled", key: "cancelled")
        case 6: return YKText("On hiatus", key: "on_hiatus")
        default:
            if let name = manga.sourceName, !name.isEmpty { return name }
            return nil
        }
    }
}

@MainActor
final class YKMangaCollectionRowCell: UICollectionViewCell {
    static let reuseIdentifier = "YKMangaCollectionRowCell"
    let row = YKMangaRowView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(manga: YKManga, imageLoader: YKImageLoader, isChosen: Bool = false) {
        row.configure(manga: manga, imageLoader: imageLoader)
        accessibilityLabel = manga.title
        accessibilityValue = YKMangaRowView.subtitle(for: manga)
        contentView.backgroundColor = isChosen ? YKTokens.accentSoft : .clear
        accessibilityTraits = isChosen ? [.button, .selected] : [.button]
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        row.cancelImageLoad()
        accessibilityLabel = nil
        accessibilityValue = nil
        contentView.backgroundColor = .clear
        accessibilityTraits = .button
    }
}

// MARK: - Filter pill

/// A pill that toggles on and off. `YKPills` always keeps one pill selected, so it cannot
/// express Mihon's independent "Has results" toggle. It uses the same pill language.
@MainActor
final class YKPillToggle: UIControl {
    private static let capsuleHeight: CGFloat = 34

    private let capsule = UIView()
    private let label = UILabel()

    override var isSelected: Bool {
        didSet { restyle() }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }

    var title: String {
        get { label.text ?? "" }
        set {
            label.text = newValue
            accessibilityLabel = newValue
        }
    }

    init(title: String) {
        super.init(frame: .zero)
        capsule.isUserInteractionEnabled = false
        capsule.layer.borderWidth = 1
        capsule.translatesAutoresizingMaskIntoConstraints = false
        addSubview(capsule)
        label.text = title
        label.font = YKFont.caption(13, .medium)
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(label)
        let inset = (YKSpace.hitTarget - Self.capsuleHeight) / 2
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            capsule.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            capsule.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.capsuleHeight),
            label.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: capsule.topAnchor, constant: YKSpace.sm),
            label.bottomAnchor.constraint(equalTo: capsule.bottomAnchor, constant: -YKSpace.sm),
        ])
        isAccessibilityElement = true
        accessibilityTraits = [.button]
        accessibilityLabel = title
        registerForTraitChanges([UITraitUserInterfaceStyle.self, YKThemeTrait.self, YKTrueBlackTrait.self]) {
            (pill: YKPillToggle, _) in pill.restyle()
        }
        addTarget(self, action: #selector(tap), for: .touchUpInside)
        restyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = capsule.bounds.height / 2
    }

    @objc private func tap() {
        isSelected.toggle()
        YKHaptics.selection()
        sendActions(for: .valueChanged)
    }

    private func restyle() {
        capsule.backgroundColor = isSelected ? YKTokens.accentSoft : YKTokens.surface
        capsule.layer.borderColor = (isSelected ? YKTokens.accent
            : YKTokens.separator).cgColor
        label.textColor = isSelected ? YKTokens.accent : YKTokens.textSecondary
        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
    }
}

// MARK: - Catalogue pills

/// Popular / Latest / Filter pills for one source. None may be selected while a search runs,
/// which `YKPills` cannot show. The size and colors follow the kit pill.
@MainActor
final class YKCataloguePills: UIView {
    enum Item: Sendable, Equatable {
        case popular
        case latest
        case filter
        /// One saved search for this source, Komikku's chip after Popular and Latest.
        case savedSearch(id: String, name: String)
    }

    private let scroll = UIScrollView()
    private let stack = UIStackView()

    var onSelect: ((Item) -> Void)?
    /// Komikku deletes a saved search from a long press on its chip.
    var onLongPress: ((Item) -> Void)?

    private(set) var selected: Item? {
        didSet { restyle() }
    }

    private var items: [Item] = []

    init(items: [Item]) {
        super.init(frame: .zero)
        scroll.disableOverscroll()
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.axis = .horizontal
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -YKSpace.screen),
            scroll.heightAnchor.constraint(equalTo: stack.heightAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
        setItems(items)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setItems(_ items: [Item]) {
        self.items = items
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            let pill = YKPillToggle(title: Self.title(for: item))
            pill.accessibilityIdentifier = "catalogue.\(Self.identifier(for: item))"
            pill.addAction(UIAction { [weak self] _ in
                self?.selected = item
                self?.onSelect?(item)
            }, for: .touchUpInside)
            let hold = UILongPressGestureRecognizer(
                target: self, action: #selector(pillLongPressed(_:)))
            hold.minimumPressDuration = 0.45
            pill.addGestureRecognizer(hold)
            stack.addArrangedSubview(pill)
        }
        restyle()
    }

    @objc private func pillLongPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began,
              let index = stack.arrangedSubviews.firstIndex(where: { $0 === gesture.view }),
              items.indices.contains(index) else { return }
        onLongPress?(items[index])
    }

    func setSelection(_ item: Item?) {
        selected = item
    }

    private func restyle() {
        for (index, view) in stack.arrangedSubviews.enumerated() {
            guard let pill = view as? YKPillToggle, items.indices.contains(index) else { continue }
            pill.isSelected = items[index] == selected
        }
    }

    private static func title(for item: Item) -> String {
        switch item {
        case .popular: YKText("Popular", key: "popular")
        case .latest: YKText("Latest", key: "latest")
        case .filter: YKText("Filter", key: "action_filter")
        case .savedSearch(_, let name): name
        }
    }

    private static func identifier(for item: Item) -> String {
        switch item {
        case .popular: "popular"
        case .latest: "latest"
        case .filter: "filter"
        case .savedSearch(let id, _): "saved.\(id)"
        }
    }
}

// MARK: - Footer

/// The catalogue page footer: spinner, honest error with Retry, or an end note.
@MainActor
final class YKCatalogueFooter: UICollectionReusableView {
    enum State: Equatable {
        case idle
        case loading
        case error(String)
        case end(String)
    }

    static let reuseIdentifier = "YKCatalogueFooter"

    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()
    private let retry = UIButton(type: .system)

    var onRetry: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true

        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        label.textAlignment = .center

        retry.setTitle(YKText("Retry", key: "action_retry"), for: .normal)
        retry.setTitleColor(YKTokens.accent, for: .normal)
        retry.titleLabel?.font = YKFont.caption(13, .semibold)
        retry.titleLabel?.adjustsFontForContentSizeCategory = true
        retry.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
        retry.addTarget(self, action: #selector(runRetry), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [spinner, label, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ state: State) {
        // VoiceOver reads the footer's state, not just the spinner.
        accessibilityLabel = nil
        switch state {
        case .idle:
            spinner.stopAnimating()
            label.text = nil
            label.isHidden = true
            retry.isHidden = true
            isAccessibilityElement = false
        case .loading:
            spinner.startAnimating()
            label.text = YKText("Loading more…")
            label.isHidden = false
            retry.isHidden = true
            accessibilityLabel = label.text
            isAccessibilityElement = true
        case .error(let message):
            spinner.stopAnimating()
            label.text = message
            label.isHidden = false
            retry.isHidden = false
            accessibilityLabel = message
            isAccessibilityElement = true
        case .end(let text):
            spinner.stopAnimating()
            label.text = text
            label.isHidden = false
            retry.isHidden = true
            accessibilityLabel = text
            isAccessibilityElement = true
        }
    }

    @objc private func runRetry() {
        onRetry?()
    }
}
