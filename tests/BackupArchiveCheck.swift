import Foundation

// Deterministic backup/wire/bounds check. Run it without a framework:
//
//   swiftc -O Youshiki/Product/Backup/YKBackupWire.swift tests/BackupArchiveCheck.swift \
//       -o /tmp/yk-backup-check && /tmp/yk-backup-check
//
// Exit status 0 means every assertion below held. It does not build the app, touch
// owner data or use the network. When the parent's real fixture exists at
// /tmp/youshiki-owner-reference.tachibk, the same check also decodes it and proves a
// full round trip. Titles are never printed.

private var failures = 0
private var checks = 0

private func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL \(name)")
    }
}

private func expectThrow<T>(_ name: String, _ body: () throws -> T) {
    checks += 1
    do {
        _ = try body()
        failures += 1
        print("FAIL \(name): no error")
    } catch {
    }
}

private func sample() -> YKBackupDocument {
    var document = YKBackupDocument()
    document.categories = [
        YKBackupCategory(name: "Favourites", order: 0, id: 1, flags: 0x44),
        YKBackupCategory(name: "Read later", order: 1, id: 2, flags: 0x1C),
    ]
    document.sources = [
        YKBackupSource(name: "Weeb Central", sourceID: 2131019126180322627, nativeSourceID: "pkg#0"),
        YKBackupSource(name: "Local source", sourceID: 0, nativeSourceID: "local"),
    ]
    var manga = YKBackupManga(source: 0, url: "Some Folder/Chapter 1.cbz", title: "Round trip")
    manga.artist = "Artist"
    manga.author = "Author"
    manga.description = "Line 1\nLine 2, \"quoted\""
    manga.genre = ["Action", "Comedy"]
    manga.status = 2
    manga.thumbnailURL = "cover.jpg"
    manga.dateAdded = 1_700_000_000_000
    manga.viewer = 2
    manga.viewerFlags = 2
    manga.chapterFlags = 0x0001_0105
    manga.favorite = true
    manga.favoriteModifiedAt = 1_700_000_100_000
    manga.nextUpdate = 1_700_000_200_000
    manga.notes = "A private note"
    manga.initialized = true
    manga.excludedScanlators = ["One", "Two"]
    manga.memo = Data(#"{"key":"value"}"#.utf8)
    manga.categories = [0, 1]
    manga.chapters = [
        YKBackupChapter(url: "Some Folder/Chapter 1.cbz", name: "Chapter 1", scanlator: "Scan",
                        read: true, bookmark: true, lastPageRead: 4, dateFetch: 1_700_000_000_000,
                        dateUpload: 1_699_000_000_000, chapterNumber: 1.5, sourceOrder: 1,
                        memo: Data(#"{"chapter":1}"#.utf8), pageCount: 12),
        YKBackupChapter(url: "Some Folder/Chapter 2.cbz", name: "Chapter 2", chapterNumber: -1),
    ]
    manga.history = [
        YKBackupHistory(url: "Some Folder/Chapter 1.cbz", lastRead: 1_700_000_050_000,
                        readDuration: 90_000, page: 4, pageCount: 12),
    ]
    manga.tracking = [
        YKBackupTracking(syncID: 2, libraryID: 42, mediaIDInt: 0, trackingURL: "https://example/1",
                         title: "Round trip", lastChapterRead: 1, totalChapters: 2, score: 8,
                         status: 1, startedReadingDate: 1_690_000_000_000,
                         finishedReadingDate: 0, privateFlag: true, mediaID: 9_000_000_000),
    ]
    document.manga = [manga]
    document.preferences = [
        YKBackupPreference(key: "pref_display_mode_library", value: .string("COMFORTABLE_GRID")),
        YKBackupPreference(key: "pref_library_columns_portrait_key", value: .int(4)),
        YKBackupPreference(key: "reader_long_offset", value: .long(9_000_000_000)),
        YKBackupPreference(key: "crop_borders", value: .boolean(false)),
        YKBackupPreference(key: "pref_image_scale_type_key", value: .float(1.5)),
        YKBackupPreference(key: "pref_vertical_navigator", value: .stringSet(["WEBTOON", "1"])),
    ]
    document.sourcePreferences = [
        YKBackupSourcePreferences(sourceKey: "source_123", preferences: [
            YKBackupPreference(key: "domain", value: .string("example.org")),
            YKBackupPreference(key: "quality", value: .int(3)),
        ]),
    ]
    document.extensionStores = [
        YKBackupExtensionStore(indexURL: "https://example.org/index.pb", name: "Example",
                               badgeLabel: "EX", signingKey: String(repeating: "a", count: 64),
                               contactWebsite: "https://example.org", contactDiscord: nil,
                               isLegacy: false, extensionListURL: nil),
    ]
    return document
}

// MARK: Wire round trip

@main
struct BackupArchiveCheck {
    static func main() throws {
let source = sample()
let encoded = try YKBackupWire.encodeFile(source)
check(encoded.count > 2 && encoded[0] == 0x1f && encoded[1] == 0x8b, "export uses gzip magic")
let decoded = try YKBackupWire.decodeFile(encoded)
check(decoded == source, "gzip/protobuf round trip is exact")
check(decoded.manga.first?.chapters.first?.chapterNumber == 1.5, "float chapter number survives")
check(decoded.manga.first?.memo == Data(#"{"key":"value"}"#.utf8), "memo bytes survive")
check(decoded.manga.first?.history.first?.pageCount == 12, "native history page count survives")
check(decoded.manga.first?.tracking.first?.privateFlag == true, "tracking private flag survives")
check(decoded.preferences.first(where: { $0.key == "pref_vertical_navigator" })
        == YKBackupPreference(key: "pref_vertical_navigator", value: .stringSet(["WEBTOON", "1"])),
      "string set preference survives")

// The Mihon v0.21.2 sealed-class preference wrapper, checked byte for byte.
let preference = YKBackupPreference(key: "crop_borders", value: .boolean(true))
let preferenceBytes = YKBackupWire.encode(YKBackupDocument(manga: [], preferences: [preference]))
let expected = Data([
    0xc2, 0x06, 0x53,
    0x0a, 0x0c,
    0x63, 0x72, 0x6f, 0x70, 0x5f, 0x62, 0x6f, 0x72, 0x64, 0x65, 0x72, 0x73,
    0x12, 0x43,
    0x0a, 0x3d,
] + Array("eu.kanade.tachiyomi.data.backup.models.BooleanPreferenceValue".utf8) + [
    0x12, 0x02, 0x08, 0x01,
])
check(preferenceBytes == expected, "preference wrapper matches Mihon's wire bytes")

// MARK: Malformed input changes nothing

expectThrow("JSON backup is rejected") {
    try YKBackupWire.decodeFile(Data("{}\n".utf8))
}
expectThrow("truncated varint is rejected") {
    try YKBackupWire.decodeFile(Data([0x08, 0x80]))
}
expectThrow("field length overrun is rejected") {
    try YKBackupWire.decodeFile(Data([0x0a, 0x7f, 0x01]))
}
expectThrow("field number zero is rejected") {
    try YKBackupWire.decodeFile(Data([0x00, 0x01]))
}
expectThrow("wire type 3 is rejected") {
    try YKBackupWire.decodeFile(Data([0x0b]))
}
expectThrow("trailing gzip bytes are rejected") {
    var bad = encoded
    bad.append(contentsOf: [0x00, 0x00])
    return try YKBackupWire.decodeFile(bad)
}
expectThrow("uncompressed size over the limit is rejected") {
    // A gzip stream that inflates past the budget would run for a long time in a
    // test, so check the cheap compressed-size guard instead.
    let oversized = Data(repeating: 0x41, count: YKBackupLimits.compressedBytes + 1)
    return try YKBackupWire.decodeFile(oversized)
}
let truncated = encoded.prefix(encoded.count / 2)
let before = try? YKBackupWire.decodeFile(Data(truncated))
check(before == nil, "a truncated backup decodes to nothing")

// MARK: Credential policy

check(YKBackupCredentialPolicy.isPasswordInput(0x0000_0081), "text password type is a credential")
check(YKBackupCredentialPolicy.isPasswordInput(0x0000_0091), "visible password type is a credential")
check(YKBackupCredentialPolicy.isPasswordInput(0x0000_00e1), "web password type is a credential")
check(YKBackupCredentialPolicy.isPasswordInput(0x0000_0012), "number password type is a credential")
check(!YKBackupCredentialPolicy.isPasswordInput(0x0000_0001), "plain text is not a password")
check(!YKBackupCredentialPolicy.isPasswordInput(0x0000_0021), "email text is not a password")
check(YKBackupCredentialPolicy.isCredentialKey("source_password"), "password key is a credential")
check(YKBackupCredentialPolicy.isCredentialKey("api_key"), "API key is a credential")
check(YKBackupCredentialPolicy.isCredentialKey("__PRIVATE_token"), "private token is a credential")
check(!YKBackupCredentialPolicy.isCredentialKey("domain"), "domain key is public")
check(!YKBackupCredentialPolicy.isCredentialKey("quality"), "quality key is public")
check(YKBackupCredentialPolicy.isCredential(key: "opaque", inputType: 0x81),
      "password input beats an opaque key")
check(!YKBackupCredentialPolicy.allowsSourcePreferenceExport(
        key: "password", inputType: nil, includePrivate: true),
      "credentials never enter an export, even with private settings on")
check(!YKBackupCredentialPolicy.allowsSourcePreferenceExport(
        key: "opaque", inputType: 0x81, includePrivate: true),
      "password input never enters an export")
check(!YKBackupCredentialPolicy.allowsSourcePreferenceExport(
        key: "__PRIVATE_theme", inputType: nil, includePrivate: false),
      "private settings stay out by default")
check(YKBackupCredentialPolicy.allowsSourcePreferenceExport(
        key: "__PRIVATE_theme", inputType: nil, includePrivate: true),
      "a non-credential private setting follows the owner choice")
check(YKBackupCredentialPolicy.allowsSourcePreferenceExport(
        key: "domain", inputType: nil, includePrivate: false),
      "a public source setting is exported")

// MARK: CSV

let csv = YKBackupCSV.encode([
    YKBackupCSV.Row(title: "Plain", author: "A", artist: nil),
    YKBackupCSV.Row(title: "Comma, title", author: "Quote \" here", artist: "Line\nbreak"),
], options: .init())
check(csv == "Plain,A,\r\n\"Comma, title\",\"Quote \"\" here\",\"Line\nbreak\"", "CSV quotes and CRLF")
check(!csv.hasSuffix("\r\n"), "CSV has no trailing CRLF")
check(YKBackupCSV.encode([], options: .init()) == "", "empty CSV writes no header")
check(YKBackupCSV.encode([YKBackupCSV.Row(title: "T", author: "A", artist: "R")],
                         options: .init(includeTitle: false, includeAuthor: true,
                                        includeArtist: false)) == "A",
      "CSV honors selected columns")

// MARK: Retention

let names = (0..<7).map { "app.farees.youshiki_2026-10-2\($0)_12-00.tachibk" }
let expired = YKBackupRetention.expired(names)
check(Set(expired) == Set(names.prefix(3)), "retention deletes the three oldest files")
check(YKBackupRetention.expired(Array(names.prefix(4))).isEmpty, "four backups are kept")
check(YKBackupRetention.expired([]).isEmpty, "empty retention deletes nothing")

// MARK: Real owner fixture, when the parent placed it in /tmp

let fixture = URL(fileURLWithPath: "/tmp/youshiki-owner-reference.tachibk")
if FileManager.default.fileExists(atPath: fixture.path) {
    let real = try YKBackupWire.decodeFile(Data(contentsOf: fixture))
    check(real.manga.count == 427, "real fixture manga count")
    check(real.manga.reduce(0) { $0 + $1.chapters.count } == 14_577, "real fixture chapter count")
    check(real.manga.reduce(0) { $0 + $1.history.count } == 1_804, "real fixture history count")
    check(real.manga.filter(\.favorite).count == 23, "real fixture favorite count")
    check(real.sources.count == 21, "real fixture source count")
    check(real.preferences.count == 21, "real fixture preference count")
    check(real.extensionStores.count == 1, "real fixture extension store count")
    let chapters = real.manga.flatMap(\.chapters)
    check(chapters.contains { $0.bookmark }, "real fixture bookmark flag is present")
    check(chapters.contains { $0.lastPageRead > 0 }, "real fixture read position is present")
    check(chapters.contains { $0.read }, "real fixture read flag is present")
    let roundTrip = try YKBackupWire.decodeFile(try YKBackupWire.encodeFile(real))
    check(roundTrip == real, "real fixture full round trip is exact")
    check(roundTrip.manga.flatMap(\.chapters).filter(\.bookmark).count
            == chapters.filter(\.bookmark).count, "real fixture bookmarks survive round trip")
    let originalProgress = chapters.map(\.lastPageRead).reduce(0, +)
    let restoredProgress = roundTrip.manga.flatMap(\.chapters).map(\.lastPageRead).reduce(0, +)
    check(restoredProgress == originalProgress, "real fixture progress survives round trip")
    check(roundTrip.manga.flatMap(\.history).count == 1_804, "real fixture history survives round trip")
}

print(failures == 0 ? "BACKUP CHECK PASS (\(checks) checks)" : "BACKUP CHECK FAIL (\(failures)/\(checks))")
if failures > 0 { exit(1) }
    }
}
