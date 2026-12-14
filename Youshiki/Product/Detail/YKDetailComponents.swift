import UIKit

// MARK: - Header

/// The detail hero: cover, metadata, actions, description, genres and the chapter heading.
/// It is the table header, so the chapter list scrolls under it.
@MainActor
final class YKDetailHeaderView: UIView, UITextViewDelegate {
    var onCover: (() -> Void)?
    var onTitleMenu: (UIView) -> Void = { _ in }
    var onAuthorMenu: (UIView) -> Void = { _ in }
    var onLibrary: (UIView) -> Void = { _ in }
    var onInterval: (UIView) -> Void = { _ in }
    var onTracking: (UIView) -> Void = { _ in }
    var onWeb: (UIView) -> Void = { _ in }
    var onNotes: () -> Void = {}
    var onGenreMenu: (String, UIView) -> Void = { _, _ in }
    var onSearchChapters: () -> Void = {}
    var onChapterQuery: (String) -> Void = { _ in }
    var onStartReading: () -> Void = {}
    var onToggleDescription: () -> Void = {}
    var onOpenURL: (URL) -> Void = { _ in }
    var onNeedsLayout: () -> Void = {}

    /// Komikku's auto theme colour: a quiet wash behind the header, tinted from the cover.
    private let tintWash = UIView()
    private let coverButton = UIControl()
    private let coverImage = UIImageView()
    private let customCoverBadge = UIImageView()
    private let titleLabel = UILabel()
    private let authorButton = UIButton(type: .system)
    private let metaLabel = UILabel()
    private let authorRow = UIStackView()
    private let metaRow = UIStackView()
    private let authorGlyph = UIImageView()
    private let metaGlyph = UIImageView()
    private let readingTimeRow = UIStackView()
    private let readingTimeLabel = UILabel()
    private let actionRow = UIStackView()
    private let libraryAction = YKDetailActionButton()
    private let intervalAction = YKDetailActionButton()
    private let trackingAction = YKDetailActionButton()
    private let webAction = YKDetailActionButton()
    private let descriptionView = UITextView()
    private let moreButton = UIButton(type: .system)
    private let notesButton = UIButton(type: .system)
    private let imageStack = UIStackView()
    private let genrePills = UIStackView()
    private let genreScroll = UIScrollView()
    private let headingLabel = UILabel()
    private let countLabel = UILabel()
    private let suggestionsSection = UIStackView()
    private let suggestionsRow = UIStackView()
    private let suggestionsTitle = UILabel()
    private var suggestionCards: [YKSuggestionCardView] = []
    private var onSuggestion: ((YKManga) -> Void)?
    private let chapterHeadingRow = UIStackView()
    private let chapterSearchRow = UIStackView()
    private let chapterSearchField = YKSearchFieldView(
        placeholder: YKText("Search chapters", key: "action_search_chapter"))
    private let searchButton = YKIconButton(symbol: "magnifyingglass", label: YKText("Search chapters", key: "action_search_chapter"),
                                            identifier: "detail.search") {}
    private var descriptionExpanded = false
    private var descriptionText = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        tintWash.isUserInteractionEnabled = false
        tintWash.isAccessibilityElement = false
        tintWash.alpha = 0
        tintWash.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tintWash)
        NSLayoutConstraint.activate([
            tintWash.topAnchor.constraint(equalTo: topAnchor),
            tintWash.leadingAnchor.constraint(equalTo: leadingAnchor),
            tintWash.trailingAnchor.constraint(equalTo: trailingAnchor),
            tintWash.heightAnchor.constraint(equalTo: heightAnchor, multiplier: 0.55),
        ])
        sendSubviewToBack(tintWash)
        build()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (header: YKDetailHeaderView, _) in
            header.coverImage.layer.borderColor = YKTokens.separator.resolvedColor(with: header.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A nil colour clears the wash; the header keeps its normal surface.
    func applyCoverTint(_ color: UIColor?) {
        tintWash.backgroundColor = color?.withAlphaComponent(0.16)
        UIView.animate(withDuration: YKMotion.reduceMotion ? 0 : 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.tintWash.alpha = color == nil ? 0 : 1
        }
    }

    func update(manga: YKManga, display: YKMangaDisplay, isFavorite: Bool, nextUpdate: String,
                customInterval: Bool, trackingCount: Int, chapters: Int, missing: Int,
                filterActive: Bool, notes: String, cover: UIImage?, hasCustomCover: Bool,
                canOpenWeb: Bool = false, isLocal: Bool = false, readingTime: String? = nil) {
        titleLabel.text = display.title
        titleLabel.accessibilityLabel = display.title
        authorButton.setTitle(display.creditsLine, for: .normal)
        authorRow.isHidden = display.creditsLine.isEmpty
        metaLabel.text = display.metaLine
        metaRow.isHidden = display.metaLine.isEmpty
        readingTimeLabel.text = readingTime
        readingTimeRow.isHidden = readingTime == nil
        if let cover, coverImage.image != nil, !YKMotion.reduceMotion {
            UIView.transition(with: coverImage, duration: YKMotion.quick,
                              options: [.transitionCrossDissolve, .allowUserInteraction]) {
                coverImage.image = cover
            }
        } else {
            coverImage.image = cover
        }
        customCoverBadge.isHidden = !hasCustomCover
        libraryAction.configure(
            symbol: isFavorite ? "heart.fill" : "heart",
            title: isFavorite ? YKText("In library", key: "in_library")
                : YKText("Add to library", key: "add_to_library"),
            tinted: isFavorite)
        intervalAction.configure(symbol: "hourglass", title: nextUpdate, tinted: customInterval)
        intervalAction.isHidden = isLocal
        trackingAction.configure(
            symbol: trackingCount == 0 ? "arrow.triangle.2.circlepath" : "checkmark.circle",
            title: trackingCount == 0 ? YKText("Tracking", key: "manga_tracking_tab")
                : YKPlural("num_trackers", count: trackingCount),
            tinted: trackingCount > 0)
        webAction.configure(symbol: "globe", title: YKText("WebView", key: "action_web_view"), tinted: false)
        webAction.isHidden = !canOpenWeb || isLocal
        if descriptionText != display.description {
            descriptionText = display.description
            descriptionView.attributedText = Self.markdown(display.description)
        }
        descriptionView.isHidden = display.description.isEmpty
        moreButton.isHidden = display.description.isEmpty
        moreButton.setImage(
            UIImage(systemName: descriptionExpanded ? "chevron.up" : "chevron.down"), for: .normal)
        applyDescriptionState()
        notesButton.setTitle(notes.isEmpty ? YKText("Add notes")
            : YKText("Notes", key: "action_notes") + ": " + Self.preview(notes), for: .normal)
        rebuildGenres(display.genres)
        headingLabel.text = YKPlural("manga_num_chapters", count: chapters)
        countLabel.isHidden = missing == 0
        countLabel.text = YKPlural("missing_chapters", count: missing)
        // A local title is already on disk: no chapter download menu.
        _ = filterActive
        setNeedsLayout()
    }

    var isDescriptionExpanded: Bool { descriptionExpanded }

    /// Description images, already loaded. Empty hides the container.
    func setDescriptionImages(_ images: [UIImage]) {
        for view in imageStack.arrangedSubviews { view.removeFromSuperview() }
        for image in images {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            imageView.clipsToBounds = true
            imageView.layer.cornerRadius = YKRadius.control
            imageView.backgroundColor = YKTokens.surfaceRaised
            imageView.isAccessibilityElement = false
            imageView.heightAnchor.constraint(lessThanOrEqualToConstant: 200).isActive = true
            imageView.widthAnchor.constraint(lessThanOrEqualTo: imageStack.widthAnchor).isActive = true
            imageStack.addArrangedSubview(imageView)
        }
        imageStack.isHidden = images.isEmpty
    }

    /// Sources do not share a related list, so the section hides until a search returns titles.
    func setSuggestions(_ items: [YKManga], images: YKImageLoader,
                        onSelect: @escaping (YKManga) -> Void) {
        onSuggestion = onSelect
        for card in suggestionCards { card.removeFromSuperview() }
        suggestionCards = items.prefix(12).map { manga in
            let card = YKSuggestionCardView(manga: manga, images: images)
            card.addAction(UIAction { [weak self] _ in self?.onSuggestion?(manga) }, for: .touchUpInside)
            suggestionsRow.addArrangedSubview(card)
            return card
        }
        suggestionsSection.isHidden = suggestionCards.isEmpty
        setNeedsLayout()
    }

    private func applyDescriptionState() {
        descriptionView.textContainer.maximumNumberOfLines = descriptionExpanded ? 0 : 3
        descriptionView.textContainer.lineBreakMode = descriptionExpanded ? .byWordWrapping : .byTruncatingTail
        descriptionView.invalidateIntrinsicContentSize()
    }

    // MARK: Build

    private func build() {
        coverButton.accessibilityLabel = YKText("Cover")
        coverButton.accessibilityHint = YKText("Open cover actions")
        coverButton.addAction(UIAction { [weak self] _ in self?.onCover?() }, for: .touchUpInside)
        coverImage.contentMode = .scaleAspectFill
        coverImage.clipsToBounds = true
        coverImage.layer.cornerRadius = 8
        coverImage.layer.borderWidth = 1
        coverImage.layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        coverImage.backgroundColor = YKTokens.surfaceRaised
        coverImage.isUserInteractionEnabled = false
        customCoverBadge.image = UIImage(systemName: "photo.badge.checkmark")
        customCoverBadge.tintColor = YKTokens.accent
        customCoverBadge.backgroundColor = YKTokens.surface
        customCoverBadge.layer.cornerRadius = 9
        customCoverBadge.isHidden = true
        customCoverBadge.isUserInteractionEnabled = false

        // A label wraps and reports its real height; a multi-line button reports one line and paints over the rows below.
        titleLabel.font = YKFont.title(28, .bold)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 3
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.isUserInteractionEnabled = true
        titleLabel.isAccessibilityElement = true
        titleLabel.accessibilityTraits = .button
        titleLabel.accessibilityHint = YKText("Open the title actions")
        titleLabel.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(titleTapped)))

        authorButton.contentHorizontalAlignment = .leading
        authorButton.titleLabel?.font = YKFont.body(15, .medium)
        authorButton.titleLabel?.numberOfLines = 2
        authorButton.titleLabel?.lineBreakMode = .byTruncatingTail
        authorButton.setTitleColor(YKTokens.textSecondary, for: .normal)
        authorButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        authorButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onAuthorMenu(self.authorButton)
        }, for: .touchUpInside)

        metaLabel.font = YKFont.caption(13)
        metaLabel.textColor = YKTokens.textTertiary
        metaLabel.numberOfLines = 2
        metaLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        libraryAction.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onLibrary(self.libraryAction)
        }, for: .touchUpInside)
        intervalAction.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onInterval(self.intervalAction)
        }, for: .touchUpInside)
        trackingAction.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onTracking(self.trackingAction)
        }, for: .touchUpInside)
        webAction.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onWeb(self.webAction)
        }, for: .touchUpInside)
        actionRow.axis = .horizontal
        actionRow.distribution = .fillEqually
        actionRow.spacing = YKSpace.sm
        for view in [libraryAction, intervalAction, trackingAction, webAction] {
            actionRow.addArrangedSubview(view)
        }

        descriptionView.isEditable = false
        descriptionView.isSelectable = true
        descriptionView.isScrollEnabled = false
        descriptionView.backgroundColor = .clear
        descriptionView.textContainerInset = .zero
        descriptionView.textContainer.lineFragmentPadding = 0
        descriptionView.linkTextAttributes = [
            .foregroundColor: YKTokens.accent,
            .underlineStyle: 0,
        ]
        descriptionView.delegate = self
        descriptionView.adjustsFontForContentSizeCategory = true
        descriptionView.disableOverscroll()
        descriptionView.setContentCompressionResistancePriority(.required, for: .vertical)

        // Mihon folds a long description with a chevron under the text, not a word.
        moreButton.contentHorizontalAlignment = .center
        moreButton.tintColor = YKTokens.textSecondary
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        moreButton.accessibilityLabel = YKText("More")
        moreButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.descriptionExpanded.toggle()
            self.moreButton.setImage(
                UIImage(systemName: self.descriptionExpanded ? "chevron.up" : "chevron.down"),
                for: .normal)
            self.moreButton.accessibilityLabel = self.descriptionExpanded
                ? YKText("Less") : YKText("More")
            self.applyDescriptionState()
            self.onToggleDescription()
        }, for: .touchUpInside)

        notesButton.contentHorizontalAlignment = .leading
        notesButton.titleLabel?.font = YKFont.body(14)
        notesButton.titleLabel?.numberOfLines = 2
        notesButton.setTitleColor(YKTokens.accent, for: .normal)
        notesButton.addAction(UIAction { [weak self] _ in self?.onNotes() }, for: .touchUpInside)

        imageStack.axis = .vertical
        imageStack.spacing = YKSpace.sm
        imageStack.isHidden = true
        genrePills.axis = .horizontal
        genrePills.spacing = YKSpace.sm
        genrePills.alignment = .center
        genreScroll.showsHorizontalScrollIndicator = false
        genreScroll.disableOverscroll()
        genreScroll.contentInsetAdjustmentBehavior = .never
        genreScroll.addSubview(genrePills)
        genrePills.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            genrePills.leadingAnchor.constraint(equalTo: genreScroll.contentLayoutGuide.leadingAnchor),
            genrePills.trailingAnchor.constraint(equalTo: genreScroll.contentLayoutGuide.trailingAnchor),
            genrePills.topAnchor.constraint(equalTo: genreScroll.contentLayoutGuide.topAnchor),
            genrePills.bottomAnchor.constraint(equalTo: genreScroll.contentLayoutGuide.bottomAnchor),
            genrePills.heightAnchor.constraint(equalTo: genreScroll.frameLayoutGuide.heightAnchor),
        ])

        headingLabel.font = YKFont.title(20, .semibold)
        headingLabel.textColor = YKTokens.textPrimary
        headingLabel.adjustsFontForContentSizeCategory = true
        countLabel.font = YKFont.caption(12, .semibold)
        countLabel.textColor = YKTokens.textTertiary
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        searchButton.addAction(UIAction { [weak self] _ in self?.onSearchChapters() }, for: .touchUpInside)

        // Reading time: a book glyph and the compact value under the status line.
        let bookGlyph = UIImageView(image: UIImage(systemName: "book"))
        bookGlyph.tintColor = YKTokens.textTertiary
        bookGlyph.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        bookGlyph.isAccessibilityElement = false
        readingTimeLabel.font = YKFont.caption(13)
        readingTimeLabel.textColor = YKTokens.textTertiary
        readingTimeLabel.adjustsFontForContentSizeCategory = true
        readingTimeRow.axis = .horizontal
        readingTimeRow.spacing = 4
        readingTimeRow.alignment = .center
        readingTimeRow.isHidden = true
        readingTimeRow.addArrangedSubview(bookGlyph)
        readingTimeRow.addArrangedSubview(readingTimeLabel)

        // Mihon puts a person before the credits and a clock before the status and the source.
        for (glyph, symbol) in [(authorGlyph, "person"), (metaGlyph, "clock")] {
            glyph.image = UIImage(systemName: symbol)
            glyph.tintColor = YKTokens.textTertiary
            glyph.contentMode = .center
            glyph.isAccessibilityElement = false
            glyph.translatesAutoresizingMaskIntoConstraints = false
            glyph.widthAnchor.constraint(equalToConstant: 16).isActive = true
        }
        for row in [authorRow, metaRow] {
            row.axis = .horizontal
            row.spacing = 6
            row.alignment = .center
        }
        authorRow.addArrangedSubview(authorGlyph)
        authorRow.addArrangedSubview(authorButton)
        metaRow.addArrangedSubview(metaGlyph)
        metaRow.addArrangedSubview(metaLabel)

        chapterHeadingRow.axis = .horizontal
        chapterHeadingRow.spacing = YKSpace.xs
        chapterHeadingRow.alignment = .center
        // Mihon's chapter header is the count alone. Download and the funnel live in the top bar,
        // so a second copy here only duplicated them.
        for view in [headingLabel, countLabel, UIView(), searchButton] {
            chapterHeadingRow.addArrangedSubview(view)
        }

        // Chapter search replaces the whole chapter header row with a field and a close button.
        let closeSearch = YKIconButton(symbol: "xmark", label: YKText("Close search"),
                                       identifier: "detail.search.close") { [weak self] in
            self?.setChapterSearching(false)
        }
        chapterSearchField.onChange = { [weak self] text in self?.onChapterQuery(text) }
        chapterSearchRow.axis = .horizontal
        chapterSearchRow.spacing = YKSpace.sm
        chapterSearchRow.alignment = .center
        chapterSearchRow.isHidden = true
        chapterSearchRow.addArrangedSubview(chapterSearchField)
        chapterSearchRow.addArrangedSubview(closeSearch)

        let chapterHeader = UIStackView(arrangedSubviews: [chapterHeadingRow, chapterSearchRow])
        chapterHeader.axis = .vertical
        chapterHeader.spacing = YKSpace.xs

        let hero = UIStackView(arrangedSubviews: [
            titleLabel, authorRow, metaRow, readingTimeRow,
        ])
        hero.axis = .vertical
        hero.spacing = 2
        // A wrapped title keeps real space under it, so the meta rows never touch the last line.
        hero.setCustomSpacing(YKSpace.sm, after: titleLabel)
        hero.setCustomSpacing(6, after: metaLabel)
        hero.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let heroRow = UIStackView(arrangedSubviews: [coverButton, hero])
        heroRow.axis = .horizontal
        heroRow.spacing = YKSpace.base
        heroRow.alignment = .top

        suggestionsTitle.text = YKText("Suggestions")
        suggestionsTitle.font = YKFont.preferredFont(forTextStyle: .headline)
        suggestionsTitle.textColor = YKTokens.text
        suggestionsTitle.adjustsFontForContentSizeCategory = true
        suggestionsTitle.isAccessibilityElement = true
        suggestionsTitle.accessibilityTraits = .header
        suggestionsTitle.accessibilityLabel = YKText("Suggestions")

        suggestionsRow.axis = .horizontal
        suggestionsRow.spacing = YKSpace.sm
        suggestionsRow.translatesAutoresizingMaskIntoConstraints = false
        let suggestionsScroll = UIScrollView()
        suggestionsScroll.showsHorizontalScrollIndicator = false
        suggestionsScroll.disableOverscroll()
        suggestionsScroll.addSubview(suggestionsRow)
        suggestionsSection.axis = .vertical
        suggestionsSection.spacing = YKSpace.sm
        suggestionsSection.addArrangedSubview(suggestionsTitle)
        suggestionsSection.addArrangedSubview(suggestionsScroll)
        suggestionsSection.isHidden = true
        NSLayoutConstraint.activate([
            suggestionsRow.leadingAnchor.constraint(equalTo: suggestionsScroll.contentLayoutGuide.leadingAnchor),
            suggestionsRow.trailingAnchor.constraint(equalTo: suggestionsScroll.contentLayoutGuide.trailingAnchor),
            suggestionsRow.topAnchor.constraint(equalTo: suggestionsScroll.contentLayoutGuide.topAnchor),
            suggestionsRow.bottomAnchor.constraint(equalTo: suggestionsScroll.contentLayoutGuide.bottomAnchor),
            suggestionsScroll.heightAnchor.constraint(equalTo: suggestionsRow.heightAnchor),
        ])

        let stack = UIStackView(arrangedSubviews: [
            heroRow, actionRow, descriptionView, moreButton, imageStack, notesButton, genreScroll,
            chapterHeader,
        ])
        // Above the chapter header, so the strip sits under the genres.
        stack.insertArrangedSubview(suggestionsSection, at: stack.arrangedSubviews.count - 1)
        stack.axis = .vertical
        stack.spacing = YKSpace.md
        stack.setCustomSpacing(YKSpace.base, after: heroRow)
        stack.setCustomSpacing(YKSpace.xs, after: descriptionView)
        stack.setCustomSpacing(YKSpace.sm, after: moreButton)
        stack.setCustomSpacing(YKSpace.base, after: notesButton)
        stack.setCustomSpacing(YKSpace.base, after: genreScroll)
        stack.setCustomSpacing(YKSpace.base, after: suggestionsSection)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        coverButton.addSubview(coverImage)
        coverButton.addSubview(customCoverBadge)
        for view in [coverImage, customCoverBadge] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.screen),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            coverButton.widthAnchor.constraint(equalToConstant: 116),
            coverButton.heightAnchor.constraint(equalToConstant: 164),
            coverImage.topAnchor.constraint(equalTo: coverButton.topAnchor),
            coverImage.leadingAnchor.constraint(equalTo: coverButton.leadingAnchor),
            coverImage.trailingAnchor.constraint(equalTo: coverButton.trailingAnchor),
            coverImage.bottomAnchor.constraint(equalTo: coverButton.bottomAnchor),
            customCoverBadge.widthAnchor.constraint(equalToConstant: 18),
            customCoverBadge.heightAnchor.constraint(equalToConstant: 18),
            customCoverBadge.trailingAnchor.constraint(equalTo: coverButton.trailingAnchor, constant: -6),
            customCoverBadge.topAnchor.constraint(equalTo: coverButton.topAnchor, constant: 6),
            genreScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            descriptionView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            titleLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            authorButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            moreButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            notesButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
    }

    var isChapterSearching: Bool { !chapterSearchRow.isHidden }

    /// Chapter search replaces the whole chapter header: the count and the three actions go, a field and a close come.
    /// Closing restores the header and clears the query.
    func setChapterSearching(_ searching: Bool) {
        guard searching != isChapterSearching else { return }
        chapterHeadingRow.isHidden = searching
        chapterSearchRow.isHidden = !searching
        if searching {
            chapterSearchField.focus()
        } else {
            chapterSearchField.textField.text = ""
            chapterSearchField.textField.sendActions(for: .editingChanged)
            chapterSearchField.textField.resignFirstResponder()
        }
        onNeedsLayout()
    }

    @objc private func titleTapped() {
        onTitleMenu(titleLabel)
    }

    private func rebuildGenres(_ genres: [String]) {
        for view in genrePills.arrangedSubviews {
            view.removeFromSuperview()
        }
        for genre in genres where !genre.isEmpty {
            genrePills.addArrangedSubview(YKGenrePill(title: genre) { [weak self] pill in
                self?.onGenreMenu(genre, pill)
            })
        }
        genreScroll.isHidden = genres.isEmpty
    }

    // MARK: Links

    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem,
                  defaultAction: UIAction) -> UIAction? {
        guard case .link(let url) = textItem.content else { return defaultAction }
        return UIAction { [weak self] _ in self?.onOpenURL(url) }
    }

    static func markdown(_ text: String) -> NSAttributedString {
        let font = YKFont.body(15)
        let color = YKTokens.textSecondary
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            let result = NSMutableAttributedString(attributed)
            result.addAttributes([.font: font, .foregroundColor: color],
                                 range: NSRange(location: 0, length: result.length))
            return result
        }
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    }

    private static func preview(_ notes: String) -> String {
        let cleaned = notes
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "#", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count <= 48 { return cleaned }
        return String(cleaned.prefix(48)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

// MARK: - Action button

/// One column of the detail action row: a 44 pt circle and a caption.
@MainActor
final class YKDetailActionButton: UIControl {
    private let circle = UIView()
    private let icon = UIImageView()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        circle.backgroundColor = YKTokens.surface
        circle.layer.cornerRadius = YKSpace.hitTarget / 2
        circle.isUserInteractionEnabled = false
        icon.contentMode = .scaleAspectFit
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)
        icon.isUserInteractionEnabled = false
        label.font = YKFont.caption(12)
        label.textColor = YKTokens.textSecondary
        label.textAlignment = .center
        label.numberOfLines = 2
        label.adjustsFontForContentSizeCategory = true
        label.isUserInteractionEnabled = false
        for view in [circle, icon, label] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            circle.topAnchor.constraint(equalTo: topAnchor),
            circle.centerXAnchor.constraint(equalTo: centerXAnchor),
            circle.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            circle.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            icon.centerXAnchor.constraint(equalTo: circle.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),
            label.topAnchor.constraint(equalTo: circle.bottomAnchor, constant: 4),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget + 20),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(symbol: String, title: String, tinted: Bool) {
        icon.image = UIImage(systemName: symbol)
        icon.tintColor = tinted ? YKTokens.accent : YKTokens.textSecondary
        label.text = title
        label.textColor = tinted ? YKTokens.accent : YKTokens.textSecondary
        accessibilityLabel = title
        accessibilityTraits = tinted ? [.button, .selected] : [.button]
        accessibilityValue = tinted ? YKText("Selected") : nil
    }

    override var isHighlighted: Bool {
        // Press feedback scales the circle (and its centred icon), never the whole
        // control: the label stays opaque and the hit target does not move.
        didSet {
            let scale: CGFloat = isHighlighted ? 0.94 : 1
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            if YKMotion.reduceMotion {
                circle.transform = transform
                icon.transform = transform
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0,
                               options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.circle.transform = transform
                    self.icon.transform = transform
                }
            }
        }
    }
}

// MARK: - Genre pill

@MainActor
final class YKGenrePill: UIControl {
    private let label = UILabel()
    private let onTap: (YKGenrePill) -> Void

    init(title: String, onTap: @escaping (YKGenrePill) -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        // Mihon's genre chip: 48 dp tall, a 16 dp side pad and a 1 dp outline.
        layer.cornerRadius = 24
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor
        label.text = title
        label.font = YKFont.body(15, .medium)
        label.textColor = YKTokens.textPrimary
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 48),
        ])
        accessibilityLabel = title
        accessibilityHint = YKText("Search or copy this genre")
        addAction(UIAction { [weak self] _ in
            guard let self else { return }
            YKHaptics.selection()
            self.onTap(self)
        }, for: .touchUpInside)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (pill: YKGenrePill, _) in
            pill.layer.borderColor = YKTokens.separator.resolvedColor(with: pill.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isHighlighted: Bool {
        // The pill's own layer is the capsule, so the control scales itself;
        // Reduce Motion drops the scale (no motion at all).
        didSet {
            let scale: CGFloat = isHighlighted ? 0.94 : 1
            if YKMotion.reduceMotion {
                transform = CGAffineTransform(scaleX: scale, y: scale)
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0,
                               options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.transform = CGAffineTransform(scaleX: scale, y: scale)
                }
            }
        }
    }
}

// MARK: - Chapter cell

@MainActor
final class YKChapterCell: UITableViewCell {
    static let reuseIdentifier = "YKChapterCell"

    private let unreadDot = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let bookmarkView = UIImageView()
    private let downloadButton = UIButton(type: .system)
    /// The ring sits on the button layer, so the 44 pt hit target does not move.
    private let ringTrack = CAShapeLayer()
    private let ringValue = CAShapeLayer()
    private var ringState = DownloadRing.hidden
    private var downloadDescription = ""
    var onDownload: (() -> Void)?

    /// The trailing download button, exposed so its menu anchors to the button, not the cell.
    var downloadAnchorView: UIView { downloadButton }

    /// Mihon `ChapterDownloadIndicator`: one ring, five states, no paused ring.
    private enum DownloadRing: Equatable {
        case hidden
        case indeterminate
        case progress(CGFloat)
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .default
        let selected = UIView()
        selected.backgroundColor = YKTokens.accentSoft
        selectedBackgroundView = selected
        unreadDot.backgroundColor = YKTokens.unread
        unreadDot.layer.cornerRadius = 4
        unreadDot.isAccessibilityElement = false

        titleLabel.font = YKFont.body(16, .medium)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.adjustsFontForContentSizeCategory = true

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.textColor = YKTokens.textTertiary
        subtitleLabel.numberOfLines = 2
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.adjustsFontForContentSizeCategory = true

        bookmarkView.image = UIImage(systemName: "bookmark.fill")
        bookmarkView.tintColor = YKTokens.accent
        bookmarkView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        bookmarkView.isHidden = true
        bookmarkView.isAccessibilityElement = false

        downloadButton.tintColor = YKTokens.textTertiary
        downloadButton.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(pointSize: 20, weight: .regular), forImageIn: .normal)
        downloadButton.addAction(UIAction { [weak self] _ in self?.onDownload?() }, for: .touchUpInside)

        for ring in [ringTrack, ringValue] {
            ring.fillColor = UIColor.clear.cgColor
            ring.lineWidth = 3
            ring.lineCap = .round
            ring.isHidden = true
            downloadButton.layer.addSublayer(ring)
        }
        ringTrack.strokeEnd = 1

        // Mihon `MangaChapterListItem`: unread dot, bookmark glyph, then the title.
        let titleRow = UIStackView(arrangedSubviews: [unreadDot, bookmarkView, titleLabel])
        titleRow.axis = .horizontal
        titleRow.spacing = 6
        titleRow.alignment = .center

        let textColumn = UIStackView(arrangedSubviews: [titleRow, subtitleLabel])
        textColumn.axis = .vertical
        textColumn.spacing = 3

        let row = UIStackView(arrangedSubviews: [textColumn, downloadButton])
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        for view in [unreadDot, bookmarkView, downloadButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            unreadDot.widthAnchor.constraint(equalToConstant: 8),
            unreadDot.heightAnchor.constraint(equalToConstant: 8),
            bookmarkView.widthAnchor.constraint(equalToConstant: 16),
            bookmarkView.heightAnchor.constraint(equalToConstant: 16),
            downloadButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            downloadButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (cell: YKChapterCell, _) in
            cell.updateRing()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onDownload = nil
        ringState = .hidden
        ringValue.removeAnimation(forKey: "spin")
        ringValue.removeAnimation(forKey: "progress")
    }

    func configure(item: YKChapterItem, display: YKChapterDisplay, job: YKDownloadJob?,
                   isChosen: Bool, isLocal: Bool = false) {
        backgroundColor = isChosen ? YKTokens.accentSoft : .clear
        downloadButton.isHidden = isLocal
        let title = item.title(display: display)
        titleLabel.text = title
        titleLabel.textColor = item.isRead ? YKTokens.textTertiary : YKTokens.textPrimary
        unreadDot.isHidden = item.isRead
        bookmarkView.isHidden = !item.isBookmarked

        var parts: [String] = []
        if let date = item.chapter.uploadedAt {
            parts.append(Self.dayLabel(date))
        }
        if let progress = item.readProgressText { parts.append(progress) }
        if let scanlator = item.scanlator { parts.append(scanlator) }
        switch item.download {
        case .notDownloaded:
            setDownload(symbol: "arrow.down.circle", tint: YKTokens.textTertiary,
                        description: YKText("Download chapter"))
        case .queued:
            setDownload(symbol: "arrow.down", tint: YKTokens.download,
                        description: YKText("Queued for download"),
                        ring: .indeterminate, glyphSize: 16)
        case .downloading:
            let total = max(job?.totalPages ?? 0, 0)
            let done = min(max(job?.completedPages ?? 0, 0), total)
            let fraction = total > 0 ? CGFloat(done) / CGFloat(total) : 0
            let percent = Int((fraction * 100).rounded())
            setDownload(
                symbol: "arrow.down", tint: YKTokens.download,
                description: total > 0 ? YKText("Downloading") + ", \(percent)%" : YKText("Preparing download"),
                ring: fraction > 0 ? .progress(fraction) : .indeterminate,
                glyphSize: 16
            )
            parts.append(total > 0 ? YKText("Downloading") + " \(done)/\(total)" : YKText("Preparing download"))
        case .paused:
            setDownload(symbol: "pause.circle", tint: YKTokens.warning,
                        description: YKText("Paused download"))
        case .failed:
            setDownload(symbol: "exclamationmark.circle", tint: YKTokens.destructive,
                        description: YKText("Download failed, retry"))
        case .downloaded:
            // Mihon fills a downloaded chapter check with the theme ink, not a colour accent.
            setDownload(symbol: "checkmark.circle.fill", tint: YKTokens.textPrimary,
                        description: YKText("Downloaded, manage"))
        }
        subtitleLabel.text = parts.joined(separator: " • ")
        subtitleLabel.isHidden = parts.isEmpty
        downloadButton.isAccessibilityElement = false
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityValue = [item.isRead ? YKText("Read") : YKText("Unread", key: "action_filter_unread"),
                              item.isBookmarked ? YKText("Bookmarked", key: "action_filter_bookmarked") : nil,
                              downloadDescription].compactMap { $0 }.joined(separator: ", ")
        accessibilityTraits = isChosen ? [.button, .selected] : [.button]
        accessibilityCustomActions = [UIAccessibilityCustomAction(
            name: downloadDescription, target: self, selector: #selector(activateDownload))]
        updateRing()
        setNeedsLayout()
    }

    @objc private func activateDownload() {
        onDownload?()
    }

    private func setDownload(symbol: String, tint: UIColor, description: String,
                             ring: DownloadRing = .hidden, glyphSize: CGFloat = 20) {
        downloadButton.setImage(UIImage(systemName: symbol), for: .normal)
        downloadButton.setPreferredSymbolConfiguration(
            UIImage.SymbolConfiguration(pointSize: glyphSize, weight: .regular), forImageIn: .normal)
        downloadButton.tintColor = tint
        downloadButton.accessibilityLabel = description
        downloadDescription = description
        ringState = ring
    }

    /// A reused cell recomputes the ring on configure and on every layout pass.
    private func updateRing() {
        let showsRing = ringState != .hidden && !downloadButton.isHidden
        ringTrack.isHidden = !showsRing
        ringValue.isHidden = !showsRing
        if showsRing, downloadButton.bounds.width > 0 {
            // A 30 pt ring with a 3 pt stroke reads at a glance; the 16 pt glyph stays inside it.
            // The layers cover the button, so the spin turns about the icon and the arc starts at
            // the top, not at the layer corner.
            ringTrack.frame = downloadButton.bounds
            ringValue.frame = downloadButton.bounds
            let side: CGFloat = 30
            let rect = CGRect(
                x: downloadButton.bounds.midX - side / 2,
                y: downloadButton.bounds.midY - side / 2,
                width: side,
                height: side
            ).insetBy(dx: 1.5, dy: 1.5)
            let path = UIBezierPath(ovalIn: rect).cgPath
            let tint = downloadButton.tintColor.resolvedColor(with: traitCollection)
            ringTrack.path = path
            ringValue.path = path
            ringTrack.strokeColor = tint.withAlphaComponent(0.25).cgColor
            ringValue.strokeColor = tint.cgColor
        }
        applyRingAnimation()
    }

    private func applyRingAnimation() {
        switch ringState {
        case .hidden:
            ringValue.removeAnimation(forKey: "spin")
            ringValue.removeAnimation(forKey: "progress")
            ringValue.transform = CATransform3DIdentity
        case .indeterminate:
            ringValue.removeAnimation(forKey: "progress")
            // A waiting download reads as motion without a progress value.
            // Reduce Motion: a static 270° arc instead of a forever spin.
            ringValue.strokeStart = 0
            if YKMotion.reduceMotion {
                ringValue.removeAnimation(forKey: "spin")
                ringValue.strokeEnd = 0.75
                ringValue.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
                return
            }
            ringValue.strokeEnd = 0.25
            guard ringValue.animation(forKey: "spin") == nil else { return }
            ringValue.transform = CATransform3DIdentity
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0.0
            spin.toValue = 2 * Double.pi
            spin.duration = 1
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            ringValue.add(spin, forKey: "spin")
        case .progress(let fraction):
            ringValue.removeAnimation(forKey: "spin")
            ringValue.strokeStart = 0
            let target = min(max(fraction, 0), 1)
            ringValue.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
            // `updateRing` runs on every layout pass; sweep only when the value
            // actually moves, and never under Reduce Motion.
            guard !YKMotion.reduceMotion, abs(ringValue.strokeEnd - target) > 0.001 else {
                ringValue.removeAnimation(forKey: "progress")
                ringValue.strokeEnd = target
                return
            }
            guard ringValue.animation(forKey: "progress") == nil else { return }
            let sweep = CABasicAnimation(keyPath: "strokeEnd")
            sweep.fromValue = ringValue.presentation()?.strokeEnd ?? ringValue.strokeEnd
            sweep.toValue = target
            sweep.duration = YKMotion.quick
            sweep.timingFunction = CAMediaTimingFunction(name: .linear)
            ringValue.strokeEnd = target
            ringValue.add(sweep, forKey: "progress")
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateRing()
    }

    /// The upload day as the row shows it: "Today", "Yesterday", then the date.
    static func dayLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return YKText("Today", key: "relative_time_today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return YKText("Yesterday")
        }
        // Mihon draws a numeric date with a four-digit year in this locale: 27/03/2026.
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("ddMMyyyy")
        return formatter.string(from: date)
    }
}

// MARK: - Gap cell

@MainActor
final class YKChapterGapCell: UITableViewCell {
    static let reuseIdentifier = "YKChapterGapCell"
    private let label = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        label.font = YKFont.caption(12, .semibold)
        label.textColor = YKTokens.faint
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(count: Int) {
        label.text = YKPlural("missing_chapters", count: count).uppercased()
        isAccessibilityElement = true
        accessibilityLabel = label.text
    }
}

// MARK: - Selection bar

/// The chapter selection bar. Library keeps its own; this one is private to Detail.
@MainActor
final class YKDetailSelectionBar: UIView {
    var onClose: () -> Void = {}
    var onSelectAll: () -> Void = {}
    var onInvert: () -> Void = {}
    var onRead: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onBookmark: () -> Void = {}
    var onDownload: () -> Void = {}
    var onDelete: () -> Void = {}

    private let countLabel = UILabel()
    private let closeButton = YKIconButton(symbol: "xmark", label: YKText("Exit selection"), identifier: "selection.close") {}
    private let selectAllButton = YKIconButton(symbol: "checklist", label: YKText("Select all"), identifier: "selection.all") {}
    private let invertButton = YKIconButton(symbol: "arrow.triangle.2.circlepath", label: YKText("Select inverse"),
                                            identifier: "selection.invert") {}
    private let bookmarkButton = YKIconButton(symbol: "bookmark", label: YKText("Bookmark chapter"), identifier: "selection.bookmark") {}
    private let previousButton = YKIconButton(symbol: "arrow.uturn.backward", label: YKText("Mark previous as read"),
                                              identifier: "selection.previous") {}
    private let readButton = YKIconButton(symbol: "book", label: YKText("Mark as read"), identifier: "selection.read") {}
    private let downloadButton = YKIconButton(symbol: "arrow.down.circle", label: YKText("Download", key: "action_download"), identifier: "selection.download") {}
    private let deleteButton = YKIconButton(symbol: "trash", label: YKText("Delete downloaded"), identifier: "selection.delete") {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.card
        layer.borderWidth = 1
        layer.borderColor = YKTokens.separator.resolvedColor(with: traitCollection).cgColor

        countLabel.font = YKFont.body(14, .semibold)
        countLabel.textColor = YKTokens.textPrimary
        countLabel.adjustsFontForContentSizeCategory = true

        closeButton.addAction(UIAction { [weak self] _ in self?.onClose() }, for: .touchUpInside)
        selectAllButton.addAction(UIAction { [weak self] _ in self?.onSelectAll() }, for: .touchUpInside)
        invertButton.addAction(UIAction { [weak self] _ in self?.onInvert() }, for: .touchUpInside)
        readButton.addAction(UIAction { [weak self] _ in self?.onRead() }, for: .touchUpInside)
        previousButton.addAction(UIAction { [weak self] _ in self?.onPrevious() }, for: .touchUpInside)
        bookmarkButton.addAction(UIAction { [weak self] _ in self?.onBookmark() }, for: .touchUpInside)
        downloadButton.addAction(UIAction { [weak self] _ in self?.onDownload() }, for: .touchUpInside)
        deleteButton.addAction(UIAction { [weak self] _ in self?.onDelete() }, for: .touchUpInside)

        let top = UIStackView(arrangedSubviews: [countLabel, UIView(), selectAllButton, invertButton, closeButton])
        top.axis = .horizontal
        top.alignment = .center
        top.spacing = YKSpace.xs
        let bottom = UIStackView(arrangedSubviews: [
            bookmarkButton, previousButton, readButton, downloadButton, deleteButton,
        ])
        bottom.axis = .horizontal
        bottom.distribution = .equalSpacing
        bottom.alignment = .center

        let stack = UIStackView(arrangedSubviews: [top, bottom])
        stack.axis = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.base),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Mihon chapter selection: bookmark, mark previous as read, mark as read for an unread pick,
    /// then Delete for a downloaded pick or Download otherwise.
    func update(count: Int, canMarkPrevious: Bool, canMarkRead: Bool, canDownload: Bool, canDelete: Bool) {
        countLabel.text = "\(count) " + YKText("Selected")
        previousButton.isEnabled = canMarkPrevious
        previousButton.alpha = canMarkPrevious ? 1 : 0.35
        readButton.isHidden = !canMarkRead
        downloadButton.isHidden = canDelete
        deleteButton.isHidden = !canDelete
        downloadButton.isEnabled = canDownload
        downloadButton.alpha = canDownload ? 1 : 0.35
        deleteButton.isEnabled = canDelete
        deleteButton.alpha = canDelete ? 1 : 0.35
    }
}

/// One suggestion: cover on top, two title lines under it. A tap opens that title.
final class YKSuggestionCardView: UIControl {
    private let cover = UIImageView()
    private let placeholder = UIView()
    private let titleLabel = UILabel()
    private var imageTask: Task<Void, Never>?
    private let manga: YKManga

    init(manga: YKManga, images: YKImageLoader) {
        self.manga = manga
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = manga.title
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = YKRadius.control
        cover.layer.cornerCurve = .continuous
        cover.backgroundColor = YKTokens.surfaceRaised
        cover.isUserInteractionEnabled = false
        placeholder.backgroundColor = YKTokens.surfaceRaised
        placeholder.layer.cornerRadius = YKRadius.control
        placeholder.isUserInteractionEnabled = false
        titleLabel.text = manga.title
        titleLabel.font = YKFont.preferredFont(forTextStyle: .caption1)
        titleLabel.textColor = YKTokens.text
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 2
        titleLabel.isUserInteractionEnabled = false
        for view in [cover, placeholder, titleLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 88),
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.heightAnchor.constraint(equalToConstant: 124),
            placeholder.topAnchor.constraint(equalTo: cover.topAnchor),
            placeholder.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            placeholder.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            placeholder.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            titleLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])
        guard let thumbnail = manga.thumbnailURL, !thumbnail.isEmpty else { return }
        imageTask = Task { [weak self] in
            let image = try? await images.image(sourceID: manga.sourceID, url: thumbnail)
            guard !Task.isCancelled, let self else { return }
            if let image, !YKMotion.reduceMotion {
                UIView.transition(with: self.cover, duration: YKMotion.quick,
                                  options: [.transitionCrossDissolve, .allowUserInteraction]) {
                    self.cover.image = image
                }
            } else {
                self.cover.image = image
            }
            self.placeholder.isHidden = image != nil
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { imageTask?.cancel() }
}
