import UIKit

/// A 44 pt icon control used by the reader chrome only.
final class YKReaderIconButton: UIControl {
    private let imageView = UIImageView()
    private var handler: () -> Void
    /// Selection tick for chapter arrows, bookmark and crop toggles (item 1).
    var usesSelectionHaptic = false

    init(symbol: String, label: String, usesSelectionHaptic: Bool = false, action: @escaping () -> Void) {
        self.usesSelectionHaptic = usesSelectionHaptic
        handler = action
        super.init(frame: .zero)
        imageView.image = UIImage(systemName: symbol)
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false
        imageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(greaterThanOrEqualToConstant: YoushikiPolicy.minimumHitTarget),
            heightAnchor.constraint(greaterThanOrEqualToConstant: YoushikiPolicy.minimumHitTarget),
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 26),
            imageView.heightAnchor.constraint(equalToConstant: 26),
        ])
        accessibilityLabel = label
        accessibilityTraits = .button
        isAccessibilityElement = true
        // A reader row must not stretch an icon past its 44 pt hit box. High hugging lets a
        // wider stack grow another arranged view instead.
        setContentHuggingPriority(.defaultHigh, for: .horizontal)
        setContentHuggingPriority(.defaultHigh, for: .vertical)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: YoushikiPolicy.minimumHitTarget, height: YoushikiPolicy.minimumHitTarget)
    }

    var tint: UIColor = YKTokens.text {
        didSet { imageView.tintColor = isHighlighted ? YKTokens.accent : tint }
    }

    override var isHighlighted: Bool {
        didSet {
            let highlighted = isHighlighted && isEnabled
            let transform: CGAffineTransform = highlighted && !YKMotion.reduceMotion
                ? CGAffineTransform(scaleX: 0.88, y: 0.88) : .identity
            let tintColor = highlighted ? YKTokens.accent : tint
            if YKMotion.reduceMotion {
                imageView.transform = transform
                imageView.tintColor = tintColor
            } else {
                UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                    self.imageView.transform = transform
                    self.imageView.tintColor = tintColor
                }
            }
        }
    }

    var symbol: String = "" {
        didSet { imageView.image = UIImage(systemName: symbol) }
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.35 }
    }

    @objc private func tapped() {
        if usesSelectionHaptic { YKHaptics.selection() }
        handler()
    }
}

/// Reader top and bottom chrome. It covers only its own bars, so a tap on the page still reaches
/// the page tap zones while the chrome is visible.
final class YKReaderChromeView: UIView {
    var onBack: (() -> Void)?
    var onTitle: (() -> Void)?
    var onBookmark: (() -> Void)?
    var onMore: (() -> Void)?
    var onPreviousChapter: (() -> Void)?
    var onNextChapter: (() -> Void)?
    var onSeek: ((Int) -> Void)?
    var onReadingMode: (() -> Void)?
    var onOrientation: (() -> Void)?
    var onCrop: (() -> Void)?
    var onSettings: (() -> Void)?

    private let topBar = UIView()
    private let bottomBar = UIView()
    private lazy var backButton = YKReaderIconButton(symbol: "chevron.left", label: YKRText("Back", key: "action_back")) { [weak self] in self?.onBack?() }
    private lazy var bookmarkButton = YKReaderIconButton(symbol: "bookmark", label: YKRText("Bookmark chapter"), usesSelectionHaptic: true) { [weak self] in self?.onBookmark?() }
    private lazy var moreButton = YKReaderIconButton(symbol: "ellipsis", label: YKRText("More actions")) { [weak self] in self?.onMore?() }
    private lazy var leftChapterButton = YKReaderIconButton(symbol: "chevron.left", label: YKRText("Previous chapter"), usesSelectionHaptic: true) { [weak self] in self?.leftChapterTapped() }
    private lazy var rightChapterButton = YKReaderIconButton(symbol: "chevron.right", label: YKRText("Next chapter"), usesSelectionHaptic: true) { [weak self] in self?.rightChapterTapped() }
    private lazy var modeButton = YKReaderIconButton(symbol: "rectangle.split.3x1", label: YKRText("Reading mode")) { [weak self] in self?.onReadingMode?() }
    private lazy var orientationButton = YKReaderIconButton(symbol: "rotate.right", label: YKRText("Rotation")) { [weak self] in self?.onOrientation?() }
    private lazy var cropButton = YKReaderIconButton(symbol: "crop", label: YKRText("Crop borders", key: "pref_crop_borders"), usesSelectionHaptic: true) { [weak self] in self?.onCrop?() }
    private lazy var settingsButton = YKReaderIconButton(symbol: "slider.horizontal.3", label: YKRText("Reader settings")) { [weak self] in self?.onSettings?() }
    private lazy var customBookmarkButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.bookmark.symbol,
        label: YKReaderToolbarButton.bookmark.displayName,
        usesSelectionHaptic: true
    ) { [weak self] in self?.onBookmark?() }
    private lazy var customPreviousButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.previous.symbol,
        label: YKReaderToolbarButton.previous.displayName,
        usesSelectionHaptic: true
    ) { [weak self] in self?.leftChapterTapped() }
    private lazy var customNextButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.next.symbol,
        label: YKReaderToolbarButton.next.displayName,
        usesSelectionHaptic: true
    ) { [weak self] in self?.rightChapterTapped() }
    private lazy var customReadingModeButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.readingMode.symbol,
        label: YKReaderToolbarButton.readingMode.displayName
    ) { [weak self] in self?.onReadingMode?() }
    private lazy var customRotationButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.rotation.symbol,
        label: YKReaderToolbarButton.rotation.displayName
    ) { [weak self] in self?.onOrientation?() }
    private lazy var customCropButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.crop.symbol,
        label: YKReaderToolbarButton.crop.displayName,
        usesSelectionHaptic: true
    ) { [weak self] in self?.onCrop?() }
    private lazy var customSettingsButton = YKReaderIconButton(
        symbol: YKReaderToolbarButton.settings.symbol,
        label: YKReaderToolbarButton.settings.displayName
    ) { [weak self] in self?.onSettings?() }
    private var customButtons: [YKReaderIconButton] {
        [
            customBookmarkButton, customPreviousButton, customNextButton,
            customReadingModeButton, customRotationButton, customCropButton, customSettingsButton,
        ]
    }
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let counterLabel = UILabel()
    /// Mihon puts the page count on the left of the seekbar and the page on the right.
    private let totalPagesLabel = UILabel()
    private let currentPageLabel = UILabel()
    private let slider = UISlider()
    private let toastLabel = UILabel()
    private let bottomStack = UIStackView()
    private var titleStack: UIStackView!
    private var toolbarLayout: YKReaderBottomToolbar = .classic
    private var toolbarButtons: [YKReaderToolbarButton] = []

    private(set) var isVisible = true
    private var hideWorkItem: DispatchWorkItem?
    /// The reading direction mirrors only the slider. The arrow plates keep their places.
    private var isRightToLeft = false
    private var canGoPreviousChapter = true
    private var canGoNextChapter = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear


        topBar.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(topBar)
        addSubview(bottomBar)

        titleLabel.font = YKFont.preferredFont(forTextStyle: .headline)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.font = YKFont.preferredFont(forTextStyle: .footnote)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        titleStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        titleStack.axis = .vertical
        titleStack.spacing = 2
        titleStack.isUserInteractionEnabled = true
        titleStack.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(titleTapped)))
        titleStack.isAccessibilityElement = true
        titleStack.accessibilityTraits = .button

        for label in [totalPagesLabel, currentPageLabel] {
            label.font = YKFont.caption(13, .medium)
            label.adjustsFontForContentSizeCategory = true
            label.textAlignment = .center
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.isAccessibilityElement = false
        }
        counterLabel.font = YKFont.preferredFont(forTextStyle: .caption1)
        counterLabel.adjustsFontForContentSizeCategory = true
        counterLabel.textAlignment = .center
        counterLabel.setContentHuggingPriority(.required, for: .horizontal)

        slider.setThumbImage(Self.sliderThumb(YKTokens.accent), for: .normal)
        slider.setThumbImage(Self.sliderThumb(YKTokens.muted), for: .disabled)
        slider.setMinimumTrackImage(Self.sliderTrack(YKTokens.accent), for: .normal)
        slider.setMaximumTrackImage(Self.sliderTrack(YKTokens.muted.withAlphaComponent(0.4)), for: .normal)
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        slider.accessibilityLabel = YKRText("Page seek")
        slider.isContinuous = true
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderReleased), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        let topRow = UIStackView(arrangedSubviews: [backButton, titleStack, bookmarkButton, moreButton])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 8
        topRow.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(topRow)

        bottomStack.axis = .vertical
        bottomStack.spacing = 2
        bottomStack.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(bottomStack)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: topAnchor),
            topBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: trailingAnchor),

            topRow.topAnchor.constraint(equalTo: topBar.safeAreaLayoutGuide.topAnchor, constant: 4),
            topRow.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 8),
            topRow.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -8),
            topRow.bottomAnchor.constraint(equalTo: topBar.bottomAnchor, constant: -4),
            backButton.widthAnchor.constraint(equalToConstant: 44),
            backButton.heightAnchor.constraint(equalToConstant: 44),
            bookmarkButton.widthAnchor.constraint(equalToConstant: 44),
            moreButton.widthAnchor.constraint(equalToConstant: 44),
            leftChapterButton.widthAnchor.constraint(equalToConstant: YoushikiPolicy.minimumHitTarget),
            rightChapterButton.widthAnchor.constraint(equalToConstant: YoushikiPolicy.minimumHitTarget),

            bottomBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomStack.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 8),
            bottomStack.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -8),
            bottomStack.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 4),
            bottomStack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -4),
        ])

        toastLabel.font = YKFont.preferredFont(forTextStyle: .subheadline)
        toastLabel.adjustsFontForContentSizeCategory = true
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 0
        toastLabel.alpha = 0
        toastLabel.isAccessibilityElement = true
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toastLabel)
        NSLayoutConstraint.activate([
            toastLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            toastLabel.bottomAnchor.constraint(equalTo: bottomBar.topAnchor, constant: -12),
            toastLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            toastLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
        ])
        rebuildBottomBar()
        updateTheme(background: YKTokens.reader)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The design seekbar is a 4 pt track with a 12 pt accent thumb. The default slider thumb is
    /// a large white circle, which reads as a floating control on the black reader.
    private static func sliderThumb(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 12, height: 12)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func sliderTrack(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 8, height: 4)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2).fill()
        }
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4))
    }

    /// Only the bars take touches.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        if let hit, hit !== self { return hit }
        return nil
    }

    // MARK: - Configuration

    /// Applies the bottom toolbar layout. Classic keeps the two-row bar and ignores `buttons`.
    /// Compact and custom draw only the given buttons, in order.
    func applyToolbar(layout: YKReaderBottomToolbar, buttons: [YKReaderToolbarButton]) {
        guard layout != toolbarLayout || buttons != toolbarButtons else { return }
        toolbarLayout = layout
        toolbarButtons = buttons
        rebuildBottomBar()
    }

    private func rebuildBottomBar() {
        for view in bottomStack.arrangedSubviews {
            bottomStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        switch toolbarLayout {
        case .classic:
            addClassicRows()
        case .compact, .custom:
            let row = UIStackView(arrangedSubviews: toolbarButtons.map(toolbarView(for:)))
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 8
            bottomStack.addArrangedSubview(row)
        }
        setNeedsLayout()
    }

    /// Mihon's bar: the previous chapter, the page total, the seekbar, the page, the next chapter,
    /// then four reader actions. Bookmark stays in the top bar, so Classic never draws a second one.
    private func addClassicRows() {
        let pageRow = UIStackView(arrangedSubviews: [
            leftChapterButton, totalPagesLabel, slider, currentPageLabel, rightChapterButton,
        ])
        pageRow.axis = .horizontal
        pageRow.alignment = .center
        pageRow.spacing = 8
        let actionRow = UIStackView(arrangedSubviews: [modeButton, orientationButton, cropButton, settingsButton])
        actionRow.axis = .horizontal
        actionRow.alignment = .center
        actionRow.spacing = 8
        bottomStack.addArrangedSubview(pageRow)
        bottomStack.addArrangedSubview(actionRow)
    }

    private func toolbarView(for button: YKReaderToolbarButton) -> UIView {
        switch button {
        case .previous: customPreviousButton
        case .slider: slider
        case .next: customNextButton
        case .readingMode: customReadingModeButton
        case .rotation: customRotationButton
        case .crop: customCropButton
        case .bookmark: customBookmarkButton
        case .settings: customSettingsButton
        }
    }

    /// A menu hangs from the button that opened it, never from the full-width bar.
    enum MenuAnchor { case more, readingMode, rotation }

    func anchorView(_ anchor: MenuAnchor) -> UIView? {
        let candidates: [UIView]
        switch anchor {
        case .more: candidates = [moreButton]
        case .readingMode: candidates = [modeButton, customReadingModeButton]
        case .rotation: candidates = [orientationButton, customRotationButton]
        }
        return candidates.first(where: isOnScreen)
    }

    private func isOnScreen(_ view: UIView) -> Bool {
        guard view.window != nil else { return false }
        var current: UIView? = view
        while let item = current {
            if item.isHidden || item.alpha == 0 { return false }
            current = item.superview
        }
        return true
    }

    func updateTheme(background: UIColor) {
        let ink = YKReaderPalette.ink(on: background)
        let dim = background.withAlphaComponent(0.94)
        topBar.backgroundColor = dim
        bottomBar.backgroundColor = dim
        titleLabel.textColor = ink
        subtitleLabel.textColor = ink.withAlphaComponent(0.7)
        counterLabel.textColor = ink.withAlphaComponent(0.8)
        totalPagesLabel.textColor = ink.withAlphaComponent(0.8)
        currentPageLabel.textColor = ink.withAlphaComponent(0.8)
        toastLabel.textColor = ink
        toastLabel.backgroundColor = ink.withAlphaComponent(0.12)
        toastLabel.layer.cornerRadius = 12
        toastLabel.clipsToBounds = true
        for button in [backButton, bookmarkButton, moreButton, leftChapterButton, rightChapterButton, modeButton, orientationButton, cropButton, settingsButton] {
            button.tint = ink
        }
        for button in customButtons {
            button.tint = ink
        }
        titleStack.accessibilityLabel = "\(titleLabel.text ?? ""). \(subtitleLabel.text ?? "")"
    }

    func setTitles(manga: String, chapter: String) {
        titleLabel.text = manga
        subtitleLabel.text = chapter
        titleStack.accessibilityLabel = "\(manga). \(chapter)"
        titleStack.accessibilityHint = YKRText("Opens the series page")
    }

    func setBookmarked(_ bookmarked: Bool) {
        let symbol = bookmarked ? "bookmark.fill" : "bookmark"
        let label = bookmarked ? YKRText("Remove chapter bookmark") : YKRText("Bookmark chapter")
        bookmarkButton.symbol = symbol
        bookmarkButton.accessibilityLabel = label
        customBookmarkButton.symbol = symbol
        customBookmarkButton.accessibilityLabel = label
    }

    func setPages(current: Int, total: Int) {
        let safeTotal = max(1, total)
        let safeCurrent = min(max(1, current), safeTotal)
        counterLabel.text = "\(safeCurrent) / \(safeTotal)"
        totalPagesLabel.text = "\(safeTotal)"
        currentPageLabel.text = "\(safeCurrent)"
        slider.minimumValue = 1
        slider.maximumValue = Float(safeTotal)
        if !slider.isTracking {
            slider.value = Float(safeCurrent)
        }
        slider.accessibilityValue = YKRText("Page") + " \(safeCurrent) / \(safeTotal)"
        counterLabel.accessibilityLabel = YKRText("Page") + " \(safeCurrent) / \(safeTotal)"
    }

    func setCropOn(_ isOn: Bool) {
        let symbol = isOn ? "crop" : "crop.rotate"
        let label = isOn ? YKRText("Crop borders on") : YKRText("Crop borders off")
        cropButton.symbol = symbol
        cropButton.accessibilityLabel = label
        customCropButton.symbol = symbol
        customCropButton.accessibilityLabel = label
    }

    /// Mihon shows the seek control only when the chapter has two or more pages.
    func setSeekAvailable(_ available: Bool) {
        slider.isEnabled = available
    }

    /// Gallery mode has no page seek and no chapter arrows: the grid is the navigation.
    /// The screen space the visible bars cover, safe areas included. The gallery keeps its grid
    /// clear of it so the first and last row never sit behind a bar.
    var reservedInsets: UIEdgeInsets {
        UIEdgeInsets(top: topBar.frame.maxY,
                     left: 0,
                     bottom: max(0, bounds.maxY - bottomBar.frame.minY),
                     right: 0)
    }

    func setPageControlsHidden(_ hidden: Bool) {
        bottomBar.isHidden = hidden
        bottomBar.accessibilityElementsHidden = hidden
    }

    /// Only the seekbar mirrors. Page 1 sits at the right edge in a right-to-left mode.
    func setRightToLeft(_ rightToLeft: Bool) {
        isRightToLeft = rightToLeft
        slider.semanticContentAttribute = rightToLeft ? .forceRightToLeft : .forceLeftToRight
        updateChapterButtons()
    }

    /// An arrow is enabled only for a loaded neighbour chapter, not for a page.
    func setChapterNavigation(canGoPrevious: Bool, canGoNext: Bool) {
        canGoPreviousChapter = canGoPrevious
        canGoNextChapter = canGoNext
        updateChapterButtons()
    }

    /// In a right-to-left mode the left plate goes to the next chapter. Mihon `ChapterNavigator`.
    private func updateChapterButtons() {
        leftChapterButton.accessibilityLabel = isRightToLeft ? YKRText("Next chapter") : YKRText("Previous chapter")
        rightChapterButton.accessibilityLabel = isRightToLeft ? YKRText("Previous chapter") : YKRText("Next chapter")
        leftChapterButton.isEnabled = isRightToLeft ? canGoNextChapter : canGoPreviousChapter
        rightChapterButton.isEnabled = isRightToLeft ? canGoPreviousChapter : canGoNextChapter
        customPreviousButton.accessibilityLabel = leftChapterButton.accessibilityLabel
        customNextButton.accessibilityLabel = rightChapterButton.accessibilityLabel
        customPreviousButton.isEnabled = leftChapterButton.isEnabled
        customNextButton.isEnabled = rightChapterButton.isEnabled
    }

    private func leftChapterTapped() {
        if isRightToLeft { onNextChapter?() } else { onPreviousChapter?() }
    }

    private func rightChapterTapped() {
        if isRightToLeft { onPreviousChapter?() } else { onNextChapter?() }
    }

    func setVisible(_ visible: Bool, animated: Bool, fullscreen: Bool) {
        isVisible = visible
        hideWorkItem?.cancel()
        if !visible { toastLabel.alpha = 0 }
        // Slide ±12 pt while fading (item 6, no scrim geometry). Reduce Motion: crossfade only.
        let reduceMotion = YKMotion.reduceMotion
        let topTransform: CGAffineTransform = visible || reduceMotion ? .identity : CGAffineTransform(translationX: 0, y: -12)
        let bottomTransform: CGAffineTransform = visible || reduceMotion ? .identity : CGAffineTransform(translationX: 0, y: 12)
        let changes = {
            self.topBar.alpha = visible ? 1 : 0
            self.bottomBar.alpha = visible ? 1 : 0
            self.topBar.transform = topTransform
            self.bottomBar.transform = bottomTransform
        }
        if animated && !reduceMotion {
            let animator = YKMotion.spring(duration: YKMotion.quick)
            animator.addAnimations(changes)
            animator.startAnimation()
        } else if animated {
            UIView.animate(withDuration: YKMotion.quick, animations: changes)
        } else {
            changes()
        }
        accessibilityElementsHidden = !visible
        if fullscreen {
            setNeedsLayout()
        }
    }

    func hideToast() {
        toastLabel.alpha = 0
    }

    func showToast(_ text: String, ink: UIColor) {
        toastLabel.text = "  \(text)  "
        toastLabel.textColor = ink
        toastLabel.backgroundColor = ink.withAlphaComponent(0.12)
        toastLabel.alpha = 1
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: YKMotion.reduceMotion ? 0 : 0.2) { self?.toastLabel.alpha = 0 }
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    @objc private func titleTapped() {
        onTitle?()
    }

    @objc private func sliderChanged() {
        let page = Int(slider.value.rounded())
        counterLabel.text = "\(page) / \(Int(slider.maximumValue))"
        currentPageLabel.text = "\(page)"
    }

    @objc private func sliderReleased() {
        onSeek?(Int(slider.value.rounded()))
    }
}

/// Full-screen flash, tap-zone hint and the page counter shown while the chrome is hidden.
final class YKReaderOverlayView: UIView {
    private let flashView = UIView()
    private let hintView = YKReaderTapHintView()
    private let counter = UILabel()
    private var flashWork: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear

        flashView.frame = bounds
        flashView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        flashView.alpha = 0
        addSubview(flashView)

        hintView.frame = bounds
        hintView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hintView.alpha = 0
        addSubview(hintView)

        counter.font = YKFont.preferredFont(forTextStyle: .subheadline)
        counter.adjustsFontForContentSizeCategory = true
        counter.textAlignment = .center
        counter.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        counter.layer.cornerRadius = 12
        counter.clipsToBounds = true
        counter.isAccessibilityElement = false
        counter.frame = CGRect(x: 0, y: 0, width: 96, height: 30)
        counter.isHidden = true
        addSubview(counter)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = counter.sizeThatFits(CGSize(width: bounds.width, height: 40))
        counter.frame = CGRect(
            x: (bounds.width - max(72, size.width + 20)) / 2,
            y: bounds.height - safeAreaInsets.bottom - 28,
            width: max(72, size.width + 20),
            height: 30
        )
    }

    func setCounter(current: Int, total: Int, visible: Bool, ink: UIColor) {
        counter.isHidden = !visible
        counter.textColor = ink
        counter.text = "\(current) / \(total)"
        setNeedsLayout()
    }

    func flash(_ color: YKFlashColor, duration: Double) {
        guard !YKMotion.reduceMotion else { return }
        flashWork?.cancel()
        flashView.alpha = 0
        let steps: [UIColor]
        switch color {
        case .black: steps = [.black]
        case .white: steps = [.white]
        case .whiteBlack: steps = [.white, .black]
        }
        let stepDuration = max(0.05, duration / Double(steps.count))
        var delay: TimeInterval = 0
        for step in steps {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.flashView.backgroundColor = step
                self.flashView.alpha = 1
                UIView.animate(withDuration: stepDuration) { self.flashView.alpha = 0 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            flashWork = work
            delay += stepDuration
        }
    }

    func showHint(layout: YKTapZoneLayout, invert: YKTapInvert, mode: YKReadingMode, ink: UIColor) {
        hintView.configure(layout: layout, invert: invert, mode: mode, ink: ink)
        hintView.alpha = 0
        hintView.isHidden = false
        let duration = UIAccessibility.isReduceMotionEnabled ? 0 : 1.0
        UIView.animate(withDuration: duration) { self.hintView.alpha = 1 }
        hintView.accessibilityLabel = YKRText("Tap zones") + ". " + YKReaderTapZones.resolvedLayout(layout, mode: mode).displayName
    }

    func hideHint() {
        guard !hintView.isHidden else { return }
        let finish = { self.hintView.alpha = 0; self.hintView.isHidden = true }
        if YKMotion.reduceMotion {
            finish()
        } else {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: {
                self.hintView.alpha = 0
            }, completion: { _ in finish() })
        }
    }

    var isHintVisible: Bool { hintView.alpha > 0.01 }
}

/// Draws the active tap zones with the Mihon colors and names.
final class YKReaderTapHintView: UIView {
    private var regions: [YKReaderRegion] = []
    private var ink: UIColor = .white

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(layout: YKTapZoneLayout, invert: YKTapInvert, mode: YKReadingMode, ink: UIColor) {
        regions = YKReaderTapZones.activeRegions(layout: layout, invert: invert, mode: mode)
        self.ink = ink
        setNeedsDisplay()
    }

    private func color(for region: YKReaderNavRegion) -> UIColor {
        switch region {
        case .menu: UIColor(red: 0x95 / 255, green: 0x81 / 255, blue: 0x8D / 255, alpha: 0.45)
        case .prev: UIColor(red: 0xFF / 255, green: 0x77 / 255, blue: 0x33 / 255, alpha: 0.45)
        case .next: UIColor(red: 0x84 / 255, green: 0xE2 / 255, blue: 0x96 / 255, alpha: 0.45)
        case .left: UIColor(red: 0x7D / 255, green: 0x11 / 255, blue: 0x28 / 255, alpha: 0.45)
        case .right: UIColor(red: 0xA6 / 255, green: 0xCF / 255, blue: 0xD5 / 255, alpha: 0.45)
        }
    }

    private func arrow(for region: YKReaderNavRegion) -> String {
        switch region {
        case .prev, .left: "\u{2190} "
        case .next, .right: "\u{2192} "
        case .menu: "\u{2026} "
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: YKFont.preferredFont(forTextStyle: .headline),
            .foregroundColor: ink,
        ]
        for region in regions {
            let frame = CGRect(
                x: region.rect.minX * bounds.width,
                y: region.rect.minY * bounds.height,
                width: region.rect.width * bounds.width,
                height: region.rect.height * bounds.height
            ).insetBy(dx: 2, dy: 2)
            context.setFillColor(color(for: region.region).cgColor)
            context.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 12).cgPath)
            context.fillPath()
            let text = (arrow(for: region.region) + region.region.displayName) as NSString
            let size = text.size(withAttributes: attributes)
            text.draw(
                at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2),
                withAttributes: attributes
            )
        }
    }
}
