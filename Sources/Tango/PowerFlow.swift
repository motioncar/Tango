import Foundation
import IOKit

/// 外接 USB 设备（USB-C 口供电/连接的设备；仅名称与速度可靠，功率暂不可得）
struct ExternalDevice: Equatable {
    let name: String
    let speed: String?
}

enum USBDevices {
    static func list() -> [ExternalDevice] {
        var out: [ExternalDevice] = []
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var service = IOIteratorNext(iter)
        while service != 0 {
            defer { IOObjectRelease(service); service = IOIteratorNext(iter) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let d = propsRef?.takeRetainedValue() as? [String: Any] else { continue }
            let name = (d["USB Product Name"] as? String) ?? ""
            guard !name.isEmpty, !name.lowercased().contains("hub") else { continue }
            let speedCode = (d["Device Speed"] as? NSNumber)?.intValue ?? -1
            let speed: String?
            switch speedCode {
            case 0: speed = "1.5 Mbps"
            case 1: speed = "12 Mbps"
            case 2: speed = "480 Mbps"
            case 3: speed = "5 Gbps"
            case 4: speed = "10 Gbps"
            case 5: speed = "20 Gbps"
            default: speed = nil
            }
            out.append(ExternalDevice(name: name, speed: speed))
        }
        return out
    }
}

/// 一次电源遥测快照（数据全部来自 IORegistry 的 AppleSmartBattery，无需特权）
struct PowerReading: Equatable {
    var available = false
    var onAC = false
    var isCharging = false
    var fullyCharged = false
    var percent: Int?

    /// 适配器进入系统的功率（W），仅插电时有值
    var inputWatts: Double?
    /// 系统负载功率（W）
    var systemWatts: Double?
    /// 电池功率（W）：正 = 充入电池，负 = 电池放电
    var batteryWatts: Double?

    var batteryVolts: Double?
    var batteryAmps: Double?

    var adapterWatts: Int?
    var adapterVolts: Double?   // V
    var adapterAmps: Double?    // A
    var pdStageCount: Int?
    var adapterStages: [String] = []   // 如 ["5V/3A", "9V/3A", …]

    var cycleCount: Int?
    var maxCapacityPercent: Int?   // 电量百分比（BMS MaxCapacity）
    var designCapacity: Int?       // mAh
    var rawMaxCapacity: Int?       // mAh（AppleRawMaxCapacity）
    var temperatureC: Double?
    var externalDevices: [ExternalDevice] = []

    /// 健康度：AppleRawMaxCapacity / DesignCapacity
    var healthPercent: Int? {
        guard let raw = rawMaxCapacity, let design = designCapacity, design > 0 else { return nil }
        return Int((Double(raw) / Double(design) * 100).rounded())
    }
}

enum PowerReader {
    static func read() -> PowerReading {
        var r = PowerReading()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return r }
        defer { IOObjectRelease(service) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = propsRef?.takeRetainedValue() as? [String: Any] else { return r }

        r.available = true
        r.onAC = boolValue(d["ExternalConnected"])
        r.isCharging = boolValue(d["IsCharging"])
        r.fullyCharged = boolValue(d["FullyCharged"])
        r.percent = intValue(d["CurrentCapacity"])

        // 功率遥测（单位 mW）
        if let t = d["PowerTelemetryData"] as? [String: Any] {
            if let v = intValue(t["SystemPowerIn"]) { r.inputWatts = Double(v) / 1000 }
            if let v = intValue(t["SystemLoad"]) { r.systemWatts = Double(v) / 1000 }
            if let v = intValue(t["BatteryPower"]) { r.batteryWatts = Double(v) / 1000 }
        }

        // 电池本体
        if let mv = intValue(d["Voltage"]) { r.batteryVolts = Double(mv) / 1000 }
        if let ma = intValue(d["InstantAmperage"]) { r.batteryAmps = Double(ma) / 1000 }
        r.cycleCount = intValue(d["CycleCount"])
        r.maxCapacityPercent = intValue(d["MaxCapacity"])
        r.designCapacity = intValue(d["DesignCapacity"])
        r.rawMaxCapacity = intValue(d["AppleRawMaxCapacity"])
        if let t = intValue(d["Temperature"]) { r.temperatureC = Double(t) / 100 }

        r.externalDevices = USBDevices.list()

        // 适配器（含 PD 档位）
        if let ad = d["AdapterDetails"] as? [String: Any] {
            r.adapterWatts = intValue(ad["Watts"])
            if let mv = intValue(ad["AdapterVoltage"]) { r.adapterVolts = Double(mv) / 1000 }
            if let ma = intValue(ad["Current"]) { r.adapterAmps = Double(ma) / 1000 }
            if let menu = ad["UsbHvcMenu"] as? [[String: Any]] {
                r.pdStageCount = menu.count
                r.adapterStages = menu.compactMap { m in
                    guard let mv = intValue(m["MaxVoltage"]), let ma = intValue(m["MaxCurrent"]) else { return nil }
                    return "\(mv / 1000)V/\(String(format: "%g", Double(ma) / 1000))A"
                }
            }
        }
        return r
    }

    private static func boolValue(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "Yes" }
        return false
    }

    private static func intValue(_ v: Any?) -> Int? {
        if let n = v as? NSNumber { return n.intValue }
        if let i = v as? Int { return i }
        return nil
    }
}

/// 实时电源遥测（1.5 秒刷新一次）
final class PowerFlow: ObservableObject {
    static let shared = PowerFlow()
    @Published private(set) var reading = PowerReading()
    private var timer: Timer?

    private init() {
        refresh()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        let r = PowerReader.read()
        if r != reading { reading = r }
    }
}
