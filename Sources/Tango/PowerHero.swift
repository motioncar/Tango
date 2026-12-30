import SwiftUI

/// 电源模式深色 STATUS 仪表盘：AWAKE 翻页钟 + 状态点列表 + 实时充电流
/// 参考截图布局（左：AWAKE 倒计时与状态点；右：充电流读数 + 系统/电池节点），配色用 Tango 橙。
struct PowerHero: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @ObservedObject var flow = PowerFlow.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack {
                micro("STATUS")
                Spacer()
                Text("电源")
                    .font(Type.callout.weight(.semibold))
                    .foregroundStyle(Ink.accent)
            }
            HStack(alignment: .top, spacing: Space.lg) {
                awakeBlock
                Spacer(minLength: Space.sm)
                flowBlock
            }
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Hero.bg))
    }

    private func micro(_ text: String) -> some View {
        Text(text)
            .font(Type.caption2.weight(.bold))
            .tracking(Type.trackingLabel)
            .foregroundStyle(Hero.dim)
    }

    // MARK: AWAKE 区块

    private var awakeBlock: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            micro("AWAKE")
            clock
            VStack(alignment: .leading, spacing: Space.xs) {
                heroDot("防休眠", awake.isOn)
                heroDot("屏幕保持常亮", prefs.keepDisplayOn)
                heroDot("电量不足时自动停", prefs.stopOnLowBattery)
                heroDot("合盖后保持唤醒", false)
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
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.sm).fill(Hero.digitBG)
                        Text(String(ch))
                            .font(Hero.clockFont)
                            .foregroundStyle(Hero.text)
                            .monospacedDigit()
                    }
                    .frame(width: Hero.clockDigitWidth, height: Hero.clockDigitHeight)
                }
            }
        }
    }

    private func heroDot(_ label: String, _ on: Bool) -> some View {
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

    // MARK: 充电流区块

    @ViewBuilder private var flowBlock: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            micro("CHARGING")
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
                    }
                    VStack(alignment: .leading, spacing: Space.xs) {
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
        .padding(.vertical, Space.xs)
        .frame(width: Hero.nodeWidth)
        .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Hero.digitBG))
        .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Hero.faint, lineWidth: Stroke.hairline))
    }
}
