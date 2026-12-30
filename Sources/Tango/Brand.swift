import CoreText
import SwiftUI

/// 启动时把 app 包内 Resources/Fonts 的字体注册给当前进程（比 ATSApplicationFontsPath 更可靠）
enum FontRegistrar {
    static func registerBundledFonts() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for url in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        if ProcessInfo.processInfo.environment["TANGO_FONT_DEBUG"] == "1" {
            FileHandle.standardError.write("InstrumentSans available: \(NSFont(name: "Instrument Sans", size: 12) != nil)\n".data(using: .utf8)!)
        }
    }
}

/// 品牌定义：爱马仕橙强调色 + 字距品牌字
enum Brand {
    static let orangeHex = 0xF37021

    static var orange: Color {
        Color(red: 0.953, green: 0.439, blue: 0.129) // #F37021
    }

    static var orangeNS: NSColor {
        NSColor(red: 0.953, green: 0.439, blue: 0.129, alpha: 1)
    }

    /// 字距品牌字（如菜单头部/设置底部）
    static func wordmark(_ size: CGFloat = 13, weight: Font.Weight = .semibold) -> some View {
        Text("TANGO")
            .font(.custom("Instrument Sans", size: size).weight(weight))
            .tracking(size * 0.35)
    }
}
