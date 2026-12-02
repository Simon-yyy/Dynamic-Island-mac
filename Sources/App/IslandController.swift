import AppKit
import SwiftUI
import Combine

/// 把模型、窗口、尺寸动画、让位探测串起来。
final class IslandController {

    private let model = IslandModel()

    /// 给 AppDelegate 用（完整性自检结果要写进模型）
    var islandModel: IslandModel { model }
    private let panel = IslandPanel()

    private var container: RoundedContainer?
    private var hosting: NSHostingView<IslandRootView>?

    private var moveTimer: Timer?
    private var dockTimer: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []

    private var currentRect: NSRect = .zero
    private var targetRect: NSRect = .zero
    private var dropShift: CGFloat = 0      // 目标让位量

    // MARK: - 启动

    func start() {
        buildWindow()
        model.start()
        bindModel()
        observeEnvironment()
        startDockProbe()
        Log.i("ui", "面板就绪 rect=\(describe(currentRect))")
    }

    func stop() {
        moveTimer?.invalidate(); moveTimer = nil
        dockTimer?.invalidate(); dockTimer = nil
        model.stop()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
    }

    // MARK: - 搭窗口

    private func buildWindow() {
        let c = RoundedContainer(frame: NSRect(origin: .zero, size: IslandSize.collapsed))
        c.radius = IslandSize.collapsedRadius
        container = c

        let host = NSHostingView(rootView: IslandRootView(model: model))
        host.frame = c.bounds
        host.autoresizingMask = [.width, .height]
        c.addSubview(host)
        hosting = host

        panel.contentView = c

        currentRect = frameFor(size: IslandSize.collapsed)
        targetRect = currentRect
        panel.setFrame(currentRect, display: false)
        panel.orderFrontRegardless()
    }

    private func frameFor(size: CGSize) -> NSRect {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return NSRect(origin: .zero, size: size)
        }
        let f = screen.visibleFrame
        let width = size.width
        let height = min(size.height, max(IslandSize.collapsed.height, f.height - 12))
        let x = (f.midX - width / 2).rounded()
        // 挂在菜单栏下方：visibleFrame 已经排除了菜单栏和 Dock
        let y = f.maxY - IslandSize.topGap - height - dropShift
        return NSRect(x: x, y: y, width: width, height: height)
    }

    // MARK: - 状态绑定

    private func bindModel() {
        model.$expanded
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] expanded in
                guard let self = self else { return }
                let size = expanded ? IslandSize.expanded : IslandSize.collapsed
                self.targetRect = self.frameFor(size: size)
                self.startMoving()
                Log.i("ui", "形态 -> \(expanded ? "展开" : "收起") 目标=\(self.describe(self.targetRect))")
            }
            .store(in: &subscriptions)
    }

    private func observeEnvironment() {
        let center = NSWorkspace.shared.notificationCenter
        let token = center.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                       object: nil, queue: .main) { [weak self] note in
            guard let self = self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            if app.bundleIdentifier != Bundle.main.bundleIdentifier {
                self.model.collapse()
            }
        }
        observers.append(token)

        let screenToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            self.targetRect = self.frameFor(size: self.model.expanded ? IslandSize.expanded : IslandSize.collapsed)
            self.startMoving()
            Log.i("ui", "屏幕参数变化，重算位置")
        }
        observers.append(screenToken)
    }

    // MARK: - 尺寸动画（60fps 指数插值，不用 NSAnimationContext，避免和 SwiftUI 抢节奏）

    private func startMoving() {
        guard moveTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.step()
        }
        moveTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func step() {
        let k: CGFloat = 0.34
        var r = currentRect
        r.origin.x += (targetRect.origin.x - r.origin.x) * k
        r.origin.y += (targetRect.origin.y - r.origin.y) * k
        r.size.width  += (targetRect.width  - r.size.width)  * k
        r.size.height += (targetRect.height - r.size.height) * k

        let settled = abs(r.minX - targetRect.minX) < 0.5
            && abs(r.minY - targetRect.minY) < 0.5
            && abs(r.width - targetRect.width) < 0.5
            && abs(r.height - targetRect.height) < 0.5

        if settled {
            r = targetRect
            moveTimer?.invalidate()
            moveTimer = nil
        }

        currentRect = r
        panel.setFrame(r, display: true)
        updateHitRadius()
    }

    private func updateHitRadius() {
        let span = max(1, IslandSize.expanded.width - IslandSize.collapsed.width)
        let t = max(0, min(1, (currentRect.width - IslandSize.collapsed.width) / span))
        container?.radius = IslandSize.collapsedRadius
            + (IslandSize.expandedRadius - IslandSize.collapsedRadius) * t
    }

    // MARK: - 浏览器让位探测

    private func startDockProbe() {
        let timer = Timer(timeInterval: 0.7, repeats: true) { [weak self] _ in
            self?.probeDock()
        }
        dockTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        probeDock()
    }

    private func probeDock() {
        let want: CGFloat = DockAvoid.shouldDrop() ? IslandSize.dockDrop : 0
        guard abs(want - dropShift) > 0.5 else { return }
        dropShift = want
        targetRect = frameFor(size: model.expanded ? IslandSize.expanded : IslandSize.collapsed)
        startMoving()
        Log.i("ui", "让位 \(want > 0 ? "下移 30pt" : "复位")")
    }

    // MARK: - 工具

    private func describe(_ r: NSRect) -> String {
        String(format: "%.0f,%.0f %.0fx%.0f", r.minX, r.minY, r.width, r.height)
    }
}
