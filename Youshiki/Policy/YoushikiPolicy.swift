import CoreGraphics
import Foundation

/// Every tunable number lives here. A number in a view is a bug.
enum YoushikiPolicy {
    // Library
    static let libraryEntryLimit = 5_000
    static let historyEntryLimit = 10_000
    static let gridCompactColumns = 3
    static let gridRegularPortraitColumns = 5
    static let gridRegularLandscapeColumns = 7
    static let gridCellMinimumWidth: CGFloat = 140
    static let contentMaximumWidth: CGFloat = 1_200
    static let readableMaximumWidth: CGFloat = 700
    static let coverCacheLimitBytes = 128 * 1024 * 1024
    static let coverMaximumPixel = 600
    static let coverAspectRatio: CGFloat = 1.5
    static let coverLabelReserve: CGFloat = 40

    /// Columns follow the available width, not the device idiom.
    static func gridColumns(for width: CGFloat) -> Int {
        let fitted = Int((width / 140).rounded(.down))
        return min(gridRegularLandscapeColumns, max(gridCompactColumns, fitted))
    }

    // Engine
    static let engineHeapMiB = 128
    static let engineStackKiB = 1_024
    static let engineBootTimeout: TimeInterval = 20
    static let engineCallTimeout: TimeInterval = 60
    static let engineSearchTimeout: TimeInterval = 90
    static let engineImportPollInterval: TimeInterval = 0.25
    static let engineResponseLimitBytes = 8 * 1024 * 1024
    static let engineWorkerCount = 2
    static let engineImageWorkerCount = 2
    /// A call that outlives this is logged once. It is a measurement aid, not a timeout: the
    /// engine call is never cancelled from here.
    static let engineSlowCallSeconds: TimeInterval = 30
    /// The UI stops waiting after this. The JVM call keeps running; the log names it at 30 s.
    static let engineCallSeconds: TimeInterval = 25
    static let maximumImageConcurrency = 15

    // Import and trust
    static let supportedLibraryVersions: Set<Double> = [1.4, 1.6]
    static let maximumAPKBytes = 64 * 1024 * 1024
    static let maximumZipEntries = 20_000
    static let maximumUncompressedBytes = 256 * 1024 * 1024
    static let maximumDEXBytes = 32 * 1024 * 1024
    static let maximumClassCount = 60_000
    static let maximumCompressionRatio = 100
    static let conversionTimeout: TimeInterval = 300
    static let maximumExtensionCount = 50

    // Network
    static let connectTimeout: TimeInterval = 20
    static let readTimeout: TimeInterval = 30
    static let callTimeout: TimeInterval = 120
    static let imageRequestTimeout: TimeInterval = 60
    static let pageSessionChapterLimit = 8
    static let pageSessionPageLimit = 2_000
    static let maximumImageBytes = 32 * 1024 * 1024
    static let maximumRedirects = 10
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    // Reader
    static let prefetchPageCount = 4
    static let pageCacheLimitBytes = 512 * 1024 * 1024
    static let pageMaximumPixel = 4_096
    static let webtoonPageGap: CGFloat = 8
    static let pageTransitionDuration: TimeInterval = 0.25
    static let chromeFadeDuration: TimeInterval = 0.2
    static let doubleTapZoomScale: CGFloat = 2.0
    static let maximumZoomScale: CGFloat = 5.0
    static let tapZoneFraction: CGFloat = 0.33
    static let progressSaveDebounce: TimeInterval = 2
    static let downloadChapterConcurrency = 2
    static let readerPrefetchBack = 2
    static let readerPageListCacheFiles = 200
    static let readerPageListPruneEvery = 32
    static let readerRenderCachePages = 6
    static let readerRenderCacheBytes = 96 * 1024 * 1024
    static let readerDecodedPagePixels = 32_000_000
    static let readerTileHeight = 4_096
    static let readerAnimationMaximumFrames = 200
    static let readerAnimationMaximumPixels = 4_000_000

    // Mihon parity. These are calibrated defaults, not device measurements.
    static let libraryUpdateConcurrency = 5
    static let libraryUpdateStaleWindowMonths = 3
    static let updateReportLimit = 50
    static let upcomingWindowDays = 28
    static let updatesMaxItems = 500
    static let chapterTombstoneLimit = 500
    static let updateRunTimeout: TimeInterval = 300
    static let statsMinimumReadSeconds: TimeInterval = 1
    static let coverDecodedBytes = 32 * 1024 * 1024
    static let pageDecodedBytes = 128 * 1024 * 1024
    static let coverMemoryCacheBytes = 32 * 1024 * 1024
    static let pageMemoryCacheBytes = 64 * 1024 * 1024
    static let coverMaximumSourcePixels = 64_000_000
    static let pageMaximumSourcePixels = 250_000_000
    static let customCoverMaximumBytes = 16 * 1024 * 1024
    static let customCoverMaximumSourcePixels = 100_000_000
    static let maximumRequestedPixel = 16_384
    static let minimumImageBytes = 12
    static let preferenceKeyMaximumLength = 128
    static let preferenceStringMaximumBytes = 4_096
    static let preferenceArrayMaximumElements = 5_000

    // UI
    static let bottomBarHeight: CGFloat = 56
    static let minimumHitTarget: CGFloat = 44
    static let toggleWidth: CGFloat = 51
    static let toggleHeight: CGFloat = 31
    static let sheetTopCornerRadius: CGFloat = 20
    static let sheetGrabberTopInset: CGFloat = 8
    static let sheetGrabberHeight: CGFloat = 5
    static let sheetGrabberToContent: CGFloat = 20
    static let sheetBottomPadding: CGFloat = 12
    static let sheetMaximumHeightFraction: CGFloat = 0.9
    static let sheetPresentationDuration: TimeInterval = 0.32
    static let bottomBarAnimationDuration: TimeInterval = 0.22
    static let spinnerDelay: TimeInterval = 0.15
    static let toastDuration: TimeInterval = 2.0

    #if DEBUG
    /// Relations that tests assert. Returns one line per violation.
    static func selfCheck() -> [String] {
        var violations: [String] = []
        if !(maximumDEXBytes < maximumAPKBytes) { violations.append("maximumDEXBytes < maximumAPKBytes") }
        if !(maximumUncompressedBytes < maximumAPKBytes * 8) { violations.append("zip budget below 8x APK") }
        if !(coverCacheLimitBytes + pageCacheLimitBytes < 1024 * 1024 * 1024) { violations.append("cache budget over 1 GiB") }
        if !(0.5...0.9 ~= sheetMaximumHeightFraction) { violations.append("sheet height fraction") }
        if minimumHitTarget < 44 { violations.append("hit target below 44 pt") }
        if abs(toggleWidth / toggleHeight - 51.0 / 31.0) > 0.01 { violations.append("toggle ratio") }
        for timeout in [engineBootTimeout, engineCallTimeout, engineSearchTimeout, conversionTimeout,
                        connectTimeout, readTimeout, callTimeout, imageRequestTimeout] where timeout <= 0 || timeout >= 600 {
            violations.append("timeout out of range: \(timeout)")
        }
        if !(2...5 ~= prefetchPageCount) { violations.append("prefetchPageCount") }
        if !(1...32 ~= pageSessionChapterLimit) { violations.append("pageSessionChapterLimit") }
        if pageSessionPageLimit < 100 { violations.append("pageSessionPageLimit") }
        if !(4 * 1024 * 1024...128 * 1024 * 1024 ~= maximumImageBytes) { violations.append("maximumImageBytes") }
        return violations
    }
    #endif
}
