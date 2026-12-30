import AppKit
import SwiftUI

/// 非编辑模式截图后的右下角卡片：已复制到剪贴板 + 复制/存储/编辑/钉图，8 秒自动收起。
final class ShotCardController {
    private static var window: NSWindow?
    private static var timer: Timer?

    static func show(image: NSImage, cg: CGImage) {
        close()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let view = ShotCardView(
            image: image,
            onCopy: {
                if let png = ScreenshotSaver.pngData(image: image, cg: cg) {
                    ScreenshotSaver.copyToClipboard(png: png)
                }
            },
            onSave: {
                _ = ScreenshotSaver.save(image: image, cg: cg)
                close()
            },
            onEdit: {
                close()
                AnnotationEditorController.open(image: image, cg: cg)
            },
            onPin: {
                close()
                PinWindowController.pin(image)
            },
            onClose: { close() }
        )
        let size = NSSize(width: ShotCard.cardW, height: ShotCard.cardH)
        let vf = screen.visibleFrame
        let frame = NSRect(x: vf.maxX - size.width - Space.lg,
                           y: vf.minY + Space.lg,
                           width: size.width, height: size.height)
        let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.level = .floating
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.contentView = NSHostingView(rootView: view)
        w.orderFrontRegardless()
        window = w
        timer = Timer.scheduledTimer(withTimeInterval: ShotCard.autoDismiss, repeats: false) { _ in
            close()
        }
    }

    static func close() {
        timer?.invalidate()
        timer = nil
        window?.orderOut(nil)
        window = nil
    }
}

struct ShotCardView: View {
    let image: NSImage
    let onCopy: () -> Void
    let onSave: () -> Void
    let onEdit: () -> Void
    let onPin: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Space.md) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: ShotCard.thumbW, height: ShotCard.thumbH)
                .background(Color.black.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
                .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline))
            VStack(alignment: .leading, spacing: Space.sm) {
                HStack(spacing: Space.xs) {
                    Circle().fill(Ink.accent).frame(width: 6, height: 6)
                    Text("已复制到剪贴板").font(Type.caption.weight(.semibold))
                    Spacer(minLength: Space.sm)
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
                HStack(spacing: Space.xs) {
                    actionButton("复制", "doc.on.doc", onCopy)
                    actionButton("存储", "square.and.arrow.down", onSave)
                    actionButton("编辑", "pencil", onEdit)
                    actionButton("钉图", "pin", onPin)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(Space.lg)
        .frame(width: ShotCard.cardW, height: ShotCard.cardH, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Ink.controlBG))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline))
    }

    private func actionButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Space.xxs) {
                Image(systemName: icon).font(.system(size: 14, weight: .medium))
                Text(title).font(Type.caption2)
            }
            .frame(width: ShotCard.btnW)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
