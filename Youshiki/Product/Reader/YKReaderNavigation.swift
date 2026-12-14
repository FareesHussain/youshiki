import CoreGraphics
import Foundation

/// A tap zone. `prev`/`next` follow reading order; `left`/`right` follow the screen direction.
enum YKReaderNavRegion: String, Sendable {
    case menu
    case prev
    case next
    case left
    case right

    @MainActor var displayName: String {
        switch self {
        case .menu: YKRText("Menu", key: "action_menu")
        case .prev: YKRText("Previous", key: "nav_zone_prev")
        case .next: YKRText("Next", key: "nav_zone_next")
        case .left: YKRText("Left", key: "nav_zone_left")
        case .right: YKRText("Right", key: "nav_zone_right")
        }
    }
}

struct YKReaderRegion: Sendable {
    /// Normalized 0...1 rect in the page area.
    let rect: CGRect
    let region: YKReaderNavRegion
}

/// Exact ViewerNavigation geometry, including the top 5% menu fallback and the inversion rule.
enum YKReaderTapZones {
    static let menuStrip = CGRect(x: 0, y: 0, width: 1, height: 0.05)

    /// Mihon resolves the "Default" layout per viewer: L navigation for the vertical pager and
    /// webtoon, right-and-left for the horizontal pagers.
    static func resolvedLayout(_ layout: YKTapZoneLayout, mode: YKReadingMode) -> YKTapZoneLayout {
        guard layout == .standard else { return layout }
        if mode.isVerticalPager || mode.isWebtoon { return .lNavigation }
        return .rightAndLeft
    }

    static func regions(for layout: YKTapZoneLayout) -> [YKReaderRegion] {
        switch layout {
        case .disabled:
            return []
        case .lNavigation:
            return [
                YKReaderRegion(rect: CGRect(x: 0, y: 0.33, width: 0.33, height: 0.33), region: .prev),
                YKReaderRegion(rect: CGRect(x: 0, y: 0, width: 1, height: 0.33), region: .prev),
                YKReaderRegion(rect: CGRect(x: 0.66, y: 0.33, width: 0.34, height: 0.33), region: .next),
                YKReaderRegion(rect: CGRect(x: 0, y: 0.66, width: 1, height: 0.34), region: .next),
            ]
        case .kindlish:
            return [
                YKReaderRegion(rect: CGRect(x: 0.33, y: 0.33, width: 0.67, height: 0.67), region: .next),
                YKReaderRegion(rect: CGRect(x: 0, y: 0.33, width: 0.33, height: 0.67), region: .prev),
            ]
        case .edge:
            return [
                YKReaderRegion(rect: CGRect(x: 0, y: 0, width: 0.33, height: 1), region: .next),
                YKReaderRegion(rect: CGRect(x: 0.33, y: 0.66, width: 0.33, height: 0.34), region: .prev),
                YKReaderRegion(rect: CGRect(x: 0.66, y: 0, width: 0.34, height: 1), region: .next),
            ]
        case .rightAndLeft:
            return [
                YKReaderRegion(rect: CGRect(x: 0, y: 0, width: 0.33, height: 1), region: .left),
                YKReaderRegion(rect: CGRect(x: 0.66, y: 0, width: 0.34, height: 1), region: .right),
            ]
        case .standard:
            return regions(for: .lNavigation)
        }
    }

    static func invert(_ rect: CGRect, mode: YKTapInvert) -> CGRect {
        let horizontal = mode.invertsHorizontal
        let vertical = mode.invertsVertical
        if horizontal && vertical {
            return CGRect(x: 1 - rect.maxX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
        }
        if vertical {
            return CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
        }
        if horizontal {
            return CGRect(x: 1 - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
        }
        return rect
    }

    /// Ordered regions with inversion already applied, for hit testing and for the hint overlay.
    static func activeRegions(layout: YKTapZoneLayout, invert: YKTapInvert, mode: YKReadingMode) -> [YKReaderRegion] {
        let resolved = resolvedLayout(layout, mode: mode)
        return regions(for: resolved).map { YKReaderRegion(rect: Self.invert($0.rect, mode: invert), region: $0.region) }
    }

    /// `point` is normalized to the page area. Regions win over the menu strip, as in Mihon.
    static func action(at point: CGPoint, layout: YKTapZoneLayout, invert: YKTapInvert, mode: YKReadingMode) -> YKReaderNavRegion {
        for region in activeRegions(layout: layout, invert: invert, mode: mode) where region.rect.contains(point) {
            return region.region
        }
        return .menu
    }

    /// Screen-direction zones follow the viewer, as in Mihon's R2L viewer: in R2L the next page
    /// sits at the left, so a left tap reads forward. Reading-order zones never change.
    static func pageDirection(_ region: YKReaderNavRegion, mode: YKReadingMode) -> YKReaderNavRegion {
        switch region {
        case .left: mode.isRightToLeft ? .next : .prev
        case .right: mode.isRightToLeft ? .prev : .next
        case .menu, .prev, .next: region
        }
    }
}

/// The drag that closes the fullscreen gallery preview.
///
/// The preview pages horizontally, so a horizontal drag closes only where the pager cannot turn:
/// a right drag on the first page, a left drag on the last page. That is the same swipe that
/// pops the reader, so the preview closes like a pushed screen. A downward drag closes from any
/// page. A zoomed page owns both axes, so no drag closes the preview.
enum YKGalleryDismissDrag: Equatable, Sendable {
    case down
    case right
    case left

    var isVertical: Bool { self == .down }

    /// Finger travel along this drag's axis, in points. Never negative.
    func offset(_ translation: CGPoint) -> CGFloat {
        switch self {
        case .down: return max(0, translation.y)
        case .right: return max(0, translation.x)
        case .left: return max(0, -translation.x)
        }
    }

    /// Finger speed along this drag's axis, in points per second. Positive means the drag's way.
    func speed(_ velocity: CGPoint) -> CGFloat {
        switch self {
        case .down: return velocity.y
        case .right: return velocity.x
        case .left: return -velocity.x
        }
    }

    /// The transform that moves the page with the finger.
    func travel(_ translation: CGPoint) -> CGPoint {
        let distance = offset(translation)
        switch self {
        case .down: return CGPoint(x: 0, y: distance)
        case .right: return CGPoint(x: distance, y: 0)
        case .left: return CGPoint(x: -distance, y: 0)
        }
    }
}

enum YKGalleryDismissGesture {
    /// The accepted drag for this finger movement, or nil when the pager should keep it.
    static func drag(
        dx: CGFloat,
        dy: CGFloat,
        index: Int,
        pageCount: Int,
        isZoomed: Bool
    ) -> YKGalleryDismissDrag? {
        guard !isZoomed, pageCount > 0, index >= 0, index < pageCount else { return nil }
        guard abs(dx) > 0.5 || abs(dy) > 0.5 else { return nil }
        if abs(dy) > abs(dx) { return dy > 0 ? .down : nil }
        if abs(dx) > abs(dy) {
            if dx > 0, index == 0 { return .right }
            if dx < 0, index == pageCount - 1 { return .left }
        }
        return nil
    }

    /// A third of the travel, or a fast flick, closes. The reader uses the same numbers.
    static func shouldDismiss(progress: CGFloat, velocity: CGFloat) -> Bool {
        progress > 0.3 || velocity > 800
    }
}

/// Maps a point normalized to one page view back to the whole pager area.
/// A page view's frame sits at its spread slot inside the scroll content, so the slot origin
/// must come off before normalizing; a double-spread half keeps its half-page offset.
enum YKReaderPagerPointMapping {
    static func normalized(
        point: CGPoint, frame: CGRect, spreadOrigin: CGPoint, boundsSize: CGSize
    ) -> CGPoint {
        guard boundsSize.width > 0, boundsSize.height > 0 else { return point }
        return CGPoint(
            x: (frame.minX - spreadOrigin.x + point.x * frame.width) / boundsSize.width,
            y: (frame.minY - spreadOrigin.y + point.y * frame.height) / boundsSize.height
        )
    }
}

/// Pixel-space tile slicing for tall pages. `CGImage.cropping(to:)` works in pixels while
/// `UIImage.size` is in points, so rects must be built per space: pixel rects crop the buffer,
/// point rects (pixel / scale) place the tiles. Mixing them drops every slice past the first
/// point-height when the image scale is not 1.
enum YKReaderTileMath {
    static func slices(
        pixelWidth: Int, pixelHeight: Int, scale: CGFloat, tilePixelHeight: Int
    ) -> [(pixelRect: CGRect, pointRect: CGRect)] {
        guard pixelWidth > 0, pixelHeight > 0, tilePixelHeight > 0 else { return [] }
        let safeScale = scale > 0 ? scale : 1
        var result: [(pixelRect: CGRect, pointRect: CGRect)] = []
        var top = 0
        while top < pixelHeight {
            let height = min(tilePixelHeight, pixelHeight - top)
            let pixelRect = CGRect(x: 0, y: top, width: pixelWidth, height: height)
            let pointRect = CGRect(
                x: 0, y: CGFloat(top) / safeScale,
                width: CGFloat(pixelWidth) / safeScale, height: CGFloat(height) / safeScale)
            result.append((pixelRect, pointRect))
            top += height
        }
        return result
    }
}

/// Letterbox centering for a scaled page. Mihon draws the page with FIT_CENTER, so a page
/// smaller than the viewport sits in the middle of the letterbox. A pager page that keeps the
/// content at the scroll view origin draws it at the top instead.
enum YKReaderPageCentering {
    /// Extra space on each side of a scaled page. Zero when the page fills or exceeds an axis.
    static func insets(content: CGSize, bounds: CGSize) -> (horizontal: CGFloat, vertical: CGFloat) {
        guard content.width.isFinite, content.height.isFinite,
              bounds.width > 0, bounds.height > 0 else { return (0, 0) }
        return (
            max(0, (bounds.width - content.width) / 2),
            max(0, (bounds.height - content.height) / 2)
        )
    }
}
