import ServiceManagement
import SwiftUI

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

/// Form 分组标题（橙色微型标签，统一品牌语气）
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.custom("Instrument Sans", size: 10).weight(.bold))
            .tracking(Type.trackingLabel)
            .foregroundStyle(Ink.textSecondary)
    }
}

/// 右侧控件的设置行
struct PrefRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title)
                if let subtitle {
                    Text(subtitle).font(Type.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Space.md)
            trailing()
        }
        .padding(.vertical, Space.xxs)
    }
}

/// 离散滑块：int 偏好绑定成 Slider 用的 Double，下方带刻度标签（与滑块右对齐）
struct TickSlider: View {
    @ObservedObject var prefs: Prefs
    let title: String
    var subtitle: String? = nil
    let keyPath: ReferenceWritableKeyPath<Prefs, Int>
    let labels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            PrefRow(title: title, subtitle: subtitle) {
                Slider(
                    value: Binding(
                        get: { Double(prefs[keyPath: keyPath]) },
                        set: { prefs[keyPath: keyPath] = Int($0) }
                    ),
                    in: 0...Double(labels.count - 1),
                    step: 1
                )
                .frame(width: Layout.controlFieldWidth)
            }
            HStack {
                ForEach(labels.indices, id: \.self) { i in
                    Text(labels[i]).font(Type.caption2).foregroundStyle(.secondary)
                    if i < labels.count - 1 { Spacer() }
                }
            }
            .frame(width: Layout.controlFieldWidth)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// 子设置行：左侧垂直引导线 + 缩进（从属设置样式）
struct SubRow<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: Space.sm) {
            Rectangle()
                .fill(Ink.borderSubtle)
                .frame(width: Stroke.regular)
                .padding(.vertical, Space.xs)
            content()
        }
        .padding(.leading, Space.xs)
    }
}

struct ModifierPicker: View {
    @ObservedObject var prefs: Prefs
    let title: String
    let keyPath: ReferenceWritableKeyPath<Prefs, Int>
    static let options = ["关", "⇧", "⌃", "⌥", "⌘", "自定义..."]

    var body: some View {
        PrefRow(title: title) {
            Picker("", selection: Binding(
                get: { prefs[keyPath: keyPath] },
                set: { prefs[keyPath: keyPath] = $0 }
            )) {
                ForEach(Self.options.indices, id: \.self) { Text(Self.options[$0]).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: Layout.pickerWide)
        }
    }
}
