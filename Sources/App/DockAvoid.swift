import AppKit
import CoreGraphics

/// 浏览器最大化时把胶囊让到标签栏位置。
/// 判定与 Windows 版一致：前台进程属于浏览器白名单 + 窗口铺满工作区 + 不是真全屏。
enum DockAvoid {

    private static let browsers: Set<String> = [
        "com.apple.Safari",
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "com.microsoft.edgemac",
        "org.mozilla.firefox",
        "com.brave.Browser",
        "com.operasoftware.Opera",
        "com.vivaldi.Vivaldi",
        "company.thebrowser.Browser",     // Arc
        "com.pushplaylabs.sidekick",
        "org.chromium.Chromium",
        "com.nickvision.nickvision"
    ]

    static func shouldDrop() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier,
              browsers.contains(bundleID) else { return false }

        guard let screen = NSScreen.main else { return false }
        let full = screen.frame
        let visible = screen.visibleFrame
        guard let rect = frontWindowFrame(pid: app.processIdentifier) else { return false }

        // CGWindow 坐标原点在左上，y 向下为正。
        // 真全屏：窗口顶边贴在 y=0 且高度等于整屏
        let isFullScreen = rect.minY <= 1 && rect.height >= full.height - 2
        if isFullScreen { return false }

        // 最大化：宽度铺满，高度约等于「屏高 - 菜单栏高」
        let menuBarHeight = max(0, full.height - visible.height)
        let expectedHeight = full.height - menuBarHeight
        let fullWidth = rect.width >= full.width - 4
        let rightHeight = abs(rect.height - expectedHeight) < 40

        if fullWidth && rightHeight {
            Log.i("dock", "命中 \(bundleID) rect=\(Int(rect.minX)),\(Int(rect.minY)) \(Int(rect.width))x\(Int(rect.height))")
            return true
        }
        return false
    }

    private static func frontWindowFrame(pid: pid_t) -> CGRect? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        for item in list {
            guard let owner = item[kCGWindowOwnerPID as String] as? pid_t, owner == pid,
                  let layer = item[kCGWindowLayer as String] as? Int, layer == 0,
                  let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width > 200, rect.height > 200
            else { continue }
            return rect
        }
        return nil
    }
}
