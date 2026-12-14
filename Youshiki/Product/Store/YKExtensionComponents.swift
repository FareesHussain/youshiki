import UIKit

/// Small capsule label for a status or a content warning.
final class YKExtensionPill: UIView {
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        layer.cornerRadius = 11
        label.font = YKFont.caption(12, .medium)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 22),
        ])
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(text: String, color: UIColor, background: UIColor) {
        label.text = text
        label.textColor = color
        backgroundColor = background
        isHidden = false
    }

    func hide() {
        isHidden = true
        label.text = nil
    }
}

/// A 44 pt icon button. An icon-only control always carries an accessibility label.
final class YKExtensionIconButton: UIButton {
    init(symbol: String, label: String, tint: UIColor = YKTokens.textPrimary) {
        super.init(frame: .zero)
        setImage(UIImage(systemName: symbol), for: .normal)
        tintColor = tint
        accessibilityLabel = label
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])
        imageView?.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// A text button with a 44 pt height and a soft container. It never shrinks below its title.
final class YKExtensionTextButton: UIButton {
    init(title: String, filled: Bool = false, destructive: Bool = false) {
        super.init(frame: .zero)
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        configuration.baseForegroundColor = destructive ? YKTokens.destructive
            : (filled ? YKTokens.onAccent : YKTokens.accent)
        configuration.background.backgroundColor = filled ? YKTokens.accent
            : (destructive ? YKTokens.surface : YKTokens.surfaceRaised)
        configuration.background.cornerRadius = 12
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var updated = incoming
            updated.font = YKFont.body(15, .semibold)
            return updated
        }
        self.configuration = configuration
        titleLabel?.adjustsFontForContentSizeCategory = true
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// The icon square of an extension row. A symbol is honest; the app never bundles store art.
final class YKExtensionIconView: UIView {
    private let imageView = UIImageView()
    private let symbolSize: CGFloat
    private var loadTask: Task<Void, Never>?
    private var loadedURL: URL?

    init(size: CGFloat = 44) {
        symbolSize = size
        super.init(frame: .zero)
        backgroundColor = YKTokens.surfaceRaised
        layer.cornerRadius = 12
        imageView.image = UIImage(systemName: "puzzlepiece.extension.fill")
        imageView.tintColor = YKTokens.accent
        imageView.contentMode = .scaleAspectFit
        imageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: size * 0.44,
                                                                            weight: .regular)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    /// Loads the store icon. A recycled row checks the URL so it never keeps another row's icon.
    func load(_ url: URL?) {
        guard loadedURL != url else { return }
        loadedURL = url
        loadTask?.cancel()
        guard let url else {
            loadTask = nil
            showPlaceholder()
            return
        }
        imageView.image = nil
        loadTask = Task { [weak self] in
            let image = await YKExtensionIcons.image(for: url)
            guard !Task.isCancelled, let self, self.loadedURL == url else { return }
            guard let image else {
                // A failed fetch must not stick: clear the URL so a later configure retries,
                // and put the placeholder symbol back instead of a blank square.
                self.loadedURL = nil
                self.showPlaceholder()
                return
            }
            self.imageView.preferredSymbolConfiguration = nil
            self.imageView.contentMode = .scaleAspectFit
            self.imageView.clipsToBounds = true
            self.imageView.layer.cornerRadius = 12
            self.imageView.image = image
        }
    }

    private func showPlaceholder() {
        imageView.image = UIImage(systemName: "puzzlepiece.extension.fill")
        imageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(
            pointSize: symbolSize * 0.44, weight: .regular)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = false
        imageView.layer.cornerRadius = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// "UPDATES" / "INSTALLED" / a language name.
final class YKExtensionSectionHeader: UIView {
    private let label = UILabel()

    init(title: String) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.background

        label.text = title.uppercased()
        label.font = YKFont.caption(12, .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textTertiary
        label.accessibilityTraits = .header
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.screen),
            label.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.base),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// The "Updates pending" banner. It shows only while at least one update exists.
final class YKExtensionUpdateBanner: UIView {
    private let icon = UIImageView(image: UIImage(systemName: "arrow.down.circle"))
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let updateAll = YKExtensionTextButton(title: YKExtensionStrings.updateAll, filled: true)

    var onUpdateAll: (@MainActor () -> Void)?

    init() {
        super.init(frame: .zero)
        backgroundColor = YKTokens.surface
        layer.cornerRadius = YKRadius.control
        layer.cornerCurve = .continuous

        icon.tintColor = YKTokens.accent
        icon.contentMode = .scaleAspectFit
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        icon.isAccessibilityElement = false
        icon.setContentHuggingPriority(.required, for: .horizontal)

        titleLabel.text = YKExtensionStrings.updates
        titleLabel.font = YKFont.body(15, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0

        detailLabel.font = YKFont.caption(13)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = YKTokens.textSecondary
        detailLabel.numberOfLines = 0

        let text = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        text.axis = .vertical
        text.spacing = 2

        updateAll.setContentCompressionResistancePriority(.required, for: .horizontal)
        updateAll.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onUpdateAll?() }
        }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [icon, text, updateAll])
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: YKSpace.sm),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -YKSpace.sm),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: YKSpace.md),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -YKSpace.sm),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(count: Int) {
        detailLabel.text = YKExtensionStrings.extensionCount(count)
    }
}

/// One stat of the detail header: a value and its caption.
final class YKExtensionStatView: UIView {
    private let valueLabel = UILabel()
    private let captionLabel = UILabel()

    init(caption: String) {
        super.init(frame: .zero)
        valueLabel.font = YKFont.body(16, .semibold)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = YKTokens.textPrimary
        valueLabel.numberOfLines = 0
        captionLabel.text = caption
        captionLabel.font = YKFont.caption(12)
        captionLabel.adjustsFontForContentSizeCategory = true
        captionLabel.textColor = YKTokens.textTertiary
        captionLabel.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [valueLabel, captionLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(value: String, caption: String? = nil) {
        valueLabel.text = value
        if let caption { captionLabel.text = caption }
        accessibilityLabel = "\(captionLabel.text ?? ""): \(value)"
        accessibilityTraits = .staticText
    }
}

/// A row of pills. At accessibility text sizes it stacks vertically so no pill truncates
/// mid-word; otherwise it stays one horizontal line.
final class YKExtensionPillRow: UIView {
    private let stack = UIStackView()
    private(set) var pills: [YKExtensionPill] = []

    init() {
        super.init(frame: .zero)
        stack.spacing = YKSpace.xs
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        ])
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: YKExtensionPillRow, _) in
            row.updateLayout()
        }
    }

    private func updateLayout() {
        let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        stack.axis = largeText ? .vertical : .horizontal
        stack.alignment = largeText ? .leading : .center
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func reset() {
        for pill in pills { pill.removeFromSuperview() }
        pills = []
    }

    func add(_ text: String, color: UIColor = YKTokens.textSecondary,
             background: UIColor = YKTokens.surfaceRaised) {
        let pill = YKExtensionPill()
        pill.configure(text: text, color: color, background: background)
        pills.append(pill)
        stack.addArrangedSubview(pill)
    }
}

/// Formats real byte counts without inventing a total.
enum YKExtensionFormat {
    @MainActor
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    @MainActor
    static func phase(_ phase: ExtensionInstallPhase) -> String {
        switch phase {
        case .preparing:
            return YKExtensionStrings.preparing
        case .downloading(let received, let total):
            if let total, total > 0 {
                return "\(YKExtensionStrings.downloading) \(bytes(received)) / \(bytes(total))"
            }
            return "\(YKExtensionStrings.downloading) \(bytes(received))"
        case .inspecting:
            return YKExtensionStrings.checkingAPK
        case .installing:
            return YKExtensionStrings.converting
        }
    }

    @MainActor
    static func date(_ date: Date?) -> String {
        guard let date else { return YKExtensionStrings.notCheckedYet }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    @MainActor
    static func signer(_ signer: String) -> String {
        guard signer.count == 64 else { return signer.isEmpty ? YKExtensionStrings.signerNotFetched : signer }
        return String(signer.prefix(16)) + "…" + String(signer.suffix(12))
    }
}

/// A notice row with up to two 44 pt actions. Used for store failures and honest empty states.
final class YKExtensionMessageCell: UITableViewCell {
    private let card = UIView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let actions = UIStackView()
    private var buttons: [UIButton] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.control
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        bodyLabel.font = YKFont.body(14)
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.textColor = YKTokens.textSecondary
        bodyLabel.numberOfLines = 0
        actions.axis = .vertical
        actions.spacing = YKSpace.sm

        let stack = UIStackView(arrangedSubviews: [titleLabel, bodyLabel, actions])
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.base),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, body: String, primary: YKExtensionCellAction?,
                   secondary: YKExtensionCellAction? = nil) {
        titleLabel.text = title
        bodyLabel.text = body
        bodyLabel.isHidden = body.isEmpty
        for button in buttons { button.removeFromSuperview() }
        buttons = []
        if let primary {
            let button = YKExtensionTextButton(title: primary.title, filled: !primary.destructive,
                                               destructive: primary.destructive)
            let handler = primary.handler
            button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
            actions.addArrangedSubview(button)
            buttons.append(button)
        }
        if let secondary {
            let button = YKExtensionTextButton(title: secondary.title)
            let handler = secondary.handler
            button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
            actions.addArrangedSubview(button)
            buttons.append(button)
        }
        actions.isHidden = buttons.isEmpty
    }
}

/// One switch row. The toggle keeps its 51 × 31 pt size in every layout.
final class YKExtensionToggleCell: UITableViewCell {
    private let toggle = YKToggle()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var onToggle: (@MainActor (Bool) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        titleLabel.font = YKFont.body(16)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 0
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 0
        let text = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        text.axis = .vertical
        text.spacing = 2
        text.translatesAutoresizingMaskIntoConstraints = false
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onToggle?(self.toggle.isOn)
            }
        }, for: .valueChanged)
        contentView.addSubview(text)
        contentView.addSubview(toggle)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            text.trailingAnchor.constraint(equalTo: toggle.leadingAnchor, constant: -YKSpace.md),
            toggle.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            toggle.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, subtitle: String, isOn: Bool, onToggle: @escaping @MainActor (Bool) -> Void) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle.isEmpty
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        self.onToggle = onToggle
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onToggle = nil
    }
}

/// One source row: enable toggle and, only for a configurable source, a 44 pt settings button.
final class YKExtensionSourceCell: UITableViewCell {
    private let toggle = YKToggle()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let gear = YKExtensionIconButton(symbol: "gearshape", label: YKExtensionStrings.sourceSettings,
                                             tint: YKTokens.textSecondary)
    private var onToggle: (@MainActor (Bool) -> Void)?
    private var onConfigure: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        titleLabel.font = YKFont.body(16)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2
        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 2
        let text = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        text.axis = .vertical
        text.spacing = 2
        text.translatesAutoresizingMaskIntoConstraints = false
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onToggle?(self.toggle.isOn)
            }
        }, for: .valueChanged)
        gear.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onConfigure?() }
        }, for: .touchUpInside)
        // A trailing stack, so a hidden gear takes no width instead of reserving 44 pt.
        let trailing = UIStackView(arrangedSubviews: [gear, toggle])
        trailing.axis = .horizontal
        trailing.spacing = YKSpace.sm
        trailing.alignment = .center
        trailing.translatesAutoresizingMaskIntoConstraints = false
        for view in [text, trailing] { contentView.addSubview(view) }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            text.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -YKSpace.sm),
            trailing.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            trailing.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, subtitle: String, enabled: Bool, configurable: Bool,
                   onToggle: @escaping @MainActor (Bool) -> Void, onConfigure: (() -> Void)?) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle.isEmpty
        titleLabel.textColor = enabled ? YKTokens.textPrimary : YKTokens.textTertiary
        subtitleLabel.textColor = enabled ? YKTokens.textSecondary : YKTokens.textTertiary
        toggle.isOn = enabled
        toggle.accessibilityLabel = title
        gear.isHidden = onConfigure == nil || !configurable
        self.onToggle = onToggle
        self.onConfigure = onConfigure
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onToggle = nil
        onConfigure = nil
        titleLabel.textColor = YKTokens.textPrimary
        subtitleLabel.textColor = YKTokens.textSecondary
    }
}

/// The extension detail header card: identity, repo, the version, language and warning stats, the full
/// signer and the store contact.
final class YKExtensionDetailHeaderCell: UITableViewCell {
    struct Model {
        var name: String
        var packageName: String
        var versionName: String
        var libraryVersion: String
        var language: String
        var warning: StoreExtension.Warning?
        var status: ExtensionStatus
        var signer: String
        var repo: String
        var storeURL: URL?
        var iconURL: URL?
    }

    private let icon = YKExtensionIconView(size: 64)
    private let nameLabel = UILabel()
    private let packageLabel = UILabel()
    private let repoLabel = UILabel()
    private let versionStat = YKExtensionStatView(caption: YKExtensionStrings.version)
    private let languageStat = YKExtensionStatView(caption: YKExtensionStrings.language)
    private let warningStat = YKExtensionStatView(caption: YKExtensionStrings.warning)
    private let statusLabel = UILabel()
    private let signerLabel = UILabel()
    private let copyButton = YKExtensionIconButton(symbol: "doc.on.doc", label: YKExtensionStrings.copySigner,
                                                   tint: YKTokens.textSecondary)
    private let storeButton = YKExtensionTextButton(title: YKExtensionStrings.openStore)
    private var onCopy: (@MainActor () -> Void)?
    private var onStore: (@MainActor () -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        nameLabel.font = YKFont.title(22, .semibold)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0
        packageLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        packageLabel.adjustsFontForContentSizeCategory = true
        packageLabel.textColor = YKTokens.textSecondary
        packageLabel.numberOfLines = 0
        repoLabel.font = YKFont.body(14)
        repoLabel.adjustsFontForContentSizeCategory = true
        repoLabel.textColor = YKTokens.textSecondary
        repoLabel.numberOfLines = 0
        statusLabel.font = YKFont.caption(13, .semibold)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = YKTokens.textSecondary
        statusLabel.numberOfLines = 0
        signerLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        signerLabel.adjustsFontForContentSizeCategory = true
        signerLabel.textColor = YKTokens.textPrimary
        signerLabel.numberOfLines = 0

        let identity = UIStackView(arrangedSubviews: [nameLabel, packageLabel])
        identity.axis = .vertical
        identity.spacing = 2
        let top = UIStackView(arrangedSubviews: [icon, identity])
        top.axis = .horizontal
        top.spacing = YKSpace.md
        top.alignment = .center

        let stats = UIStackView(arrangedSubviews: [versionStat, languageStat, warningStat])
        stats.axis = .horizontal
        stats.distribution = .fillEqually
        stats.alignment = .top
        stats.spacing = YKSpace.sm

        let signerHeading = UILabel()
        signerHeading.text = YKExtensionStrings.signer.uppercased()
        signerHeading.font = YKFont.caption(12, .semibold)
        signerHeading.textColor = YKTokens.textTertiary
        signerHeading.adjustsFontForContentSizeCategory = true
        let signerRow = UIStackView(arrangedSubviews: [signerLabel, copyButton])
        signerRow.axis = .horizontal
        signerRow.spacing = YKSpace.sm
        signerRow.alignment = .center

        copyButton.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onCopy?() }
        }, for: .touchUpInside)
        storeButton.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onStore?() }
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            top, repoLabel, stats, statusLabel, signerHeading, signerRow, storeButton,
        ])
        stack.axis = .vertical
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.backgroundColor = YKTokens.surface
        card.layer.cornerRadius = YKRadius.control
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        contentView.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: YKSpace.base),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -YKSpace.base),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: YKSpace.base),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -YKSpace.base),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ model: Model, onCopy: @escaping @MainActor () -> Void,
                   onStore: (@MainActor () -> Void)?) {
        icon.load(model.iconURL)
        nameLabel.text = model.name
        packageLabel.text = model.packageName
        repoLabel.text = model.repo
        repoLabel.isHidden = model.repo.isEmpty
        versionStat.configure(
            value: model.versionName.isEmpty ? String(model.libraryVersion) : model.versionName,
            caption: model.libraryVersion.isEmpty
                ? YKExtensionStrings.version : YKExtensionStrings.libraryLabel(model.libraryVersion))
        languageStat.configure(value: model.language.isEmpty ? YKText("Unknown") : model.language)
        warningStat.configure(value: model.warning.flatMap(YKExtensionStrings.warning) ?? YKText("None"))
        statusLabel.text = YKExtensionStrings.status(model.status)
        statusLabel.isHidden = statusLabel.text == nil
        statusLabel.textColor = model.status.isActive ? YKTokens.textSecondary : YKTokens.destructive
        signerLabel.text = model.signer.isEmpty ? YKExtensionStrings.noSigner : model.signer
        storeButton.setTitle(model.repo.isEmpty ? YKExtensionStrings.openStore
            : "\(YKExtensionStrings.openStore) · \(model.repo)", for: .normal)
        storeButton.isHidden = model.storeURL == nil
        self.onCopy = onCopy
        self.onStore = onStore
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onCopy = nil
        onStore = nil
    }
}

/// One extension store: name, contact, pinned signer and its own actions.
final class YKExtensionStoreCell: UITableViewCell {
    private let nameLabel = UILabel()
    private let badgeLabel = UILabel()
    private let metaLabel = UILabel()
    private let signerLabel = UILabel()
    private let errorLabel = UILabel()
    private let website = YKExtensionIconButton(symbol: "globe", label: YKExtensionStrings.openStore)
    private let discord = YKExtensionIconButton(symbol: "bubble.left", label: YKText("Open store Discord"))
    private let copy = YKExtensionIconButton(symbol: "doc.on.doc", label: YKText("Copy store index URL"))
    private let remove = YKExtensionIconButton(symbol: "trash", label: YKExtensionStrings.removeStore,
                                               tint: YKTokens.destructive)
    private var onWebsite: (() -> Void)?
    private var onDiscord: (() -> Void)?
    private var onCopy: (() -> Void)?
    private var onRemove: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        nameLabel.font = YKFont.body(16, .semibold)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = YKTokens.textPrimary
        nameLabel.numberOfLines = 0
        badgeLabel.font = YKFont.caption(12)
        badgeLabel.adjustsFontForContentSizeCategory = true
        badgeLabel.textColor = YKTokens.textTertiary
        badgeLabel.numberOfLines = 1
        metaLabel.font = YKFont.caption(12)
        metaLabel.adjustsFontForContentSizeCategory = true
        metaLabel.textColor = YKTokens.textSecondary
        metaLabel.numberOfLines = 2
        signerLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        signerLabel.adjustsFontForContentSizeCategory = true
        signerLabel.textColor = YKTokens.textSecondary
        signerLabel.numberOfLines = 0
        signerLabel.lineBreakMode = .byCharWrapping
        errorLabel.font = YKFont.caption(12)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = YKTokens.destructive
        errorLabel.numberOfLines = 3

        let titles = UIStackView(arrangedSubviews: [nameLabel, badgeLabel, metaLabel, signerLabel, errorLabel])
        titles.axis = .vertical
        titles.spacing = 2
        titles.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titles)

        website.addAction(UIAction { [weak self] _ in MainActor.assumeIsolated { self?.onWebsite?() } },
                          for: .touchUpInside)
        discord.addAction(UIAction { [weak self] _ in MainActor.assumeIsolated { self?.onDiscord?() } },
                          for: .touchUpInside)
        copy.addAction(UIAction { [weak self] _ in MainActor.assumeIsolated { self?.onCopy?() } },
                       for: .touchUpInside)
        remove.addAction(UIAction { [weak self] _ in MainActor.assumeIsolated { self?.onRemove?() } },
                         for: .touchUpInside)
        let actions = UIStackView(arrangedSubviews: [website, discord, copy, remove])
        actions.axis = .horizontal
        actions.spacing = YKSpace.sm
        actions.alignment = .center
        actions.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(actions)
        NSLayoutConstraint.activate([
            titles.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            titles.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            titles.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
            actions.topAnchor.constraint(equalTo: titles.bottomAnchor, constant: YKSpace.sm),
            actions.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            actions.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(store: ExtensionStoreRecord, count: Int?,
                   onWebsite: (() -> Void)?, onDiscord: (() -> Void)?,
                   onCopy: @escaping () -> Void, onRemove: @escaping () -> Void) {
        nameLabel.text = store.name
        badgeLabel.text = store.badge == store.name ? store.contactWebsite : store.badge
        badgeLabel.isHidden = (badgeLabel.text ?? "").isEmpty
        var meta: [String] = []
        if let count { meta.append(count == 1 ? "1 extension" : "\(count) extensions") }
        meta.append("\(YKExtensionStrings.checked) " + YKExtensionFormat.date(store.lastCheckedAt))
        metaLabel.text = meta.joined(separator: " · ")
        signerLabel.text = store.hasSigningKey ? store.signingKey : YKExtensionStrings.signerNotFetched
        signerLabel.accessibilityLabel = store.hasSigningKey
            ? "\(YKExtensionStrings.signer) \(store.signingKey)" : YKExtensionStrings.signerNotFetched
        errorLabel.text = store.lastError
        errorLabel.isHidden = (store.lastError ?? "").isEmpty
        website.isHidden = store.websiteURL == nil
        discord.isHidden = store.discordURL == nil
        website.accessibilityLabel = "\(YKExtensionStrings.openStore) · \(store.name)"
        discord.accessibilityLabel = "\(YKText("Open store Discord")) · \(store.name)"
        copy.accessibilityLabel = "\(YKText("Copy store index URL")) · \(store.name)"
        remove.accessibilityLabel = "\(YKExtensionStrings.removeStore) · \(store.name)"
        self.onWebsite = onWebsite
        self.onDiscord = onDiscord
        self.onCopy = onCopy
        self.onRemove = onRemove
        accessibilityLabel = [store.name, metaLabel.text, store.lastError]
            .compactMap { $0 }.joined(separator: ". ")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onWebsite = nil
        onDiscord = nil
        onCopy = nil
        onRemove = nil
        accessibilityLabel = nil
    }
}


/// One action of a message cell. A struct keeps the global-actor handler out of optional tuples.
struct YKExtensionCellAction {
    let title: String
    let destructive: Bool
    let handler: @MainActor () -> Void

    init(_ title: String, destructive: Bool = false, handler: @escaping @MainActor () -> Void) {
        self.title = title
        self.destructive = destructive
        self.handler = handler
    }
}

/// One installed extension: repo, "Language · version", the warning chip, Settings always and Update
/// only while an update exists.
struct YKExtensionInstalledModel {
    var title: String
    var repo: String
    var meta: String
    var pills: [(text: String, color: UIColor, background: UIColor)] = []
    var phase: ExtensionInstallPhase?
    var error: String?
    /// Always present: the row always offers the extension info screen.
    var settingsLabel: String
    /// Present only while the store lists a newer version.
    var updateLabel: String?
    /// Present only for an installed package without a trust record and without an update.
    var trustLabel: String?
    var showsChevron = true
    var iconURL: URL?
}

/// The installed row of the Extensions list. Settings sits on every row; Update only where one exists.
final class YKExtensionInstalledCell: UITableViewCell {
    private let icon = YKExtensionIconView()
    private let titleLabel = UILabel()
    private let repoLabel = UILabel()
    private let metaLabel = UILabel()
    private let errorLabel = UILabel()
    private let pillRow = YKExtensionPillRow()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let settingsButton = YKExtensionIconButton(symbol: "gearshape", label: YKText("Settings"))
    private let secondButton = YKExtensionIconButton(symbol: "arrow.down.circle", label: YKExtensionStrings.update)
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private var onSettings: (@MainActor () -> Void)?
    private var onSecond: (@MainActor () -> Void)?
    private var inlineConstraints: [NSLayoutConstraint] = []
    private var stackedConstraints: [NSLayoutConstraint] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .default
        let selected = UIView()
        selected.backgroundColor = YKTokens.surfaceRaised
        selectedBackgroundView = selected

        titleLabel.font = YKFont.body(16, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.textPrimary
        titleLabel.numberOfLines = 2

        repoLabel.font = YKFont.caption(13)
        repoLabel.adjustsFontForContentSizeCategory = true
        repoLabel.textColor = YKTokens.textSecondary
        repoLabel.numberOfLines = 2

        metaLabel.font = YKFont.caption(12)
        metaLabel.adjustsFontForContentSizeCategory = true
        metaLabel.textColor = YKTokens.textTertiary
        metaLabel.numberOfLines = 2

        errorLabel.font = YKFont.caption(12)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = YKTokens.destructive
        errorLabel.numberOfLines = 3

        let text = UIStackView(arrangedSubviews: [titleLabel, repoLabel, metaLabel, pillRow, errorLabel])
        text.axis = .vertical
        text.spacing = 2
        text.translatesAutoresizingMaskIntoConstraints = false

        spinner.color = YKTokens.textSecondary
        spinner.hidesWhenStopped = true

        chevron.tintColor = YKTokens.textTertiary
        chevron.contentMode = .center
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        chevron.isAccessibilityElement = false

        settingsButton.tintColor = YKTokens.textSecondary
        settingsButton.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onSettings?() }
        }, for: .touchUpInside)
        secondButton.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onSecond?() }
        }, for: .touchUpInside)

        let trailing = UIStackView(arrangedSubviews: [spinner, settingsButton, secondButton, chevron])
        trailing.axis = .horizontal
        trailing.spacing = YKSpace.xs
        trailing.alignment = .center
        trailing.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 24),
            spinner.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            spinner.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
        ])

        contentView.addSubview(icon)
        contentView.addSubview(text)
        contentView.addSubview(trailing)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            icon.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.md),
            icon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: YKSpace.md),
        ])
        // Inline: actions trail the text. At accessibility sizes they move below the text
        // stack so the ~160 pt cluster never squeezes the title (design INDEX.md:102).
        inlineConstraints = [
            text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            text.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -YKSpace.sm),
            trailing.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            trailing.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.sm),
        ]
        stackedConstraints = [
            text.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -YKSpace.md),
            trailing.topAnchor.constraint(equalTo: text.bottomAnchor, constant: YKSpace.sm),
            trailing.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            trailing.leadingAnchor.constraint(equalTo: text.leadingAnchor),
        ]
        text.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor,
                                       constant: -YKSpace.screen).isActive = true
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: YKExtensionInstalledCell, _) in
            cell.updateLayout()
        }
        icon.setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func updateLayout() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        NSLayoutConstraint.deactivate(stacked ? inlineConstraints : stackedConstraints)
        NSLayoutConstraint.activate(stacked ? stackedConstraints : inlineConstraints)
    }

    func configure(_ model: YKExtensionInstalledModel,
                   onSettings: @escaping @MainActor () -> Void,
                   onSecond: (@MainActor () -> Void)?) {
        self.onSettings = onSettings
        self.onSecond = onSecond
        icon.load(model.iconURL)
        titleLabel.text = model.title
        repoLabel.text = model.repo
        repoLabel.isHidden = model.repo.isEmpty
        metaLabel.text = model.phase.map(YKExtensionFormat.phase) ?? model.meta
        metaLabel.textColor = model.phase == nil ? YKTokens.textTertiary : YKTokens.accent
        pillRow.reset()
        for pill in model.pills {
            pillRow.add(pill.text, color: pill.color, background: pill.background)
        }
        pillRow.isHidden = pillRow.pills.isEmpty
        errorLabel.text = model.error
        errorLabel.isHidden = (model.error ?? "").isEmpty

        settingsButton.accessibilityLabel = model.settingsLabel
        secondButton.isHidden = true
        if let update = model.updateLabel {
            secondButton.setImage(UIImage(systemName: "arrow.down.circle"), for: .normal)
            secondButton.tintColor = YKTokens.accent
            secondButton.accessibilityLabel = update
            secondButton.isHidden = false
        } else if let trust = model.trustLabel {
            secondButton.setImage(UIImage(systemName: "checkmark.shield"), for: .normal)
            secondButton.tintColor = YKTokens.textSecondary
            secondButton.accessibilityLabel = trust
            secondButton.isHidden = false
        }
        if model.phase != nil {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        chevron.isHidden = !model.showsChevron
        accessibilityLabel = ([model.title, model.repo, model.meta, model.error] as [String?]
            + model.pills.map { Optional($0.text) })
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onSettings = nil
        onSecond = nil
        icon.load(nil)
        pillRow.reset()
        spinner.stopAnimating()
        secondButton.isHidden = true
        accessibilityLabel = nil
    }
}

/// Two text buttons in one row: Uninstall and App info.
final class YKExtensionActionRowCell: UITableViewCell {
    private let row = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        row.axis = .horizontal
        row.spacing = YKSpace.sm
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.sm),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.sm),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(first: YKExtensionCellAction, second: YKExtensionCellAction) {
        for view in row.arrangedSubviews {
            row.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let firstHandler = first.handler
        let firstButton = YKExtensionTextButton(title: first.title, destructive: first.destructive)
        firstButton.addAction(UIAction { _ in firstHandler() }, for: .touchUpInside)
        row.addArrangedSubview(firstButton)
        let secondHandler = second.handler
        let secondButton = YKExtensionTextButton(title: second.title)
        secondButton.addAction(UIAction { _ in secondHandler() }, for: .touchUpInside)
        row.addArrangedSubview(secondButton)
    }
}

/// Left-aligned name and value rows in a sheet. Used by App info, where an alert would wrap a hash.
final class YKExtensionFactsSheet: YKSheetController {
    private let facts: [(name: String, value: String)]

    init(title: String, facts: [(name: String, value: String)]) {
        self.facts = facts
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        detent = .fit
        let heading = UILabel()
        heading.text = title
        heading.font = YKFont.title(22, .semibold)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = YKTokens.textPrimary
        heading.numberOfLines = 0
        heading.accessibilityTraits = .header
        stack.addArrangedSubview(heading)
        for fact in facts {
            let name = UILabel()
            name.text = fact.name.uppercased()
            name.font = YKFont.caption(12, .semibold)
            name.adjustsFontForContentSizeCategory = true
            name.textColor = YKTokens.textTertiary
            name.numberOfLines = 0
            let value = UILabel()
            value.text = fact.value
            value.font = YKFont.body(15)
            value.adjustsFontForContentSizeCategory = true
            value.textColor = YKTokens.textPrimary
            value.numberOfLines = 0
            let row = UIStackView(arrangedSubviews: [name, value])
            row.axis = .vertical
            row.spacing = 2
            stack.addArrangedSubview(row)
        }
        let done = YKExtensionTextButton(title: YKExtensionStrings.ok, filled: true)
        done.addAction(UIAction { [weak self] _ in self?.dismissSheet() }, for: .touchUpInside)
        setFooter([done])
    }
}
