import UIKit

/// Fullscreen page viewer, opened by a tap in the gallery grid.
///
/// One page per screen, swipe left and right, tap to show or hide the bar, drag down to close,
/// the same way the Photos viewer works. It is a preview only: it never records progress and it
/// never crosses into the next chapter.
@MainActor
final class YKGalleryPreviewController: YKViewController {
    private let pages: [YKReaderPageID]
    private let chapterTitle: String
    private let pageSource: YKReaderPageSource
    private let style: YKReaderImageStyle

    private var index: Int
    private var isBarVisible = true
    private var isPageZoomed = false
    private var lastSize: CGSize = .zero

    private let collectionView: UICollectionView
    private let headerBar = UIView()
    private let footerBar = UIView()
    private lazy var closeButton = YKReaderIconButton(
        symbol: "xmark", label: YKRText("Close"), action: { [weak self] in
            self?.dismiss(animated: true)
        })
    private let titleLabel = UILabel()
    private let counterLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressWidth: NSLayoutConstraint?
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))

    init(
        pages: [YKReaderPageID],
        startIndex: Int,
        chapterTitle: String,
        pageSource: YKReaderPageSource,
        style: YKReaderImageStyle
    ) {
        self.pages = pages
        self.index = min(max(0, startIndex), max(0, pages.count - 1))
        self.chapterTitle = chapterTitle
        self.pageSource = pageSource
        self.style = style
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.accessibilityViewIsModal = true

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isPagingEnabled = true
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.register(YKGalleryPreviewCell.self, forCellWithReuseIdentifier: "page")
        collectionView.disableOverscroll()
        view.addSubview(collectionView)

        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)

        buildTopBar()
        buildBottomBar()

        NSLayoutConstraint.activate([
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = collectionView.bounds.size
        if size != lastSize, size.width > 0, size.height > 0 {
            lastSize = size
            if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
                layout.itemSize = size
                layout.invalidateLayout()
            }
            collectionView.layoutIfNeeded()
            // A rotation keeps the same page under the eye.
            collectionView.setContentOffset(CGPoint(x: size.width * CGFloat(index), y: 0),
                                            animated: false)
        }
        updateProgress()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        collectionView.layoutIfNeeded()
        collectionView.setContentOffset(
            CGPoint(x: collectionView.bounds.width * CGFloat(index), y: 0), animated: false)
        updateChrome()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { false }

    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }

    // MARK: - Chrome

    private func buildTopBar() {
        headerBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerBar)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.tint = .white
        headerBar.addSubview(closeButton)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = YKFont.preferredFont(forTextStyle: .headline)
        titleLabel.textColor = .white
        titleLabel.text = chapterTitle
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        headerBar.addSubview(titleLabel)

        let scrim = UIView()
        scrim.translatesAutoresizingMaskIntoConstraints = false
        scrim.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        scrim.isUserInteractionEnabled = false
        headerBar.insertSubview(scrim, at: 0)

        NSLayoutConstraint.activate([
            headerBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerBar.topAnchor.constraint(equalTo: view.topAnchor),

            scrim.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            scrim.topAnchor.constraint(equalTo: headerBar.topAnchor),
            scrim.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),

            closeButton.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 8),
            closeButton.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: -10),
            closeButton.widthAnchor.constraint(equalToConstant: YKSpace.hitTarget),
            closeButton.heightAnchor.constraint(equalToConstant: YKSpace.hitTarget),

            titleLabel.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            titleLabel.leadingAnchor.constraint(
                greaterThanOrEqualTo: closeButton.trailingAnchor, constant: 8),
            headerBar.bottomAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor, constant: YKSpace.hitTarget)
        ])
    }

    private func buildBottomBar() {
        footerBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footerBar)

        let scrim = UIView()
        scrim.translatesAutoresizingMaskIntoConstraints = false
        scrim.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        scrim.isUserInteractionEnabled = false
        footerBar.addSubview(scrim)

        counterLabel.translatesAutoresizingMaskIntoConstraints = false
        counterLabel.font = YKFont.preferredFont(forTextStyle: .footnote)
        counterLabel.textColor = .white
        counterLabel.textAlignment = .center
        footerBar.addSubview(counterLabel)

        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.backgroundColor = UIColor.white.withAlphaComponent(0.25)
        progressTrack.layer.cornerRadius = 1.5
        progressTrack.layer.cornerCurve = .continuous
        footerBar.addSubview(progressTrack)

        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFill.backgroundColor = .white
        progressFill.layer.cornerRadius = 1.5
        progressFill.layer.cornerCurve = .continuous
        progressTrack.addSubview(progressFill)

        let width = progressFill.widthAnchor.constraint(equalToConstant: 0)
        progressWidth = width

        NSLayoutConstraint.activate([
            footerBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footerBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footerBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrim.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor),
            scrim.topAnchor.constraint(equalTo: footerBar.topAnchor),
            scrim.bottomAnchor.constraint(equalTo: footerBar.bottomAnchor),

            counterLabel.topAnchor.constraint(equalTo: footerBar.topAnchor, constant: 12),
            counterLabel.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor, constant: 20),
            counterLabel.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor, constant: -20),

            progressTrack.topAnchor.constraint(equalTo: counterLabel.bottomAnchor, constant: 10),
            progressTrack.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor, constant: 20),
            progressTrack.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor, constant: -20),
            progressTrack.heightAnchor.constraint(equalToConstant: 3),

            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            width,

            footerBar.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -56)
        ])
    }

    private func updateChrome() {
        counterLabel.text = YKRText("Page") + " \(index + 1) / \(max(1, pages.count))"
        counterLabel.accessibilityLabel = counterLabel.text
        updateProgress()
    }

    private func updateProgress() {
        guard let progressWidth else { return }
        let width = progressTrack.bounds.width
        guard width > 0, !pages.isEmpty else { return }
        progressWidth.constant = max(0, width * CGFloat(index + 1) / CGFloat(pages.count))
    }

    private func setBarVisible(_ visible: Bool, animated: Bool) {
        isBarVisible = visible
        let duration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.2
        let changes = {
            self.headerBar.alpha = visible ? 1 : 0
            self.footerBar.alpha = visible ? 1 : 0
        }
        if animated {
            UIView.animate(withDuration: duration, animations: changes)
        } else {
            changes()
        }
        headerBar.accessibilityElementsHidden = !visible
        footerBar.accessibilityElementsHidden = !visible
    }

    // MARK: - Gestures

    private func toggleChrome() {
        setBarVisible(!isBarVisible, animated: true)
    }

    /// Closes like a pushed screen: a downward drag from any page, a right drag on the first page,
    /// or a left drag on the last page. The page follows the finger and returns after a short,
    /// slow drag. A zoomed page owns both axes, so it never closes the preview.
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        let velocity = gesture.velocity(in: view)
        let drag = YKGalleryDismissGesture.drag(
            dx: translation.x, dy: translation.y,
            index: index, pageCount: pages.count, isZoomed: isPageZoomed)
        switch gesture.state {
        case .changed:
            guard let drag else { return }
            let travel = drag.travel(translation)
            collectionView.transform = CGAffineTransform(translationX: travel.x, y: travel.y)
            view.backgroundColor = UIColor.black.withAlphaComponent(
                max(0.25, 1 - drag.offset(translation) / span(for: drag)))
        case .ended, .cancelled:
            guard let drag else {
                restoreAfterPan()
                return
            }
            let progress = drag.offset(translation) / span(for: drag)
            if YKGalleryDismissGesture.shouldDismiss(
                progress: progress, velocity: drag.speed(velocity)) {
                dismiss(animated: true)
            } else {
                restoreAfterPan()
            }
        default:
            break
        }
    }

    private func span(for drag: YKGalleryDismissDrag) -> CGFloat {
        max(1, drag.isVertical ? view.bounds.height : view.bounds.width)
    }

    private func restoreAfterPan() {
        UIView.animate(withDuration: 0.2) {
            self.collectionView.transform = .identity
            self.view.backgroundColor = .black
        }
    }

    // MARK: - Paging

    private func setPageZoomed(_ zoomed: Bool) {
        isPageZoomed = zoomed
        // A zoomed page pans itself. Paging off keeps the two drags from fighting.
        collectionView.isScrollEnabled = !zoomed
    }

    /// Only the page under the eye changes paging. A neighbour that renders ahead must not
    /// leave the pager switched off.
    private func pageZoomChanged(_ cell: YKGalleryPreviewCell) {
        guard collectionView.indexPath(for: cell)?.item == index else { return }
        setPageZoomed(cell.isZoomed)
    }

    private func pageChanged(to newIndex: Int) {
        guard newIndex != index, pages.indices.contains(newIndex) else { return }
        index = newIndex
        setPageZoomed(false)
        updateChrome()
        prefetchNeighbours()
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement,
                                   argument: YKRText("Page") + " \(newIndex + 1) / \(max(1, pages.count))")
        }
    }

    private func goToGalleryPage(_ target: Int) -> Bool {
        guard pages.indices.contains(target), target != index else { return false }
        collectionView.scrollToItem(at: IndexPath(item: target, section: 0),
                                      at: .centeredHorizontally,
                                      animated: !YKMotion.reduceMotion)
        pageChanged(to: target)
        return true
    }

    private func prefetchNeighbours() {
        let ids = [index - 1, index + 1].compactMap { offset -> YKReaderPageID? in
            pages[safeIndex: index + offset]
        }
        guard !ids.isEmpty else { return }
        pageSource.prefetch(ids, style: style)
    }
}

// MARK: - Gesture delegate

extension YKGalleryPreviewController: UIGestureRecognizerDelegate {
    /// The dismiss drag starts only when the pager cannot use the movement, so a normal page
    /// swipe never lifts the page and never shakes it.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan else { return true }
        if isPageZoomed { return false }
        // A slow drag starts with no velocity, so the axis is not known yet. At either end the
        // pager cannot turn that way, so the drag always starts and the direction check happens
        // on the first movement. A vertical drag never pages.
        if index == 0 || index == pages.count - 1 { return true }
        let velocity = pan.velocity(in: view)
        return abs(velocity.y) > abs(velocity.x)
    }

    /// The pager keeps its own pan. At an end it stays put while the preview follows the finger.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === pan || other === pan
    }
}

// MARK: - Collection view

extension YKGalleryPreviewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        pages.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: "page", for: indexPath) as! YKGalleryPreviewCell
        guard let id = pages[safeIndex: indexPath.item] else { return cell }
        cell.accessibilityLabel = YKRText("Page") + " \(indexPath.item + 1) / \(max(1, pages.count))"
        cell.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: YKRText("Next page")) { [weak self] _ in
                self?.goToGalleryPage(indexPath.item + 1) ?? false
            },
            UIAccessibilityCustomAction(name: YKRText("Previous page")) { [weak self] _ in
                self?.goToGalleryPage(indexPath.item - 1) ?? false
            },
        ]
        cell.onTap = { [weak self] in self?.toggleChrome() }
        cell.onZoomChanged = { [weak self, weak cell] _ in
            guard let self, let cell else { return }
            self.pageZoomChanged(cell)
        }
        cell.show(cached: pageSource.cachedImage(for: id), pageID: id)
        load(id, into: cell)
        return cell
    }

    /// One page into its cell, with the same rendered image the reader shows.
    private func load(_ id: YKReaderPageID, into cell: YKGalleryPreviewCell) {
        pageSource.loadImage(for: id, style: style) { [weak cell] result in
            guard let cell, cell.pageID == id else { return }
            switch result {
            case .success(let image):
                cell.show(image: image, pageID: id)
            case .failure:
                cell.showFailure()
            }
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        prefetchNeighbours()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView.bounds.width > 0 else { return }
        pageChanged(to: Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded()))
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        scrollViewDidEndDecelerating(scrollView)
    }
}

// MARK: - Cell

@MainActor
final class YKGalleryPreviewCell: UICollectionViewCell, UIScrollViewDelegate {
    var pageID: YKReaderPageID?

    var onTap: (() -> Void)?
    var onZoomChanged: ((Bool) -> Void)?

    /// True while the page is larger than its fit scale. The controller reads this, not the
    /// callback value, so a page that renders ahead cannot leave the pager switched off.
    var isZoomed: Bool { scrollView.zoomScale > minimumScale + 0.01 }

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let failureLabel = UILabel()
    private var imageSize: CGSize = .zero
    private var minimumScale: CGFloat = 1
    private var needsFit = false
    /// Set only by a pinch or a double tap. A plain layout fits the page again, so a reused cell
    /// can never come back zoomed and a neighbour never shows at the wrong scale.
    private var hasUserZoom = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityTraits = .image

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.delegate = self
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.maximumZoomScale = 3
        scrollView.panGestureRecognizer.isEnabled = false
        scrollView.disableOverscroll()
        contentView.addSubview(scrollView)

        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = false
        scrollView.addSubview(imageView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
        spinner.hidesWhenStopped = true
        contentView.addSubview(spinner)

        failureLabel.translatesAutoresizingMaskIntoConstraints = false
        failureLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        failureLabel.font = YKFont.caption()
        failureLabel.numberOfLines = 0
        failureLabel.textAlignment = .center
        failureLabel.isHidden = true
        failureLabel.accessibilityLabel = YKRText("Page failed to load")
        contentView.addSubview(failureLabel)

        let single = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        let double = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        contentView.addGestureRecognizer(single)
        contentView.addGestureRecognizer(double)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: contentView.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            spinner.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            failureLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            failureLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            failureLabel.leadingAnchor.constraint(
                greaterThanOrEqualTo: contentView.leadingAnchor, constant: 24)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutImage()
    }

    func show(cached image: UIImage?, pageID: YKReaderPageID) {
        self.pageID = pageID
        failureLabel.isHidden = true
        if let image {
            show(image: image, pageID: pageID)
        } else {
            imageView.image = nil
            imageSize = .zero
            spinner.startAnimating()
        }
    }

    func show(image: UIImage, pageID: YKReaderPageID) {
        self.pageID = pageID
        // Fade in only from blank (item 2): a loaded image replacing the cached one must not blink.
        let wasBlank = imageView.image == nil
        imageView.image = image
        imageSize = image.size
        needsFit = true
        failureLabel.isHidden = true
        spinner.stopAnimating()
        accessibilityValue = nil
        setNeedsLayout()
        layoutIfNeeded()
        if wasBlank, !YKMotion.reduceMotion {
            imageView.alpha = 0
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.curveEaseOut]) {
                self.imageView.alpha = 1
            }
        } else {
            imageView.alpha = 1
        }
    }

    func showFailure() {
        imageView.image = nil
        imageSize = .zero
        spinner.stopAnimating()
        failureLabel.text = YKRText("The page did not load. Close and try again.")
        failureLabel.isHidden = false
        accessibilityValue = failureLabel.text
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        pageID = nil
        accessibilityValue = nil
        imageView.image = nil
        imageSize = .zero
        needsFit = false
        hasUserZoom = false
        failureLabel.isHidden = true
        imageView.alpha = 1
        spinner.stopAnimating()
        scrollView.setZoomScale(1, animated: false)
        scrollView.contentInset = .zero
    }

    // MARK: - Zoom

    private func layoutImage() {
        let bounds = contentView.bounds
        guard imageSize.width > 0, imageSize.height > 0,
              bounds.width > 1, bounds.height > 1 else { return }
        // No manual scrollView.frame: it is pinned to all edges by constraints, and fighting
        // Auto Layout from layoutSubviews resets the frame the constraints just set.
        imageView.frame = CGRect(origin: .zero, size: imageSize)
        scrollView.contentSize = imageSize
        let fit = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        minimumScale = fit
        scrollView.minimumZoomScale = fit
        scrollView.maximumZoomScale = max(fit * 3, fit + 0.001)
        if needsFit || !hasUserZoom {
            needsFit = false
            scrollView.zoomScale = fit
        } else {
            scrollView.zoomScale = min(max(scrollView.zoomScale, fit), scrollView.maximumZoomScale)
        }
        centerImage()
        scrollView.panGestureRecognizer.isEnabled = isZoomed
    }

    /// A fitted page sits in the middle of the letterbox, the same as the reader.
    private func centerImage() {
        let scaled = CGSize(width: imageSize.width * scrollView.zoomScale,
                            height: imageSize.height * scrollView.zoomScale)
        let insets = YKReaderPageCentering.insets(content: scaled, bounds: scrollView.bounds.size)
        scrollView.contentInset = UIEdgeInsets(top: insets.vertical, left: insets.horizontal,
                                               bottom: insets.vertical, right: insets.horizontal)
        var offset = scrollView.contentOffset
        if insets.horizontal > 0 { offset.x = -insets.horizontal }
        if insets.vertical > 0 { offset.y = -insets.vertical }
        scrollView.contentOffset = offset
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        hasUserZoom = isZoomed
        centerImage()
        scrollView.panGestureRecognizer.isEnabled = isZoomed
        onZoomChanged?(isZoomed)
    }

    @objc private func handleSingleTap() {
        onTap?()
    }

    /// Double tap zooms to twice the fit scale on the tapped point, and back. Same gesture as
    /// the reading modes.
    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard imageSize != .zero else { return }
        let zoomIn = !isZoomed
        let target = zoomIn ? min(minimumScale * 2, scrollView.maximumZoomScale) : minimumScale
        let point = gesture.location(in: imageView)
        let scaled = CGSize(width: imageSize.width * target, height: imageSize.height * target)
        var offset = scrollView.contentOffset
        if zoomIn {
            offset.x = min(max(0, point.x * target - scrollView.bounds.width / 2),
                           max(0, scaled.width - scrollView.bounds.width))
            offset.y = min(max(0, point.y * target - scrollView.bounds.height / 2),
                           max(0, scaled.height - scrollView.bounds.height))
        }
        let duration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.25
        UIView.animate(withDuration: duration) {
            self.scrollView.zoomScale = target
            if zoomIn {
                self.scrollView.contentOffset = offset
            } else {
                // Zooming out to fit: the legal offset is the centered `-inset` for the fit
                // scale, set here rather than racing scrollViewDidZoom→centerImage.
                let fit = YKReaderPageCentering.insets(content: scaled, bounds: self.scrollView.bounds.size)
                self.scrollView.contentOffset = CGPoint(x: -fit.horizontal, y: -fit.vertical)
            }
        }
        scrollView.panGestureRecognizer.isEnabled = target > minimumScale + 0.01
        onZoomChanged?(target > minimumScale + 0.01)
    }
}
