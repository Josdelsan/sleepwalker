import Foundation
import SleepwalkerCore

/// Append-only JSONL event log in ~/Library/Logs/Sleepwalker (0600 file in a 0700 directory).
/// Rotated once at launch when it exceeds 5 MB. Contains no credentials or user data.
final class EventLogger {
    let url: URL
    private var handle: FileHandle?

    init() throws {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Sleepwalker", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        url = dir.appendingPathComponent("events.jsonl")
        let fm = FileManager.default
        if let size = try? fm.attributesOfItem(atPath: url.path)[.size] as? Int, size > 5_000_000 {
            let old = dir.appendingPathComponent("events.1.jsonl")
            try? fm.removeItem(at: old)
            try fm.moveItem(at: url, to: old)
        }
        if !fm.fileExists(atPath: url.path) {
            guard fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw InhibitionLogError(description: "cannot create \(url.path)")
            }
        }
        handle = try FileHandle(forWritingTo: url)
        try handle?.seekToEnd()
    }

    func write(_ record: LogRecord) {
        guard let line = try? record.jsonLine() else { return }
        try? handle?.write(contentsOf: Data((line + "\n").utf8))
    }
}

struct InhibitionLogError: Error, CustomStringConvertible {
    let description: String
}
