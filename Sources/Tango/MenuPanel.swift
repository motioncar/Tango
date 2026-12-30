import SwiftUI

/// 菜单栏面板：字距品牌头 + 状态点、截屏入口、防休眠滑块、关于/退出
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
            row(label: "截取屏幕", trailing: Text(prefs.screenshotKey)
                .font(Type.caption.weight(.medium))
                .foregroundStyle(Ink.accentText)) {
                ScreenshotCoordinator.shared.startRegionCapture()
            }

            Divider()

            // 防休眠 + 刻度滑块
            HStack {
                Text("防休眠")
                Spacer()
                Text(awake.isOn ? "已开启" : "未开启")
                    .font(Type.caption)
                    .foregroundStyle(awake.isOn ? Ink.accentText : .secondary)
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
                    in: 0...Double(Prefs.awakeDurationLabels.count - 1),
                    step: 1
                )
                .tint(Ink.accent)
                HStack {
                    Text(Prefs.awakeDurationLabels.first ?? "")
                        .font(Type.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Prefs.awakeDurationLabels[min(max(prefs.awakeDuration, 0), Prefs.awakeDurationLabels.count - 1)])
                        .font(Type.caption2.weight(.medium))
                        .foregroundStyle(Ink.accentText)
                    Spacer()
                    Text(Prefs.awakeDurationLabels.last ?? "")
                        .font(Type.caption2)
                        .foregroundStyle(.secondary)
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
}
