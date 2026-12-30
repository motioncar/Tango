import Combine
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

/// 用 IOPMAssertion 阻止系统空闲休眠；时长档位与 Prefs.awakeDuration 对齐（0=关,1=2h,2=4h,3=8h,4=∞）
final class KeepAwakeController: ObservableObject {
    static let shared = KeepAwakeController()

    @Published private(set) var isOn = false
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var lastError: String?

    private var sysAssertion: IOPMAssertionID = 0
    private var dispAssertion: IOPMAssertionID = 0
    private var endAt: Date?
    private var ticker: Timer?
    private var batteryTimer: Timer?

    init() {
        if ProcessInfo.processInfo.environment["TANGO_AUTOSTART"] == "1" {
            setEnabled(true)
        } else if Prefs.shared.keepAwakeOn {
            // 上次退出时防休眠是开的：启动后恢复运行，避免"开关显示开、断言却没生效"
            start()
        }
    }

    // MARK: - 对外控制（由 UI 在 onChange 里调用）

    func setEnabled(_ on: Bool) {
        let prefs = Prefs.shared
        if on, prefs.awakeDuration == 0 { prefs.awakeDuration = Prefs.awakeDefaultDurationIndex }
        if prefs.keepAwakeOn != on { prefs.keepAwakeOn = on }
        SoundCenter.play(on ? .toggleOn : .toggleOff)
        on ? start() : stop()
    }

    /// 时长档位变化（正在运行则按新档位重启计时）
    func applyDuration() {
        if isOn { restart() }
    }

    /// 屏幕常亮断言变化
    func applyDisplay() {
        if isOn { updateDisplay(Prefs.shared.keepDisplayOn) }
    }

    /// 低电量自动停开关变化：运行中也要立即生效（之前只在 start() 时创建定时器）
    func applyLowBattery() {
        batteryTimer?.invalidate()
        batteryTimer = nil
        guard isOn, Prefs.shared.stopOnLowBattery else { return }
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.checkBattery()
        }
        checkBattery()
    }

    // MARK: - 内部实现

    private func restart() {
        stop()
        start()
    }

    private func start() {
        let prefs = Prefs.shared
        guard prefs.awakeDuration > 0 else {
            if prefs.keepAwakeOn { prefs.keepAwakeOn = false }
            return
        }
        stopAssertions()
        lastError = nil

        var id: IOPMAssertionID = 0
        let r = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Tango Keep Awake" as CFString,
            &id
        )
        guard r == kIOReturnSuccess else {
            lastError = "IOPMAssertionCreateWithName failed: \(r)"
            return
        }
        sysAssertion = id
        if prefs.keepDisplayOn { createDisplayAssertion() }
        isOn = true

        if let seconds = Prefs.awakeDurationSeconds[prefs.awakeDuration] {
            endAt = Date().addingTimeInterval(seconds)
            remaining = seconds
            ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.tick()
            }
        } else {
            endAt = nil
            remaining = 0
        }

        if prefs.stopOnLowBattery {
            batteryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                self?.checkBattery()
            }
        }
    }

    private func stop() {
        stopAssertions()
        ticker?.invalidate(); ticker = nil
        batteryTimer?.invalidate(); batteryTimer = nil
        endAt = nil
        remaining = 0
        isOn = false
    }

    private func stopAssertions() {
        if sysAssertion != 0 { IOPMAssertionRelease(sysAssertion); sysAssertion = 0 }
        if dispAssertion != 0 { IOPMAssertionRelease(dispAssertion); dispAssertion = 0 }
    }

    private func createDisplayAssertion() {
        var id: IOPMAssertionID = 0
        let r = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Tango Keep Awake (Display)" as CFString,
            &id
        )
        if r == kIOReturnSuccess { dispAssertion = id }
    }

    private func updateDisplay(_ on: Bool) {
        if on, dispAssertion == 0 { createDisplayAssertion() }
        if !on, dispAssertion != 0 {
            IOPMAssertionRelease(dispAssertion)
            dispAssertion = 0
        }
    }

    private func tick() {
        guard let endAt else { return }
        remaining = endAt.timeIntervalSinceNow
        if remaining <= 0 {
            Prefs.shared.keepAwakeOn = false
            stop()
        }
    }

    // MARK: - 电量

    /// 当前是否为「电池供电且电量低于 10%」
    private func batteryIsLow() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFString] else { return false }
        for src in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, src)?.takeRetainedValue() as? [String: Any] else { continue }
            let state = desc[kIOPSPowerSourceStateKey as String] as? String ?? ""
            if state == (kIOPSACPowerValue as String) { return false }
            if state == (kIOPSBatteryPowerValue as String) {
                let cur = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 100
                let max = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
                guard max > 0 else { continue }
                return Double(cur) / Double(max) < 0.1
            }
        }
        return false
    }

    private func checkBattery() {
        if isOn, batteryIsLow() {
            lastError = "电量不足，已自动停止防休眠"
            Prefs.shared.keepAwakeOn = false
            stop()
        }
    }

    deinit {
        stopAssertions()
    }
}
