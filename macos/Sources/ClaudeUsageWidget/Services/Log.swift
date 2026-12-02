import Foundation
import UsageCore

/// Appends to `widget.log` in the data folder (rotated at 512 KB, like the Windows app).
/// Never pass a token or any other secret here.
enum Log {
    private static let queue = DispatchQueue(label: "cuw.log")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func info(_ msg: String) { write(msg, level: "INFO ") }
    static func warn(_ msg: String) { write("WARNING " + msg, level: "") }
    static func error(_ msg: String) { write("ERROR " + msg, level: "") }

    private static func write(_ msg: String, level: String) {
        let oneLine = msg.replacingOccurrences(of: "\r\n", with: " | ").replacingOccurrences(of: "\n", with: " | ")
        queue.async {
            let url = Paths.logFile
            let fm = FileManager.default
            if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber, size.intValue > 512_000 {
                let old = url.appendingPathExtension("1")
                try? fm.removeItem(at: old)
                try? fm.moveItem(at: url, to: old)
            }
            let line = "\(stamp.string(from: Date())) \(level)\(oneLine) [macos]\n"
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
            guard let fh = try? FileHandle(forWritingTo: url) else { return }
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: Data(line.utf8))
        }
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
