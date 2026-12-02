import SwiftUI

/// 天气条：展开面板最下方的「天气动效区」。
/// 13 种天气全部有对应动效（WeatherFXView），动效铺满整块卡片做底，
/// 文字压在动效上、带一点暗影保证可读。
struct WeatherStrip: View {
    @ObservedObject var model: IslandModel

    private var wx: Wx { model.weather.wx }

    private var stamp: String {
        guard model.weather.ok else { return "取数中" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return "更新于 " + f.string(from: model.weather.updated)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            WeatherFXView(kind: wx)
                .opacity(0.9)
                .allowsHitTesting(false)

            // 左侧压一层左深右透的渐变，文字永远看得清
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.07, blue: 0.12).opacity(0.72),
                         Color(red: 0.05, green: 0.07, blue: 0.12).opacity(0.12)],
                startPoint: .leading, endPoint: .trailing
            )

            HStack(spacing: 11) {
                Image(systemName: wx.symbol)
                    .font(.system(size: 24, weight: .regular))
                    .foregroundColor(Palette.text)
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                    .frame(width: 34)

                VStack(alignment: .leading, spacing: 3) {
                    Text(model.weather.ok
                         ? "\(model.weather.city) · \(wx.title) \(model.weather.tempC)°"
                         : "天气取数中")
                        .font(.island(13, weight: .semibold))
                        .foregroundColor(Palette.text)
                        .shadow(color: .black.opacity(0.5), radius: 5, y: 1)

                    Text(stamp)
                        .font(.island(9.5))
                        .foregroundColor(Palette.textDim.opacity(0.75))
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
        }
        .frame(height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.hairline, lineWidth: 1)
        )
    }
}
