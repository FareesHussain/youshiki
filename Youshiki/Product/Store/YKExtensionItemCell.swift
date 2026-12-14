import UIKit

struct YKExtensionItemModel {
    var title: String
    var subtitle: String
    var meta: String
    var pills: [(text: String, color: UIColor, background: UIColor)] = []
    var phase: ExtensionInstallPhase?
    var error: String?
    var actionSymbol: String?
    var actionLabel: String?
    var actionTint: UIColor = YKTokens.accent
    var showsChevron = true
    var iconURL: URL?
}

final class YKExtensionItemCell: UITableViewCell {
    private let icon = YKExtensionIconView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let metaLabel = UILabel()
    private let errorLabel = UILabel()
    private let pillRow = YKExtensionPillRow()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let actionButton = UIButton(type: .system)
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let textStack = UIStackView()
    private var onAction: (@MainActor () -> Void)?
    private var chevronWidth: NSLayoutConstraint?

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

        subtitleLabel.font = YKFont.caption(13)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = YKTokens.textSecondary
        subtitleLabel.numberOfLines = 2

        metaLabel.font = YKFont.caption(12)
        metaLabel.adjustsFontForContentSizeCategory = true
        metaLabel.textColor = YKTokens.textTertiary
        metaLabel.numberOfLines = 0

        errorLabel.font = YKFont.caption(12)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = YKTokens.destructive
        errorLabel.numberOfLines = 3

        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        [titleLabel, subtitleLabel, metaLabel, pillRow, errorLabel].forEach { textStack.addArrangedSubview($0) }

        spinner.color = YKTokens.textSecondary
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false

        actionButton.tintColor = YKTokens.accent
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.addAction(UIAction { [weak self] _ in
            MainActor.assumeIsolated { self?.onAction?() }
        }, for: .touchUpInside)

        chevron.tintColor = YKTokens.textTertiary
        chevron.contentMode = .center
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.isAccessibilityElement = false

        for view in [icon, textStack, spinner, actionButton, chevron] {
            contentView.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: YKSpace.screen),
            icon.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: YKSpace.md),
            icon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: YKSpace.md),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -YKSpace.md),
            textStack.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: YKSpace.md),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: spinner.leadingAnchor, constant: -YKSpace.sm),

            spinner.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            spinner.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            spinner.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            spinner.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -YKSpace.xs),

            actionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actionButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            actionButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            actionButton.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -YKSpace.xs),

            chevron.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            chevron.heightAnchor.constraint(equalToConstant: 24),
            chevron.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -YKSpace.screen),
        ])
        // A hidden chevron must not reserve its 16 pt on rows that never show one.
        chevronWidth = chevron.widthAnchor.constraint(equalToConstant: 16)
        chevronWidth?.isActive = true
        icon.setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ model: YKExtensionItemModel, onAction: (@MainActor () -> Void)?) {
        self.onAction = onAction
        icon.load(model.iconURL)
        titleLabel.text = model.title
        subtitleLabel.text = model.subtitle
        subtitleLabel.isHidden = model.subtitle.isEmpty
        metaLabel.text = model.phase.map(YKExtensionFormat.phase) ?? model.meta
        metaLabel.textColor = model.phase == nil ? YKTokens.textTertiary : YKTokens.accent
        pillRow.reset()
        for pill in model.pills {
            pillRow.add(pill.text, color: pill.color, background: pill.background)
        }
        errorLabel.text = model.error
        errorLabel.isHidden = (model.error ?? "").isEmpty
        pillRow.isHidden = pillRow.pills.isEmpty

        actionButton.isHidden = true
        spinner.stopAnimating()
        if let symbol = model.actionSymbol, let label = model.actionLabel {
            actionButton.setImage(UIImage(systemName: symbol), for: .normal)
            actionButton.tintColor = model.actionTint
            actionButton.accessibilityLabel = label
            actionButton.isHidden = false
        } else if model.phase != nil {
            spinner.startAnimating()
        }
        chevron.isHidden = !model.showsChevron
        chevronWidth?.constant = model.showsChevron ? 16 : 0
        accessibilityLabel = ([model.title, model.subtitle, model.meta, model.error] as [String?]
            + model.pills.map { Optional($0.text) })
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onAction = nil
        icon.load(nil)
        pillRow.reset()
        spinner.stopAnimating()
        actionButton.isHidden = true
        accessibilityLabel = nil
    }
}
