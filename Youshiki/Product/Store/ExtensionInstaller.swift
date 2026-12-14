import Foundation

enum ExtensionInstallPhase: Sendable, Equatable {
    case preparing
    case downloading(received: Int64, total: Int64?)
    case inspecting
    case installing
}

enum ExtensionInstallError: LocalizedError {
    case noAPK
    case badResponse
    case tooLarge
    case emptyDownload
    case fileAccess
    case notRegularFile
    case wrongPackage(expected: String, actual: String)
    case storeSignerMismatch(expected: String, actual: String)
    case signerChange(packageName: String, installed: String, requested: String)
    case downgrade(packageName: String, installed: Int64, requested: Int64)
    case unsupportedLibrary(String)
    case notTrusted(String)
    case installMismatch(String)

    var errorDescription: String? {
        switch self {
        case .noAPK: "The store has no APK link for this extension."
        case .badResponse: "The extension server did not answer with a usable file."
        case .tooLarge: "The APK is larger than \(YoushikiPolicy.maximumAPKBytes) bytes."
        case .emptyDownload: "The downloaded APK is empty."
        case .fileAccess: "The app cannot read the chosen file."
        case .notRegularFile: "The chosen item is not a file."
        case .wrongPackage(let expected, let actual):
            "The APK holds \(actual), not \(expected). Nothing was installed."
        case .storeSignerMismatch(let expected, let actual):
            "The APK signer does not match the store key. Expected \(expected), got \(actual)."
        case .signerChange(let packageName, let installed, let requested):
            "\(packageName) is installed with signer \(installed). The new APK uses \(requested). "
                + "The installed extension was not changed."
        case .downgrade(let packageName, let installed, let requested):
            "\(packageName) is installed at version \(installed). Version \(requested) is older. "
                + "The installed extension was not changed."
        case .unsupportedLibrary(let version):
            "This APK uses extension library \(version). This app runs 1.4 and 1.6."
        case .notTrusted(let packageName):
            "\(packageName) is not trusted. Trust the package and its signer before it can run."
        case .installMismatch(let detail):
            "The engine installed a different extension than the inspected APK. \(detail)"
        }
    }
}

/// A bounded private copy of an APK plus its inspected manifest and verified signer.
/// The file is temporary; the class removes its private directory when it is released.
final class PreparedExtension: Sendable {
    let apkURL: URL
    let directory: URL
    let inspection: ExtensionInspection
    let storeName: String?
    let listing: ExtensionListing?

    init(apkURL: URL, directory: URL, inspection: ExtensionInspection,
         storeName: String?, listing: ExtensionListing?) {
        self.apkURL = apkURL
        self.directory = directory
        self.inspection = inspection
        self.storeName = storeName
        self.listing = listing
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}

enum ExtensionInstaller {
    typealias Progress = @MainActor @Sendable (ExtensionInstallPhase) -> Void

    /// Downloads a store APK, bounds it, then inspects it without converting or loading code.
    static func download(_ listing: ExtensionListing, installed: [InstalledExtension],
                         progress: @escaping Progress) async throws -> PreparedExtension {
        guard let url = listing.entry.apkURL else { throw ExtensionInstallError.noAPK }
        try precheck(packageName: listing.entry.packageName, signer: listing.store.signingKey,
                     versionCode: listing.entry.versionCode, installed: installed)
        let directory = try privateDirectory()
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at: directory) } }
        let apk = directory.appendingPathComponent("extension.apk")
        do {
            try await BoundedDownload.file(from: url, to: apk, limit: Int64(YoushikiPolicy.maximumAPKBytes)) {
                received, total in
                progress(.downloading(received: received, total: total))
            }
        } catch let error as ExtensionInstallError {
            throw error
        } catch {
            throw ExtensionInstallError.badResponse
        }
        let prepared = try await inspect(apk: apk, directory: directory, storeName: listing.store.name,
                                         listing: listing, progress: progress)
        try verifyStore(prepared.inspection, listing: listing)
        try precheck(inspection: prepared.inspection, installed: installed)
        keep = true
        return prepared
    }

    /// Copies a Files selection through its security scope into a private bounded file, then inspects it.
    static func importCopy(from external: URL, installed: [InstalledExtension],
                           progress: @escaping Progress) async throws -> PreparedExtension {
        let directory = try privateDirectory()
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at: directory) } }
        let apk = directory.appendingPathComponent("import.apk")
        do {
            try await Task.detached(priority: .userInitiated) {
                try copyBounded(from: external, to: apk)
            }.value
        } catch let error as ExtensionInstallError {
            throw error
        } catch {
            throw ExtensionInstallError.fileAccess
        }
        let prepared = try await inspect(apk: apk, directory: directory, storeName: nil,
                                         listing: nil, progress: progress)
        try precheck(inspection: prepared.inspection, installed: installed)
        keep = true
        return prepared
    }

    /// The only conversion and load path. It refuses to run without explicit package plus signer trust,
    /// then hands the APK to the engine, which re-verifies the signer and rolls back a failed publish.
    static func install(_ prepared: PreparedExtension, paths: AppPaths,
                        progress: @escaping Progress) async throws -> InstalledExtension {
        let trusted = try await MainActor.run {
            try YKExtensionTrust.isTrusted(packageName: prepared.inspection.packageName,
                                           signer: prepared.inspection.signer, paths: paths)
        }
        guard trusted else { throw ExtensionInstallError.notTrusted(prepared.inspection.packageName) }
        await progress(.installing)
        let payload = try await EngineClient.call(
            "install", [prepared.apkURL.path, paths.root.path, prepared.inspection.signer])
        let installed = try ExtensionPayload.installed(from: payload)
        guard installed.packageName == prepared.inspection.packageName else {
            throw ExtensionInstallError.installMismatch(
                "Expected \(prepared.inspection.packageName), the engine listed \(installed.packageName).")
        }
        guard installed.signer.caseInsensitiveCompare(prepared.inspection.signer) == .orderedSame else {
            throw ExtensionInstallError.installMismatch("The installed signer differs from the inspected signer.")
        }
        return installed
    }

    private static func inspect(apk: URL, directory: URL, storeName: String?, listing: ExtensionListing?,
                                progress: @escaping Progress) async throws -> PreparedExtension {
        await progress(.inspecting)
        let payload = try await EngineClient.call("inspectAPK", [apk.path])
        let inspection = try ExtensionPayload.inspection(from: payload)
        guard inspection.libraryVersionSupported else {
            throw ExtensionInstallError.unsupportedLibrary(inspection.libraryVersion)
        }
        return PreparedExtension(apkURL: apk, directory: directory, inspection: inspection,
                                 storeName: storeName, listing: listing)
    }

    private static func verifyStore(_ inspection: ExtensionInspection, listing: ExtensionListing) throws {
        guard inspection.packageName == listing.entry.packageName else {
            throw ExtensionInstallError.wrongPackage(expected: listing.entry.packageName,
                                                     actual: inspection.packageName)
        }
        guard inspection.signer.caseInsensitiveCompare(listing.store.signingKey) == .orderedSame else {
            throw ExtensionInstallError.storeSignerMismatch(expected: listing.store.signingKey,
                                                            actual: inspection.signer)
        }
    }

    private static func precheck(packageName: String, signer: String, versionCode: Int64,
                                 installed: [InstalledExtension]) throws {
        guard let current = installed.first(where: { $0.packageName == packageName }) else { return }
        guard signer.caseInsensitiveCompare(current.signer) == .orderedSame else {
            throw ExtensionInstallError.signerChange(packageName: packageName, installed: current.signer,
                                                     requested: signer)
        }
        guard versionCode >= current.versionCode else {
            throw ExtensionInstallError.downgrade(packageName: packageName, installed: current.versionCode,
                                                  requested: versionCode)
        }
    }

    private static func precheck(inspection: ExtensionInspection, installed: [InstalledExtension]) throws {
        try precheck(packageName: inspection.packageName, signer: inspection.signer,
                     versionCode: inspection.versionCode, installed: installed)
    }

    private static func privateDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("YKExtension-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        return directory
    }

    /// Copies without following a link and stops at the APK limit. The security scope opens and closes
    /// inside this one detached task, and the destination is a private app temporary directory.
    private static func copyBounded(from source: URL, to destination: URL) throws {
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isSymbolicLink != true else { throw ExtensionInstallError.notRegularFile }
        guard values.isRegularFile == true else { throw ExtensionInstallError.notRegularFile }
        if let size = values.fileSize, size > YoushikiPolicy.maximumAPKBytes {
            throw ExtensionInstallError.tooLarge
        }

        var coordinationError: NSError?
        var thrown: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: source, options: .withoutChanges, error: &coordinationError
        ) { readable in
            do {
                let input = try FileHandle(forReadingFrom: readable)
                defer { try? input.close() }
                FileManager.default.createFile(atPath: destination.path, contents: nil,
                                               attributes: [.posixPermissions: 0o600])
                let output = try FileHandle(forWritingTo: destination)
                defer { try? output.close() }
                var total: Int64 = 0
                while true {
                    let chunk = try input.read(upToCount: 1 << 20) ?? Data()
                    if chunk.isEmpty { break }
                    total += Int64(chunk.count)
                    guard total <= Int64(YoushikiPolicy.maximumAPKBytes) else {
                        throw ExtensionInstallError.tooLarge
                    }
                    try output.write(contentsOf: chunk)
                }
                guard total > 0 else { throw ExtensionInstallError.emptyDownload }
            } catch {
                thrown = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let thrown { throw thrown }
    }
}

// MARK: - Bounded APK download

/// URLSession delegate that writes one file, stops at a byte limit, and reports real byte counts.
/// The delegate queue is serial, so `received` and `finish` need no extra lock.
private final class BoundedDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let limit: Int64
    private let destination: URL
    private let progress: @MainActor @Sendable (Int64, Int64?) -> Void
    private let file: FileHandle
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var continuation: CheckedContinuation<Void, Error>?
    private var received: Int64 = 0
    private var expected: Int64?
    private var failure: Error?
    private var reported: Int64 = 0

    private init(destination: URL, limit: Int64,
                 progress: @escaping @MainActor @Sendable (Int64, Int64?) -> Void) throws {
        self.destination = destination
        self.limit = limit
        self.progress = progress
        file = try FileHandle(forWritingTo: destination)
        super.init()
    }

    static func file(from url: URL, to destination: URL, limit: Int64,
                     progress: @escaping @MainActor @Sendable (Int64, Int64?) -> Void) async throws {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            throw ExtensionInstallError.badResponse
        }
        FileManager.default.createFile(atPath: destination.path, contents: nil,
                                       attributes: [.posixPermissions: 0o600])
        let download = try BoundedDownload(destination: destination, limit: limit, progress: progress)
        try await download.start(url: url)
    }

    private func start(url: URL) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = YoushikiPolicy.readTimeout
        configuration.timeoutIntervalForResource = YoushikiPolicy.callTimeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        var request = URLRequest(url: url)
        request.setValue(YoushikiPolicy.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let task = session.dataTask(with: request)
            self.task = task
            task.resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else {
            failure = ExtensionInstallError.badResponse
            completionHandler(.cancel)
            return
        }
        guard (200..<300).contains(http.statusCode) else {
            failure = ExtensionStoreError.badStatus(http.statusCode)
            completionHandler(.cancel)
            return
        }
        if let finalURL = http.url {
            let finalScheme = finalURL.scheme?.lowercased()
            if finalScheme != "https" && finalScheme != "http" {
                failure = ExtensionInstallError.badResponse
                completionHandler(.cancel)
                return
            }
            if dataTask.originalRequest?.url?.scheme?.lowercased() == "https", finalScheme != "https" {
                failure = ExtensionInstallError.badResponse
                completionHandler(.cancel)
                return
            }
        }
        if http.expectedContentLength > 0 {
            expected = http.expectedContentLength
            if http.expectedContentLength > limit {
                failure = ExtensionInstallError.tooLarge
                completionHandler(.cancel)
                return
            }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        received += Int64(data.count)
        guard received <= limit else {
            failure = ExtensionInstallError.tooLarge
            dataTask.cancel()
            return
        }
        do {
            try file.write(contentsOf: data)
        } catch {
            failure = ExtensionInstallError.badResponse
            dataTask.cancel()
            return
        }
        if received - reported >= 1 << 20 {
            reported = received
            let snapshot = received
            let total = expected
            let report = progress
            Task { @MainActor in report(snapshot, total) }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? file.close()
        session.finishTasksAndInvalidate()
        if failure == nil, let error { failure = error }
        if failure == nil, received == 0 { failure = ExtensionInstallError.emptyDownload }
        if failure == nil {
            let report = progress
            let snapshot = received
            let total = expected
            Task { @MainActor in report(snapshot, total) }
        }
        guard let continuation else { return }
        self.continuation = nil
        if let failure {
            try? FileManager.default.removeItem(at: destination)
            continuation.resume(throwing: failure)
        } else {
            continuation.resume()
        }
    }
}
