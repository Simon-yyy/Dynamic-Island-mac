import AppKit

// 入口。LSUIElement=true 已让 app 不出现在 Dock，
// 这里再显式设一次 .accessory，避免从终端启动时冒出 Dock 图标。
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
