import Foundation
import Darwin
import IOKit
import IOKit.ps

/// 系统指标。对应 Windows 版的 Native.SystemCpuPercent / MemoryInfo /
/// BatteryPercentEx / Environment.TickCount64。
enum Metrics {

    // MARK: - CPU

    private static var lastCPU: (user: Double, sys: Double, idle: Double, nice: Double)?

    /// 返回 0...100。首次调用返回 0（没有上一次采样做差）。
    static func cpuPercent() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)

        let kr = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { ip in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, ip, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }

        let user = Double(info.cpu_ticks.0)
        let sys  = Double(info.cpu_ticks.1)
        let idle = Double(info.cpu_ticks.2)
        let nice = Double(info.cpu_ticks.3)

        defer { lastCPU = (user, sys, idle, nice) }
        guard let prev = lastCPU else { return 0 }

        let dUser = max(0, user - prev.user)
        let dSys  = max(0, sys  - prev.sys)
        let dIdle = max(0, idle - prev.idle)
        let dNice = max(0, nice - prev.nice)
        let total = dUser + dSys + dIdle + dNice
        guard total > 0 else { return 0 }
        return ((dUser + dSys + dNice) / total) * 100.0
    }

    // MARK: - 内存

    struct Memory {
        var usedBytes: UInt64
        var totalBytes: UInt64
        var percent: Double
    }

    static func memory() -> Memory {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

        let kr = withUnsafeMutablePointer(to: &stats) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { ip in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, ip, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard kr == KERN_SUCCESS else {
            return Memory(usedBytes: 0, totalBytes: total, percent: 0)
        }
        let page = UInt64(vm_kernel_page_size)
        // 与活动监视器「已用内存」口径接近：active + wired + compressed
        let used = (UInt64(stats.active_count)
                    + UInt64(stats.wire_count)
                    + UInt64(stats.compressor_page_count)) * page
        let pct = total > 0 ? Double(used) / Double(total) * 100.0 : 0
        return Memory(usedBytes: used, totalBytes: total, percent: pct)
    }

    // MARK: - 电池

    struct Battery {
        var present = false
        var percent = 0
        var charging = false
        var onAC = false
    }

    static func battery() -> Battery {
        var out = Battery()
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let rawList = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? NSArray
        else { return out }

        for item in rawList {
            let src = item as CFTypeRef
            guard let desc = IOPSGetPowerSourceDescription(snapshot, src)?
                    .takeUnretainedValue() as? [String: Any] else { continue }
            // 用字面量而不是 kIOPS* 常量，避免 Swift 桥接时的类型差异
            guard (desc["Type"] as? String) == "InternalBattery" else { continue }

            let cur = desc["Current Capacity"] as? Int ?? 0
            let maxCap = desc["Max Capacity"] as? Int ?? 100
            out.present = true
            out.percent = maxCap > 0 ? Int((Double(cur) / Double(maxCap) * 100).rounded()) : cur
            out.charging = desc["Is Charging"] as? Bool ?? false
            out.onAC = (desc["Power Source State"] as? String) == "AC Power"
            return out
        }
        return out
    }

    // MARK: - 开机时长

    /// 系统已运行秒数（≈ 开机时长，不含休眠）
    static func uptimeSeconds() -> TimeInterval {
        return ProcessInfo.processInfo.systemUptime
    }

    static func formatUptime(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let d = total / 86400
        let h = (total % 86400) / 3600
        let m = (total % 3600) / 60
        if d > 0 { return "\(d)天\(h)小时" }
        if h > 0 { return "\(h)小时\(m)分" }
        return "\(m)分"
    }

    // MARK: - 格式化

    static func bytes(_ value: UInt64) -> String {
        let gb = Double(value) / 1_073_741_824.0
        if gb >= 1 { return String(format: "%.1fG", gb) }
        let mb = Double(value) / 1_048_576.0
        return String(format: "%.0fM", mb)
    }
}
