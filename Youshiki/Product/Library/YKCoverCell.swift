import UIKit

/// One cover tile. The Library uses all three styles; source catalogue brows rows
/// use `.comfortable` and `.compact`.
enum YKCoverStyle: Sendable {
    /// Cover with the title below it.
    case comfortable
    /// Cover only, with a title overlay along the bottom.
    case compact
    /// Cover only, no title.
    case coverOnly
}

struct YKCoverBadges: Sendable, Equatable {
    var unreadCount: Int = 0
    var downloadCount: Int = 0
    var isLocal: Bool = false
    var sourceLanguage: String = ""

    static let none = YKCoverBadges()
}

/// A real cover tile: cover, title, unread/download/local/language badges,
/// selection state and an optional Continue reading button.
@MainActor
final class YKCoverCell: UICollectionViewCell {
    static let reuseIdentifier = "YKCoverCell"

    var onContinueReading: (() -> Void)?
    /// Set by the library so VoiceOver can enter selection mode from this cell.
    var onSelect: (() -> Void)? {
        didSet { applyAccessibility(title: configuredTitle) }
    }

    private let cover = UIView()
    private let coverImage = UIImageView()
    private let placeholder = UIImageView()
    private let gradient = CAGradientLayer()
    private let titleLabel = UILabel()
    private let unreadBadge = UILabel()
    private let downloadBadge = UILabel()
    private let languageBadge = UILabel()
    private let localBadge = UIImageView()
    private let checkBadge = UIImageView()
    private let continueButton = UIButton(type: .custom)
    private let continueDisc = UIView()
    private let continueIcon = UIImageView()
    private var coverTask: Task<Void, Never>?
    private var configuredID: String?
    private var configuredStyle: YKCoverStyle?
    private var configuredThumbnail: String?
    private var configuredTitle = ""
    private var badges = YKCoverBadges.none
    private var inLibrary = false
    private var titleConstraints: [NSLayoutConstraint] = []

    private let badgeHeight: CGFloat = 20
    private let continueSize: CGFloat = 44
    private var continueSide: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.clipsToBounds = false

        cover.backgroundColor = YKTokens.surface
        cover.layer.cornerRadius = 8
        cover.layer.cornerCurve = .continuous
        cover.clipsToBounds = true
        cover.translatesAutoresizingMaskIntoConstraints = false

        coverImage.contentMode = .scaleAspectFill
        coverImage.clipsToBounds = true
        coverImage.translatesAutoresizingMaskIntoConstraints = false

        placeholder.image = UIImage(
            systemName: "book.closed",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular))
        placeholder.tintColor = YKTokens.textTertiary
        placeholder.contentMode = .center
        // Empty slots read as intentional: the glyph sits in a raised disc.
        placeholder.backgroundColor = YKTokens.raised
        placeholder.layer.cornerRadius = 22
        placeholder.clipsToBounds = true
        placeholder.translatesAutoresizingMaskIntoConstraints = false

        gradient.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.62).cgColor]
        gradient.locations = [0.45, 1]

        titleLabel.font = YKFont.caption(11, .medium)
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        // ponytail: Cap text at 14 pt inside the 20 pt badge. Grow the badge before raising the cap.
        unreadBadge.font = YKFont.caption(11, .semibold, maximumPointSize: 14)
        // Mihon's library badge: the background ink at two thirds, with the theme ink on it.
        // On the dark theme that is a black chip with white digits, over any cover.
        unreadBadge.textColor = YKTokens.textPrimary
        unreadBadge.backgroundColor = YKTokens.background.withAlphaComponent(0.66)
        unreadBadge.textAlignment = .center
        unreadBadge.layer.cornerRadius = 0
        unreadBadge.clipsToBounds = true
        unreadBadge.isHidden = true
        unreadBadge.translatesAutoresizingMaskIntoConstraints = false

        downloadBadge.font = YKFont.caption(11, .semibold, maximumPointSize: 14)
        downloadBadge.textColor = YKTokens.textPrimary
        downloadBadge.backgroundColor = YKTokens.background.withAlphaComponent(0.5)
        downloadBadge.textAlignment = .center
        downloadBadge.layer.cornerRadius = 0
        downloadBadge.clipsToBounds = true
        downloadBadge.isHidden = true
        downloadBadge.translatesAutoresizingMaskIntoConstraints = false

        languageBadge.font = YKFont.caption(10, .bold, maximumPointSize: 14)
        languageBadge.textColor = YKTokens.downloadedInk
        languageBadge.backgroundColor = YKTokens.downloaded
        languageBadge.textAlignment = .center
        languageBadge.layer.cornerRadius = badgeHeight / 2
        languageBadge.clipsToBounds = true
        languageBadge.isHidden = true
        languageBadge.translatesAutoresizingMaskIntoConstraints = false

        localBadge.image = UIImage(
            systemName: "folder.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold))
        localBadge.tintColor = YKTokens.downloadedInk
        localBadge.backgroundColor = YKTokens.downloaded
        localBadge.contentMode = .center
        localBadge.layer.cornerRadius = badgeHeight / 2
        localBadge.clipsToBounds = true
        localBadge.isHidden = true
        localBadge.isAccessibilityElement = false
        localBadge.translatesAutoresizingMaskIntoConstraints = false

        checkBadge.image = UIImage(
            systemName: "checkmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
        checkBadge.tintColor = YKTokens.onAccent
        checkBadge.backgroundColor = YKTokens.accent
        checkBadge.layer.cornerRadius = 11
        checkBadge.clipsToBounds = true
        checkBadge.isHidden = true
        checkBadge.isAccessibilityElement = false
        checkBadge.translatesAutoresizingMaskIntoConstraints = false

        // Mihon's play button: a white disc with a dark triangle, bottom right of the cover.
        // The button keeps a fixed 44 pt frame; only the disc inside it scales with the tile.
        continueDisc.backgroundColor = YKTokens.textPrimary
        continueDisc.isUserInteractionEnabled = false
        continueDisc.layer.cornerRadius = continueSize / 2
        continueDisc.clipsToBounds = true
        continueDisc.translatesAutoresizingMaskIntoConstraints = false
        continueButton.addSubview(continueDisc)
        continueIcon.image = UIImage(systemName: "play.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))?
            .withRenderingMode(.alwaysTemplate)
        continueIcon.tintColor = YKTokens.background
        continueIcon.contentMode = .center
        continueIcon.isUserInteractionEnabled = false
        continueIcon.translatesAutoresizingMaskIntoConstraints = false
        continueDisc.addSubview(continueIcon)
        NSLayoutConstraint.activate([
            continueDisc.centerXAnchor.constraint(equalTo: continueButton.centerXAnchor),
            continueDisc.centerYAnchor.constraint(equalTo: continueButton.centerYAnchor),
            continueIcon.centerXAnchor.constraint(equalTo: continueDisc.centerXAnchor),
            continueIcon.centerYAnchor.constraint(equalTo: continueDisc.centerYAnchor),
        ])
        continueButton.isHidden = true
        continueButton.addTarget(self, action: #selector(continuePressDown), for: .touchDown)
        continueButton.addTarget(self, action: #selector(continuePressUp), for: .touchUpInside)
        continueButton.addTarget(self, action: #selector(continuePressUp), for: .touchCancel)
        continueButton.addTarget(self, action: #selector(continuePressUp), for: .touchUpOutside)
        continueButton.addAction(UIAction { [weak self] _ in self?.onContinueReading?() }, for: .touchUpInside)
        continueButton.translatesAutoresizingMaskIntoConstraints = false

        // Mihon reads unread first, then downloaded, with a hairline between them.
        let divider = UIView()
        divider.backgroundColor = YKTokens.background.withAlphaComponent(0.35)
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        let badgeStack = UIStackView(arrangedSubviews: [unreadBadge, divider, downloadBadge])
        badgeStack.axis = .horizontal
        badgeStack.layer.cornerRadius = 4
        badgeStack.clipsToBounds = true
        badgeStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(cover)
        cover.addSubview(coverImage)
        cover.addSubview(placeholder)
        cover.addSubview(badgeStack)
        cover.addSubview(languageBadge)
        cover.addSubview(localBadge)
        cover.addSubview(checkBadge)
        cover.addSubview(continueButton)
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: contentView.topAnchor),
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: YoushikiPolicy.coverAspectRatio),

            coverImage.topAnchor.constraint(equalTo: cover.topAnchor),
            coverImage.bottomAnchor.constraint(equalTo: cover.bottomAnchor),
            coverImage.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            coverImage.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            placeholder.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            placeholder.widthAnchor.constraint(equalToConstant: 44),
            placeholder.heightAnchor.constraint(equalToConstant: 44),

            badgeStack.topAnchor.constraint(equalTo: cover.topAnchor, constant: 4),
            badgeStack.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 4),
            badgeStack.trailingAnchor.constraint(lessThanOrEqualTo: cover.trailingAnchor, constant: -4),
            badgeStack.heightAnchor.constraint(equalToConstant: badgeHeight),

            languageBadge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
            languageBadge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 4),
            languageBadge.heightAnchor.constraint(equalToConstant: badgeHeight),
            languageBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),

            localBadge.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
            localBadge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 4),
            localBadge.widthAnchor.constraint(equalToConstant: badgeHeight),
            localBadge.heightAnchor.constraint(equalToConstant: badgeHeight),


            checkBadge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 6),
            checkBadge.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -6),
            checkBadge.widthAnchor.constraint(equalToConstant: 22),
            checkBadge.heightAnchor.constraint(equalToConstant: 22),

            continueButton.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -4),
            continueButton.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -4),
        ])
        let side = continueDisc.widthAnchor.constraint(equalToConstant: continueSize)
        side.isActive = true
        continueDisc.heightAnchor.constraint(equalTo: continueDisc.widthAnchor).isActive = true
        continueSide = side
        continueButton.widthAnchor.constraint(equalToConstant: continueSize).isActive = true
        continueButton.heightAnchor.constraint(equalToConstant: continueSize).isActive = true

        isAccessibilityElement = true
        accessibilityTraits = .button
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (cell: YKCoverCell, _) in
            cell.refreshBorders()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // Press feedback: the cover dims and shrinks a touch, then springs back.
    // Reduce Motion keeps the dim as a short crossfade, with no scale.
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            applyPress(to: cover, down: isHighlighted, scale: 0.98)
        }
    }

    @objc private func continuePressDown() { applyPress(to: continueDisc, down: true, scale: 0.92) }
    @objc private func continuePressUp() { applyPress(to: continueDisc, down: false, scale: 0.92) }

    private func applyPress(to view: UIView, down: Bool, scale: CGFloat) {
        if YKMotion.reduceMotion {
            view.transform = .identity
            UIView.animate(withDuration: YKMotion.quick, animations: {
                view.alpha = down ? 0.85 : 1
            })
        } else {
            let animator = YKMotion.spring()
            animator.addAnimations {
                view.alpha = down ? 0.85 : 1
                view.transform = down
                    ? CGAffineTransform(scaleX: scale, y: scale) : .identity
            }
            animator.startAnimation()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = cover.bounds
        layoutContinueButton()
    }

    private func refreshBorders() {
        cover.layer.borderColor = YKTokens.accent.resolvedColor(with: traitCollection).cgColor
    }

    /// Mihon sizes the play disc with the cover: a circle of about a third of the tile width.
    /// The disc scales; the button frame stays at the 44 pt hit target (`continueSize`).
    private func layoutContinueButton() {
        let side = min(36, max(22, cover.bounds.width * 0.30))
        if abs((continueSide?.constant ?? 0) - side) > 0.5 {
            continueSide?.constant = side
        }
        continueDisc.layer.cornerRadius = side / 2
    }

    /// Loads a real cover, then shows the title and badges for `style`.
    func configure(
        manga: YKManga, imageLoader: YKImageLoader, style: YKCoverStyle,
        badges: YKCoverBadges = .none, isInLibrary: Bool = false, isSelected: Bool = false
    ) {
        self.badges = badges
        inLibrary = isInLibrary
        configuredTitle = manga.title
        applyStyle(style)
        titleLabel.text = manga.title
        refreshPlaceholderTitle()
        applyBadges()
        applySelection(isSelected)
        applyAccessibility(title: manga.title)

        let identity = manga.id
        let thumbnail = manga.thumbnailURL
        if configuredID != identity || configuredThumbnail != thumbnail || configuredStyle != style {
            configuredID = identity
            configuredThumbnail = thumbnail
            loadCover(manga: manga, imageLoader: imageLoader)
        }
    }

    /// A source result that is not yet a library row.
    func configure(
        manga: YKManga, imageLoader: YKImageLoader, style: YKCoverStyle,
        isInLibrary: Bool, isSelected: Bool = false
    ) {
        configure(manga: manga, imageLoader: imageLoader, style: style, badges: .none,
                  isInLibrary: isInLibrary, isSelected: isSelected)
    }

    func setContinueReading(_ action: (() -> Void)?) {
        onContinueReading = action
        layoutContinueButton()
        // The screen decides: it passes an action only for an entry with downloaded chapters.
        let visible = action != nil
        continueButton.isHidden = !visible
        if visible {
            continueButton.accessibilityLabel = YKText("Continue reading", key: "action_continue_reading")
            continueButton.accessibilityIdentifier = "library.continue"
        }
        applyAccessibility(title: configuredTitle)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverTask?.cancel()
        coverTask = nil
        configuredID = nil
        configuredStyle = nil
        configuredThumbnail = nil
        configuredTitle = ""
        coverImage.image = nil
        titleLabel.text = nil
        unreadBadge.isHidden = true
        downloadBadge.isHidden = true
        languageBadge.isHidden = true
        localBadge.isHidden = true
        checkBadge.isHidden = true
        checkBadge.alpha = 1
        checkBadge.transform = .identity
        cover.alpha = 1
        cover.transform = .identity
        continueDisc.alpha = 1
        continueDisc.transform = .identity
        continueButton.isHidden = true
        onContinueReading = nil
        onSelect = nil
        titleLabel.isHidden = false
        badges = .none
        inLibrary = false
        accessibilityLabel = nil
        accessibilityValue = nil
        accessibilityCustomActions = nil
        gradient.removeFromSuperlayer()
    }

    // MARK: Style

    private func applyStyle(_ style: YKCoverStyle) {
        guard configuredStyle != style else { return }
        configuredStyle = style
        NSLayoutConstraint.deactivate(titleConstraints)
        titleConstraints = []
        titleLabel.removeFromSuperview()
        gradient.removeFromSuperlayer()
        switch style {
        case .comfortable:
            contentView.addSubview(titleLabel)
            titleLabel.font = YKFont.caption(11, .medium)
            titleLabel.textColor = YKTokens.textPrimary
            titleConstraints = [
                titleLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 6),
                titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
            ]
            NSLayoutConstraint.activate(titleConstraints)
        case .compact:
            cover.addSubview(titleLabel)
            cover.layer.insertSublayer(gradient, above: coverImage.layer)
            gradient.frame = cover.bounds
            titleLabel.font = YKFont.caption(11, .semibold)
            titleLabel.textColor = .white
            titleConstraints = [
                titleLabel.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 6),
                titleLabel.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -6),
                titleLabel.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -6),
            ]
            NSLayoutConstraint.activate(titleConstraints)
        case .coverOnly:
            // The title rides on the placeholder surface until a cover arrives, so a
            // cover-less tile is never a blank grey slot.
            cover.addSubview(titleLabel)
            titleLabel.font = YKFont.caption(11, .semibold)
            titleLabel.textColor = YKTokens.textPrimary
            titleConstraints = [
                titleLabel.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 6),
                titleLabel.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -6),
                titleLabel.bottomAnchor.constraint(equalTo: cover.bottomAnchor, constant: -6),
            ]
            NSLayoutConstraint.activate(titleConstraints)
        }
        refreshPlaceholderTitle()
    }

    /// Compact/cover-only titles adapt to whether a cover is showing: white over the
    /// gradient on a real cover, primary ink on the light placeholder surface.
    private func refreshPlaceholderTitle() {
        guard let style = configuredStyle else { return }
        let hasImage = coverImage.image != nil
        switch style {
        case .comfortable:
            titleLabel.isHidden = false
        case .compact:
            titleLabel.isHidden = false
            titleLabel.textColor = hasImage ? .white : YKTokens.textPrimary
            if hasImage {
                if gradient.superlayer == nil {
                    cover.layer.insertSublayer(gradient, above: coverImage.layer)
                }
                gradient.frame = cover.bounds
            } else {
                gradient.removeFromSuperlayer()
            }
        case .coverOnly:
            titleLabel.textColor = YKTokens.textPrimary
            titleLabel.isHidden = hasImage
        }
    }

    private func applyBadges() {
        unreadBadge.isHidden = badges.unreadCount <= 0
        unreadBadge.text = badges.unreadCount > 0 ? "  \(badges.unreadCount)  " : nil
        downloadBadge.isHidden = badges.downloadCount <= 0
        downloadBadge.text = badges.downloadCount > 0 ? "  \(badges.downloadCount)  " : nil
        localBadge.isHidden = !badges.isLocal || !checkBadge.isHidden
        if badges.isLocal {
            languageBadge.isHidden = true
        } else if !badges.sourceLanguage.isEmpty {
            languageBadge.text = badges.sourceLanguage.uppercased()
            languageBadge.isHidden = !checkBadge.isHidden
            languageBadge.accessibilityLabel = YKText("Language", key: "action_display_language_badge")
        } else {
            languageBadge.isHidden = true
        }
    }

    private func applySelection(_ selected: Bool) {
        cover.layer.borderWidth = selected ? 2 : 0
        cover.layer.borderColor = YKTokens.accent.resolvedColor(with: traitCollection).cgColor
        let wasShown = !checkBadge.isHidden
        checkBadge.isHidden = !selected
        if selected, !wasShown, window != nil {
            // The badge pops in from a smaller disc; Reduce Motion only fades it.
            if YKMotion.reduceMotion {
                checkBadge.transform = .identity
                checkBadge.alpha = 0
                UIView.animate(withDuration: YKMotion.quick, animations: {
                    self.checkBadge.alpha = 1
                })
            } else {
                checkBadge.alpha = 0
                checkBadge.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
                let animator = YKMotion.spring()
                animator.addAnimations {
                    self.checkBadge.alpha = 1
                    self.checkBadge.transform = .identity
                }
                animator.startAnimation()
            }
        } else {
            checkBadge.alpha = 1
            checkBadge.transform = .identity
        }
        unreadBadge.isHidden = selected || badges.unreadCount <= 0
        downloadBadge.isHidden = selected || badges.downloadCount <= 0
        localBadge.isHidden = selected || !badges.isLocal
        languageBadge.isHidden = selected || badges.isLocal || badges.sourceLanguage.isEmpty
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    private func applyAccessibility(title: String) {
        accessibilityLabel = title
        var parts: [String] = []
        if badges.unreadCount > 0 {
            parts.append("\(badges.unreadCount) \(YKText("Unread", key: "action_filter_unread"))")
        }
        if badges.downloadCount > 0 {
            parts.append(YKText("Downloaded", key: "label_downloaded"))
        }
        if badges.isLocal {
            parts.append(YKText("Local source", key: "action_display_local_badge"))
        } else if !badges.sourceLanguage.isEmpty {
            parts.append(badges.sourceLanguage.uppercased())
        }
        if inLibrary {
            parts.append(YKText("In library", key: "in_library"))
        }
        accessibilityValue = parts.isEmpty ? nil : parts.joined(separator: ", ")
        var actions: [UIAccessibilityCustomAction] = []
        if continueButton.isHidden == false {
            actions.append(UIAccessibilityCustomAction(
                name: YKText("Continue reading", key: "action_continue_reading"),
                target: self, selector: #selector(continueFromAccessibility)))
        }
        if onSelect != nil {
            actions.append(UIAccessibilityCustomAction(
                name: YKText("Select", key: "action_select"),
                target: self, selector: #selector(selectFromAccessibility)))
        }
        accessibilityCustomActions = actions.isEmpty ? nil : actions
    }

    @objc private func continueFromAccessibility() -> Bool {
        onContinueReading?()
        return true
    }

    @objc private func selectFromAccessibility() -> Bool {
        onSelect?()
        return true
    }

    // MARK: Cover

    private func loadCover(manga: YKManga, imageLoader: YKImageLoader) {
        coverTask?.cancel()
        coverImage.image = nil
        refreshPlaceholderTitle()
        placeholder.isHidden = false
        let identity = manga.id
        let thumbnail = manga.thumbnailURL

        if let custom = imageLoader.customCoverURL(mangaID: identity) {
            coverTask = Task { [weak self] in
                let data = await Task.detached(priority: .utility) {
                    try? Data(contentsOf: custom, options: .mappedIfSafe)
                }.value
                guard !Task.isCancelled, let self, self.configuredID == identity else { return }
                if let data, let image = UIImage(data: data) {
                    self.show(image)
                }
            }
            return
        }
        guard let thumbnail, !thumbnail.isEmpty else { return }

        coverTask = Task { [weak self] in
            do {
                let image = try await imageLoader.image(sourceID: manga.sourceID, url: thumbnail, kind: .cover)
                guard !Task.isCancelled, let self, self.configuredID == identity else { return }
                self.show(image)
            } catch {
                // The placeholder is the honest state; never leave a spinner.
            }
        }
    }

    private func show(_ image: UIImage) {
        // Covers cross-dissolve in instead of popping during scroll/backfill.
        // Reduce Motion (and any off-window show) swaps instantly.
        if !YKMotion.reduceMotion, window != nil, coverImage.image == nil {
            UIView.transition(with: coverImage, duration: 0.18,
                              options: [.transitionCrossDissolve, .beginFromCurrentState, .allowUserInteraction]) {
                self.coverImage.image = image
                self.placeholder.isHidden = true
            }
        } else {
            coverImage.image = image
            placeholder.isHidden = true
        }
        refreshPlaceholderTitle()
    }
}
