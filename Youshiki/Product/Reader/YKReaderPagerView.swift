import UIKit

/// Calls from a viewer to the reader controller.
@MainActor
protocol YKReaderViewerDelegate: AnyObject {
    func viewerDidDisplay(_ item: YKReaderItem, index: Int, forward: Bool)
    func viewerDidRequest(_ region: YKReaderNavRegion, item: YKReaderItem)
    /// The gallery grid was tapped: open this page in the fullscreen preview.
    func viewerDidOpenPreview(_ page: YKReaderPageID)
    func viewerDidLongPress(_ item: YKReaderItem, at point: CGPoint)
    func viewerDidActivate(_ transition: YKReaderTransition)
    func viewerDidChangeZoom(_ isZoomed: Bool)
    func viewerPageDidLoad(_ id: YKReaderPageID, size: CGSize)
    func viewerDidScroll(by delta: CGFloat)
    /// The strip stopped its own auto scroll at either end.
    func viewerDidStopAutoScroll()
    /// Gallery mode: the grid reached an end, so this neighbour's page list is wanted now.
    func viewerNeedsChapter(forward: Bool)
}

/// Content the viewer asks the controller for.
@MainActor
protocol YKReaderViewerDataSource: AnyObject {
    var viewerItems: [YKReaderItem] { get }
    var viewerSettings: YKReaderSettings { get }
    func viewerPageView(for id: YKReaderPageID) -> YKReaderPageView
    func viewerStripPageView(for id: YKReaderPageID) -> YKReaderStripPageView
    func viewerTransitionView(for transition: YKReaderTransition) -> YKReaderTransitionView
    func viewerNaturalSize(_ id: YKReaderPageID) -> CGSize?
    func viewerReleasePage(_ id: YKReaderPageID)
}

/// Horizontal and vertical paged reader. Right to left reverses display slots, so the next page
/// sits to the left exactly as in Mihon's R2LPagerViewer.
@MainActor
final class YKReaderPagerView: UIView, UIScrollViewDelegate {
    weak var dataSource: YKReaderViewerDataSource?
    weak var delegate: YKReaderViewerDelegate?

    /// One pager slot. A double spread holds two pages side by side.
    private struct Spread {
        let first: Int
        let second: Int?
    }

    private let scrollView = UIScrollView()
    private var views: [Int: UIView] = [:]
    private var spreads: [Spread] = []
    private var usesDoublePage = false
    private var currentIndex = 0
    private var lastReportedIndex = -1
    private var lastAxisLength: CGFloat = 0
    private var isRestoringLayout = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.disableOverscroll()
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        scrollView.isDirectionalLockEnabled = true
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var items: [YKReaderItem] { dataSource?.viewerItems ?? [] }
    private var settings: YKReaderSettings { dataSource?.viewerSettings ?? YKReaderSettings() }
    private var isVertical: Bool { settings.mode.isVerticalPager }
    private var isRightToLeft: Bool { settings.mode.isRightToLeft }
    private var axisLength: CGFloat { isVertical ? max(1, bounds.height) : max(1, bounds.width) }

    /// A double spread needs a landscape page area: two pages side by side keep a portrait shape.
    private func resolvedDoublePage() -> Bool {
        guard !isVertical else { return false }
        switch settings.pageLayout {
        case .singlePage: return false
        case .doublePage: return true
        case .automatic: return bounds.width > bounds.height
        }
    }

    /// Pairs whole pages of one chapter. A split half keeps its own slot, so the split stays intact.
    private func rebuildSpreads() {
        spreads.removeAll(keepingCapacity: true)
        var index = 0
        while index < items.count {
            if usesDoublePage,
               let first = items[index].pageID, first.half == 0,
               index + 1 < items.count,
               let second = items[index + 1].pageID, second.half == 0,
               second.chapterID == first.chapterID {
                spreads.append(Spread(first: index, second: index + 1))
                index += 2
            } else {
                spreads.append(Spread(first: index, second: nil))
                index += 1
            }
        }
    }

    private var spreadItemCount: Int {
        spreads.reduce(0) { $0 + ($1.second == nil ? 1 : 2) }
    }

    private func spreadIndex(forItem index: Int) -> Int {
        spreads.firstIndex { $0.first == index || $0.second == index } ?? 0
    }

    private func position(forSpread index: Int) -> Int {
        YKReaderPagerSlot.slot(itemIndex: index, count: spreads.count, rightToLeft: isRightToLeft)
    }

    private func spread(atPosition position: Int) -> Int {
        YKReaderPagerSlot.itemIndex(slot: position, count: spreads.count, rightToLeft: isRightToLeft)
    }

    private func frame(forIndex index: Int) -> CGRect {
        let spread = spreadIndex(forItem: index)
        let slotPosition = CGFloat(position(forSpread: spread))
        let origin = isVertical
            ? CGPoint(x: 0, y: slotPosition * bounds.height)
            : CGPoint(x: slotPosition * bounds.width, y: 0)
        guard usesDoublePage, spreads.indices.contains(spread), spreads[spread].second != nil else {
            return CGRect(origin: origin, size: bounds.size)
        }
        // The first page of a spread sits on the left in a left-to-right mode.
        let isFirst = spreads[spread].first == index
        let isLeft = isRightToLeft ? !isFirst : isFirst
        let width = bounds.width / 2
        return CGRect(x: origin.x + (isLeft ? 0 : width), y: origin.y, width: width, height: bounds.height)
    }

    /// The slot origin of the spread that holds `index`. A double spread scrolls to its own start.
    private func spreadOrigin(forItem index: Int) -> CGPoint {
        let slotPosition = CGFloat(position(forSpread: spreadIndex(forItem: index)))
        return isVertical
            ? CGPoint(x: 0, y: slotPosition * bounds.height)
            : CGPoint(x: slotPosition * bounds.width, y: 0)
    }

    var currentItemIndex: Int { currentIndex }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        let doublePage = resolvedDoublePage()
        let rebuild = doublePage != usesDoublePage || spreadItemCount != items.count
        usesDoublePage = doublePage
        if rebuild { rebuildSpreads() }
        scrollView.contentSize = isVertical
            ? CGSize(width: bounds.width, height: bounds.height * CGFloat(spreads.count))
            : CGSize(width: bounds.width * CGFloat(spreads.count), height: bounds.height)

        for (index, view) in views {
            view.frame = frame(forIndex: index)
        }

        let rotation = abs(lastAxisLength - axisLength) > 0.5
        lastAxisLength = axisLength
        if rotation || rebuild || isRestoringLayout {
            restoreOffset()
        }
        materializeWindow()
    }

    /// Keeps the current page after a mode change, a layout change, a rotation or a feed reload.
    private func restoreOffset() {
        guard items.indices.contains(currentIndex) else { return }
        isRestoringLayout = true
        scrollView.setContentOffset(spreadOrigin(forItem: currentIndex), animated: false)
        isRestoringLayout = false
    }

    private func windowItemIndices() -> [Int] {
        guard !spreads.isEmpty else { return [] }
        let center = spreadIndex(forItem: currentIndex)
        let start = max(0, center - 2)
        let end = min(spreads.count - 1, center + 2)
        guard start <= end else { return [] }
        return spreads[start...end].flatMap { spread -> [Int] in
            [spread.first, spread.second].compactMap { $0 }
        }
    }

    private func materializeWindow() {
        guard !items.isEmpty else {
            for view in views.values { view.removeFromSuperview() }
            views.removeAll()
            return
        }
        let window = windowItemIndices()
        for (index, view) in views where !window.contains(index) || index >= items.count {
            if let page = view as? YKReaderPageView, let id = page.pageID {
                dataSource?.viewerReleasePage(id)
            }
            view.removeFromSuperview()
            views[index] = nil
        }
        for index in window {
            materialize(index)
        }
    }

    private func materialize(_ index: Int) {
        guard items.indices.contains(index) else { return }
        let item = items[index]
        switch item {
        case .page(let id):
            if let existing = views[index] as? YKReaderPageView, existing.pageID == id {
                return
            }
            if let old = views[index] as? YKReaderPageView, let oldID = old.pageID, oldID != id {
                dataSource?.viewerReleasePage(oldID)
                old.removeFromSuperview()
            }
            let page = dataSource?.viewerPageView(for: id) ?? YKReaderPageView()
            page.onTap = { [weak self] point in self?.handleTap(point, id: id) }
            page.onLongPress = { [weak self] point in
                guard let self,
                      let index = self.items.firstIndex(where: { $0.pageID == id }) else { return }
                // Same remap as the tap path: the point is normalized to this page view, whose
                // frame starts at its spread slot inside the scroll content.
                let frame = self.views[index]?.frame ?? self.bounds
                let remapped = YKReaderPagerPointMapping.normalized(
                    point: point, frame: frame,
                    spreadOrigin: self.spreadOrigin(forItem: index), boundsSize: self.bounds.size)
                self.delegate?.viewerDidLongPress(self.items[index], at: remapped)
            }
            page.onZoomChanged = { [weak self] zoomed in
                guard let self else { return }
                self.scrollView.isScrollEnabled = !zoomed
                self.delegate?.viewerDidChangeZoom(zoomed)
            }
            page.onImageSize = { [weak self] size in
                self?.delegate?.viewerPageDidLoad(id, size: size)
            }
            page.doubleTapSeconds = settings.doubleTapAnimationSeconds
            configureZoom(page)
            page.apply(scaleType: settings.imageScaleType, layout: bounds)
            views[index] = page
            scrollView.addSubview(page)
        case .transition(let transition):
            if views[index] is YKReaderTransitionView { return }
            let view = dataSource?.viewerTransitionView(for: transition) ?? YKReaderTransitionView()
            views[index] = view
            scrollView.addSubview(view)
        }
        views[index]?.frame = frame(forIndex: index)
    }

    private func handleTap(_ point: CGPoint, id: YKReaderPageID) {
        guard let index = items.firstIndex(where: { item in
            guard let candidate = item.pageID else { return false }
            return candidate == id
        }) else { return }
        // A page in a double spread covers half the pager, so map its local point back to the
        // whole page area before the tap zones run. The frame's slot offset inside the scroll
        // content must come off first, or every slot past 0 normalizes outside 0...1 and no
        // tap zone ever matches.
        let frame = views[index]?.frame ?? bounds
        let area = YKReaderPagerPointMapping.normalized(
            point: point, frame: frame,
            spreadOrigin: spreadOrigin(forItem: index), boundsSize: bounds.size)
        let region = YKReaderTapZones.action(
            at: area,
            layout: settings.activeTapLayout,
            invert: settings.activeTapInvert,
            mode: settings.mode
        )
        delegate?.viewerDidRequest(region, item: items[index])
    }

    // MARK: - Public control

    /// Rebuilds the pages and keeps the given page, or the current one when nil.
    func reload(keeping pageID: YKReaderPageID?) {
        if let pageID, let index = YKReaderFeed.index(of: pageID, in: items) {
            currentIndex = index
        }
        currentIndex = min(max(0, currentIndex), max(0, items.count - 1))
        usesDoublePage = resolvedDoublePage()
        rebuildSpreads()
        for (index, view) in views where index >= items.count {
            view.removeFromSuperview()
            views[index] = nil
        }
        setNeedsLayout()
        layoutIfNeeded()
        restoreOffset()
        reportDisplay(at: currentIndex, force: true)
    }

    /// Applies a page-layout change at once. The layout pass rebuilds the spreads and keeps the page.
    func applyPageLayout() {
        setNeedsLayout()
        layoutIfNeeded()
    }

    func show(itemIndex index: Int, animated: Bool) {
        guard items.indices.contains(index) else { return }
        let fromSpread = spreadIndex(forItem: currentIndex)
        currentIndex = index
        setNeedsLayout()
        layoutIfNeeded()
        materializeWindow()
        var animated = animated
        let toSpread = spreadIndex(forItem: index)
        if animated {
            let distance = abs(toSpread - fromSpread)
            if distance > 4 {
                // A long animated jump would scroll through slots the ±2 window never
                // materialized (pure black mid-turn). Jump instead.
                animated = false
            } else if distance > 0 {
                // Materialize every slot on the path before the animation starts.
                for spread in min(fromSpread, toSpread)...max(fromSpread, toSpread) {
                    guard spreads.indices.contains(spread) else { continue }
                    materialize(spreads[spread].first)
                    if let second = spreads[spread].second { materialize(second) }
                }
            }
        }
        let target = spreadOrigin(forItem: index)
        scrollView.setContentOffset(target, animated: animated)
        if !animated {
            reportDisplay(at: index)
        }
        // Animated: scrollViewDidEndScrollingAnimation reports once the page settles.
    }

    func show(pageID: YKReaderPageID, animated: Bool) {
        guard let index = YKReaderFeed.index(of: pageID, in: items) else { return }
        show(itemIndex: index, animated: animated)
    }

    /// True when the page consumed the move as a pan.
    @discardableResult
    func advance() -> Bool {
        move(by: 1)
    }

    @discardableResult
    func retreat() -> Bool {
        move(by: -1)
    }

    private func move(by delta: Int) -> Bool {
        if settings.navigateToPan,
           let page = views[currentIndex] as? YKReaderPageView,
           page.isZoomedIn {
            let pansLeft = delta > 0 ? isRightToLeft : !isRightToLeft
            if pansLeft ? page.canPanLeft() : page.canPanRight() {
                pansLeft ? page.panLeft() : page.panRight()
                return true
            }
        }
        // A double spread holds two pages, so a turn moves to the next slot.
        let target: Int
        if usesDoublePage {
            let spread = spreadIndex(forItem: currentIndex) + delta
            guard spreads.indices.contains(spread) else { return false }
            target = spreads[spread].first
        } else {
            target = currentIndex + delta
        }
        guard items.indices.contains(target) else { return false }
        show(itemIndex: target, animated: settings.pageAnimation)
        return false
    }

    func applyScaleType() {
        for view in views.values {
            (view as? YKReaderPageView)?.apply(scaleType: settings.imageScaleType, layout: bounds)
        }
    }

    /// Applies the limit-zoom and pinch-zoom settings to every live page.
    func applyZoomSettings() {
        for view in views.values {
            if let page = view as? YKReaderPageView { configureZoom(page) }
        }
    }

    private func configureZoom(_ page: YKReaderPageView) {
        page.zoomLimitFactor = settings.limitZoom ? 3 : YoushikiPolicy.maximumZoomScale
        page.allowsPinchZoom = settings.pinchZoom
    }

    var isZoomed: Bool {
        (views[currentIndex] as? YKReaderPageView)?.isZoomedIn ?? false
    }

    func releaseAll() {
        for view in views.values {
            if let page = view as? YKReaderPageView, let id = page.pageID {
                dataSource?.viewerReleasePage(id)
            }
            view.removeFromSuperview()
        }
        views.removeAll()
    }

    // MARK: - UIScrollViewDelegate

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settle()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            settle()
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        settle()
    }

    private func settle() {
        guard !items.isEmpty, !spreads.isEmpty else { return }
        let offset = isVertical ? scrollView.contentOffset.y : scrollView.contentOffset.x
        let position = min(max(0, Int((offset / axisLength).rounded())), spreads.count - 1)
        let spread = spread(atPosition: position)
        guard spreads.indices.contains(spread) else { return }
        let group = spreads[spread]
        // A page restored into the right half of a spread stays current, so progress never steps back.
        let index = group.second == currentIndex ? currentIndex : group.first
        guard items.indices.contains(index) else { return }
        currentIndex = index
        materializeWindow()
        reportDisplay(at: index)
    }

    /// The single place that reports a displayed item. A paged turn reports only after it
    /// settles, so progress is never written for a page that did not reach the screen.
    private func reportDisplay(at index: Int, force: Bool = false) {
        guard items.indices.contains(index) else { return }
        if !force, index == lastReportedIndex { return }
        let forward = lastReportedIndex < 0 || index >= lastReportedIndex
        lastReportedIndex = index
        delegate?.viewerDidDisplay(items[index], index: index, forward: forward)
    }

    func currentItem() -> YKReaderItem? {
        items[safeIndex: currentIndex]
    }
}
