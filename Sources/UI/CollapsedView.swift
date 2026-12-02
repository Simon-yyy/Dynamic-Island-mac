import SwiftUI

/// 收起态：198 × 42 胶囊。
/// 左：时间 + 日期；右：天气 + 电量。中段留白，避免拥挤。
struct CollapsedView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: -1) {
                Text(model.clockText)
                    .font(.island(16, weight: .semibold))
                    .foregroundColor(Palette.text)
                Text(model.dateText)
                    .font(.island(9.5))
                    .foregroundColor(Palette.textDim.opacity(0.75))
            }

            Spacer(minLength: 8)

            if model.weatherEnabled && model.weather.ok {
                HStack(spacing: 3) {
                    Image(systemName: model.weather.wx.symbol)
                        .font(.system(size: 12, weight: .medium))
                    Text("\(model.weather.tempC)°")
                        .font(.island(11.5, weight: .medium))
                }
                .foregroundColor(Palette.textDim)
                .padding(.trailing, 8)
            }

            batteryBadge
        }
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { model.toggleExpanded() }
        .help("点击展开")
    }

    private var batteryBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: batterySymbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(batteryColor)
            if model.battery.present {
                Text("\(model.battery.percent)%")
                    .font(.island(10.5, weight: .medium))
                    .foregroundColor(Palette.textDim)
            }
        }
    }

    private var batterySymbol: String {
        guard model.battery.present else { return "powerplug.fill" }
        if model.battery.charging { return "battery.100.bolt" }
        switch model.battery.percent {
        case ..<13:  return "battery.0"
        case ..<38:  return "battery.25"
        case ..<63:  return "battery.50"
        case ..<88:  return "battery.75"
        default:     return "battery.100"
        }
    }

    private var batteryColor: Color {
        guard model.battery.present else { return Palette.textDim }
        if model.battery.charging { return Palette.accentGreen }
        if model.battery.percent <= 20 { return Color(red: 1.0, green: 0.36, blue: 0.36) }
        return Palette.textDim
    }
}
