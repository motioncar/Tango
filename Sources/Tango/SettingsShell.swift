import SwiftUI

/// 设置窗口壳：STATUS 总览卡 + 2×3 网格标签 + 内容区 + 品牌底字
struct SettingsShell: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @State private var tab: Tab = .window

    enum Tab: String, CaseIterable {
        case window = "窗口", dock = "Dock", scroll = "滚动"
        case screenshot = "截屏", power = "电源", general = "通用"
    }

    var body: some View {
        VStack(spacing: Space.md) {
            statusCard
            tabGrid
            Divider()
            Group {
                switch tab {
                case .window: WindowTab()
                case .dock: DockTab()
                case .scroll: ScrollTab()
                case .screenshot: ScreenshotTab()
                case .power: PowerTab()
                case .general: GeneralTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Spacer()
                Brand.wordmark(10, weight: .medium)
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.bottom, Space.xxs)
        }
        .padding(Space.lg)
        .frame(width: Layout.settingsWidth, height: Layout.settingsHeight)
        .tint(Ink.accent)
    }

    // MARK: STATUS 卡片

    private var statusCard: some View {
        HStack(alignment: .top, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.sm) {
                microLabel("STATUS")
                VStack(alignment: .leading, spacing: Space.sm) {
                    statusDot("摇动聚焦", prefs.shakeFocus)
                    statusDot("⌘Tab 预览", prefs.cmdTabPreview)
                    statusDot("隐藏所有窗口", prefs.hideAllWindowsHotkey)
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: Space.sm) {
                microLabel("MODULE")
                VStack(alignment: .leading, spacing: Space.sm) {
                    statusDot("平滑滚动", prefs.smoothScroll)
                    statusDot("防休眠", awake.isOn)
                    statusDot("截屏", prefs.screenshotEnabled)
                }
            }
            Spacer()
        }
        .padding(Space.md)
        .background(
            RoundedRectangle(cornerRadius: Radius.lg)
                .fill(Ink.controlBG)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.lg)
                .strokeBorder(Ink.borderSubtle, lineWidth: Stroke.hairline)
        )
    }

    /// 卡片上的微型分栏标题（STATUS / MODULE）
    private func microLabel(_ text: String) -> some View {
        Text(text)
            .font(Type.caption2.weight(.bold))
            .tracking(Type.trackingLabel)
            .foregroundStyle(Ink.textSecondary)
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

    // MARK: 2×3 标签网格

    private var tabGrid: some View {
        VStack(spacing: Space.sm) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: Space.sm) {
                    ForEach(0..<3, id: \.self) { col in
                        let t = Tab.allCases[row * 3 + col]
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
                    .font(Type.callout.weight(.medium))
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
                    .fill(selected ? Ink.controlBG : Ink.windowBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.md)
                    .strokeBorder(selected ? Ink.accent.opacity(0.6) : Color.clear, lineWidth: Stroke.hairline)
            )
        }
        .buttonStyle(.plain)
    }
}
