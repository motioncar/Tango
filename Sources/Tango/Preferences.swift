import Combine
import Foundation

/// 防休眠自动化的单个 App 配置
struct AutomationItem: Codable, Identifiable, Equatable {
    var bundleID: String
    var display: Bool = true    // 该 App 运行时是否保持屏幕常亮
    var duration: Int = 8       // Prefs.awakeDurationLabels 下标
    var id: String { bundleID }
}

/// 全局偏好：UserDefaults 持久化，UI 与功能模块都绑定这里
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d: UserDefaults

    // 窗口
    @Published var shakeFocus: Bool { didSet { d.set(shakeFocus, forKey: "window.shakeFocus") } }
    @Published var cmdTabPreview: Bool { didSet { d.set(cmdTabPreview, forKey: "window.cmdTabPreview") } }
    @Published var missionControlClose: Bool { didSet { d.set(missionControlClose, forKey: "window.missionControlClose") } }
    @Published var hoverThumbnailTopLeft: Bool { didSet { d.set(hoverThumbnailTopLeft, forKey: "window.hoverThumbnailTopLeft") } }
    @Published var hideAllWindowsHotkey: Bool { didSet { d.set(hideAllWindowsHotkey, forKey: "window.hideHotkeyEnabled") } }
    @Published var hideAllWindowsKey: String { didSet { d.set(hideAllWindowsKey, forKey: "window.hideHotkey") } }
    @Published var hideAgainSeconds: Double { didSet { d.set(hideAgainSeconds, forKey: "window.hideAgainSeconds") } }

    // Dock
    @Published var dockClickMinimize: Bool { didSet { d.set(dockClickMinimize, forKey: "dock.clickMinimize") } }
    @Published var dockWindowPreview: Bool { didSet { d.set(dockWindowPreview, forKey: "dock.windowPreview") } }
    @Published var showWindowlessApps: Bool { didSet { d.set(showWindowlessApps, forKey: "dock.showWindowlessApps") } }
    @Published var revealDelay: Int { didSet { d.set(revealDelay, forKey: "dock.revealDelay") } }
    @Published var slideAnim: Int { didSet { d.set(slideAnim, forKey: "dock.slideAnim") } }

    // 滚动
    @Published var smoothScroll: Bool { didSet { d.set(smoothScroll, forKey: "scroll.smooth") } }
    @Published var scrollSpeed: Double { didSet { d.set(scrollSpeed, forKey: "scroll.speed") } }
    @Published var reverseScroll: Bool { didSet { d.set(reverseScroll, forKey: "scroll.reverse") } }
    @Published var horizontalModifier: Int { didSet { d.set(horizontalModifier, forKey: "scroll.hModifier") } }
    @Published var preciseModifier: Int { didSet { d.set(preciseModifier, forKey: "scroll.pModifier") } }

    // 截屏
    @Published var screenshotEnabled: Bool { didSet { d.set(screenshotEnabled, forKey: "shot.enabled") } }
    @Published var screenshotKey: String { didSet { d.set(screenshotKey, forKey: "shot.hotkey") } }
    @Published var editAfterShot: Bool { didSet { d.set(editAfterShot, forKey: "shot.editAfter") } }
    @Published var saveFolder: String { didSet { d.set(saveFolder, forKey: "shot.saveFolder") } }
    @Published var pinCloseAnim: Int { didSet { d.set(pinCloseAnim, forKey: "shot.pinCloseAnim") } }

    // 电源 / AWAKE
    @Published var keepAwakeOn: Bool { didSet { d.set(keepAwakeOn, forKey: "awake.on") } }
    @Published var awakeDuration: Int { didSet { d.set(awakeDuration, forKey: "awake.duration") } } // 0关 1=2h 2=4h 3=8h 4=∞
    @Published var keepDisplayOn: Bool { didSet { d.set(keepDisplayOn, forKey: "awake.display") } }
    @Published var stopOnLowBattery: Bool { didSet { d.set(stopOnLowBattery, forKey: "awake.stopLowBattery") } }
    @Published var lidKeepAwake: Bool { didSet { d.set(lidKeepAwake, forKey: "awake.lid") } }
    @Published var lidKeepDisplay: Bool { didSet { d.set(lidKeepDisplay, forKey: "awake.lidDisplay") } }
    @Published var automationItems: [AutomationItem] {
        didSet {
            if let data = try? JSONEncoder().encode(automationItems) { d.set(data, forKey: "awake.automationItems") }
        }
    }

    // 通用
    @Published var language: Int { didSet { d.set(language, forKey: "app.language") } }
    @Published var launchAtLogin: Bool { didSet { d.set(launchAtLogin, forKey: "app.launchAtLogin") } }
    @Published var iconMode: Int { didSet { d.set(iconMode, forKey: "app.iconMode") } } // 0=Dock 1=菜单栏
    @Published var previewAnim: Bool { didSet { d.set(previewAnim, forKey: "app.previewAnim") } }
    @Published var uiSound: Int { didSet { d.set(uiSound, forKey: "app.uiSound") } }
    @Published var autoUpdate: Bool { didSet { d.set(autoUpdate, forKey: "app.autoUpdate") } }
    @Published var updatePolicy: Int { didSet { d.set(updatePolicy, forKey: "app.updatePolicy") } } // 0 自动 1 弹窗 2 手动

    init(defaults: UserDefaults = .standard) {
        d = defaults
        d.register(defaults: [
            "window.shakeFocus": true, "window.cmdTabPreview": true,
            "window.missionControlClose": true, "window.hoverThumbnailTopLeft": true,
            "window.hideHotkeyEnabled": true, "window.hideHotkey": "^⌥H",
            "window.hideAgainSeconds": 2.0,
            "dock.clickMinimize": true, "dock.windowPreview": true,
            "dock.showWindowlessApps": true, "dock.revealDelay": 2, "dock.slideAnim": 2,
            "scroll.smooth": false, "scroll.speed": 1.0, "scroll.reverse": false,
            "scroll.hModifier": 1, "scroll.pModifier": 3,
            "shot.enabled": true, "shot.hotkey": "⇧⌘S", "shot.editAfter": true,
            "shot.saveFolder": NSHomeDirectory() + "/Desktop", "shot.pinCloseAnim": 0,
            "awake.on": false, "awake.duration": 8, "awake.display": true,
            "awake.stopLowBattery": false, "awake.lid": false, "awake.lidDisplay": false,
            "app.language": 0, "app.launchAtLogin": true, "app.iconMode": 1,
            "app.previewAnim": true, "app.uiSound": 2, "app.autoUpdate": true,
            "app.updatePolicy": 0,
        ])
        // 窗口
        shakeFocus = d.bool(forKey: "window.shakeFocus")
        cmdTabPreview = d.bool(forKey: "window.cmdTabPreview")
        missionControlClose = d.bool(forKey: "window.missionControlClose")
        hoverThumbnailTopLeft = d.bool(forKey: "window.hoverThumbnailTopLeft")
        hideAllWindowsHotkey = d.bool(forKey: "window.hideHotkeyEnabled")
        hideAllWindowsKey = d.string(forKey: "window.hideHotkey") ?? "^⌥H"
        hideAgainSeconds = d.double(forKey: "window.hideAgainSeconds")
        // Dock
        dockClickMinimize = d.bool(forKey: "dock.clickMinimize")
        dockWindowPreview = d.bool(forKey: "dock.windowPreview")
        showWindowlessApps = d.bool(forKey: "dock.showWindowlessApps")
        revealDelay = d.integer(forKey: "dock.revealDelay")
        slideAnim = d.integer(forKey: "dock.slideAnim")
        // 滚动
        smoothScroll = d.bool(forKey: "scroll.smooth")
        scrollSpeed = d.double(forKey: "scroll.speed")
        reverseScroll = d.bool(forKey: "scroll.reverse")
        horizontalModifier = d.integer(forKey: "scroll.hModifier")
        preciseModifier = d.integer(forKey: "scroll.pModifier")
        // 截屏
        screenshotEnabled = d.bool(forKey: "shot.enabled")
        screenshotKey = d.string(forKey: "shot.hotkey") ?? "⇧⌘S"
        editAfterShot = d.bool(forKey: "shot.editAfter")
        saveFolder = d.string(forKey: "shot.saveFolder") ?? NSHomeDirectory() + "/Desktop"
        pinCloseAnim = d.integer(forKey: "shot.pinCloseAnim")
        // 电源
        keepAwakeOn = d.bool(forKey: "awake.on")
        awakeDuration = d.integer(forKey: "awake.duration")
        keepDisplayOn = d.bool(forKey: "awake.display")
        stopOnLowBattery = d.bool(forKey: "awake.stopLowBattery")
        lidKeepAwake = d.bool(forKey: "awake.lid")
        lidKeepDisplay = d.bool(forKey: "awake.lidDisplay")
        if let data = d.data(forKey: "awake.automationItems"),
           let items = try? JSONDecoder().decode([AutomationItem].self, from: data) {
            automationItems = items
        } else {
            // 旧版只存了 bundle id 数组，迁移成默认配置
            automationItems = (d.stringArray(forKey: "awake.automationApps") ?? []).map { AutomationItem(bundleID: $0) }
        }
        // 通用
        language = d.integer(forKey: "app.language")
        launchAtLogin = d.bool(forKey: "app.launchAtLogin")
        iconMode = d.integer(forKey: "app.iconMode")
        previewAnim = d.bool(forKey: "app.previewAnim")
        uiSound = d.integer(forKey: "app.uiSound")
        autoUpdate = d.bool(forKey: "app.autoUpdate")
        updatePolicy = d.integer(forKey: "app.updatePolicy")
    }

    // MARK: - 防休眠时长档位（滑块刻度 0/2h/4h/8h/∞）

    static let awakeDurationLabels = ["关", "5 分钟", "15 分钟", "30 分钟", "1 小时", "2 小时", "4 小时", "8 小时", "∞"]
    static let awakeDurationSeconds: [TimeInterval?] = [nil, 300, 900, 1800, 3600, 7200, 14400, 28800, nil]
    static let awakeDefaultDurationIndex = 8 // 默认 ∞
}
