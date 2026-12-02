import Foundation

struct BTDevice: Identifiable, Equatable {
    var name: String
    var battery: Int?
    var extra: Int?      // 充电盒 / 右耳之类，能拿到就显示
    var id: String { name + "|" + String(battery ?? -1) }
}

/// 蓝牙设备电量。
/// macOS 没有公开 API 让普通 app 读配件电量，最稳的路子是 `system_profiler SPBluetoothDataType -json`
/// —— 不需要额外权限，也不依赖私有框架。它慢（0.5～2 秒），所以结果缓存 60 秒，
/// 且只在后台解析，绝不卡界面。
enum BluetoothInfo {

    private static var cache: [BTDevice] = []
    private static var cachedAt: Date = .distantPast
    private static let queue = DispatchQueue(label: "island.bluetooth", qos: .utility)
    private static var running = false

    static func cachedDevices() -> [BTDevice] {
        if Date().timeIntervalSince(cachedAt) < 60 { return cache }
        refresh()
        return cache
    }

    static func refresh() {
        guard !running else { return }
        running = true
        queue.async {
            let list = readNow()
            DispatchQueue.main.async {
                cache = list
                cachedAt = Date()
                running = false
                Log.i("bt", "蓝牙设备 \(list.count) 个：" + list.map { "\($0.name) \($0.battery.map { "\($0)%" } ?? "-")" }.joined(separator: ", "))
            }
        }
    }

    // MARK: - 实际读取

    private static func readNow() -> [BTDevice] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()

        do { try proc.run() } catch {
            Log.w("bt", "system_profiler 起不来：\(error.localizedDescription)")
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [Any],
              let first = sections.first as? [String: Any] else {
            return []
        }

        // 不同系统版本这里结构不一样：有的是 [ { 名字: {...} } ]，有的是 { 名字: {...} }
        var nodes: [[String: Any]] = []
        if let arr = first["device_connected"] as? [[String: Any]] {
            nodes = arr
        } else if let dict = first["device_connected"] as? [String: Any] {
            nodes = [dict]
        } else if let arr = first["device_not_connected"] as? [[String: Any]] {
            // 连着的优先，没连的不显示
            _ = arr
        }

        var out: [BTDevice] = []
        for node in nodes {
            for (name, value) in node {
                guard let detail = value as? [String: Any] else { continue }
                // 只保留真正有电量信息的设备
                let main = percent(detail["device_batteryLevelMain"])
                    ?? percent(detail["device_batteryLevel"])
                    ?? percent(detail["device_batteryLevelLeft"])
                let extra = percent(detail["device_batteryLevelCase"])
                    ?? percent(detail["device_batteryLevelRight"])
                if main == nil && extra == nil { continue }
                out.append(BTDevice(name: name, battery: main, extra: extra))
            }
        }
        // 电量高的排前面，读起来稳定
        return out.sorted { ($0.battery ?? 0) > ($1.battery ?? 0) }
    }

    private static func percent(_ raw: Any?) -> Int? {
        guard let s = raw as? String else {
            if let n = raw as? Int { return n }
            return nil
        }
        let digits = s.filter { $0.isNumber }
        return Int(digits)
    }
}
