import AppKit

/// 摇动聚焦：快速左右甩动鼠标时，高亮鼠标下的窗口、其余区域短暂变暗。
/// 只用全局鼠标监听（NSEvent monitor，无需辅助功能权限）+ CGWindowList 查窗口。
final class ShakeFocusController {
    static let shared = ShakeFocusController()
    private var globalMon: Any?
    private var localMon: Any?
    private var samples: [(t: Double, x: Double, y: Double)] = []
    private var lastTrigger = Date.distantPast
    private var overlays: [NSWindow] = []
    private var hideTask: DispatchWorkItem?

    func setEnabled(_ on: Bool) {
        if on {
            guard globalMon == nil else { return }
            globalMon = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] in
                self?.track($0)
            }
            localMon = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] e in
                self?.track(e)
                return e
            }
        } else {
            if let m = globalMon { NSEvent.removeMonitor(m); globalMon = nil }
            if let m = localMon { NSEvent.removeMonitor(m); localMon = nil }
            dismissOverlays()
            samples.removeAll()
        }
    }

    // MARK: 摇动检测

    private func track(_ e: NSEvent) {
        let p = NSEvent.mouseLocation
        let now = Double(e.timestamp)
        samples.append((now, Double(p.x), Double(p.y)))
        samples.removeAll { now - $0.t > 0.7 }

        var reversals = 0
        var lastDX: Double = 0
        var path = 0.0
        for i in 1..<samples.count {
            let dx = samples[i].x - samples[i - 1].x
            path += abs(dx) + abs(samples[i].y - samples[i - 1].y)
            if abs(dx) > 6 {
                if lastDX != 0, (dx > 0) != (lastDX > 0) { reversals += 1 }
                lastDX = dx
            }
        }
        if reversals >= 4, path > 240, Date().timeIntervalSince(lastTrigger) > 2.5 {
            lastTrigger = Date()
            trigger(at: p)
        }
    }

    private func trigger(at point: NSPoint) {
        guard let win = Self.windowAt(point), win.rect.width > 60, win.rect.height > 60 else { return }
        guard let screen = NSScreen.screens.first(where: { NSPointInRect(point, $0.frame) }) else { return }
        dismissOverlays()

        // CG 全局坐标 → 本屏 flipped 局部坐标
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        let top = mainHeight - screen.frame.maxY
        let hole = CGRect(x: win.rect.minX - screen.frame.minX,
                          y: win.rect.minY - top,
                          width: win.rect.width,
                          height: win.rect.height)

        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                         backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false // Swift 数组持有强引用，禁止 close() 自动释放（防双重释放闪退）
        w.backgroundColor = .clear
        w.isOpaque = false
        w.level = .statusBar
        w.ignoresMouseEvents = true // 点击穿透
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.contentView = DimHoleView(hole: hole)
        w.orderFrontRegardless()
        overlays.append(w)

        hideTask?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.dismissOverlays() }
        hideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: task)
    }

    private func dismissOverlays() {
        let olds = overlays
        overlays.removeAll()
        hideTask?.cancel()
        hideTask = nil
        for w in olds {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                w.animator().alphaValue = 0
            }, completionHandler: {
                w.close()
            })
        }
    }

    /// 命中点的最前窗口（CG 坐标系）
    private static func windowAt(_ pt: NSPoint) -> (id: CGWindowID, rect: CGRect)? {
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        let cgpt = CGPoint(x: pt.x, y: mainHeight - pt.y)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return nil }
        let myPID = getpid()
        for info in list {
            guard let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue, layer == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.intValue, pid != myPID,
                  let b = info[kCGWindowBounds as String] as? [String: Any],
                  let x = (b["X"] as? NSNumber)?.doubleValue,
                  let y = (b["Y"] as? NSNumber)?.doubleValue,
                  let w = (b["Width"] as? NSNumber)?.doubleValue,
                  let h = (b["Height"] as? NSNumber)?.doubleValue,
                  w > 60, h > 60 else { continue }
            let r = CGRect(x: x, y: y, width: w, height: h)
            if r.contains(cgpt) {
                let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
                return (id, r)
            }
        }
        return nil
    }
}

/// 全屏变暗 + 目标窗口挖洞
final class DimHoleView: NSView {
    let hole: CGRect

    init(hole: CGRect) {
        self.hole = hole
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.38).setFill()
        if hole.isEmpty {
            bounds.fill()
        } else {
            let path = NSBezierPath()
            path.append(NSBezierPath(rect: bounds))
            path.append(NSBezierPath(rect: hole))
            path.windingRule = .evenOdd
            path.fill()
        }
    }
}
