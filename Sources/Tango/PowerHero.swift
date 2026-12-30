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
            .font(.custom("Instrument Sans", size: 10).weight(.bold))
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
    @ObservedObject var stats = SystemStats.shared
    @State private var showBattery = false
    @State private var showSystem = false
    @State private var showCharger = false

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
                HeroDotRow(label: "合盖后保持唤醒", on: prefs.lidKeepAwake)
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
                } else if let d = ch.wholeNumberValue {
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .fill(
                                LinearGradient(colors: [Hero.digitBGTop, Hero.digitBGBottom],
                                               startPoint: .top, endPoint: .bottom)
                            )
                        ReelCell(digit: d, font: Hero.clockFont,
                                 width: Hero.clockDigitWidth, height: Hero.clockDigitHeight, dim: 0.26)
                    }
                    .frame(width: Hero.clockDigitWidth, height: Hero.clockDigitHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .strokeBorder(Hero.border, lineWidth: Stroke.hairline)
                    )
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
                            ReelNumber(text: watts(primaryWatts), font: Hero.numberFont,
                                       digitWidth: Hero.reelDigitW, digitHeight: Hero.reelDigitH, dim: 0.22)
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
                        FlowDots(forward: flow.reading.onAC)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showCharger = true }
                    .popover(isPresented: $showCharger, arrowEdge: .bottom) {
                        DetailCard(title: "充电器", rows: chargerRows)
                    }
                    VStack(alignment: .leading, spacing: Space.sm) {
                        nodeBox("系统", watts: flow.reading.systemWatts, icon: "cpu") { showSystem = true }
                            .popover(isPresented: $showSystem, arrowEdge: .trailing) {
                                DetailCard(title: "系统 · 芯片", rows: chipRows)
                            }
                        nodeBox("电池", watts: batteryDisplayWatts, icon: "battery.75",
                                progress: Double(flow.reading.percent ?? 0) / 100) { showBattery = true }
                            .popover(isPresented: $showBattery, arrowEdge: .trailing) {
                                DetailCard(title: "电池", rows: batteryRows)
                            }
                    }
                }
            } else {
                Text("未检测到电池信息")
                    .font(Type.caption)
                    .foregroundStyle(Hero.dim)
            }
        }
    }

    // MARK: 详情数据

    private var batteryStateText: String {
        let r = flow.reading
        if r.isCharging { return "充电中" }
        if r.onAC && r.fullyCharged { return "已充满" }
        if r.onAC { return "已接通电源" }
        return "电池供电"
    }

    private var batteryRows: [(String, String)] {
        let r = flow.reading
        var rows: [(String, String)] = []
        if let c = r.cycleCount { rows.append(("循环次数", "\(c)")) }
        if let h = r.healthPercent { rows.append(("最大容量", "\(h)%")) }
        rows.append(("电池状态", batteryStateText))
        if let p = r.percent { rows.append(("电量", "\(p)%")) }
        rows.append(("功率", "\(watts(batteryDisplayWatts)) W"))
        if let v = r.batteryVolts { rows.append(("电压", String(format: "%.2f V", v))) }
        if let a = r.batteryAmps { rows.append(("电流", String(format: "%.2f A", a))) }
        if let d = r.designCapacity { rows.append(("设计容量", "\(d) mAh")) }
        if let t = r.temperatureC { rows.append(("温度", String(format: "%.1f ℃", t))) }
        return rows
    }

    private var chargerRows: [(String, String)] {
        let r = flow.reading
        var rows: [(String, String)] = []
        if let w = r.adapterWatts { rows.append(("额定功率", "\(w) W")) }
        if let v = r.adapterVolts { rows.append(("输入电压", String(format: "%g V", v))) }
        if let a = r.adapterAmps { rows.append(("输入电流", String(format: "%g A", a))) }
        if !r.adapterStages.isEmpty {
            rows.append(("供电档位", "\(r.adapterStages.count) 档"))
            rows.append(("档位", r.adapterStages.joined(separator: " · ")))
        }
        let devices = r.externalDevices.map { d -> String in
            if let s = d.speed { return "\(d.name)（\(s)）" }
            return d.name
        }
        if !devices.isEmpty {
            rows.append(("外接设备", devices.joined(separator: " · ")))
        }
        return rows
    }

    private var chipRows: [(String, String)] {
        var rows: [(String, String)] = [
            ("CPU 占用", String(format: "%.0f%%", stats.cpuPercent)),
            ("内存", String(format: "%.1f / %.0f GB", stats.memoryUsedGB, stats.memoryTotalGB)),
            ("交换空间", String(format: "%.1f GB", stats.swapUsedGB)),
            ("热状态", stats.thermalStateText),
        ]
        if let t = stats.chipTempMax {
            rows.append(("芯片温度", String(format: "%.1f ℃", t)))
        } else {
            rows.append(("芯片温度", "本机不可用"))
        }
        return rows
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

    private func nodeBox(_ label: String, watts v: Double?, icon: String,
                         progress: Double? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.sm) {
                Image(systemName: icon)
                    .font(Type.caption)
                    .foregroundStyle(Ink.accent)
                Text(label)
                    .font(Type.caption)
                    .foregroundStyle(Hero.dim)
                Spacer(minLength: Space.xs)
                HStack(spacing: 0) {
                    ReelNumber(text: watts(v), font: Type.callout.weight(.semibold),
                               digitWidth: Hero.nodeDigitW, digitHeight: Hero.nodeDigitH, dim: 0)
                    Text(" W")
                        .font(Type.callout.weight(.semibold))
                        .foregroundStyle(Hero.text)
                }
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
            .overlay(alignment: .bottom) {
                if let p = progress {
                    Capsule()
                        .fill(Ink.accent.opacity(0.55))
                        .frame(height: 2)
                        .scaleEffect(x: min(max(p, 0), 1), anchor: .leading)
                        .padding(.horizontal, Space.sm)
                        .padding(.bottom, Space.xxs)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(Hero.border, lineWidth: Stroke.hairline)
            )
        }
        .buttonStyle(.plain)
        .help("点击查看\(label)详情")
    }
}

// MARK: - 滚轮数字（翻页钟 / 大数字 / 节点读数 共用）

/// 单个数字滚轮：上下露邻位（暗），值变化时整体滚动
struct ReelCell: View {
    let digit: Int
    let font: Font
    let width: CGFloat
    let height: CGFloat
    let dim: Double

    var body: some View {
        ZStack {
            ForEach(0..<10, id: \.self) { d in
                Text("\(d)")
                    .font(font)
                    .foregroundStyle(Hero.text)
                    .monospacedDigit()
                    .opacity(d == digit ? 1 : dim)
                    .offset(y: CGFloat(d - digit) * height)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .animation(.easeOut(duration: 0.28), value: digit)
    }
}

/// 带滚轮数字的读数文本（数字滚，. / : 等符号静态显示）
struct ReelNumber: View {
    let text: String
    let font: Font
    let digitWidth: CGFloat
    let digitHeight: CGFloat
    let dim: Double

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, ch in
                if let d = ch.wholeNumberValue, ch.isNumber {
                    ReelCell(digit: d, font: font, width: digitWidth, height: digitHeight, dim: dim)
                } else {
                    Text(String(ch))
                        .font(font)
                        .foregroundStyle(Hero.text)
                        .frame(width: Space.sm)
                }
            }
        }
    }
}

/// 充电流动态点（沿水平方向匀速流动；插电向右、电池供电向左）
struct FlowDots: View {
    let forward: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            Canvas { c, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let count = 5
                let spacing = size.width / CGFloat(count)
                for i in 0..<count {
                    var x = (t * 26 + CGFloat(i) * spacing).truncatingRemainder(dividingBy: size.width)
                    if !forward { x = size.width - x }
                    let r = CGRect(x: x - Hero.flowDot / 2, y: size.height / 2 - Hero.flowDot / 2,
                                   width: Hero.flowDot, height: Hero.flowDot)
                    c.fill(Path(ellipseIn: r), with: .color(Ink.accent))
                }
            }
        }
        .frame(width: Hero.flowWidth, height: Space.sm)
        .padding(.top, Space.xxs)
    }
}

/// 节点详情弹层（电池 / 充电器 / 芯片）
struct DetailCard: View {
    let title: String
    let rows: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text(title)
                .font(Type.caption2.weight(.bold))
                .tracking(Type.trackingLabel)
                .foregroundStyle(Ink.accentText)
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: Space.lg) {
                    Text(rows[i].0)
                        .font(Type.callout)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: Space.lg)
                    Text(rows[i].1)
                        .font(Type.callout)
                        .monospacedDigit()
                }
            }
        }
        .padding(Space.lg)
        .frame(minWidth: 240)
    }
}
