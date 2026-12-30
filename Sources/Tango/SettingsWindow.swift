import AppKit
import SwiftUI

/// 设置窗口控制器：不用 SwiftUI 的 Settings scene（其 `showSettingsWindow:` 选择器在
/// 菜单栏应用里不可靠），改为自管一个 NSWindow，菜单面板「打开 Tango」与自检快照共用。
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private(set) var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: Layout.settingsWidth, height: Layout.settingsHeight),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            w.title = "Tango"
            w.isReleasedWhenClosed = false // Swift 持有强引用，禁止 close 自动释放（防双重释放）
            w.contentView = NSHostingView(rootView: SettingsShell())
            w.center()
            w.delegate = self
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
