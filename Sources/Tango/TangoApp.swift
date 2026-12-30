import SwiftUI

@main
struct TangoApp: App {
    @StateObject private var prefs = Prefs.shared
    @StateObject private var awake = KeepAwakeController.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel()
        } label: {
            Image(nsImage: MenuBarGlyph.image)
        }
        .menuBarExtraStyle(.window)
        // 设置窗口由 SettingsWindowController 自管（见 SettingsWindow.swift），
        // 不用 SwiftUI Settings scene —— 其打开选择器在菜单栏应用里不可靠。
    }
}

/// 菜单栏 template 图标（黑色折叠丝带 T 剪影；NSImage 设 isTemplate，系统按明暗自动着色）
enum MenuBarGlyph {
    static let image: NSImage = {
        let img = NSImage(named: "MenuBarIcon")
            ?? NSImage(systemSymbolName: "cup.and.saucer", accessibilityDescription: "Tango")
            ?? NSImage()
        img.isTemplate = true
        img.size = NSSize(width: 18, height: 18)
        if ProcessInfo.processInfo.environment["TANGO_GLYPH_DEBUG"] == "1" {
            FileHandle.standardError.write("glyph reps=\(img.representations.count) size=\(img.size) template=\(img.isTemplate)\n".data(using: .utf8)!)
        }
        return img
    }()
}

/// 默认菜单栏应用；偏好切到 Dock 时改为 regular；启动各功能引擎
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        FontRegistrar.registerBundledFonts()
        NSApplication.shared.setActivationPolicy(Prefs.shared.iconMode == 0 ? .regular : .accessory)
        HotkeyCenter.shared.action = { ScreenshotCoordinator.shared.startRegionCapture() }
        HotkeyCenter.shared.update(combo: Prefs.shared.screenshotKey, enabled: Prefs.shared.screenshotEnabled)
        // 范围收敛：平滑滚动 / 摇动聚焦 / Dock 预览 / ⌘Tab 预览暂不启用（后续版本再决定）
        AwakeAutomation.shared.refresh()
        runSnapshotIfRequested()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        ScreenshotCoordinator.shared.appDidBecomeActive()
    }

    /// DESIGN.md §7 渲染自检钩子（仅环境变量开启时生效，正常启动零开销）：
    ///   TANGO_SNAPSHOT=/path/out.png   打开设置窗口 → 导出窗口内容 PNG → 退出
    ///   TANGO_SNAPSHOT_DARK=1          以暗色外观导出
    private func runSnapshotIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["TANGO_SNAPSHOT"] else { return }
        if ProcessInfo.processInfo.environment["TANGO_SNAPSHOT_DARK"] == "1" {
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
        let isPanel = ProcessInfo.processInfo.environment["TANGO_SNAPSHOT_PANEL"] == "1"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if isPanel {
                // 菜单栏面板快照：用临时窗口承载 MenuPanel（菜单栏面板本身需点击才存在）
                let pw = NSWindow(contentRect: NSRect(x: 200, y: 200, width: Layout.menuPanelWidth, height: 380),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
                pw.isReleasedWhenClosed = false
                pw.contentView = NSHostingView(rootView: MenuPanel())
                pw.orderFrontRegardless()
                Snapshot.take(pw, to: path)
            } else {
                SettingsWindowController.shared.show()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if isPanel { return }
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

/// 自检快照助手
enum Snapshot {
    static func take(_ w: NSWindow, to path: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { exit(2) }
            v.cacheDisplay(in: v.bounds, to: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else { exit(2) }
            try? png.write(to: URL(fileURLWithPath: path))
            exit(0)
        }
    }
}
