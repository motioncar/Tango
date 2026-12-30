import SwiftUI

/// 菜单栏面板：字距品牌头 + 状态点、行尾箭头、胶囊分段、自定义刻度滑块
struct MenuPanel: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            // 头部：品牌字 + 状态点
            HStack {
                Brand.wordmark(12)
                    .foregroundStyle(Ink.accent)
                Spacer()
                Circle()
                    .fill(awake.isOn ? Ink.accent : Ink.dotOff)
                    .frame(width: Icon.dotMd, height: Icon.dotMd)
            }

            Divider()

            row(label: "打开 Tango") { openSettings() }
            row(label: "截取屏幕", trailing: Text(prefs.screenshotKey).font(Type.caption.weight(.medium)).foregroundStyle(Ink.accent)) {
                ScreenshotCoordinator.shared.startRegionCapture()
            }

            Divider()

            // 窗口与 Dock：状态点行（chevron 进入设置）
            HStack(spacing: Space.xs) {
                Text("窗口与 Dock")
                Spacer()
                ForEach(0..<2, id: \.self) { i in
                    Circle()
                        .fill([prefs.shakeFocus, prefs.revealDelay != 2 || prefs.slideAnim != 2][i]
                              ? Ink.accent : Ink.dotOff)
                        .frame(width: Icon.dotSm, height: Icon.dotSm)
                }
                Image(systemName: "chevron.right")
                    .font(Type.caption2)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture { openSettings() }

            // 滚动：胶囊分段
            HStack {
                Text("滚动")
                Spacer()
                HStack(spacing: Space.xs) {
                    capsule("平滑", prefs.smoothScroll) { prefs.smoothScroll.toggle(); SmoothScrollEngine.shared.setEnabled(prefs.smoothScroll) }
                    capsule("反转", prefs.reverseScroll) { prefs.reverseScroll.toggle() }
                }
            }

            Divider()

            // 防休眠 + 刻度滑块
            HStack {
                Text("防休眠")
                Spacer()
                Text(awake.isOn ? "已开启" : "未开启")
                    .font(Type.caption)
                    .foregroundStyle(awake.isOn ? Ink.accent : .secondary)
                Image(systemName: "chevron.right")
                    .font(Type.caption2)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture { openSettings() }
            VStack(spacing: Space.xxs) {
                Slider(
                    value: Binding(
                        get: { Double(prefs.awakeDuration) },
                        set: { prefs.awakeDuration = Int($0) }
                    ),
                    in: 0...4,
                    step: 1
                )
                .tint(Ink.accent)
                HStack {
                    ForEach(Prefs.awakeDurationLabels.indices, id: \.self) { i in
                        Text(Prefs.awakeDurationLabels[i])
                            .font(Type.caption2)
                            .foregroundStyle(.secondary)
                        if i < Prefs.awakeDurationLabels.count - 1 { Spacer() }
                    }
                }
            }
            .onChange(of: prefs.awakeDuration) { _, new in
                if new == 0 {
                    KeepAwakeController.shared.setEnabled(false)
                } else {
                    KeepAwakeController.shared.setEnabled(true)
                    KeepAwakeController.shared.applyDuration()
                }
            }

            Divider()

            HStack {
                Text("关于 Tango")
                    .contentShape(Rectangle())
                    .onTapGesture {
                        NSApplication.shared.activate(ignoringOtherApps: true)
                        NSApplication.shared.orderFrontStandardAboutPanel(nil)
                    }
                Spacer()
                Text("退出")
                    .contentShape(Rectangle())
                    .onTapGesture { NSApplication.shared.terminate(nil) }
            }
            .foregroundStyle(.secondary)
            .font(Type.caption)
        }
        .padding(Space.md)
        .frame(width: Layout.menuPanelWidth)
        .tint(Ink.accent)
    }

    private func openSettings() {
        SettingsWindowController.shared.show()
    }

    private func row<Content: View>(label: String,
                                    trailing: Content = EmptyView(),
                                    action: @escaping () -> Void) -> some View {
        HStack {
            Text(label)
            Spacer()
            trailing
            Image(systemName: "chevron.right")
                .font(Type.caption2)
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }

    private func capsule(_ label: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Circle()
                    .fill(on ? Ink.accent : Color.clear)
                    .overlay(Circle().strokeBorder(on ? Ink.accent : Ink.dotOff, lineWidth: Stroke.hairline))
                    .frame(width: Icon.dotSm, height: Icon.dotSm)
                Text(label).font(Type.caption)
            }
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
            .background(
                Capsule().fill(on ? Ink.accentBG : Ink.controlBG)
            )
        }
        .buttonStyle(.plain)
    }
}
