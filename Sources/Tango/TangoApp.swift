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
        restoreLidHelperOnLaunch()
        runDebugSnapshotsIfRequested()
        runSnapshotIfRequested()
    }

    /// 启动时：若偏好开着合盖保持唤醒且助手已安装，重新接管（上一个进程 PID 已变）
    private func restoreLidHelperOnLaunch() {
        guard Prefs.shared.lidKeepAwake else { return }
        if LidHelper.isInstalled() {
            DispatchQueue.global(qos: .utility).async { _ = LidHelper.setLidAwake(true) }
        } else {
            Prefs.shared.lidKeepAwake = false
        }
    }

    /// 正常退出：恢复系统原值（崩溃/强杀由 launchd 的 watch 在 20 秒内兜底恢复）
    func applicationWillTerminate(_ notification: Notification) {
        guard LidHelper.isInstalled() else { return }
        // 只要当前状态记录的持有者是自己（或偏好仍开着），退出即释放
        let st = LidHelper.status()
        if Prefs.shared.lidKeepAwake || st.state?.ownerPid == getpid() {
            _ = LidHelper.setLidAwake(false)
        }
    }

    /// 自检钩子（仅环境变量开启时生效）：
    ///   TANGO_SNAPSHOT_CARD=/path/card.png [TANGO_SNAPSHOT_CARD_SRC=/path/thumb.png]  导出 ShotCardView 渲染图
    ///   TANGO_SNAPSHOT_NUMBER=/path/number.png  合成序号标注导出图（验证 Renderer.number）
    private func runDebugSnapshotsIfRequested() {
        let env = ProcessInfo.processInfo.environment
        if let cardPath = env["TANGO_SNAPSHOT_CARD"] {
            let img = NSImage(contentsOfFile: env["TANGO_SNAPSHOT_CARD_SRC"] ?? "") ?? NSImage(size: NSSize(width: 640, height: 400))
            let host = NSHostingView(rootView: ShotCardView(image: img, onCopy: {}, onSave: {}, onEdit: {}, onPin: {}, onClose: {}))
            host.frame = NSRect(x: 0, y: 0, width: ShotCard.cardW, height: ShotCard.cardH)
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: cardPath))
            }
            exit(0)
        }
        if let renderPath = env["TANGO_SNAPSHOT_NUMBER"] {
            let ptW: CGFloat = 400, ptH: CGFloat = 240
            guard let cg = CGContext(data: nil, width: Int(ptW * 2), height: Int(ptH * 2),
                                     bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
            cg.setFillColor(NSColor(red: 0.93, green: 0.93, blue: 0.95, alpha: 1).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: ptW * 2, height: ptH * 2))
            guard let cgImg = cg.makeImage() else { exit(1) }
            let img = NSImage(cgImage: cgImg, size: NSSize(width: ptW, height: ptH))
            let anns: [Annotation] = [
                Annotation(shape: .number(1, CGPoint(x: 60, y: 60)), color: .systemRed, width: 4),
                Annotation(shape: .number(12, CGPoint(x: 170, y: 120)), color: .systemBlue, width: 4),
                Annotation(shape: .rect(CGRect(x: 200, y: 40, width: 140, height: 90)), color: .systemRed, width: 4),
            ]
            if let data = ScreenshotSaver.pngData(image: img, cg: cgImg, annotations: anns) {
                try? data.write(to: URL(fileURLWithPath: renderPath))
            }
            exit(0)
        }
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
