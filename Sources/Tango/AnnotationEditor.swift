import AppKit
import SwiftUI

// MARK: - 数据模型

enum ToolKind: String, CaseIterable {
    case rect = "矩形"
    case arrow = "箭头"
    case pen = "画笔"
    case text = "文字"
    case number = "序号"
    case mosaic = "马赛克"
}

struct Annotation {
    enum Shape {
        case rect(CGRect)
        case arrow(CGPoint, CGPoint)
        case pen([NSPoint])
        case text(String, CGPoint)
        case number(Int, CGPoint)
        case mosaic(CGRect)
    }
    var shape: Shape
    var color: NSColor
    var width: CGFloat
}

final class EditorModel: ObservableObject {
    @Published var tool: ToolKind = .rect
    @Published var color: NSColor = .systemRed
    @Published var strokeWidth: CGFloat = 4
    @Published var annotations: [Annotation] = []
    let image: NSImage
    let cg: CGImage

    init(image: NSImage, cg: CGImage) {
        self.image = image
        self.cg = cg
    }

    var imageSize: NSSize { image.size }
    var pixelScale: CGFloat { image.size.width > 0 ? CGFloat(cg.width) / image.size.width : 1 }

    /// 下一个序号（已有序号数 + 1）
    var nextNumber: Int {
        annotations.reduce(0) { acc, a in
            if case .number = a.shape { return acc + 1 }
            return acc
        } + 1
    }

    func undo() {
        guard !annotations.isEmpty else { return }
        annotations.removeLast()
    }
}

// MARK: - 标注绘制（画布与导出共用；画布 flipped，导出非 flipped）

enum Renderer {
    static func draw(_ a: Annotation, source: CGImage?, pixelScale: CGFloat,
                     flipped: Bool, totalH: CGFloat) {
        switch a.shape {
        case .rect(let r):
            stroke(NSBezierPath(rect: r), color: a.color, width: a.width)
        case .mosaic(let r):
            guard let src = source, pixelScale > 0 else { return }
            let px = CGRect(x: r.minX * pixelScale, y: r.minY * pixelScale,
                            width: r.width * pixelScale, height: r.height * pixelScale).integral
            guard px.width > 4, px.height > 4, let crop = src.cropping(to: px) else { return }
            let cell = 12.0
            let small = NSImage(cgImage: crop,
                                size: NSSize(width: max(1, r.width / cell), height: max(1, r.height / cell)))
            small.draw(in: r)
        case .arrow(let s, let e):
            let p1 = flipPt(s, flipped: flipped, totalH: totalH)
            let p2 = flipPt(e, flipped: flipped, totalH: totalH)
            let path = NSBezierPath()
            path.move(to: p1)
            path.line(to: p2)
            let angle = atan2(p2.y - p1.y, p2.x - p1.x)
            let hl = max(10, a.width * 3.5)
            let w1 = NSPoint(x: p2.x - hl * cos(angle - 0.4), y: p2.y - hl * sin(angle - 0.4))
            let w2 = NSPoint(x: p2.x - hl * cos(angle + 0.4), y: p2.y - hl * sin(angle + 0.4))
            path.move(to: p2); path.line(to: w1)
            path.move(to: p2); path.line(to: w2)
            stroke(path, color: a.color, width: a.width)
        case .pen(let pts):
            guard pts.count > 1 else { return }
            let path = NSBezierPath()
            var first = true
            for raw in pts {
                let p = flipPt(raw, flipped: flipped, totalH: totalH)
                if first { path.move(to: p); first = false } else { path.line(to: p) }
            }
            stroke(path, color: a.color, width: a.width)
        case .number(let n, let at):
            // 序号徽章：实心圆 + 白色数字
            let pt = flipPt(at, flipped: flipped, totalH: totalH)
            let r = max(11, a.width * 2.6)
            a.color.setFill()
            NSBezierPath(ovalIn: NSRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: r * 1.15, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
            let str = "\(n)" as NSString
            let sz = str.size(withAttributes: attrs)
            str.draw(at: NSPoint(x: pt.x - sz.width / 2, y: pt.y - sz.height / 2), withAttributes: attrs)
        case .text(let s, let at):
            let fontSize = max(12, a.width * 4)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: a.color,
            ]
            let pt = flipPt(at, flipped: flipped, totalH: totalH)
            if flipped {
                (s as NSString).draw(at: pt, withAttributes: attrs) // 画布：at 即文本框左上角
            } else {
                // 导出：NSString.draw(at:) 以左下角为原点，减去真实文本高度才能和画布左上角对齐
                let h = (s as NSString).size(withAttributes: attrs).height
                (s as NSString).draw(at: NSPoint(x: pt.x, y: pt.y - h), withAttributes: attrs)
            }
        }
    }

    private static func stroke(_ path: NSBezierPath, color: NSColor, width: CGFloat) {
        color.setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func flipPt(_ p: NSPoint, flipped: Bool, totalH: CGFloat) -> NSPoint {
        flipped ? p : NSPoint(x: p.x, y: totalH - p.y)
    }
}

// MARK: - 导出 / 保存

enum ScreenshotSaver {
    /// 按原图分辨率把标注合成导出
    static func renderRep(image: NSImage, cg: CGImage?, annotations: [Annotation]) -> NSBitmapImageRep? {
        let ptW = image.size.width
        let ptH = image.size.height
        guard ptW > 0, ptH > 0 else { return nil }
        let pixW = cg?.width ?? Int(ptW * 2)
        let pixH = cg?.height ?? Int(ptH * 2)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixW, pixelsHigh: pixH,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: ptW, height: ptH)
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        image.draw(in: NSRect(origin: .zero, size: NSSize(width: ptW, height: ptH)))
        if !annotations.isEmpty {
            let s = CGFloat(pixW) / ptW
            // 注意：NSGraphicsContext(bitmapImageRep:) 已按 rep.size 把点坐标自动映射到像素
            // （1 点 = s 像素）。这里必须按点坐标直接画，不能再 scaleBy(s)——否则标注被放大一倍、错位。
            let cctx = ctx.cgContext
            cctx.saveGState()
            for a in annotations {
                Renderer.draw(a, source: cg, pixelScale: s, flipped: false, totalH: ptH)
            }
            cctx.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// 合成导出 PNG 数据（不落盘）
    static func pngData(image: NSImage, cg: CGImage?, annotations: [Annotation] = []) -> Data? {
        renderRep(image: image, cg: cg, annotations: annotations)?.representation(using: .png, properties: [:])
    }

    /// 仅写入系统剪贴板
    static func copyToClipboard(png: Data) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.png], owner: nil)
        pb.setData(png, forType: .png)
    }

    /// 保存 PNG 到偏好目录 + 复制到剪贴板，返回文件路径
    @discardableResult
    static func save(image: NSImage, cg: CGImage?, annotations: [Annotation] = []) -> String? {
        guard let png = pngData(image: image, cg: cg, annotations: annotations) else { return nil }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Tango \(df.string(from: Date()))"
        let folder = Prefs.shared.saveFolder
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var url = URL(fileURLWithPath: folder).appendingPathComponent(base + ".png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = URL(fileURLWithPath: folder).appendingPathComponent("\(base) (\(n)).png")
            n += 1
        }
        do {
            try png.write(to: url)
        } catch {
            return nil
        }
        copyToClipboard(png: png)
        return url.path
    }
}

// MARK: - 编辑器窗口

final class AnnotationEditorController: NSObject, NSWindowDelegate {
    private static var current: AnnotationEditorController?

    static func open(image: NSImage, cg: CGImage) {
        current?.close()
        let c = AnnotationEditorController(image: image, cg: cg)
        current = c
        c.show()
    }

    private let model: EditorModel
    private var window: NSWindow?

    private init(image: NSImage, cg: CGImage) {
        model = EditorModel(image: image, cg: cg)
        super.init()
    }

    private func show() {
        let pt = model.imageSize
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1400, height: 900)
        let zoom = min(1, visible.width * 0.85 / max(pt.width, 1), visible.height * 0.72 / max(pt.height, 1))
        let view = EditorView(
            model: model,
            zoom: zoom,
            onPin: { [weak self] in self?.pinAndClose() },
            onSave: { [weak self] in self?.saveAndClose() },
            onCancel: { [weak self] in self?.close() }
        )
        // 最小宽度须容纳工具栏（工具分段 200 + 调色板 + 粗细分段 160 + 撤销/钉图/保存/关闭）
        let size = NSSize(width: max(820, pt.width * zoom + 32), height: pt.height * zoom + 96)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "编辑截图"
        // 关键：Swift 侧持有强引用时必须关掉 close() 的自动释放，否则双重释放导致
        // 主线程池排空时 objc_release 野指针闪退（崩溃报告 11:53/16:41 实证）
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: view)
        w.delegate = self
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        AnnotationEditorController.current = nil
    }

    private func pinAndClose() {
        if let rep = ScreenshotSaver.renderRep(image: model.image, cg: model.cg, annotations: model.annotations) {
            let img = NSImage(size: rep.size)
            img.addRepresentation(rep)
            PinWindowController.pin(img)
        }
        close()
    }

    private func saveAndClose() {
        ScreenshotSaver.save(image: model.image, cg: model.cg, annotations: model.annotations)
        close()
    }

    private func close() {
        // 推迟销毁：避免在 SwiftUI 按钮 action 栈内销毁承载该按钮的窗口；
        // 局部 w 持强引用直到 close 完成（isReleasedWhenClosed=false 下由我们负责释放）
        let w = window
        window = nil
        AnnotationEditorController.current = nil
        DispatchQueue.main.async { [w] in
            w?.close()
        }
    }
}

// MARK: - 编辑器 UI

struct EditorView: View {
    @ObservedObject var model: EditorModel
    let zoom: CGFloat
    let onPin: () -> Void
    let onSave: () -> Void
    let onCancel: () -> Void

    static let palette: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen,
        .systemBlue, .systemPurple, .white, .black,
    ]
    static let widths: [CGFloat] = [2, 4, 6, 8]
    static let widthLabels = ["细", "中", "粗", "极粗"]

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .padding(Space.sm)
                .background(.bar)
            Divider()
            ZStack {
                Ink.windowBG
                AnnotationCanvasRepresentable(model: model, zoom: zoom)
                    .frame(width: model.imageSize.width * zoom,
                           height: model.imageSize.height * zoom)
                    .shadow(color: .black.opacity(0.3), radius: Radius.md, y: Space.xxs)
            }
        }
        .background(Ink.underBG)
    }

    private var toolbar: some View {
        HStack(spacing: Space.md) {
            Picker("", selection: $model.tool) {
                ForEach(ToolKind.allCases, id: \.self) { t in
                    Image(systemName: iconName(t)).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: Layout.pickerMedium)
            .help("工具：矩形 / 箭头 / 画笔 / 文字 / 马赛克")

            HStack(spacing: Space.xs) {
                ForEach(Self.palette.indices, id: \.self) { i in
                    Button {
                        model.color = Self.palette[i]
                    } label: {
                        Circle()
                            .fill(Color(nsColor: Self.palette[i]))
                            .frame(width: Icon.swatch, height: Icon.swatch)
                            .overlay(Circle().strokeBorder(.black.opacity(0.25)))
                            .overlay {
                                if model.color == Self.palette[i] {
                                    Circle().strokeBorder(Ink.accent, lineWidth: Stroke.regular)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .help("颜色")

            Picker("", selection: $model.strokeWidth) {
                ForEach(Self.widths.indices, id: \.self) { i in
                    Text(Self.widthLabels[i]).tag(Self.widths[i])
                }
            }
            .pickerStyle(.segmented)
            .frame(width: Layout.pickerNarrow)
            .help("粗细（文字大小随粗细）")

            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .help("撤销上一步")
            .disabled(model.annotations.isEmpty)

            Spacer()

            Button {
                onPin()
            } label: {
                Label("钉图", systemImage: "pin")
            }
            Button {
                onSave()
            } label: {
                Label("保存", systemImage: "square.and.arrow.down")
                    .foregroundStyle(Ink.accent)
            }
            .keyboardShortcut("s", modifiers: .command)

            Button {
                onCancel()
            } label: {
                Text("关闭")
            }
            .keyboardShortcut(.cancelAction)
        }
    }

    private func iconName(_ t: ToolKind) -> String {
        switch t {
        case .rect: "rectangle"
        case .arrow: "arrow.up.right"
        case .pen: "scribble"
        case .text: "character.cursor.ibeam"
        case .number: "1.circle"
        case .mosaic: "squareshape.split.3x3"
        }
    }
}

// MARK: - 画布（NSView：鼠标事件 + 绘制）

struct AnnotationCanvasRepresentable: NSViewRepresentable {
    @ObservedObject var model: EditorModel
    let zoom: CGFloat

    func makeNSView(context: Context) -> AnnotationCanvasView {
        AnnotationCanvasView(model: model, zoom: zoom)
    }

    func updateNSView(_ nsView: AnnotationCanvasView, context: Context) {
        nsView.zoom = zoom
        nsView.needsDisplay = true
    }
}

final class AnnotationCanvasView: NSView, NSTextFieldDelegate {
    var model: EditorModel
    var zoom: CGFloat
    private var dragStart: NSPoint?
    private var liveRect: CGRect = .zero
    private var livePen: [NSPoint] = []
    private var liveEnd: NSPoint?
    private var textField: NSTextField?
    private var textAnchor: NSPoint = .zero

    init(model: EditorModel, zoom: CGFloat) {
        self.model = model
        self.zoom = zoom
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        model.image.draw(in: bounds)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.scaleBy(x: zoom, y: zoom)
        let totalH = model.imageSize.height
        for a in model.annotations {
            Renderer.draw(a, source: model.cg, pixelScale: model.pixelScale, flipped: true, totalH: totalH)
        }
        drawLive(totalH: totalH)
        ctx.restoreGState()
    }

    private func drawLive(totalH: CGFloat) {
        let color = model.color
        let w = model.strokeWidth
        switch model.tool {
        case .rect:
            if !liveRect.isEmpty {
                Renderer.draw(Annotation(shape: .rect(liveRect), color: color, width: w),
                              source: model.cg, pixelScale: model.pixelScale, flipped: true, totalH: totalH)
            }
        case .mosaic:
            if !liveRect.isEmpty {
                Renderer.draw(Annotation(shape: .mosaic(liveRect), color: color, width: w),
                              source: model.cg, pixelScale: model.pixelScale, flipped: true, totalH: totalH)
            }
        case .arrow:
            if let s = dragStart, let e = liveEnd {
                Renderer.draw(Annotation(shape: .arrow(s, e), color: color, width: w),
                              source: model.cg, pixelScale: model.pixelScale, flipped: true, totalH: totalH)
            }
        case .pen:
            if livePen.count > 1 {
                Renderer.draw(Annotation(shape: .pen(livePen), color: color, width: w),
                              source: model.cg, pixelScale: model.pixelScale, flipped: true, totalH: totalH)
            }
        case .text, .number:
            break
        }
    }

    // MARK: 鼠标（坐标统一换算到图像点空间）

    override func mouseDown(with event: NSEvent) {
        commitTextInput()
        let p = convert(event.locationInWindow, from: nil)
        let ip = NSPoint(x: p.x / zoom, y: p.y / zoom)
        switch model.tool {
        case .text:
            beginTextInput(at: ip)
        case .number:
            model.annotations.append(Annotation(shape: .number(model.nextNumber, ip),
                                                color: model.color, width: model.strokeWidth))
            needsDisplay = true
        default:
            dragStart = ip
            livePen = [ip]
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragStart != nil else { return }
        let p = convert(event.locationInWindow, from: nil)
        let ip = NSPoint(x: p.x / zoom, y: p.y / zoom)
        switch model.tool {
        case .rect, .mosaic:
            liveRect = CGRect(x: min(dragStart!.x, ip.x), y: min(dragStart!.y, ip.y),
                              width: abs(ip.x - dragStart!.x), height: abs(ip.y - dragStart!.y))
        case .arrow:
            liveEnd = ip
        case .pen:
            livePen.append(ip)
        case .text, .number:
            break
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let s = dragStart else { return }
        let color = model.color
        let w = model.strokeWidth
        switch model.tool {
        case .rect:
            if !liveRect.isEmpty {
                model.annotations.append(Annotation(shape: .rect(liveRect), color: color, width: w))
            }
        case .mosaic:
            if liveRect.width > 6 && liveRect.height > 6 {
                model.annotations.append(Annotation(shape: .mosaic(liveRect), color: color, width: w))
            }
        case .arrow:
            if let e = liveEnd, hypot(e.x - s.x, e.y - s.y) > 4 {
                model.annotations.append(Annotation(shape: .arrow(s, e), color: color, width: w))
            }
        case .pen:
            if livePen.count > 1 {
                model.annotations.append(Annotation(shape: .pen(livePen), color: color, width: w))
            }
        case .text, .number:
            break
        }
        dragStart = nil
        liveRect = .zero
        livePen = []
        liveEnd = nil
        needsDisplay = true
    }

    // MARK: 文字输入

    private func beginTextInput(at ip: NSPoint) {
        commitTextInput()
        textAnchor = ip
        let f = NSTextField(frame: NSRect(x: ip.x * zoom, y: ip.y * zoom, width: 220, height: 28))
        f.font = NSFont.systemFont(ofSize: max(14, model.strokeWidth * 4), weight: .medium)
        f.textColor = model.color
        f.backgroundColor = NSColor.black.withAlphaComponent(0.35)
        f.focusRingType = .none
        f.placeholderString = "输入文字，回车确认"
        f.target = self
        f.action = #selector(textFieldDone(_:))
        addSubview(f)
        window?.makeFirstResponder(f)
        textField = f
    }

    @objc private func textFieldDone(_ sender: NSTextField?) {
        commitTextInput()
    }

    private func commitTextInput() {
        guard let f = textField else { return }
        if !f.stringValue.isEmpty {
            model.annotations.append(
                Annotation(shape: .text(f.stringValue, textAnchor), color: model.color, width: model.strokeWidth)
            )
        }
        f.removeFromSuperview()
        textField = nil
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        commitTextInput()
        return true
    }
}
