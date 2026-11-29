import Foundation

/// Append-only session trace and engine logging for diagnosing dictation, injection, and polish behavior.
/// Written to ~/Library/Logs/SayItFlow/ (visible even when Unified Logging is silent).
enum SessionTrace {
    private static let ioQueue = DispatchQueue(label: "com.innovatorved.sayitflow.trace.io", qos: .utility)

    /// Pre-configured shared formatter (ISO8601DateFormatter is thread-safe after setup).
    nonisolated(unsafe) private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Persistent file handle accessed exclusively on `ioQueue`.
    nonisolated(unsafe) private static var traceHandle: FileHandle?
    nonisolated(unsafe) private static var directoryReady = false

    /// Maximum log file size before rotation (~1 MB).
    private static let maxLogFileSize: UInt64 = 1_048_576

    static let logsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/SayItFlow", isDirectory: true)

    static let traceURL: URL = logsDirectory.appendingPathComponent("session.trace")

    static func log(_ message: String, category: String = "session") {
        let timestamp = formatter.string(from: Date())
        let line = "\(timestamp) [\(category)] \(message)\n"
        AppLogger.dictation.notice("\(message, privacy: .public)")

        ioQueue.async {
            appendToFile(url: traceURL, line: line)
        }
    }

    private static func appendToFile(url: URL, line: String) {
        do {
            if !directoryReady {
                let dir = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                directoryReady = true
            }
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
                traceHandle?.closeFile()
                traceHandle = nil
            }

            // Rotate if file exceeds max size
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? UInt64, size > maxLogFileSize {
                traceHandle?.closeFile()
                traceHandle = nil
                let rotatedURL = url.deletingPathExtension()
                    .appendingPathExtension("prev.\(url.pathExtension)")
                try? FileManager.default.removeItem(at: rotatedURL)
                try? FileManager.default.moveItem(at: url, to: rotatedURL)
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }

            if traceHandle == nil {
                traceHandle = try FileHandle(forWritingTo: url)
            }
            guard let h = traceHandle else { return }
            try h.seekToEnd()
            if let data = line.data(using: .utf8) {
                try h.write(contentsOf: data)
            }
        } catch {
            // Best-effort only — never crash for tracing.
            traceHandle = nil
        }
    }
}
