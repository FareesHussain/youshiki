#if DEBUG
import CryptoKit
import Foundation

/// Device gates for the Java engine.
/// `-YoushikiEngineCheck` downloads one pinned store APK, installs it, then asks the engine for sources and a search.
/// `-YoushikiInstalledSourceCheck` searches the already installed Weeb Central and NHentai.to sources and installs nothing.
enum EngineProbe {
    private static let fixtureURL = URL(
        string: "https://github.com/keiyoushi/extensions/releases/download/4c8cda7/tachiyomi-all.webtoons-v1.6.2.apk"
    )!
    private static let fixtureSHA256 = "8a9842dc5db97f9d3939a35eb819b154d5805a5338f5e35706d62bd3f0476079"
    private static let signer = "9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2"
    private static let mangaDexURL = URL(
        string: "https://github.com/keiyoushi/extensions/releases/download/8ef06cd-0/tachiyomi-all.mangadex-v1.6.0.apk"
    )!
    private static let mangaDexSHA256 = "12fde77601d48c8b231340694db8446fba5a555ced4109b231c9d2e3000915fb"

    static func summary() async -> String {
        let installedCheck = ProcessInfo.processInfo.arguments.contains("-YoushikiInstalledSourceCheck")
        let engineCheck = ProcessInfo.processInfo.arguments.contains("-YoushikiEngineCheck")
        let mangaDexCheck = ProcessInfo.processInfo.arguments.contains("-YoushikiMangaDexCheck")
        guard installedCheck || engineCheck || mangaDexCheck else { return "" }
        do {
            _ = try await YKEngineAPI.prepare(paths: AppPaths.standard())
        } catch {
            return "ENGINE PREPARATION FAILED: \(error.localizedDescription)"
        }
        if installedCheck { return await installedSourceCheck() }
        if mangaDexCheck { return await mangaDexSourceCheck() }
        let started = Date()
        var fixturePath: URL?
        do {
            let paths = try AppPaths.standard()
            let apk = try await fixture(in: paths)
            fixturePath = apk
            var lines = ["ENGINE DEVICE CHECK"]

            // Negative trust test: a wrong signer must be refused before any class load.
            let wrongSigner = String(repeating: "0", count: 64)
            var trustRefused = false
            do {
                _ = try await EngineClient.call("install", [apk.path, paths.root.path, wrongSigner])
                lines.append("TRUST FAIL: wrong signer was accepted")
            } catch {
                trustRefused = error.localizedDescription.lowercased().contains("signer")
                lines.append("trust: wrong signer refused = \(trustRefused)")
            }
            guard trustRefused else { return lines.joined(separator: "\n") }

            var marks: [String: Int] = [:]
            func mark(_ name: String, _ startedAt: Date) {
                marks[name] = Int(Date().timeIntervalSince(startedAt) * 1000)
            }

            var tick = Date()
            let installed = try await EngineClient.call("install", [apk.path, paths.root.path, signer])
            mark("install", tick)
            lines.append("install ok: \(installed["package"] as? String ?? "?") \(installed["versionName"] as? String ?? "")")
            if let classes = installed["dexClasses"] as? Int { lines.append("converted classes: \(classes)") }

            tick = Date()
            let listed = try await EngineClient.call("listSources", [paths.root.path])
            mark("listSources", tick)
            let sources = listed["sources"] as? [[String: Any]] ?? []
            lines.append("sources: \(sources.count)")
            guard let first = sources.first, let sourceID = first["sourceId"] as? String else {
                return lines.joined(separator: "\n") + "\nENGINE DEVICE CHECK STOPPED: no source loaded"
            }
            lines.append("first source: \(first["name"] as? String ?? "?") [\(sourceID)]")

            tick = Date()
            let search = try await EngineClient.call("search", [sourceID, "tower of god", "1", ""])
            mark("search", tick)
            let results = search["mangas"] as? [[String: Any]] ?? []
            lines.append("search results: \(results.count)")
            guard let manga = results.first, let mangaURL = manga["url"] as? String else {
                return lines.joined(separator: "\n") + "\nENGINE DEVICE CHECK STOPPED: empty search"
            }
            lines.append("first manga: \(manga["title"] as? String ?? "?")")

            tick = Date()
            let details = try await EngineClient.call("details", [sourceID, mangaURL])
            mark("details", tick)
            let mangaInfo = details["manga"] as? [String: Any] ?? [:]
            lines.append("details: \(mangaInfo["title"] as? String ?? "?") by \(mangaInfo["author"] as? String ?? "?")")

            tick = Date()
            let chapters = try await EngineClient.call("chapters", [sourceID, mangaURL])
            mark("chapters", tick)
            let chapterList = chapters["chapters"] as? [[String: Any]] ?? []
            lines.append("chapters: \(chapterList.count)")
            guard let chapter = chapterList.first, let chapterURL = chapter["url"] as? String else {
                return lines.joined(separator: "\n") + "\nENGINE DEVICE CHECK STOPPED: no chapters"
            }

            tick = Date()
            let pages = try await EngineClient.call("pages", [sourceID, chapterURL])
            mark("pages", tick)
            let pageList = pages["pages"] as? [[String: Any]] ?? []
            lines.append("pages: \(pageList.count)")
            guard let page = pageList.first, let pageURL = page["pageUrl"] as? String, !pageURL.isEmpty else {
                return lines.joined(separator: "\n") + "\nENGINE DEVICE CHECK STOPPED: no pages"
            }

            tick = Date()
            let image = try await EngineClient.call("image", [sourceID, pageURL])
            mark("image", tick)
            let bytes = image["bytes"] as? Int ?? 0
            let path = image["path"] as? String ?? "-"
            lines.append("image: \(bytes) bytes at \(path)")
            let timings = ["install", "listSources", "search", "details", "chapters", "pages", "image"]
                .compactMap { name in marks[name].map { "\(name) \($0) ms" } }
                .joined(separator: ", ")
            lines.append("timings: \(timings)")
            lines.append("ENGINE DEVICE CHECK PASS (\(String(format: "%.1f", Date().timeIntervalSince(started))) s)")
            return lines.joined(separator: "\n")
        } catch {
            var detail = "ENGINE DEVICE CHECK FAIL: \(error.localizedDescription)"
            if let apk = fixturePath, let paths = try? AppPaths.standard(),
               let diagnosis = try? await EngineClient.call("diagnose", [apk.path, paths.root.path]),
               let failures = diagnosis["failures"] as? [[String: Any]], !failures.isEmpty {
                let text = failures.prefix(3).map { failure -> String in
                    let name = failure["class"] as? String ?? failure["target"] as? String ?? "?"
                    let chain = failure["error"] as? String ?? failure["cause"] as? String ?? ""
                    return "  \(name): \(chain)"
                }
                detail += "\nDIAGNOSE\n" + text.joined(separator: "\n")
            }
            return detail
        }
    }

    /// Runs only with `-YoushikiInstalledSourceCheck`. It uses the sources that are
    /// already installed and trusted. It installs nothing and writes no files.
    private static func installedSourceCheck() async -> String {
        let started = Date()
        var lines = ["INSTALLED SOURCE SEARCH CHECK"]
        let paths: AppPaths
        do {
            paths = try AppPaths.standard()
        } catch {
            return lines.joined(separator: "\n")
                + "\nINSTALLED SOURCE SEARCH CHECK FAIL: \(error.localizedDescription)"
        }

        var sources: [[String: Any]] = []
        var listError: String?
        do {
            let listed = try await EngineClient.call("listSources", [paths.root.path])
            sources = listed["sources"] as? [[String: Any]] ?? []
            lines.append("sources listed: \(sources.count)")
        } catch {
            listError = error.localizedDescription
            lines.append("listSources: FAIL \(error.localizedDescription)")
        }

        let targets: [(name: String, package: String, lang: String, query: String, wantsOnePiece: Bool)] = [
            ("weebcentral", "eu.kanade.tachiyomi.extension.en.weebcentral", "en", "one piece", true),
            ("nhentaito", "eu.kanade.tachiyomi.extension.all.nhentaito", "en", "english", false),
            ("mangadex", "eu.kanade.tachiyomi.extension.all.mangadex", "all", "yuri", false),
        ]

        var passed = 0
        for target in targets {
            guard let source = sources.first(where: {
                ($0["package"] as? String) == target.package && ($0["lang"] as? String) == target.lang
            }), let sourceID = source["sourceId"] as? String else {
                if let listError {
                    lines.append("\(target.name): FAIL not checked, listSources failed: \(listError)")
                } else {
                    lines.append("\(target.name): FAIL not installed, package \(target.package) lang \(target.lang)")
                }
                continue
            }

            var sourceOK = true
            var counts: [String] = []
            var onePiece: Bool?
            var detail: [String] = []
            // The second search proves that the JVM still works after the first call.
            for attempt in 1...2 {
                let tick = Date()
                do {
                    let reply = try await EngineClient.call("search", [sourceID, target.query, "1", ""])
                    let elapsed = Int(Date().timeIntervalSince(tick) * 1000)
                    guard let mangas = reply["mangas"] as? [[String: Any]] else {
                        detail.append("  search \(attempt): FAIL no mangas array in \(elapsed) ms")
                        sourceOK = false
                        continue
                    }
                    let broken = mangas.filter { !isUsable($0) }.count
                    guard !mangas.isEmpty, broken == 0 else {
                        detail.append("  search \(attempt): FAIL \(mangas.count) mangas, \(broken) with no title or URL in \(elapsed) ms")
                        sourceOK = false
                        continue
                    }
                    detail.append("  search \(attempt): PASS \(mangas.count) mangas in \(elapsed) ms")
                    counts.append("\(mangas.count)")
                    if target.wantsOnePiece { onePiece = mangas.contains(where: isOnePiece) }
                } catch {
                    let elapsed = Int(Date().timeIntervalSince(tick) * 1000)
                    detail.append("  search \(attempt): FAIL \(elapsed) ms: \(error.localizedDescription)")
                    sourceOK = false
                }
            }

            let verdict = sourceOK && counts.count == 2 ? "PASS" : "FAIL"
            if verdict == "PASS" { passed += 1 }
            var head = "\(target.name): \(verdict) (\(counts.isEmpty ? "0" : counts.joined(separator: " + ")) results)"
            if let onePiece { head += ", one piece title \(onePiece)" }
            lines.append(head)
            lines.append(contentsOf: detail)
        }

        let verdict = passed == targets.count ? "PASS" : "FAIL"
        let total = Int(Date().timeIntervalSince(started) * 1000)
        lines.append("INSTALLED SOURCE SEARCH CHECK \(verdict) \(passed)/\(targets.count) sources in \(total) ms")
        return lines.joined(separator: "\n")
    }

    /// Runs only with `-YoushikiMangaDexCheck`. Downloads the pinned MangaDex 1.6.0 APK,
    /// verifies the SHA-256 and the Keiyoushi signer, installs it, then searches twice.
    private static func mangaDexSourceCheck() async -> String {
        var lines = ["MANGADEX 1.6.0 DEVICE CHECK"]
        do {
            let paths = try AppPaths.standard()
            let apk = try await mangaDexFixture(in: paths)
            let tick = Date()
            let installed = try await EngineClient.call("install", [apk.path, paths.root.path, signer])
            lines.append("install: \(installed["package"] as? String ?? "?") "
                + "\(installed["versionName"] as? String ?? "") in "
                + "\(Int(Date().timeIntervalSince(tick) * 1000)) ms")
            if let classes = installed["dexClasses"] as? Int { lines.append("converted classes: \(classes)") }
            let listed = try await EngineClient.call("listSources", [paths.root.path])
            let sources = listed["sources"] as? [[String: Any]] ?? []
            guard let source = sources.first(where: {
                ($0["package"] as? String) == "eu.kanade.tachiyomi.extension.all.mangadex"
            }), let sourceID = source["sourceId"] as? String else {
                return lines.joined(separator: "\n") + "\nMANGADEX CHECK STOPPED: source not listed"
            }
            lines.append("source: \(source["name"] as? String ?? "?") [\(sourceID)] lang "
                + "\(source["lang"] as? String ?? "?")")
            for attempt in 1...2 {
                let start = Date()
                let reply = try await EngineClient.call("search", [sourceID, "yuri", "1", ""])
                let elapsed = Int(Date().timeIntervalSince(start) * 1000)
                let mangas = reply["mangas"] as? [[String: Any]] ?? []
                let broken = mangas.filter { !isUsable($0) }.count
                lines.append("search \(attempt): \(mangas.count) results, \(broken) broken in \(elapsed) ms")
                guard !mangas.isEmpty, broken == 0 else {
                    return lines.joined(separator: "\n") + "\nMANGADEX CHECK STOPPED: unusable search"
                }
            }
            lines.append("MANGADEX 1.6.0 DEVICE CHECK PASS")
        } catch {
            lines.append("MANGADEX 1.6.0 DEVICE CHECK FAIL: \(error.localizedDescription)")
        }
        return lines.joined(separator: "\n")
    }

    private static func mangaDexFixture(in paths: AppPaths) async throws -> URL {
        let directory = paths.root.appendingPathComponent("Fixtures", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("mangadex-1.6.0.apk")
        if let data = try? Data(contentsOf: file), digest(data) == mangaDexSHA256 { return file }
        let (data, response) = try await URLSession.shared.data(from: mangaDexURL)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw EngineFailure(message: "MangaDex download failed with HTTP \(http.statusCode).")
        }
        guard digest(data) == mangaDexSHA256 else {
            throw EngineFailure(message: "MangaDex APK hash does not match the pin.")
        }
        try data.write(to: file, options: .atomic)
        return file
    }

    private static func isUsable(_ manga: [String: Any]) -> Bool {
        guard let title = (manga["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty,
              let url = (manga["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !url.isEmpty,
              url.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              URL(string: url) != nil else { return false }
        return true
    }

    private static func isOnePiece(_ manga: [String: Any]) -> Bool {
        guard isUsable(manga), let title = manga["title"] as? String else { return false }
        return title.lowercased().filter { $0.isLetter || $0.isNumber } == "onepiece"
    }

    private static func fixture(in paths: AppPaths) async throws -> URL {
        let directory = paths.root.appendingPathComponent("Fixtures", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("webtoons-1.6.2.apk")
        if let data = try? Data(contentsOf: file), digest(data) == fixtureSHA256 { return file }
        let (data, response) = try await URLSession.shared.data(from: fixtureURL)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw EngineFailure(message: "Fixture download failed with HTTP \(http.statusCode).")
        }
        guard digest(data) == fixtureSHA256 else {
            throw EngineFailure(message: "Fixture hash does not match the pin.")
        }
        try data.write(to: file, options: .atomic)
        return file
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
#endif
