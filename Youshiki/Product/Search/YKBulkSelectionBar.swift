import UIKit

/// Komikku bulk selection bar for a source result list: the count, Select all, Select inverse,
/// Add to library and Close. The bar replaces the listing pills while selection mode is on.
final class YKBulkSelectionBar: UIView {
    var onSelectAll: (() -> Void)?
    var onSelectInverse: (() -> Void)?
    var onAdd: (() -> Void)?
    var onClose: (() -> Void)?

    private let countLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let selectAll: YKIconButton
    private let selectInverse: YKIconButton
    private let add: YKIconButton
    private let close: YKIconButton

    override init(frame: CGRect) {
        selectAll = YKIconButton(symbol: "checkmark.circle",
                                 label: YKText("Select all", key: "action_select_all"),
                                 identifier: "bulk.selectAll", handler: {})
        selectInverse = YKIconButton(symbol: "arrow.triangle.2.circlepath",
                                     label: YKText("Select inverse", key: "action_select_inverse"),
                                     identifier: "bulk.selectInverse", handler: {})
        add = YKIconButton(symbol: "heart.fill", label: YKText("Add to library", key: "add_to_library"),
                           identifier: "bulk.add", handler: {})
        close = YKIconButton(symbol: "xmark", label: YKText("Cancel", key: "action_cancel"),
                             identifier: "bulk.close", handler: {})
        super.init(frame: frame)

        countLabel.font = YKFont.body(15, .semibold)
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = YKTokens.textPrimary
        countLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        spinner.color = YKTokens.muted
        spinner.hidesWhenStopped = true

        selectAll.addAction(UIAction { [weak self] _ in self?.onSelectAll?() }, for: .touchUpInside)
        selectInverse.addAction(UIAction { [weak self] _ in self?.onSelectInverse?() }, for: .touchUpInside)
        add.addAction(UIAction { [weak self] _ in self?.onAdd?() }, for: .touchUpInside)
        close.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [countLabel, spinner, selectAll, selectInverse, add, close])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = YKSpace.xs
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 0, leading: YKSpace.screen, bottom: 0, trailing: YKSpace.screen)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YKSpace.hitTarget),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Komikku shows the bare count as the bar title.
    func setCount(_ count: Int, busy: Bool) {
        countLabel.text = "\(count)"
        countLabel.accessibilityLabel = count == 1
            ? YKText("1 selected")
            : "\(count) " + YKText("selected")
        busy ? spinner.startAnimating() : spinner.stopAnimating()
        selectAll.isEnabled = !busy
        selectInverse.isEnabled = !busy
        add.isEnabled = !busy && count > 0
    }
}
