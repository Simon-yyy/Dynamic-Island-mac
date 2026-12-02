import SwiftUI
import AppKit

/// 媒体卡：封面占位 + 曲目 + 三个键。
/// 系统没有在播音乐时只显示一行提示，不占多余高度。
struct MediaCard: View {
    @ObservedObject var model: IslandModel

    private var np: NowPlaying { model.nowPlaying }

    var body: some View {
        HStack(spacing: 11) {
            artwork

            VStack(alignment: .leading, spacing: 2) {
                Text(np.has ? np.title : "没有正在播放的音乐")
                    .font(.island(12, weight: .medium))
                    .foregroundColor(np.has ? Palette.text : Palette.textDim.opacity(0.6))
                    .lineLimit(1)
                Text(np.has ? (np.artist.isEmpty ? "未知艺人" : np.artist)
                            : "打开 Spotify 或音乐 app 后自动出现")
                    .font(.island(9.5))
                    .foregroundColor(Palette.textDim.opacity(0.65))
                    .lineLimit(1)

                if np.has && np.duration > 0 {
                    ProgressBar(ratio: np.progress, color: Palette.accentGreen)
                        .frame(height: 2.5)
                        .padding(.top, 5)
                }
            }

            Spacer(minLength: 4)

            if np.has {
                controls
            }
        }
        .padding(11)
        .frame(height: 70)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.hairline, lineWidth: 1)
        )
    }

    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.16), Color.white.opacity(0.05)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: np.has ? (np.playing ? "waveform" : "music.note") : "music.note")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Palette.textDim.opacity(0.85))
        }
        .frame(width: 46, height: 46)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            key("backward.fill") { Media.shared.send(.previous) }
            key(np.playing ? "pause.fill" : "play.fill", big: true) { Media.shared.send(.toggle) }
            key("forward.fill") { Media.shared.send(.next) }
        }
    }

    private func key(_ symbol: String, big: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            action()
            // 命令下发后系统状态有几十毫秒延迟，稍等一下再取，避免闪回旧图标
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                model.refreshMedia()
            }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: big ? 14 : 11, weight: .semibold))
                .foregroundColor(Palette.text.opacity(0.92))
                .frame(width: big ? 28 : 22, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
