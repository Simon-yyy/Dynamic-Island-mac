import Foundation
import Darwin

/// 单实例：用 flock 锁一个固定文件，拿不到锁说明已有实例。
/// 比「遍历 NSRunningApplication 比 bundle id」可靠——后者在从终端直启
/// 可执行文件（bundle id 拿不到）时会失效。
enum SingleInstance {

    private static var fd: Int32 = -1

    private static var lockPath: String {
        let dir = NSTemporaryDirectory()
        return (dir as NSString).appendingPathComponent("com.dynamicisland.mac.lock")
    }

    /// true = 已有实例
    static func anotherRunning() -> Bool {
        fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        if fd < 0 { return false }          // 打不开锁文件就不拦，宁可多开也别打不开
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            fd = -1
            return true
        }
        return false
    }
}
