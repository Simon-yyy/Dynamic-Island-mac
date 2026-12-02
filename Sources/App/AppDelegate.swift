import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var controller: IslandController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.start()
        Log.i("boot", "灵动岛 (macOS) 启动，pid=\(ProcessInfo.processInfo.processIdentifier)")

        if SingleInstance.anotherRunning() {
            Log.i("boot", "已有实例在运行，退出")
            NSApp.terminate(nil)
            return
        }

        let c = IslandController()
        c.start()
        controller = c

        // 上次开着宠物的话，开机把它放回原位（对应 Windows 版 restore）
        PetController.shared.restore()

        // 完整性自检放后台跑，别拖慢首帧
        DispatchQueue.global(qos: .utility).async {
            let state = Guard.check()
            Log.i("guard", state.text)
            DispatchQueue.main.async {
                c.islandModel.guardState = state
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.i("boot", "退出")
        Log.stop()
    }

    // 关闭最后一个窗口不退出（只有悬浮面板，本来也不该退出）
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
}
