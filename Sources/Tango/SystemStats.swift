import Combine
import Darwin
import Foundation

/// 芯片/系统占用采样（CPU、内存、swap、热状态）—— 无需特权
final class SystemStats: ObservableObject {
    static let shared = SystemStats()
    @Published private(set) var cpuPercent: Double = 0
    @Published private(set) var memoryUsedGB: Double = 0
    @Published private(set) var memoryTotalGB: Double = 0
    @Published private(set) var swapUsedGB: Double = 0

    var thermalStateText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "正常"
        case .fair: return "偏热"
        case .serious: return "热"
        case .critical: return "过热"
        @unknown default: return "未知"
        }
    }

    private var prevBusy: Double = 0
    private var prevTotal: Double = 0
    private var timer: Timer?

    private init() {
        refresh()
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        sampleCPU()
        sampleMemory()
        sampleSwap()
    }

    private func sampleCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return }
        let user = Double(info.cpu_ticks.0)
        let system = Double(info.cpu_ticks.1)
        let idle = Double(info.cpu_ticks.2)
        let nice = Double(info.cpu_ticks.3)
        let total = user + system + idle + nice
        let busy = user + system + nice
        if prevTotal > 0, total > prevTotal {
            cpuPercent = max(0, min(100, (busy - prevBusy) / (total - prevTotal) * 100))
        }
        prevTotal = total
        prevBusy = busy
    }

    private func sampleMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return }
        let page = Double(vm_kernel_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
        memoryUsedGB = used / 1_073_741_824
        memoryTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    }

    private func sampleSwap() {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 {
            swapUsedGB = Double(usage.xsu_used) / 1_073_741_824
        }
    }
}
