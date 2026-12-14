import UIKit

// MARK: - Reserved regions

/// Space that another entity reserves in a view, for example the hinge band of a foldable device.
/// UIKit reports the bands in the coordinate space of the view. The API starts in iOS 27.1, so below that
/// version both helpers report no band and every caller keeps its single-region layout.
extension UIView {
    /// The active division bands in this view's coordinate space. `[]` below iOS 27.1 and with no active band.
    func ykDivisionBands() -> [CGRect] {
        guard #available(iOS 27.1, *) else { return [] }
        return reservedRegions(kind: .division, options: [.includeInactive])
            .filter(\.isActive)
            .map(\.frame)
    }

    /// The parts of `bounds` that the division bands leave free, in this view's coordinate space.
    /// `[bounds]` with no active band, the two kept parts with one band, and the remaining parts with more bands.
    /// A band that is taller than wide splits the view into left and right parts. A wider band splits it into top and bottom.
    func ykUsableRegions() -> [CGRect] {
        let bounds = self.bounds.standardized
        guard !bounds.isEmpty else { return [] }
        var regions = [bounds]
        for band in ykDivisionBands() where band.width > 0 || band.height > 0 {
            var next: [CGRect] = []
            for region in regions {
                guard region.intersects(band) else {
                    next.append(region)
                    continue
                }
                let parts: [CGRect] = band.height >= band.width
                    ? [
                        CGRect(x: region.minX, y: region.minY, width: band.minX - region.minX, height: region.height),
                        CGRect(x: band.maxX, y: region.minY, width: region.maxX - band.maxX, height: region.height),
                    ]
                    : [
                        CGRect(x: region.minX, y: region.minY, width: region.width, height: band.minY - region.minY),
                        CGRect(x: region.minX, y: band.maxY, width: region.width, height: region.maxY - band.maxY),
                    ]
                next.append(contentsOf: parts.filter { $0.width > 0 && $0.height > 0 })
            }
            regions = next
        }
        return regions
    }
}
