import UIKit

/// One row of the long strip. It never zooms by itself; the strip owns pinch and double tap.
final class YKReaderStripPageView: UIView {
    private let imageView = UIImageView()
    private var tileViews: [UIImageView] = []
    private var tileRects: [CGRect] = []
    private var totalSize: CGSize = .zero
    var onImageSize: ((CGSize) -> Void)?
    private let animation = YKReaderAnimation()
    private var animationURL: URL?
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let errorCard = YKReaderErrorCardView()
    private var retryHandler: (() -> Void)?

    private(set) var pageID: YKReaderPageID?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)

        spinner.color = .white
        spinner.hidesWhenStopped = true
        addSubview(spinner)

        errorCard.isHidden = true
        addSubview(errorCard)
        NSLayoutConstraint.activate([
            errorCard.centerXAnchor.constraint(equalTo: centerXAnchor),
            errorCard.centerYAnchor.constraint(equalTo: centerYAnchor),
            errorCard.leadingAnchor.constraint(equalTo: leadingAnchor),
            errorCard.trailingAnchor.constraint(equalTo: trailingAnchor),
            errorCard.topAnchor.constraint(equalTo: topAnchor),
            errorCard.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if tileViews.isEmpty {
            imageView.frame = bounds
        } else if totalSize.width > 0 {
            let scale = bounds.width / totalSize.width
            for (index, tile) in tileViews.enumerated() {
                // Rects are in point space from the tiling; never re-derive them from a pixel
                // constant, or scale ≠ 1 pages stack at the wrong offsets.
                let rect = tileRects[safeIndex: index] ?? .zero
                tile.frame = CGRect(x: rect.minX * scale, y: rect.minY * scale,
                                    width: rect.width * scale, height: rect.height * scale)
            }
        }
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    func showLoading() {
        stopAnimation()
        clearTiles()
        spinner.startAnimating()
        errorCard.isHidden = true
    }

    func assign(_ id: YKReaderPageID) {
        pageID = id
    }

    func show(image: UIImage, pageID: YKReaderPageID, animationURL: URL? = nil) {
        self.pageID = pageID
        stopAnimation()
        self.animationURL = animationURL
        clearTiles()
        totalSize = image.size
        let sliced = YKReaderImageTiling.tiles(image)
        // Still pages fade in (item 2); animated pages never fade per frame.
        let isAnimatedPage = animationURL.map { YKReaderAnimation.isAnimatable(url: $0) } ?? false
        let shouldFade = !isAnimatedPage && !YKMotion.reduceMotion
        if shouldFade { imageView.alpha = 0 }
        if sliced.count > 1 {
            imageView.image = nil
            for (slice, rect) in sliced {
                let view = UIImageView(image: slice)
                view.contentMode = .scaleToFill
                view.clipsToBounds = true
                view.isAccessibilityElement = false
                view.alpha = shouldFade ? 0 : 1
                // Below the spinner and error card added in init, so a tile
                // never covers the status views.
                insertSubview(view, belowSubview: spinner)
                tileViews.append(view)
                tileRects.append(rect)
            }
        } else {
            imageView.image = image
        }
        spinner.stopAnimating()
        errorCard.isHidden = true
        if shouldFade {
            UIView.animate(withDuration: YKMotion.quick, delay: 0, options: [.curveEaseOut]) {
                self.imageView.alpha = 1
                self.tileViews.forEach { $0.alpha = 1 }
            }
        }
        setNeedsLayout()
        onImageSize?(totalSize)
        startAnimationIfNeeded()
    }

    private func clearTiles() {
        for tile in tileViews { tile.removeFromSuperview() }
        tileViews.removeAll()
        tileRects.removeAll()
        totalSize = .zero
        imageView.image = nil
    }

    func showError(_ message: String, retry: @escaping () -> Void,
                   openPage: (() -> Void)? = nil) {
        stopAnimation()
        clearTiles()
        spinner.stopAnimating()
        errorCard.isHidden = false
        // A video-only post answers with an HTML page; only opening it is useful.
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

    private var openPageHandler: (() -> Void)?

    func prepareForReuse() {
        pageID = nil
        stopAnimation()
        clearTiles()
        retryHandler = nil
        spinner.stopAnimating()
        errorCard.isHidden = true
        imageView.alpha = 1
    }

    @objc private func retryTapped() {
        if let openPageHandler {
            openPageHandler()
        } else {
            retryHandler?()
        }
    }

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
        animation.start(url: url) { [weak self] frame in
            guard let self else { return }
            let image = UIImage(cgImage: frame, scale: 1, orientation: .up)
            self.imageView.image = image
            if let first = self.tileViews.first {
                first.image = image
            }
        }
    }

    private func stopAnimation() {
        animation.stop()
    }
}

/// Long strip reader. Continuous mode butts pages together; continuous vertical adds gaps.
/// Pinch zoom is the platform scroll view zoom, so pan limits and bounce are the system's.
@MainActor
final class YKReaderStripView: UIView, UIScrollViewDelegate {
    weak var dataSource: YKReaderViewerDataSource?
    weak var delegate: YKReaderViewerDelegate?

    /// Gallery mode draws no chapter gap: the next chapter's pages follow the last page directly.
    var compactTransitions = false {
        didSet { if compactTransitions != oldValue { setNeedsLayout() } }
    }

    /// Gallery mode packs the pages into a masonry grid with this many columns. 1 is the strip.
    var gridColumns = 1 {
        didSet { if gridColumns != oldValue { setNeedsLayout() } }
    }

    /// The space the reader bars cover while visible. The grid keeps that much room at both ends,
    /// so a bar never hides the first or the last page.
    var chromeInsets: UIEdgeInsets = .zero {
        didSet {
            guard chromeInsets != oldValue else { return }
            // The inset moves the offset, and that fires a scroll event. It must not report as a
            // user scroll, or the chrome toggles and the inset changes again, forever.
            applyingInsets = true
            setNeedsLayout()
            // A nested layoutIfNeeded here re-enters the parent's layout pass and hangs the app.
            DispatchQueue.main.async { [weak self] in self?.applyingInsets = false }
        }
    }

    private var applyingInsets = false

    private var isGrid: Bool { gridColumns > 1 }

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private var rows: [Int: UIView] = [:]
    private var frames: [Int: CGRect] = [:]
    /// Stable gallery slots. A page keeps its cell for the whole session.
    private var gridPlacement: [YKReaderPageID: CGRect] = [:]
    /// Placements made before the page's natural size was known (assumed ratio). These are the
    /// only slots a late size may replace; settled slots never move.
    private var gridAssumedRatioIDs: Set<YKReaderPageID> = []
    private var gridColumnHeights: [CGFloat] = []
    private var gridWidth: CGFloat = 0
    private var gridColumnsPlaced = 0
    private var currentIndex = 0
    private var lastBoundsSize: CGSize = .zero
    private var anchor: (index: Int, fraction: CGFloat)?
    private var lastOffsetY: CGFloat = 0
    private var scrollAccumulator: CGFloat = 0
    private var scrollLink: CADisplayLink?
    private var scrollSpeed: CGFloat = 0
    private var lastScrollTick: CFTimeInterval = 0
    private var holdStartY: CGFloat = 0

    /// Base speed of a held finger or a held space bar, in points per second.
    static let holdScrollSpeed: CGFloat = 240
    private static let holdScrollFloor: CGFloat = -400
    private static let holdScrollCeiling: CGFloat = 1600

    override init(frame: CGRect) {
        super.init(frame: frame)
        scrollView.delegate = self
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.disableOverscroll()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 3
        addSubview(scrollView)
        scrollView.addSubview(contentView)

        let double = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
        double.isEnabled = false
        doubleTapRecognizer = double

        let single = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        single.require(toFail: double)
        addGestureRecognizer(single)

        let long = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        long.minimumPressDuration = 0.4
        addGestureRecognizer(long)
        longPressRecognizer = long

        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var doubleTapRecognizer: UITapGestureRecognizer?
    private var longPressRecognizer: UILongPressGestureRecognizer?
    private var items: [YKReaderItem] { dataSource?.viewerItems ?? [] }
    private var settings: YKReaderSettings { dataSource?.viewerSettings ?? YKReaderSettings() }
    private var isZoomed: Bool { scrollView.zoomScale > scrollView.minimumZoomScale + 0.01 }

    var currentItemIndex: Int { currentIndex }
    var currentItem: YKReaderItem? { items[safeIndex: currentIndex] }

    /// The gallery cell under a point. `frames` are in content coordinates. A content point
    /// displays at `content * zoom - offset` (the inset only widens the legal offset range:
    /// at rest the offset is `-inset`), so converting back adds the offset alone. Adding the
    /// inset here as well shifted taps a bar-height down the grid while the chrome reserved
    /// space, and the tap opened a neighbouring chapter's page.
    private func gridItemIndex(at point: CGPoint) -> Int? {
        let zoom = max(scrollView.zoomScale, 0.001)
        let content = CGPoint(
            x: (point.x + scrollView.contentOffset.x) / zoom,
            y: (point.y + scrollView.contentOffset.y) / zoom)
        for (index, frame) in frames where frame.width > 0 && frame.contains(content) {
            return index
        }
        return nil
    }

    private var sidePadding: CGFloat {
        // The grid sits flush, like the iOS Photos grid; the strip keeps the webtoon padding.
        isGrid ? 2 : bounds.width * CGFloat(settings.webtoonSidePadding) / 100
    }

    private var contentWidth: CGFloat {
        max(1, bounds.width - sidePadding * 2)
    }

    private func rowGap() -> CGFloat {
        settings.mode.insertsStripGaps ? 8 : 0
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let sizeChanged = abs(bounds.width - lastBoundsSize.width) > 0.5
            || abs(bounds.height - lastBoundsSize.height) > 0.5
        if sizeChanged, lastBoundsSize != .zero {
            captureAnchor()
        }
        lastBoundsSize = bounds.size
        scrollView.frame = bounds
        let padding = sidePadding
        let reserved = isGrid ? chromeInsets : .zero
        scrollView.contentInset = UIEdgeInsets(
            top: reserved.top, left: padding, bottom: reserved.bottom, right: padding)
        scrollView.minimumZoomScale = settings.webtoonDisableZoomOut ? 1 : 0.5
        scrollView.maximumZoomScale = settings.limitZoom ? 3 : YoushikiPolicy.maximumZoomScale
        scrollView.pinchGestureRecognizer?.isEnabled = settings.pinchZoom && !isGrid
        scrollView.scrollsToTop = settings.statusBarTapTop
        // The gallery grid is a page picker, not a zoom surface: a double tap stays a tap pair.
        doubleTapRecognizer?.isEnabled = settings.webtoonDoubleTapZoom && !isGrid
        // Hold to scroll reads vertical travel, so the press must survive any movement.
        longPressRecognizer?.allowableMovement = settings.holdToScroll ? .greatestFiniteMagnitude : 10
        layoutContent()
        if let anchor {
            restore(anchor)
            self.anchor = nil
        }
        materialize()
    }

    private func layoutContent() {
        if isGrid {
            layoutGrid()
            return
        }
        let width = contentWidth
        var y: CGFloat = 0
        var result: [Int: CGRect] = [:]
        result.reserveCapacity(items.count)
        for (index, item) in items.enumerated() {
            if index > 0 { y += rowGap() }
            let height: CGFloat
            switch item {
            case .page(let id):
                if let natural = dataSource?.viewerNaturalSize(id), natural.width > 0, natural.height > 0 {
                    height = width * natural.height / natural.width
                } else {
                    height = width * 1.4
                }
            case .transition:
                height = compactTransitions ? 0 : 160
            }
            result[index] = CGRect(x: 0, y: y, width: width, height: height)
            y += height
        }
        frames = result
        contentView.frame = CGRect(x: 0, y: 0, width: width, height: max(y, bounds.height))
        scrollView.contentSize = contentView.frame.size
    }

    /// Gallery mode: three columns, each cell keeps the page's own aspect ratio, packed to the
    /// shortest column. No chapter separator takes a cell.
    ///
    /// A page keeps the slot it was first given. A neighbour chapter arriving or a chrome change
    /// no longer re-packs the columns and moves the cell under the finger. The one exception: a
    /// slot placed with an assumed ratio before its natural size was known is replaced (with
    /// everything placed after it) once the real size lands, instead of freezing a wrong-height
    /// black cell for the session.
    private func layoutGrid() {
        let columns = max(1, gridColumns)
        let gap: CGFloat = 2
        // Inset-adjusted width: the scroll inset adds the side padding on both sides, so laying
        // out at full bounds width clips/overflows the last column.
        let width = max(1, contentWidth)
        let cellWidth = (width - gap * CGFloat(columns - 1)).rounded(.down) / CGFloat(columns)
        if gridPlacement.isEmpty || gridWidth != width || gridColumnsPlaced != columns {
            gridPlacement = [:]
            gridAssumedRatioIDs = []
            gridColumnHeights = [CGFloat](repeating: 0, count: columns)
            gridWidth = width
            gridColumnsPlaced = columns
        }
        // Replace from the first assumed slot whose real size has arrived, or from the first
        // page that appears *before* already-placed pages (a neighbour chapter prepended by
        // a rebuild). Placing a prepended page into the still-empty columns while the old
        // rects stayed put overlapped the two chapters' cells: hit tests and the current
        // page then picked between overlapping frames at random. Replacing the suffix from
        // the prepend point re-packs once, above the finger, instead of corrupting the grid.
        let assumedFrom = items.firstIndex { item in
            guard let id = item.pageID, gridAssumedRatioIDs.contains(id) else { return false }
            let natural = dataSource?.viewerNaturalSize(id)
            return natural != nil && (natural?.width ?? 0) > 0 && (natural?.height ?? 0) > 0
        }
        var prependFrom: Int?
        var placedAfter = false
        for index in items.indices.reversed() {
            guard let id = items[index].pageID else { continue }
            if gridPlacement[id] != nil {
                placedAfter = true
            } else if placedAfter {
                prependFrom = index
            }
        }
        let replaceFrom = [assumedFrom, prependFrom].compactMap { $0 }.min()
        if let replaceFrom {
            let keep = Set(items[..<replaceFrom].compactMap(\.pageID))
            gridPlacement = gridPlacement.filter { keep.contains($0.key) }
            gridAssumedRatioIDs.formIntersection(keep)
            gridColumnHeights = [CGFloat](repeating: 0, count: columns)
            for item in items[..<replaceFrom] {
                guard let id = item.pageID, let rect = gridPlacement[id] else { continue }
                let column = min(columns - 1, max(0, Int((rect.minX / (cellWidth + gap)).rounded())))
                gridColumnHeights[column] = max(gridColumnHeights[column], rect.maxY + gap)
            }
        }
        var result: [Int: CGRect] = [:]
        result.reserveCapacity(items.count)
        var bottom = gridColumnHeights.max() ?? 0
        for (index, item) in items.enumerated() {
            guard case .page(let id) = item else {
                result[index] = CGRect(x: 0, y: 0, width: 0, height: 0)
                continue
            }
            if let placed = gridPlacement[id] {
                result[index] = placed
                bottom = max(bottom, placed.maxY)
                continue
            }
            let ratio: CGFloat
            if let natural = dataSource?.viewerNaturalSize(id), natural.width > 0, natural.height > 0 {
                ratio = natural.height / natural.width
            } else {
                ratio = 1.4
                gridAssumedRatioIDs.insert(id)
            }
            let column = gridColumnHeights.indices.min { gridColumnHeights[$0] < gridColumnHeights[$1] } ?? 0
            let x = CGFloat(column) * (cellWidth + gap)
            let height = max(1, (cellWidth * ratio).rounded())
            let rect = CGRect(x: x, y: gridColumnHeights[column], width: cellWidth, height: height)
            gridPlacement[id] = rect
            gridColumnHeights[column] += height + gap
            result[index] = rect
            bottom = max(bottom, rect.maxY)
        }
        frames = result
        let total = max(bottom, bounds.height - chromeInsets.top - chromeInsets.bottom)
        contentView.frame = CGRect(x: 0, y: 0, width: width, height: total)
        scrollView.contentSize = CGSize(width: width, height: total)
    }

    private func restore(_ anchor: (index: Int, fraction: CGFloat)) {
        guard items.indices.contains(anchor.index) else { return }
        layoutContent()
        let rowFrame = rowFrame(for: anchor.index)
        // Same target as show(pageID:): the row's top sits one top-inset below the frame top,
        // so the offset is `row - inset`, clamped to the legal range. Restoring to the bare
        // row top (and never below 0) put the row a bar-height too high, past the content
        // end when the frames had just shrunk.
        let insetTop = scrollView.contentInset.top
        let target = rowFrame.map { ($0.minY + $0.height * anchor.fraction) * scrollView.zoomScale - insetTop } ?? -insetTop
        let maximum = max(-insetTop,
                          scrollView.contentSize.height * scrollView.zoomScale - bounds.height
                              + scrollView.contentInset.bottom)
        scrollView.setContentOffset(
            CGPoint(x: scrollView.contentOffset.x, y: min(maximum, max(-insetTop, target))),
            animated: false)
        lastOffsetY = scrollView.contentOffset.y
    }

    private func rowFrame(for index: Int) -> CGRect? {
        frames[index]
    }

    private func captureAnchor() {
        guard items.indices.contains(currentIndex) else { return }
        if let frame = rowFrame(for: currentIndex), frame.height > 0 {
            let fraction = min(1, max(0, (scrollView.contentOffset.y / scrollView.zoomScale - frame.minY) / frame.height))
            anchor = (currentIndex, fraction)
        } else {
            anchor = (currentIndex, 0)
        }
    }

    private func visibleContentRect() -> CGRect {
        // Display transform inverse (see gridItemIndex): the content point at the frame's
        // top-left is the offset itself. The content inset moves the legal offset range, not
        // the mapping, so it must not enter here; adding it reported a page a bar-height
        // below the one on screen whenever the gallery bars reserved space.
        CGRect(
            x: scrollView.contentOffset.x / scrollView.zoomScale,
            y: scrollView.contentOffset.y / scrollView.zoomScale,
            width: bounds.width / scrollView.zoomScale,
            height: bounds.height / scrollView.zoomScale
        )
    }

    private func materialize() {
        let visible = visibleContentRect()
        let padded = visible.insetBy(dx: 0, dy: -visible.height)
        var needed: Set<Int> = []
        for index in items.indices {
            guard let frame = rowFrame(for: index) else { continue }
            if frame.intersects(padded) {
                needed.insert(index)
            }
        }

        for (index, view) in rows where !needed.contains(index) {
            if let page = view as? YKReaderStripPageView, let id = page.pageID {
                dataSource?.viewerReleasePage(id)
            }
            view.removeFromSuperview()
            rows[index] = nil
        }

        for index in needed.sorted() {
            if rows[index] == nil {
                guard let view = makeRow(index) else { continue }
                rows[index] = view
                contentView.addSubview(view)
            }
            if let frame = rowFrame(for: index) {
                rows[index]?.frame = frame
            }
        }
    }

    private func makeRow(_ index: Int) -> UIView? {
        guard items.indices.contains(index) else { return nil }
        switch items[index] {
        case .page(let id):
            let page = dataSource?.viewerStripPageView(for: id) ?? YKReaderStripPageView()
            page.assign(id)
            page.onImageSize = { [weak self] size in
                guard let self, size != .zero else { return }
                self.delegate?.viewerPageDidLoad(id, size: size)
                // Settled grid slots never move, but a slot placed with an assumed ratio must
                // be re-laid-out once its real size lands (layoutGrid replaces it).
                if self.isGrid {
                    self.setNeedsLayout()
                    return
                }
                self.captureAnchor()
                self.setNeedsLayout()
            }
            return page
        case .transition(let transition):
            return dataSource?.viewerTransitionView(for: transition)
        }
    }

    // MARK: - Scrolling

    func reload(keeping pageID: YKReaderPageID?) {
        // A rebuilt feed may have grown a new neighbour at either end: allow one fresh
        // edge request per rebuild instead of latching the first request for the session.
        requestedForward = false
        requestedBackward = false
        if let pageID, let index = YKReaderFeed.index(of: pageID, in: items) {
            currentIndex = index
            anchor = (index, 0)
        }
        // No nested layout here: the reload may land during the parent's layout pass.
        setNeedsLayout()
        if let item = items[safeIndex: currentIndex] {
            delegate?.viewerDidDisplay(item, index: currentIndex, forward: true)
        }
    }

    func show(pageID: YKReaderPageID) {
        guard let index = YKReaderFeed.index(of: pageID, in: items) else { return }
        currentIndex = index
        if let frame = rowFrame(for: index) {
            // The top inset already lifts the first row below the bar, so the target keeps it.
            let y = max(-scrollView.contentInset.top,
                        frame.minY * scrollView.zoomScale - scrollView.contentInset.top)
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: false)
        } else {
            // No layout yet (the reader shows the resumed page straight after installing the
            // strip): anchor it so the first layout scrolls there instead of opening on the
            // previous chapter's first row.
            anchor = (index, 0)
        }
        materialize()
    }

    func scrollPage(_ direction: Int) {
        let distance = bounds.height * (3 / 4)
        let maximum = max(0, scrollView.contentSize.height - bounds.height + scrollView.contentInset.bottom)
        let target = min(max(0, scrollView.contentOffset.y + CGFloat(direction) * distance), maximum)
        if settings.pageAnimation {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: target), animated: true)
        } else {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: target), animated: false)
        }
    }

    func releaseAll() {
        stopAutoScroll()
        for (_, view) in rows {
            if let page = view as? YKReaderStripPageView, let id = page.pageID {
                dataSource?.viewerReleasePage(id)
            }
            view.removeFromSuperview()
        }
        rows.removeAll()
    }

    func applyScaleType() {
        setNeedsLayout()
    }

    var hasZoom: Bool { isZoomed }

    // MARK: - Gestures

    private func topItemIndex() -> Int? {
        let visible = visibleContentRect()
        if isGrid {
            // The current page is the one under the visible top edge, not merely the frame
            // whose top is nearest it: in a masonry grid several chapters' columns share a
            // similar top, and nearest-top adopted a neighbouring chapter (progress, counter
            // and chapter arrows then named the wrong chapter).
            let probe = CGPoint(x: visible.midX, y: visible.minY + 1)
            for index in items.indices {
                guard let frame = rowFrame(for: index), frame.width > 0, frame.contains(probe) else { continue }
                return index
            }
        }
        var best: (index: Int, distance: CGFloat)?
        for index in items.indices {
            guard let frame = rowFrame(for: index) else { continue }
            if frame.maxY < visible.minY { continue }
            let distance = abs(frame.minY - visible.minY)
            guard frame.height > 0 else { continue }
            if best == nil || distance < best!.distance {
                best = (index, distance)
            }
            if !isGrid, frame.minY > visible.maxY { break }
        }
        return best?.index
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: self)
        if isGrid {
            // A thumb in the grid opens that page fullscreen. Tap zones do not apply here.
            guard let index = gridItemIndex(at: point), items.indices.contains(index),
                  let page = items[index].pageID else { return }
            delegate?.viewerDidOpenPreview(page)
            return
        }
        let index = topItemIndex() ?? currentIndex
        guard items.indices.contains(index) else { return }
        guard bounds.width > 0, bounds.height > 0 else { return }
        let normalized = CGPoint(x: point.x / bounds.width, y: point.y / bounds.height)
        let region = YKReaderTapZones.action(
            at: normalized,
            layout: settings.activeTapLayout,
            invert: settings.activeTapInvert,
            mode: settings.mode
        )
        delegate?.viewerDidRequest(region, item: items[index])
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard settings.webtoonDoubleTapZoom, !isGrid else { return }
        let point = gesture.location(in: contentView)
        let width = bounds.width / 2
        let height = bounds.height / 2
        guard scrollView.zoomScale <= scrollView.minimumZoomScale + 0.01 else {
            // Zoom out around the tap. A plain setZoomScale keeps the old offset and lands on the top.
            let target = scrollView.minimumZoomScale
            let rect = CGRect(
                x: point.x * target - bounds.width / 2,
                y: point.y * target - bounds.height / 2,
                width: bounds.width,
                height: bounds.height
            )
            scrollView.zoom(to: rect, animated: true)
            return
        }
        let rect = CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height)
        scrollView.zoom(to: rect, animated: true)
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        if settings.holdToScroll {
            handleHoldToScroll(gesture)
            return
        }
        guard gesture.state == .began else { return }
        let index = topItemIndex() ?? currentIndex
        guard items.indices.contains(index) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let point = gesture.location(in: self)
        delegate?.viewerDidLongPress(
            items[index], at: CGPoint(x: point.x / bounds.width, y: point.y / bounds.height))
    }

    /// A held finger scrolls. Moving it up or down changes the speed. Release stops.
    /// While `holdToScroll` is on this recognizer never opens the page action menu.
    private func handleHoldToScroll(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            holdStartY = gesture.location(in: self).y
            // The driver owns the offset while the finger is down.
            scrollView.panGestureRecognizer.isEnabled = false
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            startAutoScroll(pointsPerSecond: Self.holdScrollSpeed)
        case .changed:
            let travel = gesture.location(in: self).y - holdStartY
            setAutoScrollSpeed(
                min(Self.holdScrollCeiling, max(Self.holdScrollFloor, Self.holdScrollSpeed - travel * 6))
            )
        default:
            scrollView.panGestureRecognizer.isEnabled = true
            if settings.autoScroll {
                // The menu auto scroll was on before the hold. Start it again at the saved pace.
                startAutoScroll(pointsPerSecond: settings.autoScrollPointsPerSecond)
            } else {
                stopAutoScroll()
            }
        }
    }

    // MARK: - Auto scroll

    /// Moves the strip at `pointsPerSecond`. A negative value moves up. The hold gesture,
    /// the held space bar and the menu entry share this one driver.
    func startAutoScroll(pointsPerSecond: CGFloat) {
        scrollSpeed = pointsPerSecond
        guard scrollLink == nil else { return }
        lastScrollTick = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(stepAutoScroll))
        link.add(to: .main, forMode: .common)
        scrollLink = link
    }

    func setAutoScrollSpeed(_ pointsPerSecond: CGFloat) {
        scrollSpeed = pointsPerSecond
    }

    func stopAutoScroll() {
        scrollLink?.invalidate()
        scrollLink = nil
        scrollSpeed = 0
    }

    @objc private func stepAutoScroll(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let elapsed = min(0.1, max(0, now - lastScrollTick))
        lastScrollTick = now
        guard abs(scrollSpeed) > 0.5 else { return }
        let maximum = max(0, scrollView.contentSize.height * scrollView.zoomScale - scrollView.bounds.height)
        guard maximum > 0 else { return }
        let current = scrollView.contentOffset.y
        let next = min(max(0, current + scrollSpeed * CGFloat(elapsed)), maximum)
        guard abs(next - current) > 0.01 else {
            // Either end of the strip. Stop and let the menu clear its state.
            stopAutoScroll()
            delegate?.viewerDidStopAutoScroll()
            return
        }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: next), animated: false)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stopAutoScroll() }
    }

    // MARK: - UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        contentView
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !applyingInsets else { return }
        guard let index = topItemIndex(), items.indices.contains(index) else { return }
        if index != currentIndex {
            let forward = index > currentIndex
            currentIndex = index
            if let item = items[safeIndex: index] {
                delegate?.viewerDidDisplay(item, index: index, forward: forward)
            }
        }
        materialize()
        // Gallery: ask for the neighbour as soon as an end is near, so the scroll can continue.
        if isGrid { requestNeighbourAtEdge() }
        let delta = scrollView.contentOffset.y - lastOffsetY
        lastOffsetY = scrollView.contentOffset.y
        scrollAccumulator += delta
        if abs(scrollAccumulator) > CGFloat(settings.hideThreshold.rawValue) {
            delegate?.viewerDidScroll(by: scrollAccumulator)
            scrollAccumulator = 0
        }
    }

    /// Asks for the next or the previous chapter once, when the grid is within a screen of an end.
    private var requestedForward = false
    private var requestedBackward = false

    private func requestNeighbourAtEdge() {
        let offset = scrollView.contentOffset.y
        let height = scrollView.bounds.height
        let maximum = max(0, scrollView.contentSize.height - height + scrollView.contentInset.bottom)
        if offset >= maximum - height, !requestedForward {
            requestedForward = true
            delegate?.viewerNeedsChapter(forward: true)
        }
        if offset <= height * 0.5, !requestedBackward {
            requestedBackward = true
            delegate?.viewerNeedsChapter(forward: false)
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        materialize()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        delegate?.viewerDidChangeZoom(isZoomed)
        materialize()
    }
}
