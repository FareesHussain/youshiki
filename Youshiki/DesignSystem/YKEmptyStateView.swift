import UIKit

/// Empty and error surfaces use this one view, so every screen looks the same.
/// The content stays centered when it fits in the given space. When the space is shorter than the
/// content, the view scrolls, so every label and the action stay readable at the largest text size.
/// Pin the top and bottom edges to give the view its space. With a free height it keeps the
/// content height, so an older placement that centers this view still works.
final class YKEmptyStateView: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let actionButton = UIButton(type: .system)

    private var action: (() -> Void)?

    /// Empty vs error dressing (audit #11). Default keeps every existing caller.
    enum Kind { case empty, error }

    init(symbol: String, title: String, body: String, actionTitle: String? = nil, action: (() -> Void)? = nil, kind: Kind = .empty) {
        super.init(frame: .zero)
        self.action = action
        iconView.image = UIImage(systemName: symbol)
        iconView.tintColor = kind == .error ? YKTokens.destructive : YKTokens.muted
        iconView.contentMode = .scaleAspectFit
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 26, weight: .regular)
        iconView.isAccessibilityElement = false
        iconView.accessibilityElementsHidden = true

        titleLabel.text = title
        titleLabel.font = YKFont.preferredFont(forTextStyle: .title3)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = YKTokens.text
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header

        bodyLabel.text = body
        bodyLabel.font = YKFont.preferredFont(forTextStyle: .subheadline)
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.textColor = YKTokens.muted
        bodyLabel.textAlignment = .center
        bodyLabel.numberOfLines = 0

        actionButton.setTitle(actionTitle, for: .normal)
        actionButton.titleLabel?.font = YKFont.preferredFont(forTextStyle: .headline)
        actionButton.titleLabel?.adjustsFontForContentSizeCategory = true
        actionButton.titleLabel?.numberOfLines = 0
        actionButton.titleLabel?.textAlignment = .center
        actionButton.contentHorizontalAlignment = .center
        // Primary action matches YKSettingsButton: filled accent, 48 pt, radius 12 (audit #11).
        actionButton.backgroundColor = YKTokens.accent
        actionButton.layer.cornerRadius = YKRadius.control
        actionButton.layer.cornerCurve = .continuous
        if var configuration = actionButton.configuration {
            configuration.contentInsets = NSDirectionalEdgeInsets(top: YKSpace.md, leading: YKSpace.base, bottom: YKSpace.md, trailing: YKSpace.base)
            actionButton.configuration = configuration
        }
        actionButton.setTitleColor(YKTokens.onAccent, for: .normal)
        actionButton.addTarget(self, action: #selector(runAction), for: .touchUpInside)
        actionButton.isHidden = actionTitle == nil
        actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true

        let iconWrap = UIView()
        iconWrap.backgroundColor = kind == .error ? YKTokens.destructive.withAlphaComponent(0.15) : YKTokens.surface
        iconWrap.layer.cornerRadius = 20
        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.isAccessibilityElement = false
        iconWrap.accessibilityElementsHidden = true
        iconWrap.addSubview(iconView)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [iconWrap, titleLabel, bodyLabel, actionButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.scrollsToTop = false
        scrollView.disableOverscroll()
        addSubview(scrollView)

        // The content fills a taller frame. It falls back to the stack height when the frame is
        // free, so a screen that centers this view keeps the old intrinsic height.
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        content.addSubview(stack)

        let fill = content.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        fill.priority = .defaultLow
        let natural = content.heightAnchor.constraint(equalTo: stack.heightAnchor)
        natural.priority = UILayoutPriority(249)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            iconWrap.widthAnchor.constraint(equalToConstant: 64),
            iconWrap.heightAnchor.constraint(equalToConstant: 64),
            iconView.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -32),
            stack.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            bodyLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            fill,
            natural,
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func runAction() {
        action?()
    }
}

// MARK: - YKLoadingIndicator

/// The one loading language for settings screens (audit #11): a spinner with an optional
/// 13 pt secondary label on the mantle surface. `startAnimating`/`stopAnimating` mirror
/// `UIActivityIndicatorView` so existing call sites swap types without logic changes.
@MainActor
final class YKLoadingIndicator: UIView {
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()

    var color: UIColor? {
        get { spinner.color }
        set { spinner.color = newValue }
    }
    var hidesWhenStopped: Bool {
        get { spinner.hidesWhenStopped }
        set { spinner.hidesWhenStopped = newValue }
    }

    init(text: String? = nil) {
        super.init(frame: .zero)
        backgroundColor = YKTokens.mantle
        spinner.color = YKTokens.muted
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        label.text = text
        label.font = YKFont.caption(13)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = YKTokens.textSecondary
        label.textAlignment = .center
        label.isHidden = text == nil
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        let stack = UIStackView(arrangedSubviews: [spinner, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = YKSpace.sm
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func startAnimating() {
        isHidden = false
        spinner.startAnimating()
    }

    func stopAnimating() {
        spinner.stopAnimating()
        if hidesWhenStopped { isHidden = true }
    }
}
