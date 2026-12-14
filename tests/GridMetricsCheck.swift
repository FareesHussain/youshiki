import Foundation

/// Runnable grid metrics check, no framework:
/// xcrun swiftc Youshiki/Store/YKLocalization.swift Youshiki/Product/Library/YKLibraryModel.swift tests/GridMetricsCheck.swift -o /tmp/grid-check && /tmp/grid-check
@main
struct GridMetricsCheck {
    static func main() {
        var failures = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if condition() { return }
            failures += 1
            print("FAIL \(message)")
        }
        func metrics(_ configuration: Int, _ contentWidth: CGFloat, band: CGFloat = 0,
                     spacing: CGFloat = 10, maximum: Int = 10) -> YKGridMetrics {
            YKLibraryGrid.metrics(configuration: configuration, contentWidth: contentWidth,
                                  bandWidth: band, spacing: spacing, maximum: maximum)
        }

        // A 466 pt window keeps the four columns and the 99 pt cells it has today.
        expect(metrics(4, 426) == YKGridMetrics(columns: 4, itemWidth: 99), "four columns at 466")
        expect(metrics(0, 426).columns == 3, "auto columns at 466")

        // A minimum cell width, not a breakpoint table.
        expect(metrics(0, 200).columns == 1, "one column when nothing wider fits")
        expect(metrics(99, 426).columns == 10, "column clamp")

        // 700 pt and above rounds down to an even count, so a gap crosses the middle.
        expect(metrics(0, 699).columns == 5, "odd count below 700")
        expect(metrics(0, 800) == YKGridMetrics(columns: 4, itemWidth: 192), "even count at 800")
        expect(metrics(0, 800, band: 20) == YKGridMetrics(columns: 4, itemWidth: 187), "band leaves 20 pt")
        // The row of four cells plus its gaps stays inside the 827 pt content.
        let wide = metrics(0, 827, band: 20)
        expect(wide.columns == 4 && wide.itemWidth == 194, "four whole cells beside a 20 pt band")
        expect(CGFloat(wide.columns) * wide.itemWidth + 3 * 10 + 20 <= 827, "row fits the content")

        // The accessibility cap holds, and 2 stays even.
        expect(metrics(0, 800, maximum: 2) == YKGridMetrics(columns: 2, itemWidth: 395),
               "accessibility cap at 800")
        expect(metrics(8, 800, maximum: 2).columns == 2, "cap wins over a fixed count")

        if failures > 0 {
            print("\(failures) grid check(s) failed")
            exit(1)
        }
        print("Grid metrics check passed")
    }
}
