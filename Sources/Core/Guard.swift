import Foundation
import CryptoKit

/// 完整性自检。对标 Windows 的 Guard.cs，但按 macOS 的签名体系重写：
///
/// - 签名在 → `codesign --verify` 必须过，且 bundle id 必须是我们的；
/// - 签名不在（开发者自己 `build.sh` 出来的包）→ 只是「未签名」，不算被改，不吓人；
/// - 二进制 SHA-256 基线：首次运行记下 `Contents/MacOS/<exe>` 的哈希与版本号绑定存盘，
///   之后同一版本再启动哈希对不上 → 判定被改动；
/// - `DYLD_INSERT_LIBRARIES` 非空 → 有人往进程里注入动态库，直接标红。
///
/// 判定只影响设置页那一行字的颜色，不阻断运行 —— 商业版里误杀比漏杀更伤。
enum GuardState {
    case ok(String)          // 绿：签名有效、发布者锁定
    case unsigned(String)    // 灰蓝：开发版未签名
    case tampered(String)    // 红：被改过 / 被注入

    var isTampered: Bool {
        if case .tampered = self { return true }
        return false
    }

    var text: String {
        switch self {
        case .ok(let s), .unsigned(let s), .tampered(let s): return s
        }
    }
}

enum Guard {

    static let bundleID = "com.dynamicisland.mac"

    private static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base.appendingPathComponent("DynamicIsland", isDirectory: true)
    }

    /// 同步执行，调用方自己丢到后台队列（codesign 要几十毫秒）。
    static func check() -> GuardState {
        // 1. 注入
        if let inject = ProcessInfo.processInfo.environment["DYLD_INSERT_LIBRARIES"],
           !inject.trimmingCharacters(in: .whitespaces).isEmpty {
            Log.w("guard", "检测到 DYLD_INSERT_LIBRARIES=\(inject)")
            return .tampered("完整性：检测到动态库注入")
        }

        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app" else {
            return .unsigned("完整性：开发版直接运行（未打包成 app）")
        }

        let exeURL = Bundle.main.executableURL

        // 2. 签名
        let verifyOut = run("/usr/bin/codesign",
                            ["--verify", "--strict", "--verbose=2", bundle.path])
        if verifyOut.code != 0 {
            let msg = verifyOut.err.isEmpty ? verifyOut.out : verifyOut.err
            if msg.contains("not signed at all") || msg.contains("code object is not signed") {
                return unsignedOrBaseline(exe: exeURL, note: "完整性：开发版未签名（自检已弱化）")
            }
            Log.w("guard", "codesign 失败：\(msg)")
            return .tampered("完整性：签名无效；程序已被改动")
        }

        // 3. bundle id（防止别人拿同结构包替换）
        let idOut = run("/usr/bin/codesign", ["-dv", "--verbose=2", bundle.path])
        let idText = idOut.err + idOut.out
        if idText.contains("Identifier="),
           !idText.contains("Identifier=\(bundleID)") {
            Log.w("guard", "bundle id 不符：\(idText)")
            return .tampered("完整性：签名主体不符")
        }

        // 4. 二进制基线
        if let exe = exeURL, case .tampered(let why) = baselineCheck(exe) {
            return .tampered(why)
        }

        return .ok("完整性：签名有效 · 发布者已锁定")
    }

    // MARK: - 未签名包的基线

    private static func unsignedOrBaseline(exe: URL?, note: String) -> GuardState {
        guard let exe = exe else { return .unsigned(note) }
        if case .tampered(let why) = baselineCheck(exe) { return .tampered(why) }
        return .unsigned(note)
    }

    /// 同一版本内二进制哈希必须稳定；版本变了就重写基线。
    private static func baselineCheck(_ exe: URL) -> GuardState {
        guard let data = try? Data(contentsOf: exe) else { return .ok("") }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let version = Updater.shared.currentVersion

        let url = supportDir.appendingPathComponent("baseline.json")
        var table: [String: String] = [:]
        if let raw = try? Data(contentsOf: url),
           let obj = (try? JSONSerialization.jsonObject(with: raw)) as? [String: String] {
            table = obj
        }

        if let known = table[version] {
            if known != digest {
                Log.w("guard", "二进制哈希与 v\(version) 基线不符")
                return .tampered("完整性：程序文件与发布版本不一致")
            }
            return .ok("")
        }

        table = [version: digest]      // 只留当前版本，避免无限增长
        if let out = try? JSONSerialization.data(withJSONObject: table, options: [.prettyPrinted]) {
            try? FileManager.default.createDirectory(at: supportDir,
                                                     withIntermediateDirectories: true)
            try? out.write(to: url, options: .atomic)
        }
        return .ok("")
    }

    // MARK: - 跑外部命令

    private static func run(_ path: String, _ args: [String]) -> (code: Int32, out: String, err: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let o = Pipe(), e = Pipe()
        p.standardOutput = o
        p.standardError = e
        do { try p.run() } catch { return (-1, "", error.localizedDescription) }
        let od = o.fileHandleForReading.readDataToEndOfFile()
        let ed = e.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus,
                String(data: od, encoding: .utf8) ?? "",
                String(data: ed, encoding: .utf8) ?? "")
    }
}
