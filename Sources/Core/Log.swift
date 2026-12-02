import Foundation
import AppKit

/// 极简滚动日志，写 ~/Library/Application Support/DynamicIsland/logs/island-YYYYMMDD.log
/// 对应 Windows 版的 D:\DynamicIsland\data\logs\island-*.log
enum Log {

    private static var handle: FileHandle?
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
    private static let dayName: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base.appendingPathComponent("DynamicIsland/logs", isDirectory: true)
    }

    static func start() {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("island-\(dayName.string(from: Date())).log")
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: url)
        handle?.seekToEndOfFile()
    }

    static func stop() {
        try? handle?.close()
        handle = nil
    }

    private static func write(_ level: String, _ tag: String, _ message: String) {
        let line = "\(stamp.string(from: Date())) \(level) [\(tag)] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        handle?.write(data)
        #if DEBUG
        FileHandle.standardOutput.write(data)
        #endif
    }

    static func i(_ tag: String, _ message: String) { write("I", tag, message) }
    static func w(_ tag: String, _ message: String) { write("W", tag, message) }
    static func e(_ tag: String, _ message: String) { write("E", tag, message) }

    /// 把日志目录在 Finder 中打开
    static func revealInFinder() {
        NSWorkspace.shared.open(directory)
    }
}
