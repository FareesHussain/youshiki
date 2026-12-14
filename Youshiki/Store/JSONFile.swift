import Foundation

enum JSONFileError: LocalizedError {
    case newerSchema(found: Int, supported: Int)
    case corrupt(String)

    var errorDescription: String? {
        switch self {
        case .newerSchema(let found, let supported):
            "This file uses schema \(found). This app reads up to schema \(supported). Update the app."
        case .corrupt(let detail):
            "The saved data cannot be read. \(detail)"
        }
    }
}

/// One versioned JSON file. Writes are atomic and keep the previous copy as `.bak`.
struct JSONFile<Payload: Codable & Sendable>: Sendable {
    let url: URL
    let schemaVersion: Int

    private struct Envelope: Codable {
        let schemaVersion: Int
        let payload: Payload
    }

    /// Returns nil when the file does not exist. A newer schema or bad data throws; it never resets silently.
    func load() throws -> Payload? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try decode(url)
    }

    func save(_ payload: Payload) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(Envelope(schemaVersion: schemaVersion, payload: payload))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let backup = url.appendingPathExtension("bak")
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: url, to: backup)
        }
        try data.write(to: url, options: .atomic)
    }

    /// Reads the backup after a damaged main file. Throws when both are unusable.
    func loadBackup() throws -> Payload? {
        try decode(url.appendingPathExtension("bak"))
    }

    private func decode(_ fileURL: URL) throws -> Payload? {
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let envelope: Envelope
        do {
            envelope = try decoder.decode(Envelope.self, from: data)
        } catch {
            throw JSONFileError.corrupt(error.localizedDescription)
        }
        guard envelope.schemaVersion <= schemaVersion else {
            throw JSONFileError.newerSchema(found: envelope.schemaVersion, supported: schemaVersion)
        }
        return envelope.payload
    }
}
