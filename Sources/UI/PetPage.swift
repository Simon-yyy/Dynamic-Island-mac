import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// 宠物页：四个预设 + 自定义图 + 大小 + 显示/隐藏。
/// 点预设就把那张图贴到桌面右下角（独立窗口），面板这页只负责选。
struct PetPage: View {
    @ObservedObject var model: IslandModel

    @State private var currentId = PetController.shared.currentId
    @State private var visible = PetController.shared.isVisible
    @State private var sizeLevel = PetController.shared.currentSizeLevel
    @State private var message = "选一只放到桌面右下角；右键它可改大小或收起来。"

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                ForEach(PetStore.ids, id: \.self) { id in
                    tile(id)
                }
                customTile
            }

            HStack(spacing: 8) {
                Text("大小")
                    .font(.island(10.5))
                    .foregroundColor(Palette.textDim.opacity(0.8))
                ForEach(0..<3, id: \.self) { i in
                    sizeButton(i)
                }
                Spacer(minLength: 4)
                Button {
                    PetController.shared.toggle()
                    sync()
                } label: {
                    Text(visible ? "收起来" : "叫出来")
                        .font(.island(10.5, weight: .medium))
                        .foregroundColor(Palette.text)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(
                            Capsule().fill(Color.white.opacity(0.10))
                        )
                }
                .buttonStyle(.plain)
            }

            Text(message)
                .font(.island(9.5))
                .foregroundColor(Palette.textDim.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .onAppear(perform: sync)
    }

    // MARK: - 图块

    private func tile(_ id: String) -> some View {
        let selected = (currentId == id)
        return Button {
            PetController.shared.show(id)
            sync()
            message = "已经让「\(PetStore.names[index(of: id)])」站到桌面右下角了。"
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.14 : 0.06))
                if let url = PetStore.imageURL(for: id), let img = NSImage(contentsOf: url) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                } else {
                    Image(systemName: "pawprint")
                        .foregroundColor(Palette.textDim.opacity(0.5))
                }
            }
            .frame(width: 72, height: 72)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Palette.accentGreen.opacity(0.8) : Palette.hairline,
                            lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .help(PetStore.names[index(of: id)])
    }

    private var customTile: some View {
        let selected = (currentId == "custom")
        return Button {
            pickCustom()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.14 : 0.06))
                if let url = PetStore.imageURL(for: "custom"), let img = NSImage(contentsOf: url) {
                    Image(nsImage: img).resizable().scaledToFit().padding(4)
                } else {
                    VStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .medium))
                        Text("自定义")
                            .font(.island(8.5))
                    }
                    .foregroundColor(Palette.textDim.opacity(0.7))
                }
            }
            .frame(width: 72, height: 72)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Palette.accentGreen.opacity(0.8) : Palette.hairline,
                            lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .help("上传一张带透明背景的 PNG")
    }

    private func sizeButton(_ level: Int) -> some View {
        let labels = ["小", "中", "大"]
        let on = (sizeLevel == level)
        return Button {
            let h: CGFloat = level == 0 ? PetStore.heightSmall
                : (level == 2 ? PetStore.heightLarge : PetStore.heightMedium)
            PetController.shared.resizeKeepingFeet(h)
            sync()
        } label: {
            Text(labels[level])
                .font(.island(10, weight: on ? .medium : .regular))
                .foregroundColor(on ? Palette.text : Palette.textDim.opacity(0.75))
                .frame(width: 30, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(on ? 0.14 : 0.05))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 行为

    /// 自定义图必须是真透明 PNG，否则贴桌面上就是一块方块 —— 这一点与 Windows 版判据一致
    private func pickCustom() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "选一张带透明背景的 PNG"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let r = PetStore.importCustom(from: url)
        if r.ok {
            PetController.shared.show("custom")
            sync()
            message = "已换成你选的图。"
        } else {
            message = r.why
        }
    }

    private func sync() {
        currentId = PetController.shared.currentId
        visible = PetController.shared.isVisible
        sizeLevel = PetController.shared.currentSizeLevel
    }

    private func index(of id: String) -> Int {
        PetStore.ids.firstIndex(of: id) ?? 0
    }
}
