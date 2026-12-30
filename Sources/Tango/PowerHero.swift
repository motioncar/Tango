import SwiftUI

// MARK: - 深色仪表盘容器（顶部 STATUS 卡；电源与其他模式共用）

/// 深色圆角卡 + 细网格纹理 + 微弱描边（参考截图的仪表盘质感）
struct HeroCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(Space.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.lg).fill(Hero.bg)
                    HeroGrid()
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: Stroke.hairline
                    )
            )
            .shadow(color: .black.opacity(0.22), radius: Radius.md, y: Space.xxs)
    }
}

/// 仪表盘细网格
struct HeroGrid: View {
    var body: some View {
        Canvas { ctx, size in
            let step = Hero.gridStep
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = 0
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            ctx.stroke(path, with: .color(Hero.gridLine), lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
        .allowsHitTesting(false)
    }
}

/// 仪表盘微型标签（STATUS / AWAKE / CHARGING …）
struct HeroLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Type.caption2.weight(.bold))
            .tracking(Type.trackingLabel)
            .foregroundStyle(Hero.dim)
    }
}

/// 仪表盘状态点行
struct HeroDotRow: View {
    let label: String
    let on: Bool
    var body: some View {
        HStack(spacing: Space.sm) {
            Circle()
                .fill(on ? Ink.accent : Color.clear)
                .overlay(Circle().strokeBorder(on ? Ink.accent : Hero.faint, lineWidth: Stroke.hairline))
                .frame(width: Hero.dot, height: Hero.dot)
            Text(label)
                .font(Type.caption)
                .foregroundStyle(on ? Hero.text : Hero.dim)
        }
    }
}

// MARK: - 电源模式仪表盘

/// 电源模式深色 STATUS 仪表盘：AWAKE 翻页钟 + 状态点列表 + 实时充电流
struct PowerHero: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @ObservedObject var flow = PowerFlow.shared

    var body: some View {
        HeroCard {
            VStack(alignment: .leading, spacing: Space.md) {
                HStack {
                    HeroLabel("STATUS")
                    Spacer()
                    modePill
                }
                HStack(alignment: .top, spacing: Space.lg) {
                    awakeBlock
                    Spacer(minLength: Space.sm)
                    flowBlock
                }
            }
        }
    }

    /// 右上角 MODE 胶囊（当前模式）
    private var modePill: some View {
        HStack(spacing: Space.xs) {
            HeroLabel("MODE")
            Text("电源")
                .font(Type.callout.weight(.semibold))
                .foregroundStyle(Ink.accent)
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.xs)
                .background(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(Hero.digitBGBottom)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(Hero.border, lineWidth: Stroke.hairline)
                )
        }
    }

    // MARK: AWAKE 区块

    private var awakeBlock: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HeroLabel("AWAKE")
            clock
            VStack(alignment: .leading, spacing: Space.xs) {
                HeroDotRow(label: "防休眠", on: awake.isOn)
                HeroDotRow(label: "屏幕保持常亮", on: prefs.keepDisplayOn)
                HeroDotRow(label: "电量不足时自动停", on: prefs.stopOnLowBattery)
                HeroDotRow(label: "合盖后保持唤醒", on: false)
            }
        }
    }

    private var clockString: String {
        guard awake.isOn else { return "0:00" }
        guard awake.remaining > 0 else { return "∞" }
        let s = Int(awake.remaining.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    private var clock: some View {
        HStack(spacing: Space.xs) {
            ForEach(Array(clockString.enumerated()), id: \.offset) { _, ch in
                if ch == ":" {
                    Text(":")
                        .font(Hero.clockFont)
                        .foregroundStyle(Hero.dim)
                        .frame(width: Hero.colonWidth)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .fill(
                                LinearGradient(colors: [Hero.digitBGTop, Hero.digitBGBottom],
                                               startPoint: .top, endPoint: .bottom)
                            )
                        Text(String(ch))
                            .font(Hero.clockFont)
                            .foregroundStyle(Hero.text)
                            .monospacedDigit()
                    }
                    .frame(width: Hero.clockDigitWidth, height: Hero.clockDigitHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .strokeBorder(Hero.border, lineWidth: Stroke.hairline)
                    )
                }
            }
        }
    }

    // MARK: 充电流区块

    @ViewBuilder private var flowBlock: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HeroLabel("CHARGING")
            if flow.reading.available {
                HStack(alignment: .center, spacing: Space.md) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                            Text(watts(primaryWatts))
                                .font(Hero.numberFont)
                                .monospacedDigit()
                                .foregroundStyle(Hero.text)
                            Text("W")
                                .font(Type.caption)
                                .foregroundStyle(Hero.dim)
                        }
                        Text(adapterLine)
                            .font(Type.caption)
                            .foregroundStyle(Hero.dim)
                            .lineLimit(1)
                        Text(chargerLine)
                            .font(Type.caption)
                            .foregroundStyle(Hero.dim)
                            .lineLimit(1)
                        flowDots
                    }
                    VStack(alignment: .leading, spacing: Space.sm) {
                        nodeBox("系统", watts: flow.reading.systemWatts, icon: "cpu")
                        nodeBox("电池", watts: batteryDisplayWatts, icon: "battery.75")
                    }
                }
            } else {
                Text("未检测到电池信息")
                    .font(Type.caption)
                    .foregroundStyle(Hero.dim)
            }
        }
    }

    /// 充电流装饰点（橙色小圆点串）
    private var flowDots: some View {
        HStack(spacing: Space.xxs) {
            ForEach(0..<5, id: \.self) { _ in
                Circle()
                    .fill(Ink.accent)
                    .frame(width: Hero.flowDot, height: Hero.flowDot)
            }
        }
        .padding(.top, Space.xxs)
    }

    private var primaryWatts: Double? {
        let r = flow.reading
        if r.onAC { return r.inputWatts ?? r.systemWatts }
        return abs(r.batteryWatts ?? r.systemWatts ?? 0)
    }

    private var batteryDisplayWatts: Double? {
        guard let b = flow.reading.batteryWatts else { return nil }
        return abs(b) < 0.05 ? 0 : abs(b)
    }

    private func watts(_ v: Double?) -> String {
        String(format: "%.1f", v ?? 0)
    }

    private var adapterLine: String {
        let r = flow.reading
        guard r.onAC else { return "电池供电" }
        guard let w = r.adapterWatts else { return "电源适配器" }
        let v = r.adapterVolts.map { String(format: "%g", $0) } ?? "-"
        let a = r.adapterAmps.map { String(format: "%g", $0) } ?? "-"
        let pd = (r.pdStageCount ?? 0) > 0 ? "PD " : ""
        return "\(pd)\(v) V · \(a) A · \(w) W"
    }

    private var chargerLine: String {
        let r = flow.reading
        guard r.onAC else { return "未连接电源" }
        if let w = r.adapterWatts { return "\(w) W 充电器" }
        return "电源适配器"
    }

    private func nodeBox(_ label: String, watts v: Double?, icon: String) -> some View {
        HStack(spacing: Space.sm) {
            Image(systemName: icon)
                .font(Type.caption)
                .foregroundStyle(Ink.accent)
            Text(label)
                .font(Type.caption)
                .foregroundStyle(Hero.dim)
            Spacer(minLength: Space.xs)
            Text("\(watts(v)) W")
                .font(Type.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Hero.text)
        }
        .padding(.horizontal, Space.sm)
        .padding(.vertical, Space.sm)
        .frame(width: Hero.nodeWidth)
        .background(
            RoundedRectangle(cornerRadius: Radius.sm)
                .fill(
                    LinearGradient(colors: [Hero.digitBGTop, Hero.digitBGBottom],
                                   startPoint: .top, endPoint: .bottom)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.sm)
                .strokeBorder(Hero.border, lineWidth: Stroke.hairline)
        )
    }
}
