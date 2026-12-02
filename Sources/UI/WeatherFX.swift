import SwiftUI

/// 13 种天气动效。
/// 全部用一个 Canvas 逐帧画，不建粒子对象池 —— 每个天气最多几十个图元，
/// 面板展开时才渲染（收起来整棵树不参与布局），CPU 开销可以忽略。
struct WeatherFXView: View {
    var kind: Wx

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            Canvas { canvas, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                switch kind {
                case .clear:     drawSun(&canvas, size, t, rays: true)
                case .partly:    drawSun(&canvas, size, t, rays: false); drawCloud(&canvas, size, t, 0.55, 0.6)
                case .cloudy:    drawCloud(&canvas, size, t, 0.40, 0.85)
                                 drawCloud(&canvas, size, t + 3.1, 0.72, 0.55)
                case .fog:       drawFog(&canvas, size, t)
                case .lightRain: drawRain(&canvas, size, t, count: 16, speed: 170, slant: 4, len: 11)
                case .rain:      drawRain(&canvas, size, t, count: 26, speed: 230, slant: 5, len: 14)
                case .heavyRain: drawRain(&canvas, size, t, count: 40, speed: 300, slant: 7, len: 18)
                case .storm:     drawRain(&canvas, size, t, count: 52, speed: 340, slant: 12, len: 20)
                                 drawFlash(&canvas, size, t, period: 3.4)
                case .thunder:   drawRain(&canvas, size, t, count: 30, speed: 240, slant: 6, len: 15)
                                 drawLightning(&canvas, size, t)
                case .lightSnow: drawSnow(&canvas, size, t, count: 16, radius: 0.9, speed: 26)
                case .snow:      drawSnow(&canvas, size, t, count: 26, radius: 1.3, speed: 34)
                case .heavySnow: drawSnow(&canvas, size, t, count: 40, radius: 1.8, speed: 44)
                case .typhoon:   drawTyphoon(&canvas, size, t)
                }
            }
        }
    }

    // MARK: - 晴 / 云

    private func drawSun(_ c: inout GraphicsContext, _ size: CGSize,
                         _ t: Double, rays: Bool) {
        let cx = rays ? size.width * 0.5 : size.width * 0.30
        let cy = rays ? size.height * 0.5 : size.height * 0.60
        let pulse = 1.0 + 0.06 * sin(t * 1.3)

        // 光晕
        for i in 0..<3 {
            let r = (16.0 + Double(i) * 9.0) * pulse
            c.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                   with: .color(Color(red: 1.0, green: 0.86, blue: 0.48).opacity(0.10 - Double(i) * 0.026)))
        }

        if rays {
            for i in 0..<8 {
                let a = t * 0.35 + Double(i) * .pi / 4
                var p = Path()
                let r0 = 13.0 * pulse, r1 = 20.0 * pulse
                p.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
                p.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
                c.stroke(p, with: .color(Color(red: 1.0, green: 0.88, blue: 0.55).opacity(0.35)),
                         style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }

        let r = 8.0 * pulse
        c.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
               with: .color(Color(red: 1.0, green: 0.88, blue: 0.52).opacity(0.92)))
    }

    private func drawCloud(_ c: inout GraphicsContext, _ size: CGSize,
                           _ t: Double, _ yRatio: Double, _ alpha: Double) {
        let drift = (t * 9).truncatingRemainder(dividingBy: Double(size.width) + 90) - 45
        let cx = drift
        let cy = size.height * yRatio

        let blobs: [(Double, Double, Double)] = [(-14, 0, 9), (0, -5, 12), (14, 0, 9), (5, 3, 8)]
        for (dx, dy, r) in blobs {
            c.fill(Path(ellipseIn: CGRect(x: cx + dx - r, y: cy + dy - r, width: r * 2, height: r * 2)),
                   with: .color(Color.white.opacity(alpha * 0.30)))
        }
        c.fill(Path(roundedRect: CGRect(x: cx - 22, y: cy + 1, width: 44, height: 9),
                    cornerRadius: 4.5),
               with: .color(Color.white.opacity(alpha * 0.26)))
    }

    private func drawFog(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<3 {
            let y = size.height * (0.28 + Double(i) * 0.22)
            let w = size.width * (0.55 + Double(i) * 0.16)
            let x = (size.width - w) / 2 + sin(t * (0.25 + Double(i) * 0.08) + Double(i)) * 12
            c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 9 + Double(i) * 3),
                        cornerRadius: 8),
                   with: .color(Color.white.opacity(0.10 - Double(i) * 0.02)))
        }
    }

    // MARK: - 雨

    private func drawRain(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double,
                          count: Int, speed: Double, slant: Double, len: Double) {
        let color = Color(red: 0.60, green: 0.78, blue: 1.0)
        for i in 0..<count {
            let seed = Double(i) * 0.1731
            let lane = (seed * 997).truncatingRemainder(dividingBy: 1.0)
            let spd = speed + Double(i % 5) * speed * 0.18
            let travel = (t * spd + seed * 613)
                .truncatingRemainder(dividingBy: Double(size.height) + 40.0)
            let x = lane * size.width + travel * (slant / speed) * 0.6
            let y = Double(size.height) - travel + 20

            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x - slant, y: y + len))
            c.stroke(p, with: .color(color.opacity(0.34)), lineWidth: 1)
        }
    }

    /// 暴雨的整片闪烁
    private func drawFlash(_ c: inout GraphicsContext, _ size: CGSize,
                           _ t: Double, period: Double) {
        let phase = t.truncatingRemainder(dividingBy: period)
        guard phase < 0.16 else { return }
        let k = 1 - phase / 0.16
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .color(Color.white.opacity(0.06 * k)))
    }

    /// 雷雨：每隔几秒劈一道折线闪电
    private func drawLightning(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let period = 3.6
        let phase = t.truncatingRemainder(dividingBy: period)
        guard phase < 0.18 else { return }

        let frame = Int(t / period)
        var rng = frame &* 1103515245 &+ 12345
        func next() -> Double {
            rng = rng &* 1103515245 &+ 12345
            return Double((rng >> 16) & 0x7FFF) / 32767.0
        }

        let topX = size.width * (0.25 + next() * 0.5)
        var p = Path()
        p.move(to: CGPoint(x: topX, y: size.height * 0.08))
        var x = topX
        var y = size.height * 0.08
        for _ in 0..<5 {
            y += size.height * 0.14
            x += (next() - 0.5) * 22
            p.addLine(to: CGPoint(x: x, y: y))
        }
        let fade = 1 - phase / 0.18
        c.stroke(p, with: .color(Color(red: 0.85, green: 0.93, blue: 1.0).opacity(0.75 * fade)),
                 style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .color(Color.white.opacity(0.07 * fade)))
    }

    // MARK: - 雪

    private func drawSnow(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double,
                          count: Int, radius: Double, speed: Double) {
        let color = Color(red: 0.86, green: 0.93, blue: 1.0)
        for i in 0..<count {
            let seed = Double(i) * 0.271
            let lane = (seed * 811).truncatingRemainder(dividingBy: 1.0)
            let travel = (t * (speed + Double(i % 4) * 6) + seed * 480)
                .truncatingRemainder(dividingBy: Double(size.height) + 30)
            let sway = sin(t * 0.9 + seed * 12) * 7
            let x = lane * size.width + sway
            let y = Double(size.height) - travel

            let r = radius * (0.8 + (seed * 7).truncatingRemainder(dividingBy: 0.8))
            c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                   with: .color(color.opacity(0.62)))
        }
    }

    // MARK: - 台风

    private func drawTyphoon(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let cx = size.width * 0.5
        let cy = size.height * 0.5
        let reach = Double(min(size.width, size.height)) * 0.62

        // 螺旋臂
        for arm in 0..<3 {
            for k in 0..<14 {
                let u = Double(k) / 14.0
                let r = 5 + u * reach
                let a = Double(arm) * 2.094 + u * 3.4 + t * 1.7
                let x = cx + cos(a) * r
                let y = cy + sin(a) * r * 0.50
                let rr = 1.0 + (1 - u) * 2.0
                c.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                       with: .color(Color(red: 0.72, green: 0.82, blue: 1.0).opacity(0.14 + 0.22 * (1 - u))))
            }
        }
        // 风眼
        let er = 3.0 + sin(t * 2) * 0.6
        c.fill(Path(ellipseIn: CGRect(x: cx - er, y: cy - er, width: er * 2, height: er * 2)),
               with: .color(Color.white.opacity(0.55)))
    }
}
