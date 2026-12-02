import Foundation
import AppKit

struct NowPlaying {
    var has = false
    var title = ""
    var artist = ""
    var playing = false
    var appName = ""
    var progress: Double = 0      // 0...1，拿不到就是 0
    var duration: Double = 0
    var elapsed: Double = 0
}

/// 媒体控制。
/// macOS 没有公开的「系统当前播放」API，这里用 MediaRemote 私有框架（自己用没问题），
/// 全部通过 dlopen/dlsym 动态绑定，所以就算某个系统版本没有这些符号，也只是功能降级，不会编译或启动失败。
/// 拿不到时回退 AppleScript，读 Spotify / Music 两个 app。
final class Media {

    static let shared = Media()

    private typealias NowPlayingBlock = @convention(block) (CFDictionary?) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, NowPlayingBlock) -> Void
    private typealias SendCommandFn = @convention(c) (Int32, CFDictionary?) -> Void

    private var getInfo: GetInfoFn?
    private var sendCommand: SendCommandFn?

    /// 最近一次成功读取的结果。宠物窗口靠它判断"现在有没有在放歌"，
    /// 不必自己再开一条定时轮询，省掉一半 MediaRemote 调用。
    private(set) var latest = NowPlaying()

    // MediaRemote 命令码
    enum Command: Int32 {
        case play = 0
        case pause = 1
        case toggle = 2
        case next = 4
        case previous = 5
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let handle = dlopen(path, RTLD_NOW) else {
            Log.w("media", "MediaRemote 打不开，媒体功能降级")
            return
        }
        if let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            getInfo = unsafeBitCast(sym, to: GetInfoFn.self)
        }
        if let sym = dlsym(handle, "MRMediaRemoteSendCommand") {
            sendCommand = unsafeBitCast(sym, to: SendCommandFn.self)
        }
        Log.i("media", "MediaRemote 就绪：info=\(getInfo != nil) cmd=\(sendCommand != nil)")
    }

    // MARK: - 读取

    func refresh() async -> NowPlaying {
        let result: NowPlaying
        if let info = await fetchFromMediaRemote() { result = info }
        else if let info = appleScriptFallback() { result = info }
        else { result = NowPlaying() }
        latest = result
        return result
    }

    private func fetchFromMediaRemote() async -> NowPlaying? {
        guard let fn = getInfo else { return nil }

        let dict: [String: Any]? = await withCheckedContinuation { cont in
            // 注意：这个 block 必须在主线程以外被调用，否则可能死锁
            let block: NowPlayingBlock = { raw in
                cont.resume(returning: raw as? [String: Any])
            }
            fn(DispatchQueue.global(qos: .utility), block)
        }
        guard let d = dict, !d.isEmpty else { return nil }

        var np = NowPlaying()
        np.title  = d["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        np.artist = d["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
        np.has = !np.title.isEmpty

        let rate = d["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double ?? 0
        np.playing = rate > 0.01

        np.duration = d["kMRMediaRemoteNowPlayingInfoDuration"] as? Double ?? 0
        np.elapsed  = d["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double ?? 0
        if np.duration > 0 { np.progress = min(1, max(0, np.elapsed / np.duration)) }

        return np.has ? np : nil
    }

    /// 备源：只认 Spotify 和 Music。脚本失败返回 nil。
    private func appleScriptFallback() -> NowPlaying? {
        let candidates: [(bundle: String, script: String)] = [
            ("com.spotify.client",
             "tell application \"Spotify\" to if it is running then return (name of current track) & \"\\n\" & (artist of current track) & \"\\n\" & (player state as text)"),
            ("com.apple.Music",
             "tell application \"Music\" to if it is running then return (name of current track) & \"\\n\" & (artist of current track) & \"\\n\" & (player state as text)")
        ]

        for item in candidates {
            guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == item.bundle })
            else { continue }
            guard let out = runAppleScript(item.script) else { continue }
            let parts = out.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 2, !parts[0].isEmpty else { continue }
            var np = NowPlaying()
            np.title = parts[0]
            np.artist = parts[1]
            np.playing = parts.count >= 3 && parts[2].lowercased().contains("playing")
            np.has = true
            np.appName = item.bundle == "com.spotify.client" ? "Spotify" : "Music"
            return np
        }
        return nil
    }

    private func runAppleScript(_ source: String) -> String? {
        var err: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&err)
        if err != nil { return nil }
        return result.stringValue
    }

    // MARK: - 控制

    func send(_ command: Command) {
        if let fn = sendCommand {
            fn(command.rawValue, nil)
            return
        }
        // 没有 MediaRemote 时用 AppleScript
        let verb: String
        switch command {
        case .play:     verb = "play"
        case .pause:    verb = "pause"
        case .toggle:   verb = "playpause"
        case .next:     verb = "next track"
        case .previous: verb = "previous track"
        }
        for app in ["Spotify", "Music"] {
            let src = "tell application \"\(app)\" to if it is running then \(verb)"
            if runAppleScript(src) != nil { return }
        }
    }
}
