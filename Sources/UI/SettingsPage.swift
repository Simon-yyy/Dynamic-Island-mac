import SwiftUI
import AppKit

/// 设置页。对应 Windows 版的 BuildUpdatePage：
/// 版本信息、检查更新、随系统启动、导出反馈、打开日志、天气开关 + 刷新。
/// 更新链路（feed + RSA 验签）在第二批，这里先给到「本机版本 + 状态提示」。
struct SettingsPage: View {
    @ObservedObject var model: IslandModel

    @State private var loginNote: String?
    @State private var copied = false

    private var version: String { Updater.shared.currentVersion }

    // 版本卡里的三行文字由更新状态机推出来，不再用一句固定提示
    private var latestVersionText: String {
        switch model.updatePhase {
        case .idle, .checking:      return "—"
        case .upToDate(let v):      return "v\(v)"
        case .available(let e):     return "v\(e.version)"
        case .downloading:          return "下载中"
        case .failed:               return "—"
        }
    }

    private var noticeText: String {
        switch model.updatePhase {
        case .idle:                 return "点下面的按钮检查一次更新"
        case .checking:             return "正在连接发布源…"
        case .upToDate(let v):      return "已是最新版本（v\(v)）"
        case .available(let e):     return e.notes.isEmpty ? "发现新版本 v\(e.version)" : "v\(e.version) · \(e.notes)"
        case .downloading:          return "正在下载并校验安装包…"
        case .failed(let m):        return m
        }
    }

    private var noticeColor: Color {
        switch model.updatePhase {
        case .failed:               return Color(red: 1.0, green: 0.45, blue: 0.42)
        case .upToDate:             return Palette.accentGreen
        default:                    return Palette.textDim.opacity(0.7)
        }
    }

    private var actionTitle: String {
        switch model.updatePhase {
        case .checking:             return "检查中…"
        case .downloading:          return "下载中…"
        case .available:            return "下载并安装"
        default:                    return "检查更新"
        }
    }

    private var actionEnabled: Bool {
        switch model.updatePhase {
        case .checking, .downloading: return false
        default: return true
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            // 版本卡
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("当前版本")
                        .font(.island(11))
                        .foregroundColor(Palette.textDim)
                    Spacer()
                    Text("v\(version)")
                        .font(.island(12, weight: .semibold))
                        .foregroundColor(Palette.text)
                }
                .frame(height: 24)

                HStack {
                    Text("最新版本")
                        .font(.island(11))
                        .foregroundColor(Palette.textDim)
                    Spacer()
                    Text(latestVersionText)
                        .font(.island(12, weight: .semibold))
                        .foregroundColor(latestVersionText == "—"
                                         ? Palette.textDim.opacity(0.6) : Palette.text)
                }
                .frame(height: 24)

                Text(noticeText)
                    .font(.island(10))
                    .foregroundColor(noticeColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)

                Button {
                    switch model.updatePhase {
                    case .available(let entry):
                        model.installUpdate(entry)
                    default:
                        model.checkUpdate()
                    }
                } label: {
                    Text(actionTitle)
                        .font(.island(11.5, weight: .medium))
                        .foregroundColor(actionEnabled ? Palette.text : Palette.textDim.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.white.opacity(actionEnabled ? 0.10 : 0.04))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!actionEnabled)
                .padding(.top, 8)
            }
            .padding(12)
            .background(card)

            // 随系统启动
            HStack(spacing: 10) {
                Text("随系统启动")
                    .font(.island(11.5))
                    .foregroundColor(Palette.text)
                if let note = loginNote {
                    Text(note)
                        .font(.island(8.5))
                        .foregroundColor(Color(red: 1.0, green: 0.55, blue: 0.4))
                        .lineLimit(1)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { newValue in
                        model.launchAtLogin = newValue
                        loginNote = LoginItem.set(newValue)
                        if loginNote != nil { model.launchAtLogin = LoginItem.isEnabled }
                    }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(card)

            // 天气
            HStack(spacing: 8) {
                Text("天气效果")
                    .font(.island(11.5))
                    .foregroundColor(Palette.text)
                if model.weather.ok {
                    Text("\(model.weather.city) · \(model.weather.wx.title) \(model.weather.tempC)°")
                        .font(.island(9))
                        .foregroundColor(Palette.textDim.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    model.refreshWeather()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Palette.textDim)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.weatherRefreshing)

                Toggle("", isOn: Binding(
                    get: { model.weatherEnabled },
                    set: { newValue in
                        model.weatherEnabled = newValue
                        if newValue { model.refreshWeather() }
                    }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(card)

            // 反馈 / 日志
            HStack(spacing: 8) {
                smallButton("打开日志文件夹") {
                    Log.revealInFinder()
                }
                smallButton(copied ? "已复制" : "复制诊断信息") {
                    let text = """
                    灵动岛 macOS \(version)
                    macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
                    更新源：\(Updater.shared.feedURL.absoluteString)
                    日志：\(Log.directory.path)
                    """
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                }
            }

            // 完整性（自检跑完才出现这一行，未签名不吓人、被改动才标红）
            if let g = model.guardState {
                HStack(spacing: 6) {
                    Circle()
                        .fill(guardColor(g))
                        .frame(width: 5, height: 5)
                    Text(g.text)
                        .font(.island(9.5))
                        .foregroundColor(guardColor(g).opacity(g.isTampered ? 1.0 : 0.75))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 2)
                .frame(height: 14)
            }
        }
    }

    private func guardColor(_ g: GuardState) -> Color {
        switch g {
        case .ok:       return Palette.accentGreen
        case .unsigned: return Palette.textDim.opacity(0.55)
        case .tampered: return Color(red: 1.0, green: 0.45, blue: 0.42)
        }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white.opacity(0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Palette.hairline, lineWidth: 1)
            )
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.island(10.5))
                .foregroundColor(Palette.textDim)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }
}
