import Combine
import SwiftUI

// 范围收敛后的四个模式：截屏 / 电源 / Dock / 通用

// MARK: - 截屏

struct ScreenshotTab: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var hotkey = HotkeyCenter.shared
    @State private var screenGranted = ScreenPermission.granted

    var body: some View {
        Form {
            Section(header: SectionTitle("CAPTURE")) {
                PrefRow(title: "屏幕录制权限", subtitle: screenGranted ? "已授权" : "未授权：在系统设置勾选后需重启 Tango 生效") {
                    HStack(spacing: Space.sm) {
                        Circle()
                            .fill(screenGranted ? Color.green : Ink.accent)
                            .frame(width: Icon.dotMd, height: Icon.dotMd)
                        Button("系统设置") { ScreenPermission.openSettings() }
                        if !screenGranted {
                            Button("重启 Tango") { Relaunch.now() }
                        }
                    }
                }
                PrefRow(title: "截屏") {
                    Toggle("", isOn: $prefs.screenshotEnabled).labelsHidden()
                }
                .onChange(of: prefs.screenshotEnabled) { _, on in
                    HotkeyCenter.shared.update(combo: prefs.screenshotKey, enabled: on)
                }
                PrefRow(title: "快捷键", subtitle: "支持 ⌘⌥⌃⇧ + 字母/数字/F1-F12，修改后立即生效") {
                    TextField("", text: $prefs.screenshotKey)
                        .frame(width: Layout.controlFieldNarrow)
                        .multilineTextAlignment(.center)
                }
                .onChange(of: prefs.screenshotKey) { _, key in
                    HotkeyCenter.shared.update(combo: key, enabled: prefs.screenshotEnabled)
                }
                if hotkey.registerFailed {
                    Text("该快捷键不可用，可能与其他软件冲突。")
                        .font(Type.caption)
                        .foregroundStyle(Ink.accentText)
                }
                PrefRow(title: "立即截取", subtitle: "随时手动触发一次区域截图") {
                    Button("开始截取") {
                        ScreenshotCoordinator.shared.startRegionCapture()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Ink.accent)
                }
                PrefRow(title: "截取后立即编辑") {
                    Toggle("", isOn: $prefs.editAfterShot).labelsHidden()
                }
                PrefRow(title: "存储位置") {
                    HStack {
                        Image(systemName: "folder")
                        Text((prefs.saveFolder as NSString).lastPathComponent)
                        Button("选择...") { chooseFolder() }
                    }
                }
            }
            Section(header: SectionTitle("钉图关闭动画")) {
                PrefRow(title: "钉图关闭动画") {
                    Picker("", selection: $prefs.pinCloseAnim) {
                        Text("灰尘消散").tag(0)
                        Text("碎纸机").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: Layout.pickerMedium)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            screenGranted = ScreenPermission.granted
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: prefs.saveFolder)
        if panel.runModal() == .OK, let url = panel.url {
            prefs.saveFolder = url.path
        }
    }
}

// MARK: - 电源（AWAKE + 充电上限）

struct PowerTab: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var awake = KeepAwakeController.shared
    @State private var chargeLimit: Double = 80
    @State private var chargeCurrent: Int?
    @State private var chargeMsg: String?

    var body: some View {
        Form {
            Section(header: SectionTitle("AWAKE")) {
                PrefRow(title: "防休眠") {
                    Toggle("", isOn: $prefs.keepAwakeOn).labelsHidden()
                }
                .onChange(of: prefs.keepAwakeOn) { _, on in
                    KeepAwakeController.shared.setEnabled(on)
                }
                TickSlider(prefs: prefs, title: "时长", keyPath: \.awakeDuration,
                           labels: Prefs.awakeDurationLabels)
                    .onChange(of: prefs.awakeDuration) { _, _ in
                        KeepAwakeController.shared.applyDuration()
                    }
                PrefRow(title: "屏幕保持常亮") {
                    Toggle("", isOn: $prefs.keepDisplayOn).labelsHidden()
                }
                .onChange(of: prefs.keepDisplayOn) { _, on in
                    KeepAwakeController.shared.applyDisplay()
                }
                PrefRow(title: "电量不足时自动停", subtitle: "电池供电且电量低于 10% 时自动结束防休眠") {
                    Toggle("", isOn: $prefs.stopOnLowBattery).labelsHidden()
                }
                .onChange(of: prefs.stopOnLowBattery) { _, _ in
                    KeepAwakeController.shared.applyLowBattery()
                }
                PrefRow(title: "合盖后保持唤醒", subtitle: "需要合盖助手（规划中）") {
                    Toggle("", isOn: .constant(false)).disabled(true)
                }
                PrefRow(title: "合盖后内建显示器保持点亮", subtitle: "需要合盖助手（规划中）") {
                    Toggle("", isOn: .constant(false)).disabled(true)
                }
                if awake.isOn {
                    LabeledContent("剩余时间") {
                        Text(awake.remaining > 0
                             ? "\(Int(awake.remaining) / 60) 分 \(Int(awake.remaining) % 60) 秒"
                             : "不限时")
                    }
                }
                if let err = awake.lastError {
                    Text(err).foregroundStyle(.red)
                }
            }
            Section(header: SectionTitle("BATTERY")) {
                PrefRow(title: "当前充电上限", subtitle: "读取 SMC BCLM 键") {
                    Text(chargeCurrent.map { "\($0)%" } ?? "读取失败/不支持")
                        .monospacedDigit()
                        .foregroundStyle(chargeCurrent == nil ? .secondary : .primary)
                }
                PrefRow(title: "设置充电上限", subtitle: "写入在部分机型需要特权通道（规划中）；仅对电池充电生效。") {
                    HStack {
                        Slider(value: $chargeLimit, in: 50...100, step: 5).frame(width: Layout.sliderNarrow)
                        Text("\(Int(chargeLimit))%").monospacedDigit().frame(width: Layout.numberField)
                        Button("应用") { applyChargeLimit() }
                    }
                }
                if let chargeMsg {
                    Text(chargeMsg).font(Type.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            chargeCurrent = ChargeLimit.readCurrent()
            if let cur = chargeCurrent { chargeLimit = Double(cur) }
        }
    }

    private func applyChargeLimit() {
        do {
            try ChargeLimit.set(Int(chargeLimit))
            chargeCurrent = ChargeLimit.readCurrent() ?? Int(chargeLimit)
            chargeMsg = "已写入 \(Int(chargeLimit))%"
        } catch {
            chargeMsg = "写入被拒绝：该机型需要特权通道（规划中）。"
        }
    }
}

// MARK: - Dock（REVEAL）

struct DockTab: View {
    @ObservedObject var prefs = Prefs.shared

    var body: some View {
        Form {
            Section(header: SectionTitle("REVEAL")) {
                TickSlider(prefs: prefs, title: "唤出延迟", keyPath: \.revealDelay,
                            labels: ["立即", "快", "系统默认", "慢", "最慢"])
                    .onChange(of: prefs.revealDelay) { _, _ in DockTweaks.applyReveal(delayIndex: prefs.revealDelay, animIndex: prefs.slideAnim) }
                TickSlider(prefs: prefs, title: "滑出动画", keyPath: \.slideAnim,
                            labels: ["立即", "快", "系统默认", "慢", "最慢"])
                    .onChange(of: prefs.slideAnim) { _, _ in DockTweaks.applyReveal(delayIndex: prefs.revealDelay, animIndex: prefs.slideAnim) }
                PrefRow(title: "恢复默认", subtitle: "唤出延迟/滑出动画写入系统 Dock 偏好（需 Dock 开启自动隐藏），影响全局。") {
                    Button("重置") {
                        prefs.revealDelay = 2
                        prefs.slideAnim = 2
                        DockTweaks.resetReveal()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 通用

struct GeneralTab: View {
    @ObservedObject var prefs = Prefs.shared

    var body: some View {
        Form {
            Section(header: SectionTitle("APP")) {
                PrefRow(title: "开机自启") {
                    Toggle("", isOn: $prefs.launchAtLogin).labelsHidden()
                }
                .onChange(of: prefs.launchAtLogin) { _, on in
                    do {
                        try LoginItem.set(on)
                    } catch {
                        prefs.launchAtLogin.toggle()
                    }
                }
                PrefRow(title: "显示图标") {
                    Picker("", selection: $prefs.iconMode) {
                        Text("Dock").tag(0)
                        Text("菜单栏").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: Layout.pickerNarrow)
                }
                .onChange(of: prefs.iconMode) { _, mode in
                    NSApplication.shared.setActivationPolicy(mode == 0 ? .regular : .accessory)
                }
                PrefRow(title: "界面音效") {
                    HStack(spacing: Space.xs) {
                        Text("\(prefs.uiSound)").monospacedDigit().frame(width: Space.lg)
                        Stepper("", value: $prefs.uiSound, in: 0...2).labelsHidden()
                    }
                }
            }
            Section(header: SectionTitle("UPDATE")) {
                PrefRow(title: "自动检查更新") {
                    Toggle("", isOn: $prefs.autoUpdate).labelsHidden()
                }
                LabeledContent("版本") { Text("Tango \(AppVersion.display)") }
            }
        }
        .formStyle(.grouped)
    }
}
