import SwiftUI

/// 尺寸与配色。数值与 Windows 版一致，保证两端看起来是同一个产品。
enum IslandSize {
    static let collapsed = CGSize(width: 198, height: 42)
    static let expanded  = CGSize(width: 420, height: 500)

    static let collapsedRadius: CGFloat = 21
    static let expandedRadius: CGFloat  = 34

    /// 浏览器最大化时向下让出的距离
    static let dockDrop: CGFloat = 30

    /// 胶囊上沿与菜单栏下沿的间距。
    /// 不能设成贴屏幕最顶：14/16 寸 MacBook 的刘海就在正中，宽度约 200pt，
    /// 198pt 的胶囊贴顶会正好被刘海吃掉。所以统一挂在菜单栏下方。
    static let topGap: CGFloat = 6
}

enum Palette {
    static let glassTop    = Color(red: 0.141, green: 0.180, blue: 0.275)   // #242E46
    static let glassMid    = Color(red: 0.078, green: 0.106, blue: 0.173)   // #141B2C
    static let glassBottom = Color(red: 0.035, green: 0.051, blue: 0.094)   // #090D18

    static let text        = Color(red: 0.949, green: 0.965, blue: 1.0)     // #F2F6FF
    static let textDim     = Color(red: 0.682, green: 0.761, blue: 0.847)   // #AEC2D8

    static let accentGreen = Color(red: 0.169, green: 0.851, blue: 0.420)   // #2BD96B

    static let cpuBlue     = Color(red: 0.431, green: 0.659, blue: 1.0)     // #6EA8FF
    static let memTeal     = Color(red: 0.400, green: 0.902, blue: 0.784)   // #66E6C8
    static let batteryPurple = Color(red: 0.624, green: 0.541, blue: 1.0)   // #9F8AFF
    static let uptimeOrange  = Color(red: 1.0, green: 0.706, blue: 0.431)   // #FFB46E

    static let hairline    = Color.white.opacity(0.10)
}

extension Font {
    /// 统一用等宽数字，时钟跳动时不抖
    static func island(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}
