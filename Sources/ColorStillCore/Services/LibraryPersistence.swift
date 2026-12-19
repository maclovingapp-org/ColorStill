import Foundation

/// Deterministic JSON encoding of the library document.
public enum LibraryCodec {
    public static func encode(_ snapshot: LibrarySnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }

    public static func decode(_ data: Data) throws -> LibrarySnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LibrarySnapshot.self, from: data)
    }
}

/// Reads and writes the library file with atomic replacement and graceful recovery.
public struct LibraryFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public enum LoadOutcome: Sendable {
        /// No file yet (first launch).
        case missing
        case loaded(LibrarySnapshot)
        /// The file could not be decoded. It was moved aside to `backupURL` and an empty library is used.
        case recovered(backupURL: URL?, reason: String)
    }

    public func load() -> LoadOutcome {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .missing }
        do {
            let data = try Data(contentsOf: url)
            return .loaded(try LibraryCodec.decode(data))
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = url.deletingLastPathComponent()
                .appendingPathComponent("\(url.deletingPathExtension().lastPathComponent).unreadable-\(stamp).json")
            let moved = (try? fm.moveItem(at: url, to: backup)) != nil
            return .recovered(backupURL: moved ? backup : nil, reason: String(describing: error))
        }
    }

    public func save(_ snapshot: LibrarySnapshot) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try LibraryCodec.encode(snapshot).write(to: url, options: [.atomic])
    }
}
