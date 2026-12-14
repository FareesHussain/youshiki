import UIKit

/// The chapter transition page. It sits between chapters when a gap exists, when the setting asks
/// for every boundary, or while the adjacent chapter is not loaded.
final class YKReaderTransitionView: UIControl {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevron = UIImageView()
    private let chevronCircle = UIView()
    private var transition: YKReaderTransition?
    private var handler: (() -> Void)?
    private var isNextTransition = true

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted && isEnabled ? 0.85 : 1
            updateChevronNudge(animated: true)
        }
    }

    /// 4 pt nudge in the transition direction; static under Reduce Motion (item 3).
    private func updateChevronNudge(animated: Bool) {
        guard !YKMotion.reduceMotion else { chevron.transform = .identity; return }
        let offset: CGFloat = (isHighlighted ? (isNextTransition ? 4 : -4) : 0)
        let transform = CGAffineTransform(translationX: offset, y: 0)
        if animated {
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                self.chevron.transform = transform
            }
        } else {
            chevron.transform = transform
        }
    }

    init() {
        super.init(frame: .zero)
        // Eyebrow (b83Bo): 12/600 uppercase; destination is the prominent line.
        titleLabel.font = YKFont.caption(12, .semibold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header

        subtitleLabel.font = YKFont.title(20, .semibold)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        chevron.image = UIImage(systemName: "chevron.forward")
        chevron.contentMode = .scaleAspectFit
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        chevron.isAccessibilityElement = false
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevronCircle.layer.cornerRadius = 22
        chevronCircle.clipsToBounds = true
        chevronCircle.isAccessibilityElement = false
        chevronCircle.addSubview(chevron)
        chevronCircle.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            chevronCircle.widthAnchor.constraint(equalToConstant: 44),
            chevronCircle.heightAnchor.constraint(equalToConstant: 44),
            chevron.centerXAnchor.constraint(equalTo: chevronCircle.centerXAnchor),
            chevron.centerYAnchor.constraint(equalTo: chevronCircle.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 26),
            chevron.heightAnchor.constraint(equalToConstant: 26),
        ])

        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel, chevronCircle])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(
        transition: YKReaderTransition,
        destinationName: String?,
        ink: UIColor,
        handler: @escaping () -> Void
    ) {
        self.transition = transition
        self.handler = handler
        isNextTransition = transition.isNext
        titleLabel.textColor = YKTokens.faint
        subtitleLabel.textColor = ink
        chevron.tintColor = ink
        chevronCircle.backgroundColor = ink.withAlphaComponent(0.12)
        chevronCircle.isHidden = !transition.destinationExists
        updateChevronNudge(animated: false)

        let heading: String
        switch transition {
        case .previous: heading = YKRText("Previous chapter")
        case .next: heading = YKRText("Next chapter")
        }
        titleLabel.text = heading.uppercased()

        var parts: [String] = []
        if let destinationName { parts.append(destinationName) }
        if transition.gap == 1 { parts.append(YKRText("1 chapter is missing")) }
        if transition.gap > 1 { parts.append(YKRText("Chapters are missing") + " (\(transition.gap))") }
        if !transition.destinationExists {
            parts.append(transition.isNext ? YKRText("This is the last chapter") : YKRText("This is the first chapter"))
        }
        subtitleLabel.text = parts.joined(separator: "\n")
        accessibilityLabel = ([heading] + parts).joined(separator: ", ")
        accessibilityHint = transition.destinationExists ? YKRText("Opens the chapter") : YKRText("Shows the reader menu")
    }

    @objc private func tapped() {
        handler?()
    }
}
