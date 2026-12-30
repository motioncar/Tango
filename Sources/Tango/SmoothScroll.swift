import AppKit
import Foundation

/// 平滑滚动引擎：CGEventTap 拦截滚轮事件 → 按偏好改写（反转/水平/精准）→
/// 平滑模式用指数衰减分帧合成事件，直通模式一次性转发。
/// 注意：事件监听需要系统「输入监控」权限（首次开启会弹引导）。
final class SmoothScrollEngine {
    static let shared = SmoothScrollEngine()
    private var tap: CFMachPort?
    private var runSource: CFRunLoopSource?
    private var timer: Timer?
    private var pendingX = 0.0
    private var pendingY = 0.0

    private let callback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let engine = Unmanaged<SmoothScrollEngine>.fromOpaque(refcon).takeUnretainedValue()
        if type == .tapDisabledByUserInput || type == .tapDisabledByTimeout {
            engine.reenable()
            return Unmanaged.passUnretained(event)
        }
        guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
        return engine.handleScroll(event)
    }

    func setEnabled(_ on: Bool) {
        on ? start() : stop()
    }

    private func start() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                        options: .defaultTap, eventsOfInterest: mask,
                                        callback: callback,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            promptPermission()
            return
        }
        tap = t
        runSource = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(RunLoop.main.getCFRunLoop(), runSource, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }

    private func stop() {
        if let s = runSource {
            CFRunLoopRemoveSource(RunLoop.main.getCFRunLoop(), s, .commonModes)
            runSource = nil
        }
        if let t = tap {
            CFMachPortInvalidate(t)
            tap = nil
        }
        timer?.invalidate()
        timer = nil
        pendingX = 0
        pendingY = 0
    }

    private func reenable() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
    }

    private func promptPermission() {
        DispatchQueue.main.async {
            let a = NSAlert()
            a.messageText = "平滑滚动需要「输入监控」权限"
            a.informativeText = "请在 系统设置 → 隐私与安全性 → 输入监控 中勾选 Tango，然后重新打开平滑滚动。"
            a.addButton(withTitle: "打开系统设置")
            a.addButton(withTitle: "取消")
            NSApp.activate(ignoringOtherApps: true)
            if a.runModal() == .alertFirstButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Input_Monitoring") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    // MARK: 事件处理

    // CGEventField 原始常量（Swift 未全部导出命名）
    private static let fIsContinuous = CGEventField(rawValue: 124)!
    private static let fDeltaAxis1 = CGEventField(rawValue: 11)!
    private static let fDeltaAxis2 = CGEventField(rawValue: 22)!
    private static let fPointDeltaAxis1 = CGEventField(rawValue: 94)!
    private static let fPointDeltaAxis2 = CGEventField(rawValue: 95)!

    private func handleScroll(_ e: CGEvent) -> Unmanaged<CGEvent>? {
        let prefs = Prefs.shared
        var dy = Double(e.getIntegerValueField(Self.fPointDeltaAxis1))
        var dx = Double(e.getIntegerValueField(Self.fPointDeltaAxis2))
        if dy == 0 && dx == 0 {
            // 逐行模式的鼠标滚轮：行值换算为像素
            dy = Double(e.getIntegerValueField(Self.fDeltaAxis1)) * 12
            dx = Double(e.getIntegerValueField(Self.fDeltaAxis2)) * 12
        }
        guard dx != 0 || dy != 0 else { return Unmanaged.passUnretained(e) }

        let flags = e.flags
        // 精准修饰键：原始事件直通（不做平滑/换向）
        if hasModifier(flags, index: prefs.preciseModifier) {
            return Unmanaged.passUnretained(e)
        }
        // 水平修饰键：纵向滚动转横向
        if hasModifier(flags, index: prefs.horizontalModifier) {
            swap(&dx, &dy)
        }
        if prefs.reverseScroll {
            dx = -dx
            dy = -dy
        }
        if prefs.smoothScroll {
            pendingX += dx
            pendingY += dy
            ensureTimer()
            return nil // 吞掉原始事件
        }
        post(dx: Int(dx.rounded()), dy: Int(dy.rounded()))
        return nil
    }

    private func hasModifier(_ f: CGEventFlags, index: Int) -> Bool {
        // 索引对齐 ModifierPicker：0关 1⇧ 2⌃ 3⌥ 4⌘
        switch index {
        case 1: return f.contains(.maskShift)
        case 2: return f.contains(.maskControl)
        case 3: return f.contains(.maskAlternate)
        case 4: return f.contains(.maskCommand)
        default: return false
        }
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 90.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            // 指数衰减步进（速度偏好越高衰减越快）
            let f = min(0.85, 0.14 + 0.16 * Prefs.shared.scrollSpeed)
            let stepX = self.pendingX * f
            let stepY = self.pendingY * f
            if abs(self.pendingX) < 0.8 && abs(self.pendingY) < 0.8 {
                self.pendingX = 0
                self.pendingY = 0
                t.invalidate()
                self.timer = nil
                return
            }
            self.post(dx: Int(stepX.rounded()), dy: Int(stepY.rounded()))
            self.pendingX -= stepX
            self.pendingY -= stepY
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func post(dx: Int, dy: Int) {
        guard dx != 0 || dy != 0, let e = CGEvent(source: nil) else { return }
        e.setIntegerValueField(Self.fIsContinuous, value: 1)
        e.setIntegerValueField(Self.fDeltaAxis1, value: 0)
        e.setIntegerValueField(Self.fDeltaAxis2, value: 0)
        e.setIntegerValueField(Self.fPointDeltaAxis1, value: Int64(dy))
        e.setIntegerValueField(Self.fPointDeltaAxis2, value: Int64(dx))
        e.post(tap: CGEventTapLocation.cgSessionEventTap)
    }
}
