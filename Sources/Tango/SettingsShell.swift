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

    private var statusCard: some View {
        HStack(alignment: .top, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.sm) {
                microLabel("CAPTURE")
                VStack(alignment: .leading, spacing: Space.sm) {
                    statusDot("截屏", prefs.screenshotEnabled)
                    statusDot("截取后立即编辑", prefs.editAfterShot)
                    statusDot("钉图关闭动画", true)
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: Space.sm) {
                microLabel("POWER")
                VStack(alignment: .leading, spacing: Space.sm) {
                    statusDot("防休眠", awake.isOn)
                    statusDot("屏幕保持常亮", prefs.keepDisplayOn)
                    statusDot("低电量自动停", prefs.stopOnLowBattery)
                }
            }
            Spacer()
        }
        .padding(Space.md)
        .padding(.leading, Space.xs)
        .background(
            RoundedRectangle(cornerRadius: Radius.lg)
                .fill(Ink.controlBG)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(Ink.accent)
                .frame(width: 3)
                .padding(.vertical, Space.md)
                .padding(.leading, Space.sm)
        }
        .overlay(
            RoundedRectangle(cornerRadius: Radius.lg)
                .strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline)
        )
    }

    private func microLabel(_ text: String) -> some View {
        Text(text)
            .font(Type.caption2.weight(.bold))
            .tracking(Type.trackingLabel)
            .foregroundStyle(Ink.accentText)
    }

    private func statusDot(_ label: String, _ on: Bool) -> some View {
        HStack(spacing: Space.sm) {
            Circle()
                .fill(on ? Ink.accent : Ink.dotOff)
                .frame(width: Icon.dotMd, height: Icon.dotMd)
            Text(label)
                .font(Type.caption)
                .foregroundStyle(on ? Ink.textPrimary : Ink.textSecondary)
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
            HStack {
                Text(t.rawValue)
                    .font(Type.callout.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Ink.accentText : Ink.textPrimary)
                Spacer()
                Circle()
                    .fill(selected ? Ink.accent : Color.clear)
                    .overlay(
                        Circle().strokeBorder(selected ? Ink.accent : Ink.dotOff, lineWidth: Stroke.hairline)
                    )
                    .frame(width: Icon.dotLg, height: Icon.dotLg)
            }
            .padding(.horizontal, Space.md)
            .padding(.vertical, Space.sm)
            .background(
                RoundedRectangle(cornerRadius: Radius.md)
                    .fill(selected ? Ink.accentBG : Ink.windowBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.md)
                    .strokeBorder(selected ? Ink.accent : Color.clear, lineWidth: Stroke.regular)
            )
        }
        .buttonStyle(.plain)
    }
}
