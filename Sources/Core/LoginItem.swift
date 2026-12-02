import Foundation
import ServiceManagement

/// 开机自启。macOS 13+ 用 SMAppService.mainApp。
/// 注意：.app 需要放在 /Applications 或 ~/Applications 下才能注册成功，
/// 放在 build/ 里直接 open 的临时副本通常注册失败（正常现象）。
enum LoginItem {

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            Log.i("login", "开机自启 = \(on) 成功")
            return nil
        } catch {
            Log.e("login", "开机自启 = \(on) 失败：\(error.localizedDescription)")
            return error.localizedDescription
        }
    }
}
