import Combine
import SwiftUI
import UniformTypeIdentifiers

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
                PrefRow(title: "截取后立即编辑", subtitle: "开：截完直接进标注编辑；关：复制到剪贴板并在右下角弹出卡片（复制/存储/编辑/钉图）。取景时按 5 可临时切换") {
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
    @State private var hasControlKey = ChargeLimit.controlKeyAvailable()
    // 合盖助手（方案 B：本地特权 helper）
    @State private var lidInstalled = LidHelper.isInstalled()
    @State private var lidBusy = false
    @State private var lidMessage: String?
    @State private var lidSleepCurrent: Bool?
    @State private var lidOwnerAlive = false

    var body: some View {
        Form {
            Section(header: SectionTitle("AWAKE")) {
                PrefRow(title: "防休眠", subtitle: "开着时，Mac 不会自行进入睡眠。") {
                    Toggle("", isOn: $prefs.keepAwakeOn).labelsHidden()
                }
                .onChange(of: prefs.keepAwakeOn) { _, on in
                    KeepAwakeController.shared.setEnabled(on)
                }
                SubRow {
                    DurationSlider(prefs: prefs)
                }
                PrefRow(title: "屏幕保持常亮", subtitle: "显示器保持唤醒状态。") {
                    Toggle("", isOn: $prefs.keepDisplayOn).labelsHidden()
                }
                .onChange(of: prefs.keepDisplayOn) { _, on in
                    KeepAwakeController.shared.applyDisplay()
                }
                PrefRow(title: "电量不足时自动停", subtitle: "用电池且低于 10% 时结束，让睡眠保住电量。") {
                    Toggle("", isOn: $prefs.stopOnLowBattery).labelsHidden()
                }
                .onChange(of: prefs.stopOnLowBattery) { _, _ in
                    KeepAwakeController.shared.applyLowBattery()
                }
                PrefRow(title: "合盖后保持唤醒", subtitle: "合盖后系统仍保持唤醒。首次开启会安装「合盖助手」（需输入一次管理员密码），之后不再弹窗；Tango 退出、崩溃或重启后自动恢复系统原值。") {
                    Toggle("", isOn: Binding(get: { prefs.lidKeepAwake }, set: { on in setLidKeepAwake(on) }))
                        .labelsHidden()
                        .disabled(lidBusy)
                }
                SubRow {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        HStack(spacing: Space.sm) {
                            Circle()
                                .fill(lidInstalled ? Color.green : Ink.borderSubtle)
                                .frame(width: Icon.dotSm, height: Icon.dotSm)
                            Text(lidStatusText)
                                .font(Type.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: Space.sm)
                            if lidInstalled {
                                Button("卸载助手") { uninstallLidHelper() }.disabled(lidBusy)
                            } else {
                                Button("安装助手") { installLidHelper() }.disabled(lidBusy)
                            }
                        }
                        if let m = lidMessage {
                            Text(m)
                                .font(Type.caption)
                                .foregroundStyle(Ink.accentText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                SubRow {
                    PrefRow(title: "合盖后内建显示器保持点亮", subtitle: "未开放：等「合盖保持唤醒」实测通过后再单独验证（合盖时系统通常会被动熄灭内建屏）。") {
                        Toggle("", isOn: .constant(false)).disabled(true)
                    }
                }
                Text("仅在 Tango 运行期间有效，退出即恢复正常睡眠。")
                    .font(Type.caption)
                    .foregroundStyle(.secondary)
                if let err = awake.lastError {
                    Text(err).font(Type.caption).foregroundStyle(Ink.accentText)
                }
            }
            Section(header: SectionTitle("AUTOMATION")) {
                Text("列出的 App 运行时自动开启防休眠，App 退出后随之结束。多个 App 同时运行时，任一 App 开启的项目均生效。")
                    .font(Type.caption)
                    .foregroundStyle(.secondary)
                ForEach($prefs.automationItems) { $item in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack(spacing: Space.sm) {
                            Image(systemName: "app").foregroundStyle(Ink.accent)
                            Text(AwakeAutomation.displayName(for: item.bundleID))
                            Spacer()
                            Button {
                                prefs.automationItems.removeAll { $0.id == item.id }
                                AwakeAutomation.shared.refresh()
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                        HStack(spacing: Space.lg) {
                            Toggle("屏幕保持常亮", isOn: $item.display)
                                .font(Type.caption)
                                .toggleStyle(.switch)
                            Picker("时长", selection: $item.duration) {
                                ForEach(0..<Prefs.awakeDurationLabels.count, id: \.self) { i in
                                    Text(Prefs.awakeDurationLabels[i]).tag(i)
                                }
                            }
                            .labelsHidden()
                            .frame(width: Layout.pickerNarrow)
                        }
                    }
                    .padding(.vertical, Space.xxs)
                    .onChange(of: item.display) { _, _ in AwakeAutomation.shared.refresh() }
                    .onChange(of: item.duration) { _, _ in AwakeAutomation.shared.refresh() }
                }
                Button {
                    addAutomationApp()
                } label: {
                    Label("添加 App…", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Section(header: SectionTitle("BATTERY")) {
                PrefRow(title: "当前充电上限", subtitle: hasControlKey ? "读取 SMC BCLM 键" : "本机型没有 BCLM 键（Apple Silicon 充电控制键为 CHTE，需特权写入）") {
                    Text(chargeCurrent.map { "\($0)%" } ?? "读取失败/不支持")
                        .monospacedDigit()
                        .foregroundStyle(chargeCurrent == nil ? .secondary : .primary)
                }
                PrefRow(title: "设置充电上限", subtitle: "写入需要管理员权限（规划中）；仅对电池充电生效。") {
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
            hasControlKey = ChargeLimit.controlKeyAvailable()
            AwakeAutomation.shared.refresh()
            refreshLidStatus()
        }
    }

    // MARK: 合盖助手

    private var lidStatusText: String {
        if lidBusy { return "正在处理…（如弹出系统授权窗口，请输入管理员密码）" }
        if !lidInstalled { return "合盖助手未安装（打开上方开关或点「安装助手」）" }
        switch lidSleepCurrent {
        case .some(true):
            return (prefs.lidKeepAwake && lidOwnerAlive)
                ? "助手已安装 · 合盖保持唤醒生效中（SleepDisabled = 1）"
                : "助手已安装 · 当前 SleepDisabled = 1（由其他程序设置）"
        case .some(false):
            return "助手已安装 · 当前未接管（SleepDisabled = 0）"
        case .none:
            return "助手已安装 · 读取电源状态失败"
        }
    }

    private func refreshLidStatus() {
        let st = LidHelper.status()
        lidInstalled = st.installed
        lidSleepCurrent = st.currentSleepDisabled
        lidOwnerAlive = st.ownerAlive
    }

    private func installLidHelper() {
        guard !lidBusy else { return }
        lidBusy = true
        lidMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let err = LidHelper.install()
            DispatchQueue.main.async {
                lidBusy = false
                refreshLidStatus()
                lidMessage = err.map { "安装失败：\($0)" }
            }
        }
    }

    private func uninstallLidHelper() {
        guard !lidBusy else { return }
        lidBusy = true
        lidMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let err = LidHelper.uninstall()
            DispatchQueue.main.async {
                lidBusy = false
                if let err = err {
                    lidMessage = "卸载失败：\(err)"
                } else {
                    prefs.lidKeepAwake = false
                    lidMessage = "助手已卸载，SleepDisabled 已恢复系统原值"
                }
                refreshLidStatus()
            }
        }
    }

    private func setLidKeepAwake(_ on: Bool) {
        guard !lidBusy else { return }
        lidBusy = true
        lidMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var err: String?
            if on {
                if !LidHelper.isInstalled() { err = LidHelper.install() }
                if err == nil { err = LidHelper.setLidAwake(true) }
            } else {
                err = LidHelper.setLidAwake(false)
            }
            DispatchQueue.main.async {
                lidBusy = false
                if let err = err {
                    lidMessage = "\(on ? "开启" : "关闭")失败：\(err)"
                } else {
                    prefs.lidKeepAwake = on
                    lidMessage = on
                        ? "已开启：现在可以合盖测试（系统不会睡眠；内建屏会被系统熄灭，外接屏/后台任务不受影响）"
                        : nil
                }
                refreshLidStatus()
            }
        }
    }

    private func addAutomationApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        if panel.runModal() == .OK, let url = panel.url {
            let id = Bundle(url: url)?.bundleIdentifier ?? url.deletingPathExtension().lastPathComponent
            if !prefs.automationItems.contains(where: { $0.bundleID == id }) {
                prefs.automationItems.append(AutomationItem(bundleID: id))
            }
            AwakeAutomation.shared.refresh()
        }
    }

    private func applyChargeLimit() {
        do {
            try ChargeLimit.set(Int(chargeLimit))
            chargeCurrent = ChargeLimit.readCurrent() ?? Int(chargeLimit)
            chargeMsg = "已写入 \(Int(chargeLimit))%"
        } catch {
            chargeMsg = "写入被拒绝：该机型需要管理员权限（规划中）。"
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
                PrefRow(title: "开机自启", subtitle: "登录后自动运行 Tango。") {
                    Toggle("", isOn: $prefs.launchAtLogin).labelsHidden()
                }
                .onChange(of: prefs.launchAtLogin) { _, on in
                    do {
                        try LoginItem.set(on)
                    } catch {
                        prefs.launchAtLogin.toggle()
                    }
                }
                PrefRow(title: "显示图标", subtitle: "哪里会显示软件图标。") {
                    IconModePicker(mode: $prefs.iconMode)
                }
                .onChange(of: prefs.iconMode) { _, mode in
                    NSApplication.shared.setActivationPolicy(mode == 0 ? .regular : .accessory)
                }
                PrefRow(title: "界面音效", subtitle: "操作控件时的轻微提示音。") {
                    SoundKnob(value: $prefs.uiSound)
                }
            }
            Section(header: SectionTitle("UPDATE")) {
                PrefRow(title: "自动检查更新") {
                    Toggle("", isOn: $prefs.autoUpdate).labelsHidden()
                }
                TickSlider(prefs: prefs, title: "有新版本时",
                           subtitle: "尚未接入自动更新，当前仅保存偏好。",
                           keyPath: \.updatePolicy, labels: ["自动更新", "弹窗提醒", "手动更新"])
                LabeledContent("版本") { Text("Tango \(AppVersion.display)") }
            }
            Section(header: SectionTitle("POWER")) {
                PrefRow(title: "退出 Tango", subtitle: "拔出拨杆退出应用。") {
                    ExitLever()
                }
            }
        }
        .formStyle(.grouped)
    }
}
