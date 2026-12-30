import SwiftUI

@main
struct TangoApp: App {
    @StateObject private var prefs = Prefs.shared
    @StateObject private var awake = KeepAwakeController.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra(
            "Tango",
            systemImage: awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer"
        ) {
            MenuPanel()
        }
        .menuBarExtraStyle(.window)
        // 设置窗口由 SettingsWindowController 自管（见 SettingsWindow.swift），
        // 不用 SwiftUI Settings scene —— 其打开选择器在菜单栏应用里不可靠。
    }
}

/// 默认菜单栏应用；偏好切到 Dock 时改为 regular；启动各功能引擎
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(Prefs.shared.iconMode == 0 ? .regular : .accessory)
        HotkeyCenter.shared.action = { ScreenshotCoordinator.shared.startRegionCapture() }
        HotkeyCenter.shared.update(combo: Prefs.shared.screenshotKey, enabled: Prefs.shared.screenshotEnabled)
        SmoothScrollEngine.shared.setEnabled(Prefs.shared.smoothScroll)
        ShakeFocusController.shared.setEnabled(Prefs.shared.shakeFocus)
        runSnapshotIfRequested()
    }

    /// DESIGN.md §7 渲染自检钩子（仅环境变量开启时生效，正常启动零开销）：
    ///   TANGO_SNAPSHOT=/path/out.png   打开设置窗口 → 导出窗口内容 PNG → 退出
    ///   TANGO_SNAPSHOT_DARK=1          以暗色外观导出
    private func runSnapshotIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["TANGO_SNAPSHOT"] else { return }
        if ProcessInfo.processInfo.environment["TANGO_SNAPSHOT_DARK"] == "1" {
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            SettingsWindowController.shared.show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                guard let w = SettingsWindowController.shared.window,
                      let v = w.contentView,
                      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { exit(2) }
                v.cacheDisplay(in: v.bounds, to: rep)
                guard let png = rep.representation(using: .png, properties: [:]) else { exit(2) }
                try? png.write(to: URL(fileURLWithPath: path))
                exit(0)
            }
        }
    }
}
