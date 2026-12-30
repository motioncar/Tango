import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI

// MARK: - 全局快捷键（Carbon RegisterEventHotKey，无需辅助功能权限）

final class HotkeyCenter: ObservableObject {
    static let shared = HotkeyCenter()
    private var hotKeyRef: EventHotKeyRef?
    private var handlerInstalled = false
    var action: (() -> Void)?
    /// 注册失败（多为快捷键被其他 App 占用/组合不合法），设置页据此显示警告
    @Published var registerFailed: Bool = false

    func update(combo: String, enabled: Bool) {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        registerFailed = false
        guard enabled else { return }
        guard let (code, mods) = Self.parse(combo) else {
            registerFailed = true // 组合不合法也按"不可用"提示
            return
        }
        installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x5441_4E47), id: 1) // "TANG"
        let status = RegisterEventHotKey(code, mods, id, GetApplicationEventTarget(), 0, &ref)
        if status != noErr {
            registerFailed = true
            return
        }
        hotKeyRef = ref
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                  eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            let center = Unmanaged<HotkeyCenter>.fromOpaque(userData!).takeUnretainedValue()
            DispatchQueue.main.async { center.action?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// 解析 "⇧⌘S" / "⌥⌘F2" 之类的组合
    static func parse(_ combo: String) -> (UInt32, UInt32)? {
        var mods: UInt32 = 0
        var keyPart = ""
        for ch in combo {
            switch ch {
            case "⌘": mods |= UInt32(cmdKey)
            case "⌥": mods |= UInt32(optionKey)
            case "⌃": mods |= UInt32(controlKey)
            case "⇧": mods |= UInt32(shiftKey)
            case " ": continue
            default: keyPart.append(ch)
            }
        }
        guard !keyPart.isEmpty, let code = keyCode(for: keyPart) else { return nil }
        return (code, mods)
    }

    private static func keyCode(for s: String) -> UInt32? {
        let lower = s.lowercased()
        if lower.hasPrefix("f"), let n = Int(lower.dropFirst()), (1...12).contains(n) {
            let fKeys: [UInt32] = [0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F]
            return fKeys[n - 1]
        }
        // macOS 虚拟键码不按字母表排列（如 S=1、L=37），必须查表
        let letterCodes: [Character: UInt32] = [
            "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05,
            "z": 0x06, "x": 0x07, "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C,
            "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10, "t": 0x11, "o": 0x1F,
            "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25, "j": 0x26, "k": 0x28,
            "n": 0x2D, "m": 0x2E,
        ]
        if lower.count == 1, let ch = lower.first, let code = letterCodes[ch] {
            return code
        }
        let digits: [UInt32] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
        if let ch = lower.first, let i = Int(String(ch)), (0...9).contains(i) {
            return digits[i]
        }
        return nil
    }
}

// MARK: - 截图协调器：冻结屏幕 → 选区 → 裁剪 → 交给编辑器/保存

final class ScreenshotCoordinator: NSObject {
    static let shared = ScreenshotCoordinator()
    private var overlays: [OverlayWindow] = []
    private var hiddenWindows: [NSWindow] = []
    /// 因缺权限中断的截图请求：用户去系统设置授权后，回到 App 自动续上/提示重启
    private var waitingForPermission = false
    private var openedSettings = false
    /// 本次截图临时关闭「截取后立即编辑」（取景时按 5 切换）
    private var tempNoEdit = false
    /// 上次选区（供 R 重选上次区域）
    private var lastRegion: (screenFrame: CGRect, rect: CGRect)?
    var isTempNoEdit: Bool { tempNoEdit }

    var isEnabled: Bool { Prefs.shared.screenshotEnabled }

    func startRegionCapture() {
        guard isEnabled, overlays.isEmpty else { return }
        tempNoEdit = false
        ShotCardController.close()
        guard ScreenPermission.granted else {
            waitingForPermission = true
            ScreenPermission.request()
            showPermissionAlert()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        // 先收起自家可见窗口（只处理普通层级：设置窗/编辑器），避免被拍进去；菜单栏面板层不碰
        hiddenWindows = NSApp.windows.filter { $0.isVisible && $0.level == .normal }
        hiddenWindows.forEach { $0.orderOut(nil) }

        Task { @MainActor in
            // 给菜单面板收起/窗口 orderOut 留一点时间，再抓冻结帧
            try? await Task.sleep(nanoseconds: 80_000_000)
            let shots = await Self.captureAllScreens()
            if shots.isEmpty {
                restoreHidden()
                return
            }
            // M2.1：同时取窗口矩形（CG 全局坐标），供悬停高亮与单击截窗口
            let targets = Self.onScreenWindowTargets()
            for (screen, frozen) in shots {
                let overlay = OverlayWindow(screen: screen, frozen: frozen, targets: targets)
                overlay.coordinator = self
                overlays.append(overlay)
                overlay.makeKeyAndOrderFront(nil)
            }
            overlays.first?.makeKey()
        }
    }

    func toggleTempEdit() { tempNoEdit.toggle() }

    func lastRegionRect(matching screenFrame: CGRect) -> CGRect? {
        guard let l = lastRegion,
              abs(l.screenFrame.minX - screenFrame.minX) < 1,
              abs(l.screenFrame.minY - screenFrame.minY) < 1,
              abs(l.screenFrame.width - screenFrame.width) < 1,
              abs(l.screenFrame.height - screenFrame.height) < 1 else { return nil }
        return l.rect
    }

    fileprivate func overlayDidFinish(_ overlay: OverlayWindow, localRect: CGRect) {
        lastRegion = (overlay.screenFrame, localRect)
        let cropped = overlay.crop(localRect)
        let pointSize = NSSize(width: localRect.width, height: localRect.height)
        cleanupOverlays()
        restoreHidden()
        guard let cg = cropped else { return }
        let image = NSImage(cgImage: cg, size: pointSize)
        SoundCenter.play(.capture)
        deliver(image, cg: cg)
    }

    /// M2.1：单击命中窗口 → 单窗口截图
    fileprivate func overlayDidFinishWindow(windowID: CGWindowID) {
        cleanupOverlays()
        restoreHidden()
        Task { @MainActor in
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
                  let win = content.windows.first(where: { $0.windowID == windowID }) else { return }
            let filter = SCContentFilter(desktopIndependentWindow: win)
            let config = SCStreamConfiguration()
            config.showsCursor = false
            guard let img = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else { return }
            let frame = win.frame
            let image = NSImage(cgImage: img, size: NSSize(width: frame.width, height: frame.height))
            SoundCenter.play(.capture)
            deliver(image, cg: img)
        }
    }

    fileprivate func overlayDidCancel() {
        cleanupOverlays()
        restoreHidden()
    }

    private func cleanupOverlays() {
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
    }

    private func restoreHidden() {
        hiddenWindows.forEach { $0.orderFront(nil) }
        hiddenWindows.removeAll()
    }

    private func deliver(_ image: NSImage, cg: CGImage) {
        // 立即编辑（可按 5 临时关闭）；关闭时：复制到剪贴板 + 右下角卡片（复制/存储/编辑/钉图）
        let edit = tempNoEdit ? false : Prefs.shared.editAfterShot
        if edit {
            AnnotationEditorController.open(image: image, cg: cg)
        } else {
            if let png = ScreenshotSaver.pngData(image: image, cg: cg) {
                ScreenshotSaver.copyToClipboard(png: png)
            }
            ShotCardController.show(image: image, cg: cg)
        }
    }

    /// 用 ScreenCaptureKit 抓取每一块屏幕（CGWindowListCreateImage 已不可用）
    static func captureAllScreens() async -> [(NSScreen, CGImage)] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else {
            return []
        }
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        // 关键：把本 App 的所有窗口（菜单栏面板、设置窗、编辑器…）从抓屏里排除，
        // 否则从菜单面板触发时会把 TANGO 面板一起冻结进截图（用户实测照片 7383-7385）
        let ownPID = getpid()
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }
        var result: [(NSScreen, CGImage)] = []
        for screen in NSScreen.screens {
            let f = screen.frame
            let cgRect = CGRect(x: f.minX, y: mainHeight - f.maxY, width: f.width, height: f.height)
            guard let display = content.displays.first(where: { abs($0.frame.minX - cgRect.minX) < 1 && abs($0.frame.minY - cgRect.minY) < 1 && abs($0.frame.width - cgRect.width) < 1 }) else { continue }
            let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
            let config = SCStreamConfiguration()
            config.showsCursor = false
            let scale = screen.backingScaleFactor
            config.width = Int(f.width * scale)
            config.height = Int(f.height * scale)
            if let img = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                result.append((screen, img))
            }
        }
        return result
    }

    /// M2.1：当前在屏的窗口目标（CG 全局坐标，排除本进程与桌面元素）
    static func onScreenWindowTargets() -> [(id: CGWindowID, rect: CGRect)] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        let myPID = getpid()
        var out: [(id: CGWindowID, rect: CGRect)] = []
        for info in list {
            guard let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue, layer == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.intValue, pid != myPID,
                  let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let b = info[kCGWindowBounds as String] as? [String: Any],
                  let x = (b["X"] as? NSNumber)?.doubleValue,
                  let y = (b["Y"] as? NSNumber)?.doubleValue,
                  let w = (b["Width"] as? NSNumber)?.doubleValue,
                  let h = (b["Height"] as? NSNumber)?.doubleValue, w > 20, h > 20 else { continue }
            out.append((id, CGRect(x: x, y: y, width: w, height: h)))
        }
        return out
    }

    /// 屏幕录制权限引导
    private func showPermissionAlert() {
        let a = NSAlert()
        a.messageText = "需要「屏幕录制」权限"
        a.informativeText = "在 系统设置 → 隐私与安全性 → 屏幕录制 中勾选 Tango。授权后必须重启 Tango 才会生效（macOS 规则）。\n如果列表里 Tango 已经是勾选状态：请先取消勾选再重新勾选，然后点「重启 Tango」。"
        a.addButton(withTitle: "打开系统设置")
        a.addButton(withTitle: "重启 Tango")
        a.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn:
            openedSettings = true
            ScreenPermission.openSettings()
        case .alertSecondButtonReturn:
            Relaunch.now()
        default:
            waitingForPermission = false
        }
    }

    /// App 重新激活时调用（用户从系统设置切回来）：
    /// 权限已生效 → 自动继续刚才那次截图；仍无效但已授权过 → 引导重启
    func appDidBecomeActive() {
        guard waitingForPermission, openedSettings else { return }
        if ScreenPermission.granted {
            waitingForPermission = false
            openedSettings = false
            startRegionCapture()
            return
        }
        openedSettings = false
        let a = NSAlert()
        a.messageText = "授权后需要重启 Tango"
        a.informativeText = "屏幕录制权限只对新启动的进程生效。如果你已在系统设置勾选了 Tango，请重启后重新截图；若列表里的 Tango 此前已勾选，请取消勾选再重新勾选后重启。"
        a.addButton(withTitle: "重启 Tango")
        a.addButton(withTitle: "稍后")
        if a.runModal() == .alertFirstButtonReturn {
            Relaunch.now()
        } else {
            waitingForPermission = false
        }
    }
}

// MARK: - 选区覆盖层（每个屏幕一个）

final class OverlayWindow: NSWindow {
    var coordinator: ScreenshotCoordinator?
    let screenFrame: CGRect
    private let frozen: CGImage

    init(screen: NSScreen, frozen: CGImage, targets: [(id: CGWindowID, rect: CGRect)]) {
        self.frozen = frozen
        self.screenFrame = screen.frame
        super.init(contentRect: screen.frame, styleMask: .borderless,
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        isReleasedWhenClosed = false // Swift overlays 数组持有强引用，防 close 双重释放
        level = .screenSaver
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true // 关键：不开启则收不到 mouseMoved，十字线/放大镜/窗口悬停高亮全部失效
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // CG 全局坐标 → 本屏 flipped 局部坐标
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        let top = mainHeight - screen.frame.maxY
        let local = targets.map { (id: $0.id,
                                   rect: CGRect(x: $0.rect.minX - screen.frame.minX,
                                                y: $0.rect.minY - top,
                                                width: $0.rect.width,
                                                height: $0.rect.height)) }
        let view = SelectionView(frozen: frozen, targets: local)
        view.windowRef = self
        contentView = view
    }

    override var canBecomeKey: Bool { true }

    /// 把视图中（该屏内）的选区裁剪为像素图
    func crop(_ localRect: CGRect) -> CGImage? {
        let v = contentView?.bounds ?? .zero
        let w = v.width > 0 ? v.width : 1
        let scale = CGFloat(frozen.width) / w
        let imgRect = CGRect(x: 0, y: 0, width: CGFloat(frozen.width), height: CGFloat(frozen.height))
        let px = CGRect(x: localRect.minX * scale, y: localRect.minY * scale,
                        width: localRect.width * scale, height: localRect.height * scale)
            .integral.intersection(imgRect)
        guard px.width > 0, px.height > 0 else { return nil }
        return frozen.cropping(to: px)
    }
}

final class SelectionView: NSView {
    let frozenImage: NSImage
    let frozenCG: CGImage
    var windowRef: OverlayWindow?
    private let targets: [(id: CGWindowID, rect: CGRect)]
    private var hoverIndex: Int?
    private var dragStart: NSPoint?
    private var currentRect: CGRect = .zero
    private var mousePt: NSPoint?
    /// 拖拽中按住 ⌘：慢速微调（位移按 1/4 映射）并持续显示放大镜
    private var slowAdjusting = false

    init(frozen: CGImage, targets: [(id: CGWindowID, rect: CGRect)]) {
        // draw(in:) 会拉伸到目标矩形，size 仅作占位；裁剪用 crop() 按像素换算
        frozenImage = NSImage(cgImage: frozen, size: NSSize(width: frozen.width, height: frozen.height))
        frozenCG = frozen
        self.targets = targets
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    private var tracking: NSTrackingArea?

    /// 兜底：用 tracking area 确保 mouseMoved 一定送达（窗口级 acceptsMouseMovedEvents 同时开启）
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds,
                               options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        window?.acceptsMouseMovedEvents = true
    }

    /// 当前屏 像素/点 的缩放比（Retina = 2）
    private var pixelScale: CGFloat {
        bounds.width > 0 ? CGFloat(frozenCG.width) / bounds.width : 1
    }

    override func draw(_ dirtyRect: NSRect) {
        // 1. 冻结画面铺满
        frozenImage.draw(in: bounds)
        // 2. 整屏压暗
        NSColor.black.withAlphaComponent(0.28).setFill()
        bounds.fill()
        // 3. 未拖拽时：悬停窗口高亮（裁切到窗口矩形再按原尺寸重画，不能整图拉伸进矩形）
        if dragStart == nil, let hi = hoverIndex, let t = targets[safe: hi] {
            drawBrightRegion(t.rect)
            Brand.orangeNS.setStroke()
            let border = NSBezierPath(rect: t.rect.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2.5
            border.stroke()
        }
        // 3.5 空闲时或 ⌘ 慢速微调时：十字线 + 放大镜（普通拖拽中隐藏）
        if (dragStart == nil || slowAdjusting), let mp = mousePt {
            NSColor.white.withAlphaComponent(0.35).setStroke()
            let cross = NSBezierPath()
            cross.move(to: NSPoint(x: 0, y: mp.y)); cross.line(to: NSPoint(x: bounds.maxX, y: mp.y))
            cross.move(to: NSPoint(x: mp.x, y: 0)); cross.line(to: NSPoint(x: mp.x, y: bounds.maxY))
            cross.lineWidth = 0.5
            cross.stroke()
            drawMagnifier(around: mp)
        }
        // 4. 拖拽选区：选区内画亮 + 边框 + 尺寸角标
        if !currentRect.isEmpty {
            drawBrightRegion(currentRect)
            Brand.orangeNS.setStroke()
            let border = NSBezierPath(rect: currentRect.insetBy(dx: -0.5, dy: -0.5))
            border.lineWidth = 2
            border.stroke()
            let ps = pixelScale
            let label = "\(Int((currentRect.width * ps).rounded())) × \(Int((currentRect.height * ps).rounded()))"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.white,
            ]
            let size = (label as NSString).size(withAttributes: attrs)
            let badgeW = size.width + 16
            var badge = CGRect(x: min(currentRect.minX, bounds.maxX - badgeW - 2), y: currentRect.minY - 24,
                               width: badgeW, height: 20)
            if badge.minX < 2 { badge.origin.x = 2 }
            if badge.minY < 2 { badge.origin.y = min(currentRect.maxY + 4, bounds.maxY - 22) }
            NSColor.black.withAlphaComponent(0.65).setFill()
            badge.fill()
            (label as NSString).draw(at: NSPoint(x: badge.minX + 8, y: badge.minY + 3), withAttributes: attrs)
        } else if dragStart == nil {
            // 5. 空闲提示
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15, weight: .medium),
                .foregroundColor: NSColor.white,
            ]
            var text = "拖拽选择区域 · 单击窗口截取 · 回车全屏 · R 上次区域 · 5 不编辑 · ⌘ 慢速微调 · Esc 取消"
            if windowRef?.coordinator?.isTempNoEdit == true { text += "（本次不编辑）" }
            let size = (text as NSString).size(withAttributes: attrs)
            let pt = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
            NSColor.black.withAlphaComponent(0.5).setFill()
            NSRect(x: pt.x - 14, y: pt.y - 10, width: size.width + 28, height: size.height + 20).fill()
            (text as NSString).draw(at: pt, withAttributes: attrs)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        mousePt = p
        let new = targets.firstIndex { $0.rect.contains(p) }
        if new != hoverIndex {
            hoverIndex = new
        }
        needsDisplay = true // 十字线/放大镜跟随鼠标
    }

    override func mouseExited(with event: NSEvent) {
        mousePt = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = convert(event.locationInWindow, from: nil)
        currentRect = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        var raw = convert(event.locationInWindow, from: nil)
        raw.x = min(max(raw.x, 0), bounds.width)
        raw.y = min(max(raw.y, 0), bounds.height)
        mousePt = raw
        slowAdjusting = event.modifierFlags.contains(.command)
        var p = raw
        if slowAdjusting {
            // ⌘ 慢速微调：位移按 1/4 映射，便于精确对齐
            p = NSPoint(x: start.x + (raw.x - start.x) * 0.25, y: start.y + (raw.y - start.y) * 0.25)
        }
        if event.modifierFlags.contains(.shift) {
            // Shift：约束为正方形（取长边）
            let dx = p.x - start.x, dy = p.y - start.y
            let side = max(abs(dx), abs(dy))
            p = NSPoint(x: start.x + (dx >= 0 ? side : -side), y: start.y + (dy >= 0 ? side : -side))
        }
        currentRect = CGRect(x: min(start.x, p.x), y: min(start.y, p.y),
                             width: abs(p.x - start.x), height: abs(p.y - start.y))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        // 孤儿 mouseUp 防护：覆盖层刚出现时，面板按钮那次点击的 up 可能先于任何 down 到达
        guard dragStart != nil else { return }
        let rect = currentRect
        let hover = hoverIndex
        dragStart = nil
        slowAdjusting = false
        currentRect = .zero
        needsDisplay = true
        if rect.width < 10 || rect.height < 10 {
            // 过小：命中窗口 → 截该窗口（单击窗口捷径）；否则原地重置等下一次拖拽
            if let hi = hover, let t = targets[safe: hi] {
                windowRef?.coordinator?.overlayDidFinishWindow(windowID: t.id)
            }
            return
        }
        finish(with: rect)
    }

    override func rightMouseUp(with event: NSEvent) {
        // 右键取消（覆盖层吃掉事件，底层应用不会弹菜单）
        windowRef?.coordinator?.overlayDidCancel()
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: // Esc
            windowRef?.coordinator?.overlayDidCancel()
        case 36, 76: // Return / Enter
            finish(with: currentRect.isEmpty ? bounds : currentRect)
        case 51: // Backspace 清空当前选区
            currentRect = .zero
            needsDisplay = true
        case 15: // R：重选上次区域
            if let sf = windowRef?.screenFrame, let r = windowRef?.coordinator?.lastRegionRect(matching: sf) {
                finish(with: r)
            }
        case 23: // 5：本次截图临时关闭/恢复「立即编辑」
            windowRef?.coordinator?.toggleTempEdit()
            needsDisplay = true
        case 123, 124, 125, 126: // 方向键微调选区（按住 Shift 每次 10pt）
            guard !currentRect.isEmpty else { return }
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            switch event.keyCode {
            case 123: currentRect.origin.x -= step
            case 124: currentRect.origin.x += step
            case 125: currentRect.origin.y += step
            default:  currentRect.origin.y -= step
            }
            currentRect.origin.x = min(max(currentRect.origin.x, 0), bounds.width - currentRect.width)
            currentRect.origin.y = min(max(currentRect.origin.y, 0), bounds.height - currentRect.height)
            needsDisplay = true
        default:
            super.keyDown(with: event)
        }
    }

    /// 把冻结帧中 rect 区域按原尺寸重画亮（裁切后整幅绘制）。
    /// 不能直接 frozenImage.draw(in: rect)：那会把整张图缩放/拉伸进 rect，
    /// 导致选区内部出现“全屏画面被压扁”的错误显示。
    private func drawBrightRegion(_ rect: CGRect) {
        guard let ctx = NSGraphicsContext.current else { return }
        ctx.saveGraphicsState()
        NSBezierPath(rect: rect).addClip()
        frozenImage.draw(in: bounds)
        ctx.restoreGraphicsState()
    }

    private func finish(with rect: CGRect) {
        guard let w = windowRef, let c = w.coordinator else { return }
        c.overlayDidFinish(w, localRect: rect)
    }

    // MARK: 放大镜（8 倍，取光标周围 15×15 屏幕像素，1 像素 = 1 格）

    private func drawMagnifier(around mp: NSPoint) {
        let n = 15, z = 8
        let box = CGFloat(n * z) // 120
        let scale = pixelScale
        // 光标所在像素
        let pxF = mp.x * scale, pyF = mp.y * scale
        let side = CGFloat(n)
        let maxX = max(0, CGFloat(frozenCG.width) - side), maxY = max(0, CGFloat(frozenCG.height) - side)
        let srcRect = CGRect(x: min(max((pxF - side / 2).rounded(), 0), maxX),
                             y: min(max((pyF - side / 2).rounded(), 0), maxY),
                             width: side, height: side).integral
        guard srcRect.width > 0, srcRect.height > 0, let crop = frozenCG.cropping(to: srcRect) else { return }
        let img = NSImage(cgImage: crop, size: NSSize(width: box, height: box))

        // 位置：光标右下 20px，贴边翻到对侧
        var origin = NSPoint(x: mp.x + 20, y: mp.y + 20)
        if origin.x + box > bounds.maxX { origin.x = mp.x - 20 - box }
        if origin.y + box + 22 > bounds.maxY { origin.y = mp.y - 20 - box - 22 }
        let rect = CGRect(origin: origin, size: NSSize(width: box, height: box))

        img.draw(in: rect)
        // 像素网格
        NSColor.white.withAlphaComponent(0.25).setStroke()
        let grid = NSBezierPath()
        for i in 1..<n {
            let x = rect.minX + CGFloat(i) * CGFloat(z)
            grid.move(to: NSPoint(x: x, y: rect.minY)); grid.line(to: NSPoint(x: x, y: rect.maxY))
            let y = rect.minY + CGFloat(i) * CGFloat(z)
            grid.move(to: NSPoint(x: rect.minX, y: y)); grid.line(to: NSPoint(x: rect.maxX, y: y))
        }
        grid.lineWidth = 0.5
        grid.stroke()
        // 中心像素高亮
        Brand.orangeNS.setStroke()
        let center = CGRect(x: rect.midX - CGFloat(z) / 2, y: rect.midY - CGFloat(z) / 2,
                            width: CGFloat(z), height: CGFloat(z))
        NSBezierPath(rect: center).stroke()
        NSColor.black.withAlphaComponent(0.75).setStroke()
        NSBezierPath(rect: rect).lineWidth = 1
        NSBezierPath(rect: rect).stroke()

        // 坐标标签（屏幕像素坐标）
        let label = "\(Int(srcRect.midX)), \(Int(srcRect.midY))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (label as NSString).size(withAttributes: attrs)
        let badge = CGRect(x: rect.minX, y: rect.minY - size.height - 8, width: size.width + 12, height: size.height + 6)
        NSColor.black.withAlphaComponent(0.75).setFill()
        badge.fill()
        (label as NSString).draw(at: NSPoint(x: badge.minX + 6, y: badge.minY + 3), withAttributes: attrs)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
