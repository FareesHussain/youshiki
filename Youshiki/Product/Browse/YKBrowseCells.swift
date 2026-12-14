import UIKit

/// One source row: icon, name, language, a Latest shortcut and a pin control.
@MainActor
final class YKSourceRowCell: UITableViewCell {
    static let reuseIdentifier = "YKSourceRowCell"

    private let iconBox = UIView()
    private let iconView = UIImageView()
    private let nameLabel = UILabel()
    private let detailLabel = UILabel()
    private let latestButton = YKMiniPill()
    private let warningView = UIImageView()
    private let pinButton = UIButton(type: .system)
    private let controls = UIStackView()
    private var onLatest: (() -> Void)?
    private var onPin: (() -> Void)?
    private var inlineConstraints: [NSLayoutConstraint] = []
    private var stackedConstraints: [NSLayoutConstraint] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.backgroundColor = .clear

        iconBox.backgroundColor = YKTokens.accentSoft
        iconBox.layer.cornerRadius = 10
        iconBox.layer.cornerCurve = .continuous
        iconBox.isUserInteractionEnabled = false
        iconView.tintColor = YKTokens.accent
        iconView.contentMode = .center
        iconView.image = UIImage(
            systemName: "globe",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)
        )

        nameLabel.font = YKFont.body(17, .semibold)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 1

        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary
        detailLabel.numberOfLines = 1

        latestButton.addTarget(self, action: #selector(latestTapped), for: .touchUpInside)
        latestButton.accessibilityIdentifier = "source.latest"

        warningView.image = UIImage(
            systemName: "exclamationmark.triangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        warningView.tintColor = YKTokens.warning
        warningView.contentMode = .center
        warningView.isHidden = true
        warningView.isAccessibilityElement = false
        warningView.accessibilityElementsHidden = true
        warningView.widthAnchor.constraint(equalToConstant: 24).isActive = true
        warningView.heightAnchor.constraint(equalToConstant: 24).isActive = true

        pinButton.tintColor = YKTokens.textTertiary
        pinButton.addTarget(self, action: #selector(pinTapped), for: .touchUpInside)
        pinButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true
        pinButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget).isActive = true

        let texts = UIStackView(arrangedSubviews: [nameLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false

        controls.axis = .horizontal
        controls.spacing = 4
        controls.alignment = .center
        controls.addArrangedSubview(latestButton)
        controls.addArrangedSubview(warningView)
        controls.addArrangedSubview(pinButton)

        for view in [iconBox, texts, controls] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            iconBox.widthAnchor.constraint(equalToConstant: 36),
            iconBox.heightAnchor.constraint(equalToConstant: 36),
            iconView.widthAnchor.constraint(equalToConstant: 36),
            iconView.heightAnchor.constraint(equalToConstant: 36),
            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            texts.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: 12),
            texts.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.md),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])
        inlineConstraints = [
            iconBox.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            texts.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: controls.leadingAnchor, constant: -8),
            controls.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            controls.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.md),
        ]
        stackedConstraints = [
            iconBox.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            texts.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.md),
            controls.topAnchor.constraint(equalTo: texts.bottomAnchor, constant: 10),
            controls.leadingAnchor.constraint(equalTo: texts.leadingAnchor),
            controls.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -YKSpace.md),
            controls.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
        ]
        NSLayoutConstraint.activate(inlineConstraints)
        applyTextLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKSourceRowCell, _) in
            cell.applyTextLayout()
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    /// The row is horizontal at the normal text sizes. At an accessibility size the name and the
    /// language get the full row width and the Latest and pin controls move below them
    /// (design node wyghK). No label keeps a fixed height, so Auto Layout grows the row.
    private func applyTextLayout() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        nameLabel.numberOfLines = stacked ? 0 : 1
        detailLabel.numberOfLines = stacked ? 0 : 1
        NSLayoutConstraint.deactivate(stacked ? inlineConstraints : stackedConstraints)
        NSLayoutConstraint.activate(stacked ? stackedConstraints : inlineConstraints)
        contentView.setNeedsLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(source: YKSource, pinned: Bool, isLocal: Bool,
                   latestTitle: String, pinTitle: String, unpinTitle: String,
                   onLatest: @escaping () -> Void, onPin: @escaping () -> Void) {
        nameLabel.text = source.name
        detailLabel.text = YKSourceLanguage.displayName(source.language)
        iconView.image = UIImage(
            systemName: isLocal ? "folder" : "globe",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)
        )
        latestButton.setTitle(latestTitle)
        latestButton.setPlainStyle()
        latestButton.isHidden = !source.supportsLatest
        warningView.isHidden = true
        pinButton.isHidden = false
        pinButton.isUserInteractionEnabled = true
        let pinImage = pinned ? "pin.fill" : "pin"
        pinButton.setImage(UIImage(
            systemName: pinImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        ), for: .normal)
        pinButton.tintColor = pinned ? YKTokens.accent : YKTokens.textTertiary
        pinButton.transform = .identity
        pinButton.accessibilityLabel = pinned ? unpinTitle : pinTitle
        accessibilityLabel = source.name
        accessibilityValue = YKSourceLanguage.displayName(source.language)
        self.onLatest = onLatest
        self.onPin = onPin

        var actions: [UIAccessibilityCustomAction] = []
        if source.supportsLatest {
            actions.append(UIAccessibilityCustomAction(name: latestTitle) { [weak self] _ in
                self?.onLatest?()
                return self?.onLatest != nil
            })
        }
        actions.append(UIAccessibilityCustomAction(name: pinned ? unpinTitle : pinTitle) { [weak self] _ in
            self?.onPin?()
            return self?.onPin != nil
        })
        accessibilityCustomActions = actions
        applyTextLayout()
    }

    /// Pin glyph pop after a pin/unpin (item 8): 1 -> 1.25 -> 1 over 200 ms. Instant under Reduce Motion.
    func animatePinPop() {
        guard !YKMotion.reduceMotion, pinButton.window != nil else {
            pinButton.transform = .identity
            return
        }
        UIView.animateKeyframes(withDuration: 0.2, delay: 0, options: [.calculationModeCubic], animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.5) {
                self.pinButton.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
            }
            UIView.addKeyframe(withRelativeStartTime: 0.5, relativeDuration: 0.5) {
                self.pinButton.transform = .identity
            }
        })
    }

    /// The extension icon from the store, or the globe fallback when the package has none.
    func setSourceIcon(_ image: UIImage?) {
        if let image {
            iconView.image = image
            iconView.contentMode = .scaleAspectFit
            iconView.tintColor = nil
            iconView.clipsToBounds = true
            iconView.layer.cornerRadius = 8
            iconView.layer.cornerCurve = .continuous
        } else {
            iconView.image = UIImage(
                systemName: "globe",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)
            )
            iconView.contentMode = .center
            iconView.tintColor = YKTokens.accent
            iconView.clipsToBounds = false
            iconView.layer.cornerRadius = 0
        }
    }

    /// A library source whose extension is gone. The row keeps the name and the entry count,
    /// shows the warning badge and has no Latest or pin control.
    func configure(missing: YKMissingSource, notInstalledTitle: String, entriesTitle: String) {
        nameLabel.text = missing.name
        detailLabel.text = "\(notInstalledTitle) · \(missing.count) \(entriesTitle)"
        iconView.image = UIImage(
            systemName: "questionmark.folder",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)
        )
        // A recycled cell may carry a store icon's styling; the symbol path resets all of it.
        iconView.contentMode = .center
        iconView.tintColor = YKTokens.accent
        iconView.clipsToBounds = false
        iconView.layer.cornerRadius = 0
        latestButton.isHidden = true
        warningView.isHidden = false
        pinButton.isHidden = true
        pinButton.isUserInteractionEnabled = false
        onLatest = nil
        onPin = nil
        accessibilityLabel = missing.name
        accessibilityValue = detailLabel.text
        accessibilityCustomActions = nil
        applyTextLayout()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onLatest = nil
        onPin = nil
        iconView.contentMode = .center
        iconView.tintColor = YKTokens.accent
        iconView.clipsToBounds = false
        iconView.layer.cornerRadius = 0
        warningView.isHidden = true
        latestButton.isHidden = true
        pinButton.isHidden = false
        pinButton.isUserInteractionEnabled = true
        accessibilityCustomActions = nil
        accessibilityValue = nil
    }

    @objc private func latestTapped() {
        onLatest?()
    }

    @objc private func pinTapped() {
        onPin?()
    }
}

/// A small outline pill inside a row. It keeps a 44 pt hit height and grows with its text at the
/// accessibility text sizes.
@MainActor
final class YKMiniPill: UIControl {
    private let capsule = UIView()
    private let label = UILabel()

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }

    init() {
        super.init(frame: .zero)
        capsule.layer.borderWidth = 1
        capsule.layer.borderColor = YKTokens.separator.cgColor
        capsule.isUserInteractionEnabled = false
        capsule.translatesAutoresizingMaskIntoConstraints = false
        addSubview(capsule)
        label.font = YKFont.caption(13, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.accent
        label.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
            capsule.centerYAnchor.constraint(equalTo: centerYAnchor),
            capsule.leadingAnchor.constraint(equalTo: leadingAnchor),
            capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
            capsule.heightAnchor.constraint(greaterThanOrEqualToConstant: 34),
            heightAnchor.constraint(greaterThanOrEqualTo: capsule.heightAnchor),
            label.leadingAnchor.constraint(equalTo: capsule.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: capsule.trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: capsule.topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: capsule.bottomAnchor, constant: -5),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        capsule.layer.cornerRadius = capsule.bounds.height / 2
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setTitle(_ title: String) {
        label.text = title
        accessibilityLabel = title
    }

    /// Mihon draws the row's Latest as plain text, so the capsule goes away and the label keeps
    /// its 44 pt hit row. Call it after `setTitle`.
    func setPlainStyle() {
        capsule.layer.borderWidth = 0
        capsule.backgroundColor = .clear
        label.textColor = YKTokens.textPrimary
        label.font = YKFont.body(15, .regular)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: min(0, bounds.width - YKSpace.hitTarget) / 2,
                       dy: min(0, bounds.height - YKSpace.hitTarget) / 2).contains(point)
    }
}

/// The Browse root's last row: the extension import entry point.
@MainActor
final class YKAddExtensionCell: UITableViewCell {
    static let reuseIdentifier = "YKAddExtensionCell"

    private let iconBox = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevron = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        iconBox.backgroundColor = YKTokens.accentSoft
        iconBox.layer.cornerRadius = 10
        iconBox.layer.cornerCurve = .continuous
        iconView.image = UIImage(
            systemName: "plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        iconView.tintColor = YKTokens.accent
        iconView.contentMode = .center

        titleLabel.font = YKFont.body(17, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0

        chevron.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        chevron.tintColor = YKTokens.faint
        chevron.contentMode = .center

        let texts = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        texts.axis = .vertical
        texts.spacing = 2

        for view in [iconBox, texts, chevron] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            iconBox.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconBox.widthAnchor.constraint(equalToConstant: 36),
            iconBox.heightAnchor.constraint(equalToConstant: 36),
            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            texts.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: 12),
            texts.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            texts.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.md),
            texts.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.md),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),
            chevron.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            chevron.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 18),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, subtitle: String) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        accessibilityLabel = title
        accessibilityValue = subtitle
    }
}

/// A quiet footnote row.
@MainActor
final class YKNoteCell: UITableViewCell {
    static let reuseIdentifier = "YKNoteCell"
    private let label = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ text: String) {
        label.text = text
        accessibilityLabel = text
    }
}

/// A source or package that the extension loader could not load. It shows the real error and
/// has no action: trust and content-warning failures are fixed on the extension screen.
@MainActor
final class YKFailedSourceCell: UITableViewCell {
    static let reuseIdentifier = "YKFailedSourceCell"

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        iconView.image = UIImage(
            systemName: "exclamationmark.triangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        )
        iconView.tintColor = YKTokens.warning
        iconView.contentMode = .center

        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 1

        messageLabel.font = YKFont.caption(12)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = YKTokens.textSecondary
        messageLabel.numberOfLines = 3

        let texts = UIStackView(arrangedSubviews: [titleLabel, messageLabel])
        texts.axis = .vertical
        texts.spacing = 2

        for view in [iconView, texts] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            iconView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            texts.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            texts.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            texts.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            texts.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        applyTextLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKFailedSourceCell, _) in
            cell.applyTextLayout()
        }
    }

    /// The package line and the error keep their compact caps at the normal sizes. At an
    /// accessibility size both wrap in full and the bounded row grows with them.
    private func applyTextLayout() {
        let wrapped = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        titleLabel.numberOfLines = wrapped ? 0 : 1
        messageLabel.numberOfLines = wrapped ? 0 : 3
        contentView.setNeedsLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(failure: YKSourceFailure) {
        let title: String
        if let sourceID = failure.sourceID {
            title = sourceID
        } else if let index = failure.index {
            title = "\(failure.packageName) · \(index)"
        } else {
            title = failure.packageName
        }
        titleLabel.text = title
        messageLabel.text = failure.message
        accessibilityLabel = title
        accessibilityValue = failure.message
        applyTextLayout()
    }
}

/// Language names in the browse list. `all` is "Multi" and `other` is "Other", as in Mihon.
@MainActor
enum YKSourceLanguage {
    static func displayName(_ code: String) -> String {
        switch code {
        case "all": return YKText("Multi", key: "multi_lang")
        case "other": return YKText("Other", key: "other_source")
        case "": return YKText("Other", key: "other_source")
        default:
            return YKLocalization.locale.localizedString(forIdentifier: code)?.capitalized ?? code
        }
    }

    /// "all" sorts first, then the localized display name.
    static func sortKey(_ code: String) -> String {
        code == "all" ? "\u{0}" : displayName(code).lowercased()
    }

    static func isLocal(_ source: YKSource) -> Bool {
        source.language == "other"
    }
}
