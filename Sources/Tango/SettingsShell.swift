import SwiftUI

/// 设置窗口壳：STATUS 总览卡 + 网格标签 + 内容区 + 品牌底字
/// 范围收敛后的四个模式：截屏 / 电源 / Dock / 通用
struct SettingsShell: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @State private var tab: Tab = Tab.initialTab

    enum Tab: String, CaseIterable {
        case screenshot = "截屏", power = "电源", dock = "Dock", general = "通用"

        /// DESIGN.md §7 自检快照用：TANGO_SNAPSHOT_TAB=power 直接打开对应标签页
        static var initialTab: Tab {
            switch ProcessInfo.processInfo.environment["TANGO_SNAPSHOT_TAB"]?.lowercased() {
            case "screenshot": return .screenshot
            case "power": return .power
            case "dock": return .dock
            case "general": return .general
            default: return .screenshot
            }
        }
    }

    var body: some View {
        VStack(spacing: Space.md) {
            header
            tabGrid
            Divider()
            Group {
                switch tab {
                case .screenshot: ScreenshotTab()
                case .power: PowerTab()
                case .dock: DockTab()
                case .general: GeneralTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Spacer()
                Brand.wordmark(10, weight: .medium)
                    .foregroundStyle(Ink.accent.opacity(0.8))
                Spacer()
            }
            .padding(.bottom, Space.xxs)
        }
        .padding(Space.lg)
        .frame(width: Layout.settingsWidth, height: Layout.settingsHeight)
        .tint(Ink.accent)
    }

    // MARK: STATUS 卡片

    /// 电源模式用深色仪表盘（AWAKE 倒计时 + 充电流），其余模式用通用状态卡
    @ViewBuilder private var header: some View {
        if tab == .power {
            PowerHero()
        } else {
            statusCard
        }
    }

    /// 其他模式的深色 STATUS 卡（与电源仪表盘同一材质：深色 + 细网格）
    private var statusCard: some View {
        HeroCard {
            HStack(alignment: .top, spacing: Space.lg) {
                VStack(alignment: .leading, spacing: Space.sm) {
                    HeroLabel("CAPTURE")
                    VStack(alignment: .leading, spacing: Space.sm) {
                        HeroDotRow(label: "截屏", on: prefs.screenshotEnabled)
                        HeroDotRow(label: "截取后立即编辑", on: prefs.editAfterShot)
                        HeroDotRow(label: "钉图关闭动画", on: true)
                    }
                }
                Spacer()
                VStack(alignment: .leading, spacing: Space.sm) {
                    HeroLabel("POWER")
                    VStack(alignment: .leading, spacing: Space.sm) {
                        HeroDotRow(label: "防休眠", on: awake.isOn)
                        HeroDotRow(label: "屏幕保持常亮", on: prefs.keepDisplayOn)
                        HeroDotRow(label: "低电量自动停", on: prefs.stopOnLowBattery)
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: 2×2 标签网格

    private var tabGrid: some View {
        VStack(spacing: Space.sm) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: Space.sm) {
                    ForEach(0..<2, id: \.self) { col in
                        let t = Tab.allCases[row * 2 + col]
                        tabButton(t)
                    }
                }
            }
        }
    }

    private func tabButton(_ t: Tab) -> some View {
        let selected = tab == t
        return Button {
            tab = t
        } label: {
            ZStack(alignment: .topTrailing) {
                Text(t.rawValue)
                    .font(Type.callout.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Ink.accentText : Ink.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.sm + Space.xxs)
                Circle()
                    .fill(selected ? Ink.accent : Color.clear)
                    .overlay(
                        Circle().strokeBorder(selected ? Ink.accent : Ink.dotOff, lineWidth: Stroke.hairline)
                    )
                    .frame(width: Icon.dotLg, height: Icon.dotLg)
                    .padding(Space.sm)
            }
            .background(
                RoundedRectangle(cornerRadius: Radius.lg)
                    .fill(selected ? Ink.accentBG : Ink.controlBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg)
                    .strokeBorder(selected ? Ink.accent : Ink.borderSubtle,
                                  lineWidth: selected ? Stroke.regular : Stroke.hairline)
            )
            .overlay(alignment: .bottom) {
                if selected {
                    Capsule()
                        .fill(Ink.accent)
                        .frame(width: Space.xl, height: Stroke.indicator)
                        .offset(y: -Space.xxs)
                }
            }
            .shadow(color: .black.opacity(selected ? 0 : 0.05), radius: Space.xxs, y: 1)
        }
        .buttonStyle(.plain)
    }
}
