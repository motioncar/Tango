import SwiftUI

/// 菜单栏面板：字距品牌头 + 状态点、截屏入口、防休眠滑块、关于/退出
struct MenuPanel: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @State private var lidBusy = false
    @State private var lidMessage: String?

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

            // 合盖后保持唤醒（本地特权助手；进程内同步执行，面板视图销毁也不中断）
            HStack(spacing: Space.sm) {
                Text("合盖后保持唤醒")
                Spacer()
                Toggle("", isOn: Binding(get: { prefs.lidKeepAwake }, set: { on in setLidKeepAwake(on) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(Ink.accent)
                    .disabled(lidBusy)
            }
            if let m = lidMessage {
                Text(m)
                    .font(Type.caption2)
                    .foregroundStyle(Ink.accentText)
                    .fixedSize(horizontal: false, vertical: true)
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

    /// 进程内同步执行：菜单面板是窗口型 MenuBarExtra，密码弹窗导致面板关闭/视图销毁也不会打断流程；
    /// 首次安装弹一次管理员密码，之后走免密 sudo -n。
    private func setLidKeepAwake(_ on: Bool) {
        guard !lidBusy else { return }
        lidBusy = true
        lidMessage = nil
        var err: String?
        if on {
            if !LidHelper.isInstalled() { err = LidHelper.install() }
            if err == nil { err = LidHelper.setLidAwake(true) }
        } else {
            err = LidHelper.setLidAwake(false)
        }
        lidBusy = false
        if let err = err {
            lidMessage = "\(on ? "开启" : "关闭")失败：\(err)"
        } else {
            prefs.lidKeepAwake = on
            lidMessage = on ? "已开启：可以合盖测试了（退出或崩溃后自动恢复）" : nil
        }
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
