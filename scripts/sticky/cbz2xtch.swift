#!/usr/bin/env swift
// CBZ chapters -> XTCH books and index.json, for CrossPoint Reader on a reTerminal Sticky.
//
//   swift scripts/sticky/cbz2xtch.swift <cbz-folder> <out-folder> [gamma]
//   python3 -m http.server 8080 --directory <out-folder>
//   swift scripts/sticky/cbz2xtch.swift --check
//
// The Sticky reads index.json through the CrossPoint SD-card plugin in scripts/sticky/device.json.
// The XTCH layout follows CrossPoint lib/Xtc and XtcReaderActivity: a 56-byte header, 256 bytes of
// metadata at 0x38, 16-byte page entries, then XTH pages. An XTH page is two bit planes of
// right-to-left columns, 8 rows per byte, MSB on top. Values: 0 white, 1 dark, 2 light, 3 black.

import CoreGraphics
import Foundation
import ImageIO

let W = 480, H = 800, colBytes = (H + 7) / 8, plane = W * colBytes
let latest = 100  // ponytail: index only the newest 100 chapters. The plugin parses index.json in one piece.

/// Draws `image` aspect-fit on white into a W x h grey canvas. Row 0 is the top row.
func grey(_ image: CGImage, height h: Int) -> [UInt8] {
    var px = [UInt8](repeating: 255, count: W * h)
    px.withUnsafeMutableBytes { buf in
        let ctx = CGContext(data: buf.baseAddress, width: W, height: h, bitsPerComponent: 8, bytesPerRow: W,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        ctx.interpolationQuality = .high
        let s = min(Double(W) / Double(image.width), Double(h) / Double(image.height))
        let w = Double(image.width) * s, ih = Double(image.height) * s
        ctx.draw(image, in: CGRect(x: (Double(W) - w) / 2, y: (Double(h) - ih) / 2, width: w, height: ih))
    }
    return px
}

/// One source image as W x H grey pages, in reading order.
func pages(_ image: CGImage) -> [[UInt8]] {
    let w = image.width, h = image.height
    if w > h {  // ponytail: a spread splits right half first (manga). Add a flag for left-to-right comics.
        return [CGRect(x: w / 2, y: 0, width: w - w / 2, height: h), CGRect(x: 0, y: 0, width: w / 2, height: h)]
            .compactMap { image.cropping(to: $0) }.flatMap(pages)
    }
    guard h * 2 > w * 5 else { return [grey(image, height: H)] }
    let strip = grey(image, height: h * W / w)  // a long strip (webtoon): fit the width, cut screen-high slices
    return stride(from: 0, to: strip.count, by: W * H).map { start in
        Array(strip[start..<min(start + W * H, strip.count)])
            + [UInt8](repeating: 255, count: max(0, start + W * H - strip.count))
    }
}

/// Floyd-Steinberg to the four panel levels, packed as XTH bit planes.
func xth(_ px: [UInt8], gamma: Double) -> [UInt8] {
    let lut = (0..<256).map { Float(pow(Double($0) / 255, gamma) * 255) }
    var f = px.map { lut[Int($0)] }
    var bits = [UInt8](repeating: 0, count: plane * 2)
    let value: [UInt8] = [3, 1, 2, 0]  // level black, dark, light, white -> XTH value
    for y in 0..<H {
        for x in 0..<W {
            let i = y * W + x
            let level = min(3, max(0, Int((f[i] / 85).rounded())))
            let err = f[i] - Float(level * 85)
            if x + 1 < W { f[i + 1] += err * 7 / 16 }
            if y + 1 < H {
                if x > 0 { f[i + W - 1] += err * 3 / 16 }
                f[i + W] += err * 5 / 16
                if x + 1 < W { f[i + W + 1] += err / 16 }
            }
            let v = value[level], byte = (W - 1 - x) * colBytes + y / 8, mask = UInt8(0x80 >> (y % 8))
            if v & 2 != 0 { bits[byte] |= mask }
            if v & 1 != 0 { bits[plane + byte] |= mask }
        }
    }
    return bits
}

/// The XTCH container: header, metadata, page table, XTH pages.
func xtch(title: String, author: String, pages: [[UInt8]]) -> Data {
    var d = Data()
    func le<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func text(_ s: String, _ size: Int) {  // NUL-terminated UTF-8, cut on a scalar boundary
        var b: [UInt8] = []
        for u in s.unicodeScalars {
            let c = Array(String(u).utf8)
            if b.count + c.count >= size { break }
            b += c
        }
        d.append(contentsOf: b + [UInt8](repeating: 0, count: size - b.count))
    }
    let pageSize = 22 + plane * 2, table = 0x38 + 256, first = table + 16 * pages.count
    d.append(contentsOf: Array("XTCH".utf8) + [1, 0])
    le(UInt16(pages.count))
    d.append(contentsOf: [0, 1, 0, 0])  // pages in file order, metadata, no thumbnails, no chapters
    le(UInt32(0))
    for offset in [0x38, table, first, 0] { le(UInt64(offset)) }
    le(UInt64(0))  // chapter offset and padding
    text(title, 128)
    text(author, 64)
    d.append(Data(count: 64))  // publisher, language, time, cover, chapter count, reserved
    for i in pages.indices {
        le(UInt64(first + i * pageSize))
        le(UInt32(pageSize))
        le(UInt16(W))
        le(UInt16(H))
    }
    for p in pages {
        d.append(contentsOf: Array("XTH".utf8) + [0])
        le(UInt16(W))
        le(UInt16(H))
        d.append(contentsOf: [0, 0])  // colour mode, compression
        le(UInt32(plane * 2))
        le(UInt64(0))  // optional MD5
        d.append(contentsOf: p)
    }
    return d
}

/// Every image in a CBZ, in natural name order, as XTH pages.
func convert(_ cbz: URL, gamma: Double) throws -> [[UInt8]] {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-x", "-k", cbz.path, tmp.path])
    ditto.waitUntilExit()
    guard ditto.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
    let files = (FileManager.default.enumerator(at: tmp, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
        .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    return files.flatMap { url -> [[UInt8]] in
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [] }  // ComicInfo.xml, folders
        return pages(image).map { xth($0, gamma: gamma) }
    }
}

/// Self-check against the pixel read in CrossPoint XtcReaderActivity.
func check() {
    func image(_ w: Int, _ h: Int, black: CGRect) -> CGImage {  // CG origin is bottom-left
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(black)
        return ctx.makeImage()!
    }
    func pixel(_ bits: [UInt8], _ x: Int, _ y: Int) -> UInt8 {
        let byte = (W - 1 - x) * colBytes + y / 8, shift = 7 - y % 8
        return (bits[byte] >> shift & 1) << 1 | bits[plane + byte] >> shift & 1
    }
    let left = xth(pages(image(W, H, black: CGRect(x: 0, y: 0, width: W / 2, height: H)))[0], gamma: 1)
    precondition(pixel(left, 10, 400) == 3 && pixel(left, W - 10, 400) == 0, "column order")
    let top = xth(pages(image(W, H, black: CGRect(x: 0, y: H / 2, width: W, height: H / 2)))[0], gamma: 1)
    precondition(pixel(top, 240, 10) == 3 && pixel(top, 240, H - 10) == 0, "row order")
    let spread = pages(image(2 * W, H, black: CGRect(x: W, y: 0, width: W, height: H))).map { xth($0, gamma: 1) }
    precondition(spread.count == 2 && pixel(spread[0], 240, 400) == 3 && pixel(spread[1], 240, 400) == 0, "spread")
    let strip = pages(image(W, 2 * H + 100, black: CGRect(x: 0, y: 0, width: W, height: 2 * H + 100)))
    precondition(strip.count == 3 && strip[2][99 * W] == 0 && strip[2][100 * W] == 255, "strip")
    precondition(pixel(xth([UInt8](repeating: 85, count: W * H), gamma: 1), 9, 9) == 1, "dark grey")
    precondition(pixel(xth([UInt8](repeating: 170, count: W * H), gamma: 1), 9, 9) == 2, "light grey")
    let file = [UInt8](xtch(title: "T", author: "A", pages: [left, top]))
    func u32(_ at: Int) -> Int { (0..<4).reduce(0) { $0 | Int(file[at + $1]) << (8 * $1) } }
    let second = u32(0x138 + 16)
    precondition(Array(file[0..<6]) == Array("XTCH".utf8) + [1, 0] && u32(6) & 0xFFFF == 2, "header")
    precondition(file[0x38] == UInt8(ascii: "T") && file[0xB8] == UInt8(ascii: "A"), "metadata")
    precondition(second == 0x138 + 32 + 22 + 2 * plane && u32(second) == 0x0048_5458, "page table")
    precondition(file.count == second + 22 + 2 * plane && Array(file[(second + 22)...]) == top, "page data")
    print("check: ok")
}

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--check"] {
    check()
    exit(0)
}
guard args.count == 2 || args.count == 3, let gamma = Double(args.count == 3 ? args[2] : "1") else {
    print("usage: swift cbz2xtch.swift <cbz-folder> <out-folder> [gamma] | --check")
    exit(2)
}
let fm = FileManager.default
let src = URL(fileURLWithPath: args[0]).resolvingSymlinksInPath()
let out = URL(fileURLWithPath: args[1])
func modified(_ url: URL) -> Date {
    (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
}
let chapters = (fm.enumerator(at: src, includingPropertiesForKeys: [.contentModificationDateKey])?.allObjects as? [URL] ?? [])
    .filter { $0.pathExtension.lowercased() == "cbz" }
    .sorted { modified($0) > modified($1) }
    .prefix(latest)
var index: [[String: String]] = []
for cbz in chapters {
    let parts = cbz.resolvingSymlinksInPath().pathComponents.dropFirst(src.pathComponents.count)
    let rel = (parts.joined(separator: "/") as NSString).deletingPathExtension + ".xtch"
    let target = out.appendingPathComponent(rel)
    let series = cbz.deletingLastPathComponent().lastPathComponent
    let chapter = cbz.deletingPathExtension().lastPathComponent  // Mihon names end in "_" + 6 hex of the URL hash
        .replacingOccurrences(of: "_[0-9a-f]{6}$", with: "", options: .regularExpression)
    if modified(target) < modified(cbz) {
        do {
            let pages = try convert(cbz, gamma: gamma)
            guard !pages.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try xtch(title: "\(series) - \(chapter)", author: series, pages: pages).write(to: target, options: .atomic)
            print("\(pages.count) pages: \(rel)")
        } catch {
            print("skipped \(rel): \(error.localizedDescription)")
            continue
        }
    }
    index.append(["title": chapter, "author": series, "url": rel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!])
}
try fm.createDirectory(at: out, withIntermediateDirectories: true)
try JSONSerialization.data(withJSONObject: index, options: [.prettyPrinted, .withoutEscapingSlashes])
    .write(to: out.appendingPathComponent("index.json"), options: .atomic)
print("index.json: \(index.count) chapters")
