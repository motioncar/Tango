// 从高分辨率黑色剪影生成菜单栏 template 图标（18px / 36px）：
// 1) 按 alpha 包围盒紧贴裁切（不受源图自带留白影响）
// 2) 等比缩放到内容宽 16 / 32px，在 18 / 36px 画布里严格居中（四边留白对称）
// 用法: swift tools/make-menubar-icon.swift <源剪影.png> <输出前缀，如 Resources/MenuBarIcon>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fail("usage: make-menubar-icon.swift <src.png> <outPrefix>")
}
let srcURL = URL(fileURLWithPath: args[1])
let outPrefix = args[2]
guard let src = CGImageSourceCreateWithURL(srcURL as CFURL, nil),
      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("cannot read \(args[1])") }

// 1) alpha 包围盒（阈值 8/255，忽略极淡噪点）
let w = img.width, h = img.height
var buf = [UInt8](repeating: 0, count: w * h * 4)
guard let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("ctx") }
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
var minX = w, maxX = -1, minY = h, maxY = -1
for y in 0..<h {
    for x in 0..<w where buf[(y * w + x) * 4 + 3] > 8 {
        minX = min(minX, x); maxX = max(maxX, x)
        minY = min(minY, y); maxY = max(maxY, y)
    }
}
guard maxX >= 0 else { fail("empty alpha") }
let bbox = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
guard let glyph = img.cropping(to: bbox) else { fail("crop failed") }
print("glyph bbox \(bbox) -> \(glyph.width)x\(glyph.height)")

// 2) 生成两个尺寸
func render(canvas: Int, contentW: CGFloat, to url: URL) -> Bool {
    let gw = CGFloat(glyph.width), gh = CGFloat(glyph.height)
    let s = contentW / gw
    let dw = contentW, dh = gh * s
    // 左右留白 = (canvas - dw)/2，上下留白 = (canvas - dh)/2：严格对称
    let ox = (CGFloat(canvas) - dw) / 2, oy = (CGFloat(canvas) - dh) / 2
    guard let c = CGContext(data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: canvas * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
    c.interpolationQuality = .high
    c.setShouldAntialias(true)
    c.clear(CGRect(x: 0, y: 0, width: canvas, height: canvas))
    c.draw(glyph, in: CGRect(x: ox, y: oy, width: dw, height: dh))
    guard let out = c.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(dest, out, nil)
    return CGImageDestinationFinalize(dest)
}

guard render(canvas: 18, contentW: 16, to: URL(fileURLWithPath: outPrefix + ".png")),
      render(canvas: 36, contentW: 32, to: URL(fileURLWithPath: outPrefix + "@2x.png")) else { fail("write failed") }
print("wrote \(outPrefix).png (18px) + \(outPrefix)@2x.png (36px)")
