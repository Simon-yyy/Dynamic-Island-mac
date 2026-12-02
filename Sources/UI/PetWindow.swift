import AppKit

/// 宠物窗口：透明、置顶、无边框、不抢焦点。
/// 窗口高度 = 本体高度 + 头顶音符带，图片底边贴窗口底边。
final class PetWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(view: NSView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 200, height: 240),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        contentView = view
    }
}

/// 自绘的宠物本体。不用 SwiftUI：拖动、右键菜单、滚轮缩放都要精确到像素，
/// 而呼吸动画只作用在身体上（脚不离地），自绘最省事也最稳。
final class PetView: NSView {

    var image: NSImage? { didSet { needsDisplay = true } }
    var bodyHeight: CGFloat = PetStore.heightMedium { didSet { needsDisplay = true } }
    var playing: Bool = false

    private var t: Double = 0
    private var poke: Double = -1
    private var lastTick = Date()
    private var timer: Timer?

    private struct Note {
        var glyph: String
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: Double
        var life: Double
    }
    private var notes: [Note] = []
    private var spawnCooldown: Double = 0

    private var dragStartMouse: NSPoint = .zero
    private var dragOrigin: NSPoint = .zero
    private var dragging = false

    private static let glyphs = ["♪", "♫", "♬", "♩"]

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - 动画

    func startAnimating() {
        guard timer == nil else { return }
        lastTick = Date()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let now = Date()
        var dt = now.timeIntervalSince(lastTick)
        lastTick = now
        if dt > 0.05 { dt = 0.05 }
        t += dt

        if poke >= 0 {
            poke += dt
            if poke > 0.40 { poke = -1 }
        }

        // 放歌时头顶飘音符（拿不到实时音量，按节拍稀疏生成，与 Windows 的观感一致）
        spawnCooldown -= dt
        if playing && spawnCooldown <= 0 {
            spawnNote()
            spawnCooldown = 0.34 + Double.random(in: 0...0.36)
        }
        stepNotes(dt)

        needsDisplay = true
    }

    private var breathe: CGFloat {
        if poke < 0 {
            return 1 + 0.012 * CGFloat(sin(t * 1.6))
        }
        // 被点一下：先压扁，再弹起，再回位
        if poke < 0.07 { return 1 - 0.10 * CGFloat(poke / 0.07) }
        if poke < 0.24 {
            let u = (poke - 0.07) / 0.17
            return 0.90 + 0.16 * CGFloat(u)
        }
        let u = (poke - 0.24) / 0.16
        return 1.06 - 0.06 * CGFloat(u)
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill()

        guard let img = image else { return }
        let h = bodyHeight
        let aspect = img.size.height > 0 ? img.size.width / img.size.height : 1
        let w = h * aspect
        let bx = (bounds.width - w) / 2

        let sy = max(0.5, breathe)
        let sx = 1 / sqrt(sy)

        if let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            // 以双脚中点为原点缩放：压扁时是往下坐，不是整体缩小
            ctx.translateBy(x: bounds.midX, y: 0)
            ctx.scaleBy(x: sx, y: sy)
            ctx.translateBy(x: -bounds.midX, y: 0)
            img.draw(in: NSRect(x: bx, y: 0, width: w, height: h),
                     from: .zero, operation: .sourceOver, fraction: 1.0)
            ctx.restoreGState()
        }

        drawNotes()
    }

    private func drawNotes() {
        for n in notes {
            let alpha: CGFloat
            if n.age < 0.18 { alpha = CGFloat(n.age / 0.18) }
            else if n.age > n.life - 0.55 { alpha = CGFloat(max(0, (n.life - n.age) / 0.55)) }
            else { alpha = 1 }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 18, weight: .regular),
                .foregroundColor: NSColor(white: 0.93, alpha: alpha * 0.92)
            ]
            NSAttributedString(string: n.glyph, attributes: attrs)
                .draw(at: NSPoint(x: n.x, y: n.y))
        }
    }

    private func spawnNote() {
        guard notes.count < 6 else { return }
        let w = bounds.width
        let h = bodyHeight
        var n = Note(glyph: Self.glyphs.randomElement() ?? "♪",
                     x: w * CGFloat.random(in: 0.25...0.75),
                     y: PetStore.noteBand + h * CGFloat.random(in: 0.62...0.80),
                     vx: CGFloat.random(in: -13...13),
                     vy: CGFloat.random(in: 42...64),
                     age: 0,
                     life: Double.random(in: 1.5...2.1))
        n.y = min(n.y, bounds.height - 22)
        notes.append(n)
    }

    private func stepNotes(_ dt: Double) {
        for i in notes.indices.reversed() {
            notes[i].age += dt
            notes[i].y += notes[i].vy * CGFloat(dt)
            notes[i].x += notes[i].vx * CGFloat(dt)
            if notes[i].age >= notes[i].life || notes[i].y > bounds.height + 10 {
                notes.remove(at: i)
            }
        }
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragOrigin = window?.frame.origin ?? .zero
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - dragStartMouse.x
        let dy = p.y - dragStartMouse.y
        if !dragging && (abs(dx) > 3 || abs(dy) > 3) { dragging = true }
        guard dragging, let win = window else { return }
        var f = win.frame
        f.origin = NSPoint(x: dragOrigin.x + dx, y: dragOrigin.y + dy)
        win.setFrame(f, display: true)
    }

    override func mouseUp(with event: NSEvent) {
        if dragging {
            PetController.shared.persistFrame()
        } else {
            poke = 0
        }
        dragging = false
        NSCursor.arrow.set()
    }

    override func scrollWheel(with event: NSEvent) {
        let step: CGFloat = event.scrollingDeltaY > 0 ? 1.10 : 0.91
        PetController.shared.resizeKeepingFeet(bodyHeight * step)
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()

        let sizeItem = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let labels = ["小", "中", "大"]
        let cur = PetController.shared.currentSizeLevel
        for (i, label) in labels.enumerated() {
            let item = NSMenuItem(title: i == cur ? "\(label)（当前）" : label,
                                  action: #selector(PetController.menuSetSize(_:)),
                                  keyEquivalent: "")
            item.tag = i
            item.target = PetController.shared
            sub.addItem(item)
        }
        sizeItem.submenu = sub

        let hide = NSMenuItem(title: "收起来",
                              action: #selector(PetController.menuHide),
                              keyEquivalent: "")
        hide.target = PetController.shared

        menu.addItem(sizeItem)
        menu.addItem(.separator())
        menu.addItem(hide)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

/// 宠物的生命周期与状态。
/// 继承 NSObject 是必须的：右键菜单的 action 走 @objc 选择器。
final class PetController: NSObject {

    static let shared = PetController()

    private var window: PetWindow?
    private var view: PetView?
    private var state = PetStore.load()
    private var mediaTimer: Timer?

    private override init() { super.init() }

    var isVisible: Bool { window != nil }
    var currentId: String { state.id }
    var currentSizeLevel: Int {
        if state.height <= (PetStore.heightSmall + PetStore.heightMedium) / 2 { return 0 }
        if state.height >= (PetStore.heightMedium + PetStore.heightLarge) / 2 { return 2 }
        return 1
    }

    /// 开机恢复上次状态
    func restore() {
        guard state.on, !state.id.isEmpty else { return }
        show(state.id, quiet: true)
    }

    func show(_ id: String, quiet: Bool = false) {
        guard let url = PetStore.imageURL(for: id),
              let img = NSImage(contentsOf: url) else {
            Log.w("pet", "图片不可用：\(id)")
            return
        }

        state.id = id
        state.on = true

        if window == nil {
            let v = PetView(frame: NSRect(x: 0, y: 0, width: 200, height: 240))
            let w = PetWindow(view: v)
            window = w
            view = v
            v.startAnimating()
            startMediaPolling()
        }
        view?.image = img
        layout()
        window?.orderFrontRegardless()
        PetStore.save(state)
        if !quiet { Log.i("pet", "显示 \(id) h=\(Int(state.height))") }
    }

    func hide() {
        state.on = false
        PetStore.save(state)
        view?.stopAnimating()
        window?.orderOut(nil)
        window = nil
        view = nil
        mediaTimer?.invalidate()
        mediaTimer = nil
        Log.i("pet", "收起")
    }

    func toggle() {
        if isVisible { hide() }
        else { show(state.id.isEmpty ? PetStore.ids[0] : state.id) }
    }

    @objc func menuHide() { hide() }

    @objc func menuSetSize(_ sender: NSMenuItem) {
        let h: CGFloat
        switch sender.tag {
        case 0:  h = PetStore.heightSmall
        case 2:  h = PetStore.heightLarge
        default: h = PetStore.heightMedium
        }
        resizeKeepingFeet(h)
    }

    /// 换高度，脚底不动
    func resizeKeepingFeet(_ newHeight: CGFloat) {
        let clamped = min(PetStore.maxHeight, max(PetStore.minHeight, newHeight))
        let feet = window?.frame.minY ?? 0
        state.height = clamped
        layout(anchorBottom: feet)
        PetStore.save(state)
    }

    func persistFrame() {
        guard let f = window?.frame else { return }
        state.x = f.minX
        state.y = f.minY
        PetStore.save(state)
        Log.i("pet", "位置 \(Int(f.minX)),\(Int(f.minY))")
    }

    // MARK: - 布局

    private func layout(anchorBottom: CGFloat? = nil) {
        guard let win = window, let img = view?.image else { return }
        let h = state.height
        let aspect = img.size.height > 0 ? img.size.width / img.size.height : 1
        let w = max(40, h * aspect)
        let totalH = h + PetStore.noteBand

        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x: CGFloat
        var y: CGFloat
        if let ax = state.x, let ay = state.y {
            x = ax
            y = anchorBottom ?? ay
        } else {
            // 默认贴右下角：距右 28、距底 6
            x = vf.maxX - w - 28
            y = vf.minY + 6
        }

        // 别让它跑到屏幕外找不回来
        x = min(max(vf.minX - 10, x), vf.maxX - w + 10)
        y = min(max(vf.minY - PetStore.noteBand, y), vf.maxY - h)

        win.setFrame(NSRect(x: x, y: y, width: w, height: totalH), display: true)
        view?.frame = NSRect(x: 0, y: 0, width: w, height: totalH)
        view?.bodyHeight = h
        view?.needsDisplay = true

        state.x = x
        state.y = y
    }

    // MARK: - 跟随音乐

    private func startMediaPolling() {
        guard mediaTimer == nil else { return }
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self, let v = self.view else { return }
            v.playing = Media.shared.latest.playing && Media.shared.latest.has
        }
        mediaTimer = t
        RunLoop.main.add(t, forMode: .common)
    }
}
