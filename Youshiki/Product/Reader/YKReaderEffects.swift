import CoreImage
import Network
import CoreImage.CIFilterBuiltins
import UIKit

/// A UIImage in a Sendable box. UIKit image reads are thread safe; the box keeps strict
/// concurrency honest without annotating the whole render path.
struct YKReaderImageBox: @unchecked Sendable {
    let image: UIImage
}

/// Everything the user can apply to a page image. Part of the render cache key.
struct YKReaderImageStyle: Hashable, Sendable {
    var grayscale = false
    var inverted = false
    /// ARGB, as stored by `color_filter_value`.
    var filterColor = 0
    var filterMode: YKColorFilterMode = .sourceOver
    var cropBorders = false
    /// 0, 90 or -90 degrees, for rotate-to-fit spreads.
    var rotateDegrees = 0
    /// 0 keeps the page policy. The gallery asks for small tiles, so a grid scroll never decodes
    /// pages at full size.
    var maximumPixel = 0

    var needsProcessing: Bool {
        let alpha = (filterColor >> 24) & 0xff
        return grayscale || inverted || cropBorders || rotateDegrees != 0 || (filterColor != 0 && alpha > 0)
    }
}

/// Real Core Image pipeline for the reader filters, crop and spread rotation.
/// The output is cached by page and style, so a settings change re-renders only visible pages.
enum YKReaderImageRenderer {
    /// CIContext is documented as thread safe, so one shared context is enough.
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func render(_ image: UIImage, style: YKReaderImageStyle) -> UIImage {
        guard style.needsProcessing, let source = image.cgImage else { return image }
        var ci = CIImage(cgImage: source)
        let originalExtent = ci.extent

        if style.cropBorders {
            let trim = borderTrim(source)
            let rect = CGRect(
                x: originalExtent.minX + originalExtent.width * trim.minX,
                y: originalExtent.minY + originalExtent.height * trim.minY,
                width: originalExtent.width * trim.width,
                height: originalExtent.height * trim.height
            )
            if rect.width >= 1, rect.height >= 1 {
                ci = ci.cropped(to: rect)
            }
        }

        if ci.extent.width > ci.extent.height {
            switch style.rotateDegrees {
            case 90:
                ci = ci.oriented(.right)
            case -90:
                ci = ci.oriented(.left)
            default:
                break
            }
        }

        if style.grayscale {
            ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        }
        if style.inverted {
            ci = ci.applyingFilter("CIColorInvert")
        }
        if style.filterColor != 0 {
            let alpha = CGFloat((style.filterColor >> 24) & 0xff) / 255
            if alpha > 0 {
                let color = CIColor(
                    red: CGFloat((style.filterColor >> 16) & 0xff) / 255,
                    green: CGFloat((style.filterColor >> 8) & 0xff) / 255,
                    blue: CGFloat(style.filterColor & 0xff) / 255,
                    alpha: alpha
                )
                let tint = CIImage(color: color).cropped(to: ci.extent)
                switch style.filterMode {
                case .sourceOver:
                    ci = tint.composited(over: ci)
                case .multiply:
                    ci = tint.applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
                case .screen:
                    ci = tint.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
                case .overlay:
                    ci = tint.applyingFilter("CIOverlayBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
                case .lighten:
                    ci = tint.applyingFilter("CILightenBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
                case .darken:
                    ci = tint.applyingFilter("CIDarkenBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
                }
            }
        }

        guard let output = context.createCGImage(ci, from: ci.extent) else { return image }
        return UIImage(cgImage: output, scale: 1, orientation: .up)
    }

    /// Finds a uniform border band on each side. Runs on a small copy, so it stays cheap.
    /// Returns normalized insets from the bottom-left origin, matching CIImage.
    static func borderTrim(_ image: CGImage) -> CGRect {
        let width = 96
        let height = max(1, Int((Double(width) * Double(image.height) / Double(max(1, image.width))).rounded()))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        func pixel(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let offset = (y * width + x) * 4
            return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
        }
        func matches(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Bool {
            abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2) < 24
        }

        let reference = pixel(0, 0)
        var top = 0
        while top < height / 3, (0..<width).allSatisfy({ matches(pixel($0, top), reference) }) { top += 1 }
        var bottom = 0
        while bottom < height / 3, (0..<width).allSatisfy({ matches(pixel($0, height - 1 - bottom), reference) }) { bottom += 1 }
        var left = 0
        while left < width / 3, (top..<(height - bottom)).allSatisfy({ matches(pixel(left, $0), reference) }) { left += 1 }
        var right = 0
        while right < width / 3, (top..<(height - bottom)).allSatisfy({ matches(pixel(width - 1 - right, $0), reference) }) { right += 1 }

        // Buffer row 0 is the top of the image, CIImage y is bottom-up.
        let insetTop = CGFloat(top) / CGFloat(height)
        let insetBottom = CGFloat(bottom) / CGFloat(height)
        let insetLeft = CGFloat(left) / CGFloat(width)
        let insetRight = CGFloat(right) / CGFloat(width)
        return CGRect(
            x: insetLeft,
            y: insetBottom,
            width: max(0.1, 1 - insetLeft - insetRight),
            height: max(0.1, 1 - insetTop - insetBottom)
        )
    }
}

/// Safe texture slices for very tall strip pages. iOS rejects a layer taller than the GPU
/// texture limit; slicing keeps every pixel visible instead of a blank row.
enum YKReaderImageTiling {
    /// 4096 px is below every supported iPhone texture limit.
    static let tileHeight = CGFloat(YoushikiPolicy.readerTileHeight)
    /// Vertical slices of a very tall image. Cropping a CGImage shares the decoded buffer.
    /// Crop rects are pixel space; returned rects are point space (`image.size` space). Building
    /// crop rects from points cropped the wrong rows at scale ≠ 1 and dropped the slices below
    /// the first point-height, leaving the bottom of the page black.
    static func tiles(_ image: UIImage) -> [(image: UIImage, rect: CGRect)] {
        guard let cg = image.cgImage else { return [(image, CGRect(origin: .zero, size: image.size))] }
        let slices = YKReaderTileMath.slices(
            pixelWidth: cg.width, pixelHeight: cg.height,
            scale: image.scale, tilePixelHeight: Int(tileHeight))
        guard slices.count > 1 else { return [(image, CGRect(origin: .zero, size: image.size))] }
        var result: [(image: UIImage, rect: CGRect)] = []
        result.reserveCapacity(slices.count)
        for slice in slices {
            if let cropped = cg.cropping(to: slice.pixelRect) {
                result.append((UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation), slice.pointRect))
            }
        }
        // A partial set must never pose as the page: fall back to the whole image.
        let covered = result.last.map { $0.rect.maxY } ?? 0
        guard result.count == slices.count, abs(covered - image.size.height) < 1 else {
            return [(image, CGRect(origin: .zero, size: image.size))]
        }
        return result
    }
}

/// Bounded render cache. Six pages is the pager window; the rest re-render on demand.
final class YKReaderRenderCache: @unchecked Sendable {
    private let cache = NSCache<NSString, UIImage>()

    init(countLimit: Int = YoushikiPolicy.readerRenderCachePages) {
        cache.countLimit = countLimit
        cache.totalCostLimit = YoushikiPolicy.readerRenderCacheBytes
    }

    func image(for key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: UIImage, for key: String) {
        cache.setObject(image, forKey: key as NSString, cost: image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0)
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}

/// Custom brightness, applied exactly like Mihon: positive raises screen brightness, negative
/// dims to the minimum and adds a black overlay of `abs(value)/100`, zero restores the screen.
@MainActor
final class YKReaderBrightness {
    private var original: CGFloat?
    private weak var overlay: UIView?
    private weak var screen: UIScreen?

    init(overlay: UIView) {
        self.overlay = overlay
    }

    func apply(enabled: Bool, value: Int) {
        guard enabled else {
            restore()
            return
        }
        guard let screen = overlay?.window?.windowScene?.screen else { return }
        if self.screen !== screen {
            restoreScreenOnly()
            self.screen = screen
        }
        if original == nil { original = screen.brightness }
        if value > 0 {
            screen.brightness = min(1, CGFloat(value) / 100)
            overlay?.backgroundColor = .clear
            overlay?.isHidden = true
        } else if value < 0 {
            screen.brightness = 0.01
            overlay?.backgroundColor = UIColor.black.withAlphaComponent(CGFloat(abs(value)) / 100)
            overlay?.isHidden = false
        } else {
            restoreScreenOnly()
            overlay?.backgroundColor = .clear
            overlay?.isHidden = true
        }
    }

    func restore() {
        restoreScreenOnly()
        overlay?.backgroundColor = .clear
        overlay?.isHidden = true
    }

    private func restoreScreenOnly() {
        if let original {
            screen?.brightness = original
            self.original = nil
        }
    }
}

/// Load-ahead gate. Mihon allows it on any Wi-Fi network. `isExpensive` is false on Wi-Fi,
/// Ethernet and the simulator, and true on cellular and personal hotspot. One monitor app-wide.
final class YKReaderNetwork: @unchecked Sendable {
    static let shared = YKReaderNetwork()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var isSatisfied = false
    private var isExpensive = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.isSatisfied = path.status == .satisfied
            self.isExpensive = path.isExpensive
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "app.farees.youshiki.reader.network"))
    }

    var allowsLoadAhead: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isSatisfied && !isExpensive
    }
}

