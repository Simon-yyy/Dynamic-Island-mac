import Foundation
import AppKit
import CryptoKit

/// 清单里的一段（Windows 是顶层字段，macOS 是 `macos` 对象，结构完全一致）
struct FeedEntry: Equatable {
    var version: String
    var url: String
    var sha256: String
    var size: Int64
    var notes: String
    var sig: String
}

enum UpdateError: LocalizedError {
    case badFeed(String)
    case network(String)
    case signature(String)
    case install(String)

    var errorDescription: String? {
        switch self {
        case .badFeed(let m):   return "清单不合法：\(m)"
        case .network(let m):   return "网络错误：\(m)"
        case .signature(let m): return m
        case .install(let m):   return "安装失败：\(m)"
        }
    }
}

/// 更新器。与 Windows 客户端同一套规则：
///   清单 = 版本 | url | 小写sha256 | 字节数，RSA-SHA256 签名，公钥编在程序里
///   包必须 https + .zip + 体积上限，下载后必须哈希一致才允许装
/// 唯一差别是取哪一段：macOS 读 `macos`，读不到才退到顶层（兼容只发过 Windows 的旧清单）。
final class Updater {

    static let shared = Updater()

    /// 单包上限，与 Windows 端一致
    static let maxBytes: Int64 = 64 * 1024 * 1024

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    /// 发布源。优先级：环境变量 ISLAND_FEED > Application Support 的 update-config.json > 内置默认值。
    /// 这样你不用改程序也能把源指到别的域名（和 Windows 版 update-config.json 同样的思路）。
    var feedURL: URL {
        if let env = ProcessInfo.processInfo.environment["ISLAND_FEED"],
           let u = URL(string: env) { return u }

        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        if let dir = support {
            let cfg = dir.appendingPathComponent("DynamicIsland/update-config.json")
            if let data = try? Data(contentsOf: cfg),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let s = obj["feed"] as? String, let u = URL(string: s) {
                return u
            }
        }
        return URL(string: "https://island-c9s.pages.dev/update.json")!
    }

    // MARK: - 取清单

    func fetch() async throws -> FeedEntry {
        let url = feedURL
        guard url.scheme?.lowercased() == "https" else {
            throw UpdateError.network("更新源必须是 https：\(url.absoluteString)")
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("灵动岛-mac/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw UpdateError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.network("没有收到 HTTP 响应")
        }
        guard http.statusCode == 200 else {
            // 404 是最常见的一种：站点被删/没上传
            throw UpdateError.network("服务器返回 \(http.statusCode)（\(http.statusCode == 404 ? "清单不存在，站点可能没部署" : "请检查发布源")）")
        }
        return try parse(data)
    }

    func parse(_ data: Data) throws -> FeedEntry {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw UpdateError.badFeed("不是合法的 JSON 对象")
        }
        // 只认 macos 段。绝不回退顶层：顶层是 Windows 的 zip，
        // 真拿它去替换 .app 会把 Mac 上的程序换成一包 exe，等于装坏。
        // 没发过 mac 版时，宁可明确告诉用户「这条渠道还没有 macOS 版本」。
        guard let node = root["macos"] as? [String: Any] else {
            throw UpdateError.badFeed("这条渠道还没有 macOS 版本")
        }

        func str(_ key: String) -> String { (node[key] as? String) ?? "" }
        let version = str("version")
        let urlText = str("url")
        let sha = str("sha256")
        let sizeText = str("size")
        let notes = str("notes")
        let sig = str("sig")

        guard !version.isEmpty, version.count <= 24, Updater.isVersionLike(version) else {
            throw UpdateError.badFeed("version 缺失或不合法：\(version)")
        }
        guard let url = URL(string: urlText), url.scheme?.lowercased() == "https" else {
            throw UpdateError.badFeed("安装包地址必须是 https：\(urlText)")
        }
        guard urlText.lowercased().hasSuffix(".zip") else {
            throw UpdateError.badFeed("安装包地址不是 .zip")
        }
        guard !urlText.contains("@") else {
            throw UpdateError.badFeed("安装包地址里带了账号信息")
        }
        guard sha.count == 64, sha.allSatisfy({ $0.isHexDigit }) else {
            throw UpdateError.badFeed("sha256 缺失或不合法")
        }
        guard let size = Int64(sizeText), size > 0 else {
            throw UpdateError.badFeed("size 缺失或不合法：\(sizeText)")
        }
        guard size <= Updater.maxBytes else {
            throw UpdateError.badFeed("安装包体积异常（\(size)B），超过上限")
        }

        let entry = FeedEntry(version: version, url: urlText, sha256: sha.lowercased(),
                              size: size, notes: notes, sig: sig)
        try verifySignature(entry)
        Log.i("upd", "清单验签通过 v\(version) \(size)B")
        return entry
    }

    private func verifySignature(_ e: FeedEntry) throws {
        guard let key = FeedKey.secKey else {
            throw UpdateError.signature("公钥不可用，无法校验更新包")
        }
        guard let sig = Data(base64Encoded: e.sig), !sig.isEmpty else {
            throw UpdateError.signature("清单签名缺失或不是合法的 base64")
        }
        let canonical = "\(e.version)|\(e.url)|\(e.sha256.lowercased())|\(e.size)"
        var error: Unmanaged<CFError>?
        let ok = SecKeyVerifySignature(key,
                                       .rsaSignatureMessagePKCS1v15SHA256,
                                       Data(canonical.utf8) as CFData,
                                       sig as CFData,
                                       &error)
        guard ok else {
            throw UpdateError.signature("清单签名不匹配（清单被改过，或不是本项目的发布端）")
        }
    }

    // MARK: - 下载

    func download(_ e: FeedEntry) async throws -> URL {
        guard let url = URL(string: e.url) else { throw UpdateError.badFeed("地址不可用") }

        var req = URLRequest(url: url)
        req.timeoutInterval = 120
        req.cachePolicy = .reloadIgnoringLocalCacheData

        let tmp: URL
        let response: URLResponse
        do {
            (tmp, response) = try await URLSession.shared.download(for: req)
        } catch {
            throw UpdateError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError.network("下载失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)）")
        }

        let body = try Data(contentsOf: tmp)
        guard Int64(body.count) == e.size else {
            throw UpdateError.signature("安装包体积不符：期望 \(e.size)B，实际 \(body.count)B")
        }
        let hex = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        guard hex == e.sha256 else {
            throw UpdateError.signature("安装包哈希不符，已丢弃")
        }

        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("island-mac-\(e.version).zip")
        try? FileManager.default.removeItem(at: dest)
        try body.write(to: dest)
        Log.i("upd", "下载完成并校验通过 v\(e.version) \(body.count)B")
        return dest
    }

    // MARK: - 安装

    /// 解压 → 校验结构 → 交给一个「等本进程退出后再替换」的脚本，然后自己退出。
    /// 运行中的 .app 不能自己覆盖自己，必须借一个脱离当前进程的 shell。
    func install(zip: URL) throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            throw UpdateError.install("当前不是以 .app 方式运行，无法自替换。请先把 app 放进「应用程序」再试。")
        }

        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("island-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

        // ditto 保留符号链、可执行位与扩展属性，zip 用 unzip 解会丢东西
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, work.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else {
            throw UpdateError.install("解压失败（ditto 退出码 \(ditto.terminationStatus)）")
        }

        guard let newApp = (try? FileManager.default.contentsOfDirectory(
            at: work, includingPropertiesForKeys: nil))?
            .first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError.install("解压后没找到 .app")
        }

        // 结构自检：Info.plist 与可执行文件必须在，且要是同一个 app
        let plist = newApp.appendingPathComponent("Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: plist.path) else {
            throw UpdateError.install("新包里缺少 Contents/Info.plist")
        }
        let id = (NSDictionary(contentsOf: plist)?["CFBundleIdentifier"] as? String) ?? ""
        guard id == Guard.bundleID else {
            throw UpdateError.install("新包不是灵动岛（bundle id：\(id.isEmpty ? "缺失" : id)）")
        }
        let exeName = (NSDictionary(contentsOf: plist)?["CFBundleExecutable"] as? String) ?? "island"
        let exe = newApp.appendingPathComponent("Contents/MacOS/\(exeName)")
        guard FileManager.default.isExecutableFile(atPath: exe.path) else {
            throw UpdateError.install("新包里的可执行文件缺失或没有执行权限")
        }

        try launchSwap(app: Bundle.main.bundleURL, newApp: newApp)

        Log.i("upd", "替换脚本就绪，程序即将退出")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.terminate(nil)
        }
    }

    private func launchSwap(app: URL, newApp: URL) throws {
        let script = """
        #!/bin/bash
        APP="$1"; NEW="$2"; PID="$3"
        for i in $(seq 1 120); do
          kill -0 "$PID" 2>/dev/null || break
          sleep 0.15
        done
        sleep 0.6
        rm -rf "$APP"
        /usr/bin/ditto "$NEW" "$APP" || exit 1
        /usr/bin/xattr -dr com.apple.quarantine "$APP" 2>/dev/null
        /usr/bin/open "$APP"
        """
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("island-swap-\(UUID().uuidString).sh")
        try script.write(to: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [path.path, app.path, newApp.path,
                          "\(ProcessInfo.processInfo.processIdentifier)"]
        // 让脚本脱离本进程的会话，本进程退出后它继续跑
        try proc.run()
    }

    // MARK: - 版本比较

    static func isVersionLike(_ v: String) -> Bool {
        var dots = 0
        var digit = false
        for c in v {
            if c.isNumber { digit = true; continue }
            if c == "." {
                if !digit { return false }
                dots += 1
                digit = false
                continue
            }
            return false
        }
        return digit && dots >= 1
    }

    /// a 比 b 新？
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0
            let r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
