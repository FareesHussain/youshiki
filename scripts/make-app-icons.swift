// Builds alternate app-icon assets from design/app-icons/src.
// usage: swift scripts/make-app-icons.swift <src-dir> <xcassets-dir>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Icon { let file: String; let name: String; let dark: Bool }
let icons = [
    Icon(file: "01-nurse-red.png", name: "RedNurse", dark: false),
    Icon(file: "02-nurse-blue.png", name: "BlueNurse", dark: false),
    Icon(file: "03-bunny-white.png", name: "Bunny", dark: false),
    Icon(file: "04-cat-black.png", name: "Cat", dark: false),
    Icon(file: "05-soot-sprites.png", name: "SootSprites", dark: false),
    Icon(file: "06-pixel-book.png", name: "PixelBook", dark: true),
    Icon(file: "07-flower-girl.png", name: "FlowerGirl", dark: false),
    Icon(file: "08-flower-dark.png", name: "FlowerDark", dark: true),
]
let args = CommandLine.arguments
let src = URL(fileURLWithPath: args[1]), cat = URL(fileURLWithPath: args[2])
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

func load(_ u: URL) -> CGImage {
    let s = CGImageSourceCreateWithURL(u as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(s, 0, nil)!
}
func rgba(_ img: CGImage) -> (UnsafeMutablePointer<UInt8>, Int, Int) {
    let w = img.width, h = img.height
    let p = UnsafeMutablePointer<UInt8>.allocate(capacity: w * h * 4)
    let c = CGContext(data: p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (p, w, h)
}
func write(_ img: CGImage, _ u: URL) {
    let d = CGImageDestinationCreateWithURL(u as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, img, nil)
    precondition(CGImageDestinationFinalize(d))
}
/// size px square, subject scaled to `scale` of the canvas, over the bg colour, no alpha.
func render(_ crop: CGImage, bg: [CGFloat], size: Int, scale: CGFloat) -> CGImage {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(colorSpace: cs, components: bg + [1])!)
    c.fill(CGRect(x: 0, y: 0, width: size, height: size))
    c.interpolationQuality = .high
    let s = CGFloat(size) * scale, o = (CGFloat(size) - s) / 2
    c.draw(crop, in: CGRect(x: o, y: o, width: s, height: s))
    return c.makeImage()!
}
func json(_ file: String) -> String {
    """
    {
      "images" : [
        {
          "filename" : "\(file)",
          "idiom" : "universal",
          "platform" : "ios",
          "size" : "1024x1024"
        }
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }

    """
}
func setJSON(_ s: String, _ u: URL) { try! s.write(to: u, atomically: true, encoding: .utf8) }

for i in icons {
    let img = load(src.appendingPathComponent(i.file))
    let side = min(img.width, img.height)
    let crop = img.cropping(to: CGRect(x: (img.width - side) / 2, y: (img.height - side) / 2, width: side, height: side))!
    // Background colour: median of the four corner pixels of the crop.
    let (p, w, h) = rgba(crop)
    func px(_ x: Int, _ y: Int) -> [Int] { let o = (y * w + x) * 4; return [Int(p[o]), Int(p[o+1]), Int(p[o+2])] }
    let corners = [px(1, 1), px(w - 2, 1), px(1, h - 2), px(w - 2, h - 2)]
    let bg = (0..<3).map { ch -> CGFloat in
        let v = corners.map { $0[ch] }.sorted(); return CGFloat(v[1] + v[2]) / 2 / 255
    }
    print(i.name, "crop", side, "bg", bg.map { Int($0 * 255) })
    let appDir = cat.appendingPathComponent("AppIcon\(i.name).appiconset")
    try! FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
    write(render(crop, bg: bg, size: 1024, scale: 0.88), appDir.appendingPathComponent("Icon.png"))
    setJSON(json("Icon.png"), appDir.appendingPathComponent("Contents.json"))
    let preDir = cat.appendingPathComponent("IconPreview\(i.name).imageset")
    try! FileManager.default.createDirectory(at: preDir, withIntermediateDirectories: true)
    write(render(crop, bg: bg, size: 180, scale: 0.88), preDir.appendingPathComponent("Preview.png"))
    setJSON("""
    {
      "images" : [
        {
          "filename" : "Preview.png",
          "idiom" : "universal"
        }
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }

    """, preDir.appendingPathComponent("Contents.json"))
}
