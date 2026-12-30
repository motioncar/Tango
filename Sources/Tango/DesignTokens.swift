import SwiftUI

/// Tango 设计 Token —— 与 DESIGN.md 一一对应。
/// 铁律：UI 里的 padding/spacing/frame/cornerRadius/字号 只能引用这里，禁止魔法数字。
/// 刻度基线：Fluent 2 的 4px 体系；语义色与字号优先走 Apple 系统值。
enum Space {
    static let xxs: CGFloat = 2   // 唯一非 4 倍数例外：图标贴合/caption 微调
    static let xs:  CGFloat = 4   // 行内小组件
    static let sm:  CGFloat = 8   // 控件间默认间距 / 卡片内边距
    static let md:  CGFloat = 12  // 分组之间
    static let lg:  CGFloat = 16  // 页面外边距 / 区块之间
    static let xl:  CGFloat = 24  // 大分区
    static let xxl: CGFloat = 32  // 顶层模块间隔
    static let xxxl: CGFloat = 48 // 空状态呼吸区
}

enum Radius {
    static let sm: CGFloat = 6
    static let md: CGFloat = 8
    static let lg: CGFloat = 12
}

enum Layout {
    static let settingsWidth: CGFloat = 640      // 设置窗口宽
    static let settingsHeight: CGFloat = 900     // 设置窗口高
    static let menuPanelWidth: CGFloat = 300     // 菜单栏面板宽
    static let controlFieldWidth: CGFloat = 220  // 滑块常规宽
    static let controlFieldNarrow: CGFloat = 90  // 快捷键/数字输入框
    static let pickerWide: CGFloat = 320         // 6 档分段选择
    static let pickerMedium: CGFloat = 200       // 工具/选项分段选择
    static let pickerNarrow: CGFloat = 160       // 2 档分段选择
    static let sliderNarrow: CGFloat = 150       // 次级滑块（充电上限）
    static let numberField: CGFloat = 36         // 数值显示列
    static let rowHeight: CGFloat = 28           // 设置行最小可点击高度
}

/// 小圆点 / 色块等组件尺寸（2 的倍数，落在 4px 刻度附近）
enum Icon {
    static let dotSm: CGFloat = 6   // 行内状态点
    static let dotMd: CGFloat = 8   // 卡片状态点 / 面板头部点
    static let dotLg: CGFloat = 10  // 标签按钮选中点
    static let swatch: CGFloat = 16 // 颜色色块
}

/// 线宽
enum Stroke {
    static let hairline: CGFloat = 1
    static let regular: CGFloat = 1.5
    static let indicator: CGFloat = 2.5
}

/// 自绘旋钮（界面音效 0/1/2）
enum Knob {
    static let size: CGFloat = 40
    static let frameSize: CGFloat = 68
    static let labelRadius: CGFloat = 28
    static let indicator: CGFloat = 5
    static let indicatorRadius: CGFloat = 12
}

/// 退出拨杆（通用页 POWER 区）
enum Lever {
    static let trackW: CGFloat = 30
    static let trackH: CGFloat = 56
    static let knobW: CGFloat = 24
    static let knobH: CGFloat = 22
    static let pad: CGFloat = 3
    static let pullThreshold: CGFloat = 18
}

/// 字号一律走系统 Text Style（自动适配明暗/动态字）。
/// 数字对齐统一用 `.monospacedDigit()`，避免数值跳动导致抖动。
enum Type {
    static let headline: Font = .headline
    static let body: Font = .body
    static let callout: Font = .callout
    static let caption: Font = .caption
    static let caption2: Font = .caption2
    /// 微型标签（STATUS / MODULE 等）的字距
    static let trackingLabel: CGFloat = 1.5
}

/// 深色 STATUS 仪表盘（顶部卡片）：网格底 + 翻页钟 + 充电流
enum Hero {
    static let bg = Color(red: 0.105, green: 0.105, blue: 0.115)
    static let text = Color.white
    static let dim = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.14)
    static let border = Color.white.opacity(0.08)
    static let gridLine = Color.white.opacity(0.045)
    static let gridStep: CGFloat = 18
    static let digitBGTop = Color.white.opacity(0.13)
    static let digitBGBottom = Color.white.opacity(0.05)
    static let clockDigitWidth: CGFloat = 30
    static let clockDigitHeight: CGFloat = 44
    static let colonWidth: CGFloat = 10
    static let clockFont: Font = .custom("Instrument Sans", size: 26).weight(.bold)
    static let numberFont: Font = .custom("Instrument Sans", size: 30).weight(.bold)
    static let nodeWidth: CGFloat = 152
    static let dot: CGFloat = 5
    static let flowDot: CGFloat = 4
    static let reelDigitW: CGFloat = 18
    static let reelDigitH: CGFloat = 34
    static let nodeDigitW: CGFloat = 10
    static let nodeDigitH: CGFloat = 16
    static let flowWidth: CGFloat = 96
}

/// 语义色：只在品牌强调上用自定义值，中性色全部走系统。
enum Ink {
    static let accent = Brand.orange          // #F37021 主行动/选中/开关开启
    /// 橙色文字专用（随明暗模式自适应：浅色用深橙、暗色用亮橙，保证小字号对比度）
    static let accentText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 1.00, green: 0.56, blue: 0.28, alpha: 1)
            : NSColor(red: 0.72, green: 0.29, blue: 0.02, alpha: 1)
    })
    static let accentBG = Brand.orange.opacity(0.15) // 选中行/开关底色
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary
    static let windowBG = Color(nsColor: .windowBackgroundColor)
    static let controlBG = Color(nsColor: .controlBackgroundColor)
    static let underBG = Color(nsColor: .underPageBackgroundColor)
    static let dotOff = Color.secondary.opacity(0.35)     // 关闭态状态点
    static let borderSubtle = Color.secondary.opacity(0.25) // 引导线/弱描边
}

/// 截图右下角卡片（ShotCard）：尺寸 token（禁止魔法数字）
enum ShotCard {
    static let cardW: CGFloat = 344
    static let cardH: CGFloat = 112
    static let thumbW: CGFloat = 120
    static let thumbH: CGFloat = 78
    static let btnW: CGFloat = 40
    static let autoDismiss: TimeInterval = 8
}
