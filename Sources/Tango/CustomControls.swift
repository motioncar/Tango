import SwiftUI

// MARK: - 显示图标分段（Dock | 菜单栏，带橙色小圆点）

struct IconModePicker: View {
    @Binding var mode: Int

    var body: some View {
        HStack(spacing: Space.xxs) {
            segment("Dock", 0)
            segment("菜单栏", 1)
        }
        .padding(Space.xxs)
        .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Ink.controlBG))
        .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline))
    }

    private func segment(_ title: String, _ value: Int) -> some View {
        let on = mode == value
        return Button {
            mode = value
        } label: {
            HStack(spacing: Space.xs) {
                Circle()
                    .fill(Ink.accent)
                    .frame(width: Hero.flowDot, height: Hero.flowDot)
                Text(title)
                    .font(Type.caption.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? Ink.accentText : Ink.textPrimary)
            }
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
            .background(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(on ? Ink.accentBG : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(on ? Ink.accent : Color.clear, lineWidth: Stroke.hairline)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 界面音效旋钮（0/1/2，点击循环切换）

struct SoundKnob: View {
    @Binding var value: Int

    private func angle(_ i: Int) -> Angle {
        switch i {
        case 2: return .degrees(-90) // 上
        case 1: return .degrees(0)   // 右
        default: return .degrees(90) // 下
        }
    }

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Text("\(i)")
                    .font(Type.caption2.weight(i == value ? .bold : .regular))
                    .foregroundStyle(i == value ? Ink.accentText : Color.secondary)
                    .offset(x: cos(angle(i).radians) * Knob.labelRadius,
                            y: sin(angle(i).radians) * Knob.labelRadius)
            }
            Button {
                value = (value + 1) % 3
                SoundCenter.play(value == 0 ? .toggleOff : .toggleOn)
            } label: {
                ZStack {
                    Circle()
                        .fill(Ink.controlBG)
                        .overlay(Circle().strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline))
                        .shadow(color: .black.opacity(0.18), radius: Space.xxs, y: 1)
                    Circle()
                        .fill(Ink.accent)
                        .frame(width: Knob.indicator, height: Knob.indicator)
                        .offset(x: cos(angle(value).radians) * Knob.indicatorRadius,
                                y: sin(angle(value).radians) * Knob.indicatorRadius)
                }
                .frame(width: Knob.size, height: Knob.size)
            }
            .buttonStyle(.plain)
            .help("点击切换音效档位（0/1/2）")
        }
        .frame(width: Knob.frameSize, height: Knob.frameSize)
    }
}

// MARK: - 退出拨杆（向下拔出 → 退出 Tango）

struct ExitLever: View {
    @State private var pulled = false

    var body: some View {
        HStack(spacing: Space.md) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(Ink.controlBG)
                    .frame(width: Lever.trackW, height: Lever.trackH)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline)
                    )
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(
                        LinearGradient(colors: [Brand.orange, Color(red: 0.82, green: 0.33, blue: 0.07)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: Lever.knobW, height: Lever.knobH)
                    .padding(.top, pulled ? Lever.trackH - Lever.knobH - Lever.pad : Lever.pad)
                    .animation(.easeOut(duration: 0.12), value: pulled)
            }
            .frame(width: Lever.trackW, height: Lever.trackH)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: Space.xxs)
                    .onChanged { v in
                        pulled = v.translation.height > Lever.pullThreshold * 0.6
                    }
                    .onEnded { v in
                        if v.translation.height > Lever.pullThreshold {
                            NSApp.terminate(nil)
                        } else {
                            pulled = false
                        }
                    }
            )
            .help("向下拔出拨杆退出应用")

            VStack(alignment: .leading, spacing: Space.xs) {
                Text("运行")
                    .font(Type.caption)
                    .foregroundStyle(pulled ? Color.secondary : Color.primary)
                Spacer(minLength: 0)
                Text("退出")
                    .font(Type.caption)
                    .foregroundStyle(pulled ? Ink.accentText : Color.secondary)
            }
            .frame(height: Lever.trackH)
        }
    }
}

// MARK: - 防休眠时长滑杆（9 档：关 / 5 分钟 … 8 小时 / ∞；拖到最左松手 = 结束防休眠）

struct DurationSlider: View {
    @ObservedObject var prefs: Prefs
    @State private var dragging = false

    private var labels: [String] { Prefs.awakeDurationLabels }
    private var count: Int { labels.count }

    private var currentIndex: Int {
        min(max(prefs.awakeDuration, 0), count - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            PrefRow(title: "时长", subtitle: "值守多久后自动结束；拖到最左端松手即结束防休眠。") {
                Text(labels[currentIndex])
                    .font(Type.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(currentIndex == 0 ? Color.secondary : Ink.accentText)
            }
            GeometryReader { geo in
                let knob = Space.lg
                let usable = max(1, geo.size.width - knob)
                let idx = currentIndex
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Ink.borderSubtle)
                        .frame(height: 4)
                        .padding(.horizontal, knob / 2)
                    ForEach(0..<count, id: \.self) { i in
                        Rectangle()
                            .fill(i <= idx ? Ink.accent.opacity(0.6) : Ink.dotOff)
                            .frame(width: 1, height: 6)
                            .offset(x: knob / 2 + CGFloat(i) * usable / CGFloat(count - 1))
                    }
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().strokeBorder(Ink.accent, lineWidth: Stroke.regular))
                        .shadow(color: .black.opacity(0.18), radius: Space.xxs, y: 1)
                        .frame(width: knob, height: knob)
                        .offset(x: CGFloat(idx) * usable / CGFloat(count - 1))
                }
                .frame(height: knob + 6)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            dragging = true
                            let x = min(max(v.location.x - knob / 2, 0), usable)
                            let i = Int((x / usable * CGFloat(count - 1)).rounded())
                            if prefs.awakeDuration != i { prefs.awakeDuration = i }
                        }
                        .onEnded { _ in
                            dragging = false
                            let i = prefs.awakeDuration
                            if i == 0 {
                                // 拖到最左端松手：结束防休眠
                                KeepAwakeController.shared.setEnabled(false)
                            } else {
                                KeepAwakeController.shared.setEnabled(true)
                                KeepAwakeController.shared.applyDuration()
                            }
                        }
                )
            }
            .frame(height: Space.xl)
        }
    }
}
