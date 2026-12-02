import AppKit
import SwiftUI

/// 圆角命中区域：点在圆角外时返回 nil，事件尽量落到下层窗口。
/// （窗口尺寸本身就贴着岛体，只有四个角上极小的三角区属于这种情况。）
final class RoundedContainer: NSView {
    var radius: CGFloat = 21

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        guard path.contains(point) else { return nil }
        return super.hitTest(point)
    }
}

/// 悬浮面板。
/// - .nonactivatingPanel：点它不会抢走前台 app 的焦点
/// - level = .statusBar：盖在菜单栏之上
/// - 全空间可见：切桌面也跟着在
final class IslandPanel: NSPanel {

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: IslandSize.collapsed),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)

        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }

    // 不要抢键盘焦点：所有交互都是鼠标
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
