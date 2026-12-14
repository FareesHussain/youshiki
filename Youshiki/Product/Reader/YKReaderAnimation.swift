import CoreGraphics
import Foundation
import ImageIO

/// Streams the frames of a real animated page (GIF, APNG, or animated WebP when ImageIO accepts
/// it) from its cached file.
/// ImageIO decodes one frame at a time and calls back on the main queue, so no whole-animation
/// bitmap is built. Every start replaces the previous run; `stop()` ends it within one frame.
@MainActor
final class YKReaderAnimation {
    private var generation = 0
    private var stopped = true
    private(set) var lastStatus: OSStatus = 0

    /// True when the file holds more than one frame and is small enough to stream.
    static func isAnimatable(
        url: URL, maximumFrames: Int = YoushikiPolicy.readerAnimationMaximumFrames,
        maximumPixels: Int = YoushikiPolicy.readerAnimationMaximumPixels
    ) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        let count = CGImageSourceGetCount(source)
        guard count > 1, count <= maximumFrames else { return false }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {
            return false
        }
        return width > 0 && height > 0 && width * height <= maximumPixels
    }

    /// Starts the loop. Returns false when ImageIO rejects the file.
    @discardableResult
    func start(url: URL, onFrame: @escaping (CGImage) -> Void) -> Bool {
        stop()
        generation += 1
        let token = generation
        stopped = false

        var options: [CFString: Any] = [:]
        // Positive infinity keeps looping even for files without a loop count.
        options[kCGImageAnimationLoopCount] = NSNumber(value: Double.infinity)
        let status = CGAnimateImageAtURLWithBlock(url as CFURL, options as CFDictionary) { [weak self] _, image, stopPointer in
            // ImageIO documents main-queue delivery; assume it instead of hopping per frame.
            MainActor.assumeIsolated {
                guard let self, !self.stopped, token == self.generation else {
                    stopPointer.pointee = true
                    return
                }
                onFrame(image)
            }
        }
        lastStatus = status
        if status != 0 {
            stop()
            return false
        }
        return true
    }

    func stop() {
        stopped = true
        generation += 1
    }

    var isRunning: Bool { !stopped }
}
