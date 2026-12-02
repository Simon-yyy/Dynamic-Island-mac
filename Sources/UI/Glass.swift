import SwiftUI
import AppKit
import QuartzCore

/// 液态玻璃底。
/// 分层（从下到上）：
///   1. NSVisualEffectView 取系统模糊（hudWindow + behindWindow）
///   2. 深蓝渐变着色，压住模糊的灰白，得到 Windows 版那个偏冷的墨蓝
///   3. 顶部高光条，模拟玻璃厚度
///   4. 1px 描边 + 顶部亮、底部暗的边缘光
/// macOS 26 有原生 Liquid Glass，但 API 尚未稳定到可以盲写，这里用手工分层实现，
/// 在 13/14/15/26 上表现一致。
final class GlassBackgroundView: NSView {

    var radius: CGFloat = 21 { didSet { needsLayout = true } }

    private let blur = NSVisualEffectView()
    private let tintLayer = CAGradientLayer()
    private let sheenLayer = CAGradientLayer()
    private let rimLayer = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        addSubview(blur)

        tintLayer.colors = [
            NSColor(srgbRed: 0.141, green: 0.180, blue: 0.275, alpha: 0.92).cgColor,
            NSColor(srgbRed: 0.078, green: 0.106, blue: 0.173, alpha: 0.90).cgColor,
            NSColor(srgbRed: 0.035, green: 0.051, blue: 0.094, alpha: 0.94).cgColor
        ]
        tintLayer.locations = [0, 0.55, 1]
        tintLayer.startPoint = CGPoint(x: 0.2, y: 1.0)
        tintLayer.endPoint = CGPoint(x: 0.8, y: 0.0)
        layer?.addSublayer(tintLayer)

        sheenLayer.colors = [
            NSColor.white.withAlphaComponent(0.20).cgColor,
            NSColor.white.withAlphaComponent(0.05).cgColor,
            NSColor.white.withAlphaComponent(0.0).cgColor
        ]
        sheenLayer.locations = [0, 0.35, 1]
        sheenLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 0.55)
        layer?.addSublayer(sheenLayer)

        rimLayer.fillColor = NSColor.clear.cgColor
        rimLayer.strokeColor = NSColor.white.withAlphaComponent(0.16).cgColor
        rimLayer.lineWidth = 1
        layer?.addSublayer(rimLayer)
    }

    required init?(coder: NSCoder) { fatalError("不支持 xib") }

    override func layout() {
        super.layout()
        blur.frame = bounds

        let mask = CAShapeLayer()
        mask.path = CGPath(roundedRect: bounds,
                           cornerWidth: radius, cornerHeight: radius, transform: nil)
        blur.layer?.mask = mask

        tintLayer.frame = bounds
        tintLayer.cornerRadius = radius
        tintLayer.masksToBounds = true

        sheenLayer.frame = bounds
        sheenLayer.cornerRadius = radius
        sheenLayer.masksToBounds = true

        rimLayer.frame = bounds
        rimLayer.path = CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                               cornerWidth: max(0, radius - 0.5),
                               cornerHeight: max(0, radius - 0.5),
                               transform: nil)
    }
}

struct GlassSurface: NSViewRepresentable {
    var radius: CGFloat

    func makeNSView(context: Context) -> GlassBackgroundView {
        GlassBackgroundView(frame: .zero)
    }

    func updateNSView(_ nsView: GlassBackgroundView, context: Context) {
        if nsView.radius != radius { nsView.radius = radius }
    }
}

/// 用起来最省事的写法：GlassCard(radius: 21) { ... }
struct GlassCard<Content: View>: View {
    var radius: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(GlassSurface(radius: radius))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
