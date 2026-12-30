import AppKit
import CoreGraphics

/// 屏幕录制权限：查询 / 引导授予 / 重置 / 重启生效
enum ScreenPermission {
    static var granted: Bool { CGPreflightScreenCaptureAccess() }

    /// 触发系统授权弹窗（首次使用）
    static func request() { _ = CGRequestScreenCaptureAccess() }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 清理本 App 旧的屏幕录制授权记录（签名变化后残留的“开关显示已开但不生效”）
    static func reset() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        p.arguments = ["reset", "ScreenCapture", Bundle.main.bundleIdentifier ?? "app.tango.Tango"]
        try? p.run()
        p.waitUntilExit()
    }
}

/// 重启自己：屏幕录制权限只对新启动的进程生效，授权后必须重启
enum Relaunch {
    static func now() {
        let url = Bundle.main.bundleURL
        if url.pathExtension == "app" {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-n", url.path]
            try? p.run()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
    }
}
