import CoreGraphics
import Foundation
import ImageIO

/// Runnable check for the image cache: stable keys, atomic custom-cover publish, eviction,
/// clear isolation and tall-page downsampling.
///
/// Run from the repository root:
///   xcrun swiftc Youshiki/Policy/YoushikiPolicy.swift Youshiki/Store/AppPaths.swift \
///     Youshiki/Store/YKImageLoader.swift tests/ImageCacheCheck.swift -o /tmp/image-cache-check
///     && /tmp/image-cache-check
@main
struct ImageCacheCheck {
    static func main() async throws {
        func expect(_ condition: Bool, _ message: String) {
            precondition(condition, message)
        }

        let sandbox = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("youshiki-image-cache-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let root = sandbox.appendingPathComponent("root", isDirectory: true)
        let caches = sandbox.appendingPathComponent("caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)

        let paths = AppPaths(root: root, caches: caches)
        let disk = YKImageDisk(paths: paths, coverLimit: 250, pageLimit: 1_000_000)

        // Stable key: SHA256(sourceID + U+001F + opaque URL). The literal comes from an
        // independent implementation, so a separator or encoding change fails the check.
        expect(YKImageDisk.cacheKey(sourceID: "s1", url: "/onepiece/1")
            == "4f39a7d49e6350532e138a2f0a607d895c676afaeab40bc82bd5678f4ebc3f74",
            "cache key must be SHA256(sourceID + U+001F + url)")

        let coverKey = YKImageDisk.cacheKey(sourceID: "s1", url: "/cover")
        let coverURL = YKImageDisk.fileURL(key: coverKey, kind: .cover, root: root)
        expect(coverURL.path.hasPrefix(root.path + "/Covers/"), "covers live under root/Covers")
        expect(coverURL.lastPathComponent == coverKey + ".img", "cover file uses the key")

        let pageKey = YKImageDisk.cacheKey(sourceID: "s1", url: "/page")
        let pageURL = YKImageDisk.fileURL(key: pageKey, kind: .page, root: root)
        expect(pageURL.path.hasPrefix(root.path + "/Pages/"), "pages live under root/Pages")

        // A valid image fixture, written by CoreGraphics, not copied from app resources.
        let imageURL = sandbox.appendingPathComponent("fixture.png")
        try writePNG(width: 24, height: 36, to: imageURL)
        let imageBytes = try Data(contentsOf: imageURL)
        expect(imageBytes.count >= 12, "fixture is a real image file")

        // Existing cache file is found without the engine.
        try imageBytes.write(to: coverURL)
        let existingCover = await disk.existing(coverKey, kind: .cover)
        expect(existingCover == coverURL, "cached cover is found")
        // A new store over the same root finds the file with no engine, as after a relaunch.
        let coldDisk = YKImageDisk(paths: paths)
        let offlineCover = await coldDisk.existing(coverKey, kind: .cover)
        expect(offlineCover == coverURL, "cache lookup survives a new store")

        // A truncation is deleted, not returned as an image.
        let truncatedKey = YKImageDisk.cacheKey(sourceID: "s1", url: "/truncated")
        let truncatedURL = YKImageDisk.fileURL(key: truncatedKey, kind: .cover, root: root)
        try Data([0xFF, 0xD8]).write(to: truncatedURL)
        let truncated = await disk.existing(truncatedKey, kind: .cover)
        expect(truncated == nil, "short file is rejected")
        expect(!FileManager.default.fileExists(atPath: truncatedURL.path), "short file is removed")

        // Disk eviction removes the oldest cover until the cache is under its limit.
        try await disk.clear(.cover)
        for index in 0..<3 {
            let key = String(repeating: "a", count: 63) + String(index)
            let url = YKImageDisk.fileURL(key: key, kind: .cover, root: root)
            try Data(repeating: UInt8(index + 1), count: 100).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: Double(index + 1) * 100)],
                ofItemAtPath: url.path
            )
        }
        let coverBytesBeforeTrim = await disk.totalBytes(.cover)
        expect(coverBytesBeforeTrim == 300, "three covers take 300 bytes")
        await disk.trim(.cover, protecting: nil)
        let bytesAfterTrim = await disk.totalBytes(.cover)
        expect(bytesAfterTrim == 200, "eviction keeps the cache under the limit")
        let oldest = YKImageDisk.fileURL(key: String(repeating: "a", count: 63) + "0",
                                         kind: .cover, root: root)
        expect(!FileManager.default.fileExists(atPath: oldest.path), "oldest cover is evicted")

        // A protected file is the one the current request still needs. It is the oldest
        // file, so an unprotected trim would evict it first.
        let protected = YKImageDisk.fileURL(key: String(repeating: "a", count: 63) + "1",
                                            kind: .cover, root: root)
        let rejectedKey = String(repeating: "a", count: 63) + "2"
        let rejected = YKImageDisk.fileURL(key: rejectedKey, kind: .cover, root: root)
        let added = YKImageDisk.fileURL(key: String(repeating: "b", count: 64),
                                        kind: .cover, root: root)
        try Data(repeating: 9, count: 100).write(to: added)
        await disk.trim(.cover, protecting: protected)
        expect(FileManager.default.fileExists(atPath: protected.path), "protected file survives trim")
        expect(!FileManager.default.fileExists(atPath: rejected.path), "an unprotected old file is evicted")

        // Clear isolation: downloads, runtime files and custom covers are not cache.
        try await disk.clear(nil)
        try imageBytes.write(to: pageURL)
        let mangaID = "s1\u{1F}/custom"
        try await disk.setCustomCover(mangaID: mangaID, sourceURL: imageURL)
        let downloads = root.appendingPathComponent("Downloads/chapter/page.img")
        let runtime = root.appendingPathComponent("Runtime/state.img")
        try FileManager.default.createDirectory(at: downloads.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: runtime.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(repeating: 7, count: 64).write(to: downloads)
        try Data(repeating: 8, count: 64).write(to: runtime)

        try await disk.clear(.cover)
        expect(FileManager.default.fileExists(atPath: pageURL.path), "cover clear keeps pages")
        expect(FileManager.default.fileExists(atPath: downloads.path), "cover clear keeps downloads")
        expect(FileManager.default.fileExists(atPath: runtime.path), "cover clear keeps runtime")
        let customAfterCoverClear = await disk.customCover(mangaID: mangaID)
        expect(customAfterCoverClear != nil, "cover clear keeps custom covers")

        try await disk.clear(.page)
        expect(!FileManager.default.fileExists(atPath: pageURL.path), "page clear removes pages")
        expect(FileManager.default.fileExists(atPath: downloads.path), "page clear keeps downloads")
        let customAfterPageClear = await disk.customCover(mangaID: mangaID)
        expect(customAfterPageClear != nil, "page clear keeps custom covers")

        // Custom cover publish is validated and atomic: a bad source cannot replace a good cover.
        let customURL = try require(customAfterPageClear)
        let published = try Data(contentsOf: customURL)
        expect(published == imageBytes, "custom cover keeps the source bytes")
        let reopened = YKImageDisk(paths: paths)
        let reopenedCover = await reopened.customCover(mangaID: mangaID)
        expect(reopenedCover == customURL, "custom cover is durable in a new store")

        let corruptSource = sandbox.appendingPathComponent("corrupt.bin")
        try Data("not an image".utf8).write(to: corruptSource)
        var rejectedPublish = false
        do {
            try await disk.setCustomCover(mangaID: mangaID, sourceURL: corruptSource)
        } catch {
            rejectedPublish = true
        }
        expect(rejectedPublish, "a non-image custom cover is rejected")
        let keptBytes = try Data(contentsOf: customURL)
        expect(keptBytes == imageBytes, "failed publish keeps the old cover")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: customURL.deletingLastPathComponent().path)
        expect(!leftovers.contains { $0.hasSuffix(".tmp") || $0.hasSuffix(".part") },
               "atomic publish leaves no temporary file")

        try await disk.removeCustomCover(mangaID: mangaID)
        let removedCover = await disk.customCover(mangaID: mangaID)
        expect(removedCover == nil, "custom cover removal")

        // Tall pages keep width. A 100 x 20000 page must not become 4096 px high.
        let tallURL = sandbox.appendingPathComponent("tall.png")
        try writePNG(width: 100, height: 20_000, to: tallURL)
        let tall = try YKImageDecoder.decode(url: tallURL, kind: .page, maximumPixel: 4_096)
        expect(tall.cgImage.width == 100, "tall page keeps its source width")
        expect(tall.cgImage.height > 4_096, "tall page is not capped to 4096 high")

        // A page that exceeds the decoded-memory budget gives up some width, not its aspect.
        let scale = YKImageDecoder.targetScale(kind: .page,
                                               maximumPixel: 4_096,
                                               width: 2_000,
                                               height: 20_000)
        let scaledWidth = 2_000.0 * scale
        let scaledPixels = 2_000.0 * 20_000.0 * scale * scale
        expect(scale < 1 && scale > 0, "budget scales a 40 MP page")
        expect(scaledWidth > 1_500, "budget keeps a readable width")
        expect(scaledPixels * 4 <= Double(YoushikiPolicy.pageDecodedBytes) + 1, "decoded page fits budget")

        let coverScale = YKImageDecoder.targetScale(kind: .cover,
                                                    maximumPixel: 600,
                                                    width: 1_000,
                                                    height: 1_500)
        expect(abs(coverScale - 0.4) < 0.001, "cover limits its longest side")

        // Corrupt bytes fail validation and decoding with an error a caller can show.
        var invalidMagic = false
        do {
            try YKImageDecoder.validateMagic(at: corruptSource)
        } catch {
            invalidMagic = true
        }
        expect(invalidMagic, "bad magic is rejected")
        var undecodable = false
        do {
            _ = try YKImageDecoder.decode(url: corruptSource, kind: .cover, maximumPixel: 600)
        } catch {
            undecodable = true
        }
        expect(undecodable, "corrupt file does not decode")

        print("PASS image cache: stable key, cached lookup, short-file repair, eviction, clear isolation, "
            + "atomic custom cover, durable reopen, tall-page width, decoded budget, corrupt rejection")
    }

    private static func require<T>(_ value: T?) throws -> T {
        guard let value else { throw CheckFailure(message: "required value is nil") }
        return value
    }

    private static func writePNG(width: Int, height: Int, to url: URL) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CheckFailure(message: "cannot create bitmap context")
        }
        context.setFillColor(CGColor(red: 0.4, green: 0.2, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                               "public.png" as CFString,
                                                               1,
                                                               nil) else {
            throw CheckFailure(message: "cannot create PNG destination")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CheckFailure(message: "cannot write PNG")
        }
    }
}

private struct CheckFailure: Error {
    let message: String
}
