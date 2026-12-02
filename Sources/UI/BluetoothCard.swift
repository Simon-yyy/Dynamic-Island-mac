import SwiftUI

/// 蓝牙设备电量条。没有已连接设备时整块不出现，免得白占地方。
struct BluetoothCard: View {
    var devices: [BTDevice]

    private var shown: [BTDevice] { Array(devices.prefix(2)) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(shown.indices), id: \.self) { i in
                if i > 0 {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 1)
                        .padding(.vertical, 4)
                }
                row(shown[i])
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.hairline, lineWidth: 1)
        )
    }

    private func row(_ d: BTDevice) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "headphones")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Palette.cpuBlue.opacity(0.9))
                .frame(width: 14)

            Text(d.name)
                .font(.island(10.5, weight: .medium))
                .foregroundColor(Palette.text)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let extra = d.extra {
                Text("盒 \(extra)%")
                    .font(.island(9))
                    .foregroundColor(Palette.textDim.opacity(0.6))
            }
            if let b = d.battery {
                Text("\(b)%")
                    .font(.island(10.5, weight: .medium))
                    .foregroundColor(color(for: b))
                    .monospacedDigit()
            }
        }
        .frame(height: 18)
    }

    private func color(for percent: Int) -> Color {
        if percent <= 15 { return Color(red: 1.0, green: 0.42, blue: 0.42) }
        if percent <= 30 { return Palette.uptimeOrange }
        return Palette.textDim
    }
}
