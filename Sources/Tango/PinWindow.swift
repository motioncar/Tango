import AppKit
import SwiftUI

/// 钉图：置顶无边框窗口，可拖动，关闭动画按偏好（0=灰尘消散淡出，1=碎纸机下滑）。
/// 关闭动画只动内容视图（不动窗口 frame，避开 _NSWindowTransformAnimation 的释放陷阱），
/// 动画结束后先 orderOut，再延后销毁，期间用 closing 数组保持强引用。
enum PinWindowController {
    static var pins: [NSWindow] = []
    private static var closing: [NSWindow] = []

    static func pin(_ image: NSImage) {
        // 防御：尺寸非法直接拒绝（0/inf 会造成窗口布局崩溃）
        guard image.size.width > 0, image.size.height > 0,
              image.size.width.isFinite, image.size.height.isFinite else { return }
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let z = min(1, visible.width * 0.6 / image.size.width,
                    visible.height * 0.6 / image.size.height)
        let size = NSSize(width: image.size.width * z, height: image.size.height * z)
        let rect = NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                          width: size.width, height: size.height)
        let w = NSWindow(contentRect: rect, styleMask: [.borderless],
                         backing: .buffered, defer: false)
        w.level = .floating
        w.isMovableByWindowBackground = true
        w.hasShadow = true
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: PinView(
            image: image,
            closeAction: { close(w, anim: Prefs.shared.pinCloseAnim) }
        ))
        w.orderFrontRegardless()
        SoundCenter.play(.pin)
        pins.append(w)
    }

    static func close(_ w: NSWindow, anim: Int) {
        guard !closing.contains(where: { $0 === w }) else { return }
        pins.removeAll { $0 === w }
        closing.append(w)

        let finish = {
            w.orderOut(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                w.close()
                closing.removeAll { $0 === w }
            }
        }

        switch anim {
        case 1:
            // 碎纸机（简化版）：内容视图下滑 + 淡出
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.4
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                if let cv = w.contentView {
                    cv.animator().alphaValue = 0
                    var f = cv.frame
                    f.origin.y = cv.frame.minY - cv.frame.height * 0.6
                    cv.animator().frame = f
                }
            }, completionHandler: finish)
        default:
            // 灰尘消散（简化版）：淡出
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.45
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                w.contentView?.animator().alphaValue = 0
            }, completionHandler: finish)
        }
    }
}

struct PinView: View {
    let image: NSImage
    let closeAction: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
            Button(action: closeAction) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white, Color(nsColor: .black).opacity(0.55))
            }
            .buttonStyle(.plain)
            .padding(Space.sm)
        }
    }
}
