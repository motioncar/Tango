import SwiftUI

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
            .font(.system(size: size, weight: weight))
            .tracking(size * 0.35)
    }
}
