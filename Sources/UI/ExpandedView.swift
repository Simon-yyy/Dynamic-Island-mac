import SwiftUI

/// 展开态：420 × 500。
/// 上半大字时钟 + 标签切换，下半按标签出内容。
struct ExpandedView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        VStack(spacing: 0) {
            header

            Group {
                switch model.tab {
                case .status:   statusPage
                case .pet:      petPage
                case .settings: SettingsPage(model: model)
                }
            }
            .padding(.top, 14)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.clockText)
                    .font(.island(38, weight: .semibold))
                    .foregroundColor(Palette.text)
                HStack(spacing: 6) {
                    Text(model.dateText)
                        .font(.island(11))
                        .foregroundColor(Palette.textDim.opacity(0.8))
                    if model.weatherEnabled && model.weather.ok {
                        Text("·").foregroundColor(Palette.textDim.opacity(0.4))
                        Image(systemName: model.weather.wx.symbol)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Palette.textDim.opacity(0.9))
                        Text("\(model.weather.city) \(model.weather.tempC)°")
                            .font(.island(11))
                            .foregroundColor(Palette.textDim.opacity(0.9))
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 8) {
                TabBar(model: model)
                Button {
                    model.expanded = false
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Palette.textDim.opacity(0.7))
                        .frame(width: 22, height: 18)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help("收起")
            }
        }
    }

    // MARK: - 状态页

    private var statusPage: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                metricCard(title: "处理器",
                           value: String(format: "%.0f%%", model.cpu),
                           detail: nil,
                           ratio: model.cpu / 100.0,
                           color: Palette.cpuBlue,
                           icon: "cpu")
                metricCard(title: "内存",
                           value: String(format: "%.0f%%", model.memPercent),
                           detail: "\(Metrics.bytes(model.memUsed)) / \(Metrics.bytes(model.memTotal))",
                           ratio: model.memPercent / 100.0,
                           color: Palette.memTeal,
                           icon: "memorychip")
            }

            HStack(spacing: 10) {
                metricCard(title: "电量",
                           value: model.battery.present ? "\(model.battery.percent)%" : "外接电源",
                           detail: model.battery.charging ? "正在充电" : (model.battery.present ? "使用电池" : nil),
                           ratio: model.battery.present ? Double(model.battery.percent) / 100.0 : 1.0,
                           color: Palette.batteryPurple,
                           icon: model.battery.charging ? "bolt.fill" : "battery.75")
                metricCard(title: "开机",
                           value: model.uptimeText,
                           detail: "本次系统运行",
                           ratio: nil,
                           color: Palette.uptimeOrange,
                           icon: "clock.arrow.circlepath")
            }

            MediaCard(model: model)

            if !model.btDevices.isEmpty {
                BluetoothCard(devices: model.btDevices)
            }

            WeatherStrip(model: model)
        }
    }

    private func metricCard(title: String, value: String, detail: String?,
                            ratio: Double?, color: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.island(10))
                    .foregroundColor(Palette.textDim.opacity(0.85))
                Spacer(minLength: 2)
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(color.opacity(0.85))
            }
            Text(value)
                .font(.island(19, weight: .semibold))
                .foregroundColor(Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 6)

            if let d = detail {
                Text(d)
                    .font(.island(9))
                    .foregroundColor(Palette.textDim.opacity(0.6))
                    .lineLimit(1)
                    .padding(.top, 1)
            }

            Spacer(minLength: 0)

            if let r = ratio {
                ProgressBar(ratio: r, color: color)
                    .frame(height: 3)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 76)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - 宠物页

    private var petPage: some View {
        PetPage(model: model)
    }
}

// MARK: - 标签栏

struct TabBar: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(IslandModel.Tab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { model.tab = tab }
                } label: {
                    Text(tab.rawValue)
                        .font(.island(10.5, weight: .medium))
                        .foregroundColor(model.tab == tab ? Palette.text : Palette.textDim.opacity(0.7))
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(
                            Capsule()
                                .fill(model.tab == tab
                                      ? Color.white.opacity(0.14)
                                      : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            Capsule().fill(Color.white.opacity(0.06))
        )
    }
}

// MARK: - 进度条

struct ProgressBar: View {
    var ratio: Double
    var color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(color.opacity(0.9))
                    .frame(width: max(0, min(1, ratio)) * geo.size.width)
            }
        }
    }
}
