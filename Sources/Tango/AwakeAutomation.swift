import AppKit
import Combine

/// 防休眠自动化：列表里的 App 在运行时自动开启防休眠；它们全部退出后自动结束
final class AwakeAutomation: ObservableObject {
    static let shared = AwakeAutomation()
    @Published private(set) var runningCount = 0
    private var observers: [NSObjectProtocol] = []
    private var autoEngaged = false

    private init() {
        refresh()
        let nc = NSWorkspace.shared.notificationCenter
        observers.append(nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                        object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        observers.append(nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                        object: nil, queue: .main) { [weak self] _ in self?.refresh() })
    }

    /// 列表里当前正在运行的 App
    var runningApps: Set<String> {
        let listed = Set(Prefs.shared.automationApps)
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        return listed.intersection(running)
    }

    func refresh() {
        runningCount = runningApps.count
        let awake = KeepAwakeController.shared
        if runningCount > 0 {
            if !awake.isOn {
                autoEngaged = true
                awake.setEnabled(true)
            }
        } else if autoEngaged {
            autoEngaged = false
            if awake.isOn { awake.setEnabled(false) }
        }
    }

    static func displayName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let bundle = Bundle(url: url) {
            if let n = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String { return n }
            if let n = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String { return n }
        }
        return bundleID
    }
}
