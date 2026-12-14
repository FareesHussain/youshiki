import UIKit

/// Chapter seek overlay. The vertical navigator preference decides a side panel (left or right,
/// height percent) or a bottom panel in reading direction. It is not a sheet: it sits over the page.
final class YKReaderChapterNavigatorView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    private let chapters: [YKChapter]
    private let currentIndex: Int
    private let readIDs: Set<String>
    private let vertical: Bool
    private let onSelect: (Int) -> Void
    private let onDismiss: () -> Void

    private let scrim = UIControl()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private var collectionView: UICollectionView!
    private var ink: UIColor = .white
    private var background: UIColor = .black

    init(
        chapters: [YKChapter],
        currentIndex: Int,
        readIDs: Set<String>,
        vertical: Bool,
        onLeft: Bool,
        heightPercent: Int,
        rightToLeft: Bool,
        background: UIColor,
        onSelect: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.chapters = chapters
        self.currentIndex = currentIndex
        self.readIDs = readIDs
        self.vertical = vertical
        self.onSelect = onSelect
        self.onDismiss = onDismiss
        self.background = background
        super.init(frame: .zero)
        ink = YKReaderPalette.ink(on: background)

        scrim.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        scrim.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)
        addSubview(scrim)

        panel.backgroundColor = background.withAlphaComponent(0.97)
        panel.layer.cornerRadius = 16
        panel.clipsToBounds = true
        addSubview(panel)

        titleLabel.text = YKRText("Chapters")
        titleLabel.font = YKFont.preferredFont(forTextStyle: .headline)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = ink
        titleLabel.accessibilityTraits = .header

        countLabel.font = YKFont.preferredFont(forTextStyle: .caption1)
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = ink.withAlphaComponent(0.65)
        countLabel.text = "\(chapters.count)"

        let close = YKReaderIconButton(symbol: "xmark", label: YKRText("Close chapter list")) { [weak self] in
            self?.onDismiss()
        }
        close.tint = ink
        close.translatesAutoresizingMaskIntoConstraints = false

        let header = UIStackView(arrangedSubviews: [titleLabel, countLabel, UIView(), close])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        header.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(header)

        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 4
        layout.minimumInteritemSpacing = 4
        if vertical {
            layout.scrollDirection = .vertical
            layout.itemSize = UICollectionViewFlowLayout.automaticSize
            layout.estimatedItemSize = CGSize(width: 240, height: 44)
        } else {
            layout.scrollDirection = .horizontal
            layout.itemSize = UICollectionViewFlowLayout.automaticSize
            layout.estimatedItemSize = CGSize(width: 220, height: 44)
        }
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.disableOverscroll()
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(YKReaderChapterCell.self, forCellWithReuseIdentifier: YKReaderChapterCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        if !vertical, rightToLeft {
            collectionView.semanticContentAttribute = .forceRightToLeft
        }
        panel.addSubview(collectionView)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            header.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -8),
            header.heightAnchor.constraint(equalToConstant: 44),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),
            collectionView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),
            collectionView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 8),
            collectionView.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -8),
            collectionView.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -8),
        ])

        side = vertical ? (onLeft ? .left : .right) : .bottom
        heightFraction = CGFloat(min(100, max(65, heightPercent))) / 100
        isAccessibilityElement = false
        accessibilityViewIsModal = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private enum Side { case left, right, bottom }
    private var side: Side = .bottom
    private var heightFraction: CGFloat = 0.65

    @objc private func dismissTapped() {
        onDismiss()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrim.frame = bounds
        let safe = safeAreaInsets
        switch side {
        case .left, .right:
            let width = min(300, bounds.width * 0.74)
            let height = (bounds.height - safe.top - safe.bottom) * heightFraction
            let x = side == .left ? safe.left + 8 : bounds.width - width - safe.right - 8
            panel.frame = CGRect(x: x, y: safe.top + 8, width: width, height: height)
        case .bottom:
            let height = min(bounds.height * 0.5, 320)
            panel.frame = CGRect(
                x: safe.left + 8,
                y: bounds.height - height - safe.bottom - 8,
                width: bounds.width - safe.left - safe.right - 16,
                height: height
            )
        }
        panel.layer.cornerRadius = 16
        scrollToCurrent()
    }

    private func scrollToCurrent() {
        guard chapters.indices.contains(currentIndex) else { return }
        let position: UICollectionView.ScrollPosition = vertical ? .centeredVertically : .centeredHorizontally
        collectionView.scrollToItem(at: IndexPath(item: currentIndex, section: 0), at: position, animated: false)
    }

    // MARK: - Collection

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        chapters.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: YKReaderChapterCell.reuseID,
            for: indexPath
        ) as! YKReaderChapterCell
        let chapter = chapters[indexPath.item]
        cell.configure(
            name: chapter.name,
            isCurrent: indexPath.item == currentIndex,
            isRead: readIDs.contains(chapter.id),
            ink: ink
        )
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect(indexPath.item)
    }
}

final class YKReaderChapterCell: UICollectionViewCell {
    static let reuseID = "YKReaderChapterCell"

    private let label = UILabel()
    private let dot = UIView()
    private let marker = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 12
        contentView.clipsToBounds = true

        label.font = YKFont.preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail

        dot.layer.cornerRadius = 4
        dot.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [marker, label, UIView(), dot])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            dot.widthAnchor.constraint(equalToConstant: 8),
            dot.heightAnchor.constraint(equalToConstant: 8),
            marker.widthAnchor.constraint(equalToConstant: 3),
            marker.heightAnchor.constraint(equalToConstant: 20),
        ])
        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(name: String, isCurrent: Bool, isRead: Bool, ink: UIColor) {
        label.text = name
        label.textColor = ink
        label.font = YKFont.preferredFont(forTextStyle: isCurrent ? .headline : .body)
        contentView.backgroundColor = isCurrent ? ink.withAlphaComponent(0.12) : .clear
        marker.backgroundColor = isCurrent ? YKTokens.accent : .clear
        dot.backgroundColor = isRead ? ink.withAlphaComponent(0.35) : YKTokens.accent
        accessibilityLabel = name
        accessibilityTraits = isCurrent ? [.button, .selected] : .button
        accessibilityValue = isRead ? YKRText("Read") : YKRText("Unread")
    }
}
