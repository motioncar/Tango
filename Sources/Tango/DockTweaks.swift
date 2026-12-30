import Foundation

/// Dock REVEAL：写入系统 Dock 偏好（autohide-delay / autohide-time-modifier）并重启 Dock。
/// 仅在 Dock 开启自动隐藏时生效；影响是全局的（会改写系统 Dock 偏好）。
enum DockTweaks {
    /// 五档刻度（立即/快/系统默认/慢/最慢）→ 秒
    static let delayValues: [Double] = [0, 0.25, 0.5, 1, 2]
    static let animValues: [Double] = [0, 0.25, 0.5, 1, 2]

    static func applyReveal(delayIndex: Int, animIndex: Int) {
        guard delayValues.indices.contains(delayIndex), animValues.indices.contains(animIndex) else { return }
        guard let dock = UserDefaults(suiteName: "com.apple.dock") else { return }
        dock.set(delayValues[delayIndex], forKey: "autohide-delay")
        dock.set(animValues[animIndex], forKey: "autohide-time-modifier")
        restartDock()
    }

    static func resetReveal() {
        guard let dock = UserDefaults(suiteName: "com.apple.dock") else { return }
        dock.removeObject(forKey: "autohide-delay")
        dock.removeObject(forKey: "autohide-time-modifier")
        restartDock()
    }

    private static func restartDock() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        p.arguments = ["Dock"]
        try? p.run()
    }
}
