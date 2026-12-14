import UIKit

/// Shared page-level error card (aLgjG, item 4): glyph, message, filled 44 pt pill.
/// Stack layout replaces the old fixed frames, so Dynamic Type can grow it.
final class YKReaderErrorCardView: UIView {
    private let iconView = UIImageView()
    private let messageLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private var actionHandler: (() -> Void)?

    init() {
        super.init(frame: .zero)
        iconView.image = UIImage(systemName: "exclamationmark.triangle")
        iconView.contentMode = .scaleAspectFit
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        iconView.tintColor = YKTokens.accent
        iconView.isAccessibilityElement = false
        iconView.widthAnchor.constraint(equalToConstant: 28).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 28).isActive = true

        messageLabel.textColor = .white
        messageLabel.font = YKFont.preferredFont(forTextStyle: .subheadline)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.isAccessibilityElement = false

        actionButton.titleLabel?.font = YKFont.preferredFont(forTextStyle: .headline)
        actionButton.setTitleColor(YKTokens.onAccent, for: .normal)
        actionButton.backgroundColor = YKTokens.accent
        actionButton.layer.cornerRadius = 22
        actionButton.clipsToBounds = true
        if var configuration = actionButton.configuration {
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)
            actionButton.configuration = configuration
        }
        actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: YoushikiPolicy.minimumHitTarget).isActive = true
        actionButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 88).isActive = true
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [iconView, messageLabel, actionButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(message: String, actionTitle: String, accessibilityLabel: String, action: @escaping () -> Void) {
        messageLabel.text = message
        actionButton.setTitle(actionTitle, for: .normal)
        actionButton.accessibilityLabel = accessibilityLabel
        self.accessibilityLabel = message
        actionHandler = action
    }

    @objc private func actionTapped() { actionHandler?() }
}

/// One pager page with pinch, double tap, pan, landscape zoom and the six scale types.
/// The image is already cropped, filtered and rotated by `YKReaderImageRenderer`. A page taller
/// than the GPU texture limit is sliced into stacked tiles inside the zoom view, so no page can
/// render blank.
final class YKReaderPageView: UIView, UIScrollViewDelegate {
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private var tiles: [(view: UIImageView, rect: CGRect)] = []

    private let animation = YKReaderAnimation()
    private var animationURL: URL?
    private var isAnimated = false

    private let statusView = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let errorCard = YKReaderErrorCardView()
    private var retryHandler: (() -> Void)?
    private var openPageHandler: (() -> Void)?

    var onTap: ((CGPoint) -> Void)?
    var onLongPress: ((CGPoint) -> Void)?
    var onImageSize: ((CGSize) -> Void)?
    var onZoomChanged: ((Bool) -> Void)?

    /// Maximum zoom as a multiple of the fit scale. The limit-zoom setting caps it at three.
    var zoomLimitFactor: CGFloat = YoushikiPolicy.maximumZoomScale {
        didSet { if imageSize != .zero { layoutImage() } }
    }

    /// False turns the pinch recognizer off. Double tap is a separate setting.
    var allowsPinchZoom = true {
        didSet { scrollView.pinchGestureRecognizer?.isEnabled = allowsPinchZoom }
    }

    private(set) var pageID: YKReaderPageID?
    private(set) var imageSize: CGSize = .zero
    private var minimumScale: CGFloat = 1
    private var appliedScaleType: YKImageScaleType = .fitScreen
    private var appliedStretch = false
    private var isLandscapeZoomPending = false
    private var needsFitOnNextLayout = false
    private var didApplyZoomStart = false
    private var forwardDirection = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .clear

        scrollView.delegate = self
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.disableOverscroll()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bouncesZoom = false
        // One-finger swipes belong to the pager until the page is zoomed; pinch stays available.
        scrollView.panGestureRecognizer.isEnabled = false
        scrollView.maximumZoomScale = YoushikiPolicy.maximumZoomScale
        addSubview(scrollView)

        contentView.clipsToBounds = true
        scrollView.addSubview(contentView)

        statusView.backgroundColor = .clear
        statusView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(statusView)
        NSLayoutConstraint.activate([
            statusView.leadingAnchor.constraint(equalTo: leadingAnchor),
            statusView.trailingAnchor.constraint(equalTo: trailingAnchor),
            statusView.topAnchor.constraint(equalTo: topAnchor),
            statusView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        spinner.color = .white
        spinner.hidesWhenStopped = true
        statusView.addSubview(spinner)

        errorCard.isHidden = true
        statusView.addSubview(errorCard)
        NSLayoutConstraint.activate([
            errorCard.centerXAnchor.constraint(equalTo: statusView.centerXAnchor),
            errorCard.centerYAnchor.constraint(equalTo: statusView.centerYAnchor),
            errorCard.leadingAnchor.constraint(equalTo: statusView.leadingAnchor),
            errorCard.trailingAnchor.constraint(equalTo: statusView.trailingAnchor),
            errorCard.topAnchor.constraint(equalTo: statusView.topAnchor),
            errorCard.bottomAnchor.constraint(equalTo: statusView.bottomAnchor),
        ])

        let single = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        let double = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        addGestureRecognizer(single)
        addGestureRecognizer(double)

        let long = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        long.minimumPressDuration = 0.4
        addGestureRecognizer(long)

        isAccessibilityElement = false
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reduceMotionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        if imageSize != .zero {
            layoutImage()
        }
    }

    // MARK: - States

    func showLoading() {
        stopAnimation()
        clearTiles()
        statusView.isHidden = false
        spinner.startAnimating()
        errorCard.isHidden = true
    }

    func showError(_ message: String, retry: @escaping () -> Void,
                   openPage: (() -> Void)? = nil) {
        stopAnimation()
        clearTiles()
        statusView.isHidden = false
        spinner.stopAnimating()
        errorCard.isHidden = false
        // A video-only post answers with an HTML page. The site's own player runs in the web view,
        // so the only useful action there is to open the page.
        errorCard.configure(
            message: message,
            actionTitle: openPage == nil ? YKRText("Retry") : YKText("Open page"),
            accessibilityLabel: openPage == nil ? YKRText("Retry page") : YKText("Open page")
        ) { [weak self] in self?.retryTapped() }
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        retryHandler = retry
        openPageHandler = openPage
    }

    func show(image: UIImage, pageID: YKReaderPageID, animationURL: URL? = nil) {
        self.pageID = pageID
        stopAnimation()
        self.animationURL = animationURL
        clearTiles()
        imageSize = image.size
        var sliced = YKReaderImageTiling.tiles(image)
        if sliced.isEmpty {
            sliced = [(image, CGRect(origin: .zero, size: image.size))]
        }
        // Still pages fade in (item 2); animated pages never fade per frame.
        let isAnimatedPage = animationURL.map { YKReaderAnimation.isAnimatable(url: $0) } ?? false
        let shouldFade = !isAnimatedPage && !YKMotion.reduceMotion
        for (slice, rect) in sliced {
            let view = UIImageView(image: slice)
            view.contentMode = .scaleToFill
            view.clipsToBounds = true
            view.isAccessibilityElement = false
            view.alpha = shouldFade ? 0 : 1
            view.frame = rect
            contentView.addSubview(view)
            tiles.append((view, rect))
        }
        if shouldFade {
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.curveEaseOut]) {
                self.tiles.forEach { $0.view.alpha = 1 }
            }
        }
        scrollView.zoomScale = 1
        needsFitOnNextLayout = true
        didApplyZoomStart = false
        statusView.isHidden = true
        spinner.stopAnimating()
        setNeedsLayout()
        onImageSize?(image.size)
        startAnimationIfNeeded()
    }

    func prepareForReuse() {
        pageID = nil
        stopAnimation()
        contentView.alpha = 1
        clearTiles()
        retryHandler = nil
        scrollView.zoomScale = 1
        scrollView.contentOffset = .zero
        scrollView.contentInset = .zero
        isLandscapeZoomPending = false
        needsFitOnNextLayout = false
        didApplyZoomStart = false
        statusView.isHidden = true
        spinner.stopAnimating()
    }

    private func clearTiles() {
        for tile in tiles { tile.view.removeFromSuperview() }
        tiles.removeAll()
        imageSize = .zero
    }

    // MARK: - Animated pages

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopAnimation()
        } else {
            startAnimationIfNeeded()
        }
    }

    private func startAnimationIfNeeded() {
        guard let url = animationURL, window != nil,
              !UIAccessibility.isReduceMotionEnabled,
              YKReaderAnimation.isAnimatable(url: url) else { return }
        isAnimated = true
        animation.start(url: url) { [weak self] frame in
            guard let self, let tile = self.tiles.first else { return }
            tile.view.image = UIImage(cgImage: frame, scale: 1, orientation: .up)
        }
    }

    private func stopAnimation() {
        animation.stop()
        isAnimated = false
    }

    @objc private func reduceMotionChanged() {
        if UIAccessibility.isReduceMotionEnabled {
            stopAnimation()
        } else {
            startAnimationIfNeeded()
        }
    }

    func apply(scaleType: YKImageScaleType, layout: CGRect) {
        appliedScaleType = scaleType
        appliedStretch = scaleType == .stretch
        layoutImage()
    }

    /// Called when the page settles. Fires the delayed landscape zoom once per page.
    func pageDidDisplay(forward: Bool, settings: YKReaderSettings, isLandscape: Bool) {
        forwardDirection = forward
        if !didApplyZoomStart {
            didApplyZoomStart = true
            if contentView.bounds.width * scrollView.zoomScale > bounds.width + 1 {
                scrollTo(
                    start: YKZoomStart.position(for: settings.mode, start: settings.zoomStart),
                    animated: false
                )
            }
        }
        guard settings.landscapeZoom, isLandscape, imageSize.width > imageSize.height else { return }
        guard !isLandscapeZoomPending, abs(scrollView.zoomScale - minimumScale) < 0.01 else { return }
        isLandscapeZoomPending = true
        let start = YKZoomStart.position(for: settings.mode, start: settings.zoomStart)
        let target = heightFitScale()
        guard target > minimumScale + 0.01 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.window != nil else { return }
            let reduceMotion = UIAccessibility.isReduceMotionEnabled
            self.scrollView.setZoomScale(target, animated: !reduceMotion)
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.5)) {
                self.scrollTo(start: start, animated: !reduceMotion)
            }
        }
    }

    // MARK: - Zoom helpers

    private func layoutImage() {
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 1, bounds.height > 1 else { return }
        let half = pageID?.half ?? 0
        let source = imageSize
        let display: CGSize
        switch half {
        case 1: display = CGSize(width: floor(source.width / 2), height: source.height)
        case 2: display = CGSize(width: ceil(source.width / 2), height: source.height)
        default: display = source
        }

        if appliedStretch {
            contentView.frame = CGRect(origin: .zero, size: bounds.size)
            let scaleX = bounds.width / source.width
            let scaleY = bounds.height / source.height
            for tile in tiles {
                tile.view.frame = CGRect(
                    x: tile.rect.minX * scaleX,
                    y: tile.rect.minY * scaleY,
                    width: tile.rect.width * scaleX,
                    height: tile.rect.height * scaleY
                )
            }
            scrollView.contentSize = bounds.size
            minimumScale = 1
            scrollView.minimumZoomScale = 1
            scrollView.maximumZoomScale = max(zoomLimitFactor, 1.001)
            scrollView.zoomScale = 1
            scrollView.panGestureRecognizer.isEnabled = false
            updateCenteredInsets()
            return
        }

        contentView.frame = CGRect(origin: .zero, size: display)
        let xOffset: CGFloat = half == 2 ? -display.width : 0
        for tile in tiles {
            tile.view.frame = CGRect(
                x: tile.rect.minX + xOffset,
                y: tile.rect.minY,
                width: tile.rect.width,
                height: tile.rect.height
            )
        }
        scrollView.contentSize = contentView.bounds.size

        let fit = fitScale(for: appliedScaleType, display: display, bounds: bounds)
        minimumScale = fit
        scrollView.minimumZoomScale = fit
        scrollView.maximumZoomScale = max(fit * zoomLimitFactor, fit + 0.001)
        var preserved = min(max(scrollView.zoomScale, fit), fit * zoomLimitFactor)
        if needsFitOnNextLayout {
            preserved = fit
            needsFitOnNextLayout = false
        }
        scrollView.zoomScale = preserved
        scrollView.panGestureRecognizer.isEnabled = preserved > fit + 0.01
        updateCenteredInsets()
        onZoomChanged?(preserved > fit + 0.01)
    }

    private func fitScale(for type: YKImageScaleType, display: CGSize, bounds: CGRect) -> CGFloat {
        let widthScale = bounds.width / display.width
        let heightScale = bounds.height / display.height
        switch type {
        case .fitScreen:
            return min(widthScale, heightScale)
        case .stretch:
            return 1
        case .fitWidth:
            return widthScale
        case .fitHeight:
            return heightScale
        case .originalSize:
            return 1
        case .smartFit:
            let tall = display.height > display.width * 1.35
            return tall ? widthScale : min(widthScale, heightScale)
        }
    }

    private func heightFitScale() -> CGFloat {
        guard imageSize.height > 0 else { return minimumScale }
        return bounds.height / imageSize.height
    }

    /// Keeps a fitted page in the middle of the letterbox. `contentInset` is the only centering
    /// input: while the scaled page is smaller than the scroll view its offset range collapses to
    /// the centered point, and while it is larger the inset is zero.
    private func updateCenteredInsets() {
        guard !appliedStretch else {
            scrollView.contentInset = .zero
            return
        }
        let scaled = CGSize(
            width: contentView.bounds.width * scrollView.zoomScale,
            height: contentView.bounds.height * scrollView.zoomScale
        )
        let insets = YKReaderPageCentering.insets(content: scaled, bounds: scrollView.bounds.size)
        scrollView.contentInset = UIEdgeInsets(top: insets.vertical, left: insets.horizontal,
                                               bottom: insets.vertical, right: insets.horizontal)
        // An axis that fits has one legal offset: the centered one. Leave a scrollable axis
        // alone, so a pinch or a pan is not pulled back while it moves.
        var offset = scrollView.contentOffset
        if insets.horizontal > 0 { offset.x = -insets.horizontal }
        if insets.vertical > 0 { offset.y = -insets.vertical }
        scrollView.contentOffset = offset
    }

    private func scrollTo(start: YKZoomStart, animated: Bool) {
        let size = CGSize(width: contentView.bounds.width * scrollView.zoomScale,
                          height: contentView.bounds.height * scrollView.zoomScale)
        // A fitted axis centres through `contentInset`, so its one legal offset is `-inset`,
        // not zero. Clamping a fitted axis to 0 sticks the page to the top/left edge.
        let insets = YKReaderPageCentering.insets(content: size, bounds: scrollView.bounds.size)
        var x = (size.width - scrollView.bounds.width) / 2
        switch start {
        case .left: x = 0
        case .right: x = max(0, size.width - scrollView.bounds.width)
        case .center, .automatic: break
        }
        if insets.horizontal > 0 { x = -insets.horizontal }
        var y = (size.height - scrollView.bounds.height) / 2
        if insets.vertical > 0 { y = -insets.vertical }
        let offset = CGPoint(x: max(-insets.horizontal, x), y: max(-insets.vertical, y))
        if animated, !YKMotion.reduceMotion {
            UIView.animate(withDuration: 0.25) { self.scrollView.contentOffset = offset }
        } else {
            scrollView.contentOffset = offset
        }
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !tiles.isEmpty else { return }
        let duration = YKMotion.reduceMotion ? 0 : doubleTapSeconds
        let zoomedOut = scrollView.zoomScale <= minimumScale * 1.05
        let target = zoomedOut ? min(minimumScale * YoushikiPolicy.doubleTapZoomScale, scrollView.maximumZoomScale) : minimumScale
        // The fitted axes centre through `contentInset`, so their legal offset is `-inset`, not
        // zero. Clamping to zero is what landed the page on the top edge after a zoom-out.
        let point = gesture.location(in: contentView)
        let scaled = CGSize(width: contentView.bounds.width * target,
                            height: contentView.bounds.height * target)
        let insets = YKReaderPageCentering.insets(content: scaled, bounds: scrollView.bounds.size)
        let anchor: CGPoint
        var x = -insets.horizontal
        var y = -insets.vertical
        // Both axes anchor to the tap point (item 9), clamped to the legal range below.
        if insets.horizontal <= 0 {
            let raw = point.x * target - bounds.width / 2
            x = min(max(0, raw), max(0, scaled.width - bounds.width))
        }
        if insets.vertical <= 0 {
            let raw = point.y * target - bounds.height / 2
            y = min(max(0, raw), max(0, scaled.height - bounds.height))
        }
        anchor = CGPoint(x: x, y: y)
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            self.scrollView.zoomScale = target
            self.scrollView.contentOffset = anchor
        }
        scrollView.panGestureRecognizer.isEnabled = target > minimumScale + 0.01
        onZoomChanged?(target > minimumScale + 0.01)
    }

    @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: self)
        guard bounds.width > 0, bounds.height > 0 else { return }
        onTap?(CGPoint(x: point.x / bounds.width, y: point.y / bounds.height))
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let point = gesture.location(in: self)
        onLongPress?(CGPoint(x: point.x / bounds.width, y: point.y / bounds.height))
    }

    @objc private func retryTapped() {
        if let openPageHandler {
            openPageHandler()
        } else {
            retryHandler?()
        }
    }

    /// 1 ms double tap speed means an instant change, as in Mihon.
    var doubleTapSeconds: Double = 0.5

    // MARK: - Pan

    var isZoomedIn: Bool { scrollView.zoomScale > minimumScale + 0.01 }

    func canPanRight() -> Bool {
        scrollView.contentOffset.x + scrollView.bounds.width < contentView.bounds.width * scrollView.zoomScale - 1
    }

    func canPanLeft() -> Bool {
        scrollView.contentOffset.x > 1
    }

    func panRight() {
        pan(by: scrollView.bounds.width)
    }

    func panLeft() {
        pan(by: -scrollView.bounds.width)
    }

    private func pan(by distance: CGFloat) {
        guard isZoomedIn else { return }
        let maximum = max(0, contentView.bounds.width * scrollView.zoomScale - scrollView.bounds.width)
        let x = min(max(0, scrollView.contentOffset.x + distance), maximum)
        guard !YKMotion.reduceMotion else {
            scrollView.contentOffset.x = x
            return
        }
        UIView.animate(withDuration: 0.25) { self.scrollView.contentOffset.x = x }
    }

    // MARK: - UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        appliedStretch ? nil : contentView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        if !appliedStretch {
            scrollView.panGestureRecognizer.isEnabled = scrollView.zoomScale > minimumScale + 0.01
        }
        updateCenteredInsets()
        onZoomChanged?(scrollView.zoomScale > minimumScale + 0.01)
    }

    /// Jump instead of animate, for mode changes and rotation.
    func resetZoomImmediately() {
        guard !tiles.isEmpty else { return }
        scrollView.setZoomScale(minimumScale, animated: false)
        updateCenteredInsets()
        scrollView.contentOffset = CGPoint(x: -scrollView.contentInset.left,
                                           y: -scrollView.contentInset.top)
    }
}
