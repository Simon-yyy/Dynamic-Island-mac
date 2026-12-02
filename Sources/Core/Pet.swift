import Foundation
import AppKit
import ImageIO

/// 桌面宠物：一张带真实透明通道的 PNG，贴在桌面右下角。
/// 对应 Windows 版 Pet.cs：四张预设 + 自定义图（必须是真透明 PNG）+ 位置/大小/开关持久化。
enum PetStore {

    static let ids = ["cat", "shiba", "penguin", "dino"]
    static let names = ["橘猫", "柴犬", "企鹅", "小恐龙"]

    // 尺寸档位（本体高度，不含头顶音符带），与 Windows 一致
    static let heightSmall: CGFloat = 120
    static let heightMedium: CGFloat = 170
    static let heightLarge: CGFloat = 240
    static let minHeight: CGFloat = 70
    static let maxHeight: CGFloat = 460
    /// 头顶留出来给音符的带子
    static let noteBand: CGFloat = 64

    static var dataDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        let dir = base.appendingPathComponent("DynamicIsland/pet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var statePath: URL { dataDir.appendingPathComponent("pet.txt") }

    struct State {
        var id: String = ""
        var on: Bool = false
        var x: CGFloat? = nil
        var y: CGFloat? = nil
        var height: CGFloat = PetStore.heightMedium
    }

    // MARK: - 持久化（格式与 Windows 的 pet.txt 一样：key=value 一行一个）

    static func load() -> State {
        var s = State()
        guard let text = try? String(contentsOf: statePath, encoding: .utf8) else { return s }
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let k = parts[0].trimmingCharacters(in: .whitespaces)
            let v = parts[1].trimmingCharacters(in: .whitespaces)
            switch k {
            case "id":   s.id = v
            case "on":   s.on = (v == "1")
            case "x":    s.x = Double(v).map { CGFloat($0) }
            case "y":    s.y = Double(v).map { CGFloat($0) }
            case "h":    s.height = min(maxHeight, max(minHeight, Double(v).map { CGFloat($0) } ?? heightMedium))
            default:     break
            }
        }
        return s
    }

    static func save(_ s: State) {
        var lines = ["id=\(s.id)", "on=\(s.on ? 1 : 0)"]
        if let x = s.x { lines.append("x=\(Int(x.rounded()))") }
        if let y = s.y { lines.append("y=\(Int(y.rounded()))") }
        lines.append("h=\(Int(s.height.rounded()))")
        try? lines.joined(separator: "\n").write(to: statePath, atomically: true, encoding: .utf8)
    }

    // MARK: - 图片位置

    /// 预设图在 app 包内；自定义图在 Application Support 里
    static func imageURL(for id: String) -> URL? {
        if id == "custom" {
            let u = dataDir.appendingPathComponent("custom.png")
            return FileManager.default.fileExists(atPath: u.path) ? u : nil
        }
        guard ids.contains(id) else { return nil }
        return Bundle.main.url(forResource: id, withExtension: "png")
    }

    // MARK: - 自定义图：必须是真透明 PNG

    /// Windows 版宁可不收也不硬套，因为不透明的图贴桌面上就是一块白方块。
    /// 判据也一样：透明像素占比 ≥ 2%，同时不透明像素占比 ≥ 5%。
    static func checkTransparency(_ url: URL) -> (ok: Bool, why: String) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return (false, "读不出这张图")
        }
        let w = cg.width, h = cg.height
        guard w > 4, h > 4 else { return (false, "图片太小") }

        // 原图可能很大，先缩到最长边 240 再采样，够判断也不吃内存
        let scale = min(1.0, 240.0 / Double(max(w, h)))
        let tw = max(4, Int(Double(w) * scale))
        let th = max(4, Int(Double(h) * scale))

        var buffer = [UInt8](repeating: 0, count: tw * th * 4)
        guard let ctx = CGContext(data: &buffer,
                                  width: tw, height: th,
                                  bitsPerComponent: 8, bytesPerRow: tw * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return (false, "无法解析像素")
        }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: tw, height: th))

        var clear = 0, solid = 0
        let total = tw * th
        for i in stride(from: 3, to: buffer.count, by: 4) {
            let a = buffer[i]
            if a < 24 { clear += 1 }
            else if a > 200 { solid += 1 }
        }
        let clearRatio = Double(clear) / Double(total)
        let solidRatio = Double(solid) / Double(total)

        if clearRatio < 0.02 { return (false, "这张图没有透明背景，贴到桌面上会是一块方块") }
        if solidRatio < 0.05 { return (false, "这张图主体几乎是空的") }
        return (true, "")
    }

    /// 导入自定义图：校验通过才拷贝，然后立刻显示
    static func importCustom(from url: URL) -> (ok: Bool, why: String) {
        let r = checkTransparency(url)
        guard r.ok else { return r }
        let dest = dataDir.appendingPathComponent("custom.png")
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            return (true, "")
        } catch {
            return (false, "复制失败：\(error.localizedDescription)")
        }
    }
}
