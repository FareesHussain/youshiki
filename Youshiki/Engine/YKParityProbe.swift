#if DEBUG
import ImageIO
import UIKit

/// Opt-in device smoke run. It reads real sources and fills caches, not the library.
@MainActor
enum YKParityProbe {
    static func run(context: YKAppContext) async -> String {
        var lines = ["Youshiki parity API smoke", ISO8601DateFormatter().string(from: Date())]
        do {
            let normal = YKFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
            let large = YKFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
            let tab = YKFont.preferredFont(forTextStyle: .caption2,
                compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
                maximumPointSize: 14)
            var badgeFits = false
            var titleFits = false
            var pillFits = false
            var valueRowFits = false
            UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge).performAsCurrent {
                badgeFits = YKFont.caption(11, .semibold, maximumPointSize: 14).lineHeight <= 20
                let title = YKFont.title(34, .semibold, maximumPointSize: 44)
                titleFits = title.pointSize <= 44 && title.pointSize >= 34
                let pill = YKPillToggle(title: "Popular")
                let size = pill.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
                pillFits = size.height >= max(YKSpace.hitTarget, YKFont.caption(13, .medium).lineHeight)
                let strip = YKPills(titles: ["Filter", "Sort"], inset: 0)
                let stripSize = strip.systemLayoutSizeFitting(
                    CGSize(width: 320, height: UIView.layoutFittingCompressedSize.height),
                    withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                pillFits = pillFits && stripSize.height >= YKFont.caption(13, .medium).lineHeight + YKSpace.sm * 2
                @MainActor
                func textFits(_ view: UIView) -> Bool {
                    if let label = view as? UILabel, let text = label.text, let font = label.font {
                        let fittedHeight = label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
                        return label.bounds.height + 1 >= fittedHeight && text.split(whereSeparator: { $0.isWhitespace }).allSatisfy {
                            (String($0) as NSString).size(withAttributes: [.font: font]).width <= label.bounds.width + 1
                        }
                    }
                    return view.subviews.allSatisfy { textFits($0) }
                }
                let row = YKLibrarySettingRow(symbol: "arrow.up.arrow.down", title: "Sort by",
                                             subtitle: "Order inside a category", value: "Last update")
                row.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
                let rowSize = row.systemLayoutSizeFitting(
                    CGSize(width: 354, height: UIView.layoutFittingCompressedSize.height),
                    withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                row.frame = CGRect(origin: .zero, size: rowSize)
                row.layoutIfNeeded()
                valueRowFits = textFits(row)
                let toggleRow = YKLibrarySettingRow(symbol: "folder", title: "Local source", subtitle: nil, value: nil)
                toggleRow.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
                let toggle = YKToggle()
                toggleRow.setAccessory(toggle)
                let toggleRowSize = toggleRow.systemLayoutSizeFitting(
                    CGSize(width: 354, height: UIView.layoutFittingCompressedSize.height),
                    withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                toggleRow.frame = CGRect(origin: .zero, size: toggleRowSize)
                toggleRow.layoutIfNeeded()
                valueRowFits = valueRowFits && textFits(toggleRow) && toggle.bounds.size == YKToggle.trackSize
                let setting = YKSettingRow(symbol: "tag", title: "Edit categories", subtitle: nil,
                                           accessory: .value, identifier: "probe.setting.value")
                setting.setDetail("0 categories")
                setting.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
                let settingSize = setting.systemLayoutSizeFitting(
                    CGSize(width: 354, height: UIView.layoutFittingCompressedSize.height),
                    withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
                setting.frame = CGRect(origin: .zero, size: settingSize)
                setting.layoutIfNeeded()
                let valueTap = CGPoint(x: setting.bounds.maxX - YKSpace.base - 4, y: setting.bounds.midY)
                valueRowFits = valueRowFits && textFits(setting) && setting.hitTest(valueTap, with: nil) === setting
            }
            guard UIFont(name: "Roboto-Regular", size: 17)?.familyName == "Roboto",
                  normal.familyName == "Roboto", large.familyName == "Roboto", large.pointSize > normal.pointSize,
                  tab.pointSize <= 14, tab.pointSize > 11, badgeFits, titleFits, pillFits, valueRowFits else {
                throw EngineFailure(message: "The bundled font, Dynamic Type scale or control layout failed.")
            }
            lines.append("PASS bundled Roboto and Dynamic Type: \(normal.pointSize)/\(large.pointSize)")
            lines.append("PASS fixed-height badge text at accessibility size")
            lines.append("PASS bounded custom top-bar text at accessibility size")
            lines.append("PASS filter pill text fits at accessibility size")
            lines.append("PASS shared scrollable pill row fits at accessibility size")
            lines.append("PASS shared value-row text and 51 x 31 toggle at accessibility size")
            lines.append("PASS settings value-row text and full-row tap target at accessibility size")
            let browseFailures = YKBrowseSelfCheck.run()
            guard browseFailures.isEmpty else {
                throw EngineFailure(message: browseFailures.joined(separator: "\n"))
            }
            lines.append("PASS browse merge and filter state checks")
            let libraryFilterFailures = YKLibraryFilterCheck.run()
            guard libraryFilterFailures.isEmpty else {
                throw EngineFailure(message: libraryFilterFailures.joined(separator: "\n"))
            }
            lines.append("PASS library lewd and category filter checks")
            let historyFilterFailures = YKHistoryFilterCheck.run()
            guard historyFilterFailures.isEmpty else {
                throw EngineFailure(message: historyFilterFailures.joined(separator: "\n"))
            }
            lines.append("PASS history filter checks")
            try await YKDownloadManager.runStateCheck()
            lines.append("PASS isolated download manifest, queue and recovery checks")
            let publishedDownloads = try await context.downloads.downloadedChapterIDs()
            lines.append("Published downloads on disk: \(publishedDownloads.count)")
            try await YKBackupService.runMergeCheck()
            lines.append("PASS isolated backup category and tracker merge checks")
            let calendar = Calendar.current
            let day = calendar.startOfDay(for: Date())
            guard let noon = calendar.date(byAdding: .hour, value: 12, to: day),
                  YKHistoryFormat.sectionTitle(day, preferences: context.preferences)
                    == YKHistoryFormat.sectionTitle(noon, preferences: context.preferences) else {
                throw EngineFailure(message: "A history day changed its section title with the time of day.")
            }
            lines.append("PASS history calendar-day grouping")
            let sources = try await YKEngineAPI.sources(paths: context.paths)
            lines.append("sources: \(sources.count)")
            let libraryBefore = try await context.library.entries()
            lines.append("library before: \(libraryBefore.count)")
            if ProcessInfo.processInfo.arguments.contains("-YoushikiOfflineCheck") {
                let state = try await context.reading.snapshot()
                guard let entry = libraryBefore.first(where: { $0.title == "One Piece" }),
                      let manga = state.mangas[entry.sourceID + "\u{1f}" + entry.mangaURL],
                      let chapter = state.chapters[manga.id]?
                        .filter({ publishedDownloads.contains($0.id) })
                        .min(by: { $0.number < $1.number }),
                      let files = try await context.downloads.pageURLs(chapterID: chapter.id),
                      !files.isEmpty else {
                    throw EngineFailure(message: "The saved One Piece chapter is not available offline.")
                }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 64,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                ]
                for file in files {
                    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                          image.width > 0, image.height > 0 else {
                        throw EngineFailure(message: "A downloaded page did not decode.")
                    }
                }
                guard try await context.library.entries() == libraryBefore else {
                    throw EngineFailure(message: "The offline check changed the owner library.")
                }
                lines.append("PASS saved chapter \(chapter.number): \(files.count) local pages extracted and decoded")
                lines.append("PASS owner library preserved")
                lines.append("No source HTTP call. Radio state, UI and gesture checks remain separate.")
                return lines.joined(separator: "\n") + "\n"
            }
            for (suffix, query) in [(".weebcentral", "one piece"), (".nhentaito", "english")] {
                guard let source = sources.first(where: { $0.packageName.hasSuffix(suffix) && $0.language == "en" }) else {
                    lines.append("FAIL \(suffix): installed English source is missing")
                    continue
                }
                do {
                    let result = try await YKEngineAPI.search(sourceID: source.id, query: query, page: 1)
                    guard !result.mangas.isEmpty, result.mangas.allSatisfy({ !$0.title.isEmpty && !$0.url.isEmpty }) else {
                        throw EngineFailure(message: "The source did not return usable manga records.")
                    }
                    lines.append("PASS \(suffix) search: \(result.mangas.count) records, next=\(result.hasNextPage)")
                    let filters = try await YKEngineAPI.filters(sourceID: source.id)
                    let filtered = try await YKEngineAPI.search(sourceID: source.id, query: query, page: 1, filters: filters)
                    guard !filtered.mangas.isEmpty else {
                        throw EngineFailure(message: "The source-default filter tree lost all search results.")
                    }
                    lines.append("PASS \(suffix) filter tree: \(filters.count) roots, \(filtered.mangas.count) results")
                    guard suffix == ".weebcentral" else { continue }
                    let popular = try await YKEngineAPI.popular(sourceID: source.id, page: 1)
                    lines.append("PASS popular: \(popular.mangas.count) records, next=\(popular.hasNextPage)")
                    if source.supportsLatest {
                        let latest = try await YKEngineAPI.latest(sourceID: source.id, page: 1)
                        lines.append("PASS latest: \(latest.mangas.count) records, next=\(latest.hasNextPage)")
                    }
                    guard let entry = libraryBefore.first(where: { $0.sourceID == source.id }) else {
                        throw EngineFailure(message: "No saved manga exists for the installed source.")
                    }
                    let manga = try await YKEngineAPI.details(sourceID: source.id, mangaURL: entry.mangaURL)
                    let chapters = try await YKEngineAPI.chapters(sourceID: source.id, mangaURL: entry.mangaURL)
                    try await context.reading.save(manga: manga, chapters: chapters)
                    NotificationCenter.default.post(name: .ykReadingChanged, object: nil)
                    guard let chapter = chapters.filter({ $0.number >= 0 }).min(by: { $0.number < $1.number }) ?? chapters.last else {
                        throw EngineFailure(message: "The saved manga returned no chapters.")
                    }
                    let pages = try await YKEngineAPI.pages(sourceID: source.id, chapter: chapter)
                    guard let page = pages.first else {
                        throw EngineFailure(message: "The chapter returned no pages.")
                    }
                    let image = try await context.images.image(sourceID: source.id, url: page.pageURL, kind: .page)
                    guard image.size.width > 0, image.size.height > 0,
                          let path = context.images.cachedURL(sourceID: source.id, url: page.pageURL, kind: .page),
                          FileManager.default.fileExists(atPath: path.path) else {
                        throw EngineFailure(message: "The real page did not decode into a durable cache file.")
                    }
                    lines.append("PASS detail/chapters/pages: \(chapters.count)/\(pages.count)")
                    lines.append("PASS page decode: \(Int(image.size.width))x\(Int(image.size.height))")
                    if let thumbnail = manga.thumbnailURL, !thumbnail.isEmpty {
                        let cover = try await context.images.image(sourceID: source.id, url: thumbnail, kind: .cover)
                        guard cover.size.width > 0, cover.size.height > 0 else {
                            throw EngineFailure(message: "The cover did not decode.")
                        }
                        lines.append("PASS cover decode: \(Int(cover.size.width))x\(Int(cover.size.height))")
                    } else {
                        throw EngineFailure(message: "The saved manga has no real thumbnail URL.")
                    }
                    let cached = try await context.images.image(sourceID: source.id, url: page.pageURL, kind: .page)
                    guard cached.size == image.size else {
                        throw EngineFailure(message: "The repeated cached image changed size.")
                    }
                    lines.append("PASS repeated cache read")
                } catch {
                    lines.append("FAIL \(suffix): \(safe(error))")
                }
            }
            let libraryAfter = try await context.library.entries()
            guard libraryAfter == libraryBefore else {
                throw EngineFailure(message: "The API smoke changed the owner library.")
            }
            lines.append("PASS owner library preserved")
        } catch {
            lines.append("FAIL preparation: \(safe(error))")
        }
        lines.append("UI, radio-off, gesture and authenticated tracking checks are separate device checks.")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func safe(_ error: any Error) -> String {
        error.localizedDescription.replacingOccurrences(
            of: #"https?://\S+"#, with: "[URL]", options: .regularExpression)
    }
}
#endif
