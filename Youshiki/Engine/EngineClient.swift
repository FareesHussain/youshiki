import Foundation
import OSLog

struct EngineFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Reads a Cloudflare check out of the engine error string.
///
/// The engine stops a blocked request with `CloudflareChallengeException`, and its error text
/// starts with that class name followed by the page URL. Nothing else in the app needs the text.
enum YKCloudflareChallenge {
    /// The blocked page URL when the engine error came from a Cloudflare check, else nil.
    static func pageURL(in message: String) -> URL? {
        guard let marker = message.range(of: "CloudflareChallengeException") else { return nil }
        let tail = message[marker.upperBound...]
        guard let space = tail.firstIndex(where: { $0 == " " || $0 == "\n" }) else { return nil }
        let candidate = tail[tail.index(after: space)...]
            .prefix { $0 != " " && $0 != "\n" }
        guard let url = URL(string: String(candidate)), url.host != nil else { return nil }
        return url
    }
}

/// JNI calls stay off the main thread. Metadata uses one queue; bounded image
/// workers let download concurrency settings change actual network concurrency.
enum EngineClient {
    private static let logger = Logger(subsystem: "app.farees.youshiki", category: "engine")
    /// Calls run on a small pool, not one serial lane. A source call that never returns used to hold
    /// the only lane, so every later call waited behind it and the app looked frozen.
    private static let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "app.farees.youshiki.engine"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = YoushikiPolicy.engineWorkerCount
        return queue
    }()
    private static let images: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "app.farees.youshiki.images"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = YoushikiPolicy.engineImageWorkerCount
        return queue
    }()

    #if DEBUG
    /// DEBUG only. Writes "start"/"done" lines for every engine call, so a kill by the CPU
    /// watchdog still names the call that did not return.
    static func trace(_ line: String) {
        let url = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Documents/engine-trace.log")
        let text = "\(Int(Date.timeIntervalSinceReferenceDate)) \(line)\n"
        guard let data = text.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
    #endif

    /// Reports a call that does not return, which the system sees as a CPU spin long after the
    /// gesture or tap that started it. The message names the method before the watchdog kills
    /// the app, so the next report has a cause and not only a stack.
    private static func startSlowCallWatch(_ method: String) -> DispatchWorkItem {
        let item = DispatchWorkItem {
            logger.error("Engine operation \(method, privacy: .public) runs longer than \(YoushikiPolicy.engineSlowCallSeconds) s")
        }
        DispatchQueue.global(qos: .utility)
            .asyncAfter(deadline: .now() + YoushikiPolicy.engineSlowCallSeconds, execute: item)
        return item
    }

    /// Guards a continuation so a deadline and the real answer cannot both resume it.
    private final class ResumeOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var used = false
        func claim() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if used { return false }
            used = true
            return true
        }
    }

    static func setImageConcurrency(_ count: Int) {
        images.maxConcurrentOperationCount = min(YoushikiPolicy.maximumImageConcurrency, max(1, count))
    }

    /// Calls `app.youshiki.Engine.<method>` and returns its `ok:true` JSON object.
    /// Throws `EngineFailure` when the Java side returns `ok:false` or bad JSON.
    static func call(_ method: String, _ arguments: [String] = [],
                     deadline timeout: TimeInterval = YoushikiPolicy.engineCallSeconds) async throws
        -> [String: Any] {
        try Task.checkCancellation()
        let slowWatch = startSlowCallWatch(method)
        #if DEBUG
        trace("start " + method)
        #endif
        let started = YKPreferences.isVerboseLoggingEnabled
            ? Date.timeIntervalSinceReferenceDate : nil
        var succeeded = false
        defer {
            if let started {
                let milliseconds = (Date.timeIntervalSinceReferenceDate - started) * 1_000
                // ponytail: Native timing logs omit request data and JVM-internal debug output.
                logger.info("Engine operation \(method, privacy: .public), \(milliseconds) ms, success \(succeeded)")
            }
        }
        let cancellation = Progress(totalUnitCount: 1)
        let text: String
        do {
            text = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let once = ResumeOnce()
                    // A source call may never return. The deadline frees the caller, and the JVM call
                    // keeps running on the pool, where startSlowCallWatch names it after 30 s.
                    let deadline = DispatchWorkItem {
                        guard once.claim() else { return }
                        continuation.resume(throwing: EngineFailure(
                            message: "Engine.\(method) did not answer within \(Int(timeout)) s."))
                    }
                    DispatchQueue.global(qos: .utility)
                        .asyncAfter(deadline: .now() + timeout, execute: deadline)
                    let work: @Sendable () -> Void = {
                        guard !cancellation.isCancelled else {
                            if once.claim() { continuation.resume(throwing: CancellationError()) }
                            return
                        }
                        do {
                            let answer = try YKEngine.call(method, arguments: arguments)
                            if once.claim() { continuation.resume(returning: answer) }
                        } catch {
                            if once.claim() { continuation.resume(throwing: error) }
                        }
                    }
                    switch method {
                    case "image", "imageTo", "cover": images.addOperation(work)
                    default: queue.addOperation(work)
                    }
                }
            } onCancel: {
                cancellation.cancel()
            }
        } catch is CancellationError {
            slowWatch.cancel()
            #if DEBUG
            trace("cancelled " + method)
            #endif
            throw CancellationError()
        } catch {
            #if DEBUG
            trace("failed \(method) \(error.localizedDescription)")
            #endif
            throw EngineFailure(message: error.localizedDescription)
        }
        slowWatch.cancel()
        #if DEBUG
        trace("done \(method) bytes=\(text.utf8.count)")
        #endif
        try Task.checkCancellation()
        guard text.utf8.count <= YoushikiPolicy.engineResponseLimitBytes else {
            throw EngineFailure(message: "Engine.\(method) returned a response that is too large.")
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: Data(text.utf8))
        } catch {
            throw EngineFailure(message: "Engine.\(method) returned invalid JSON: \(error.localizedDescription)")
        }
        guard let dictionary = object as? [String: Any] else {
            throw EngineFailure(message: "Engine.\(method) returned JSON that is not an object.")
        }
        if dictionary["ok"] as? Bool == false {
            throw EngineFailure(message: dictionary["error"] as? String ?? "Engine.\(method) reported a failure.")
        }
        succeeded = true
        return dictionary
    }
}
