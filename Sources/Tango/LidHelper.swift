import AppKit
import Foundation

struct LidHelperStateInfo {
    var prior: Bool
    var ownerPid: Int32
    var bootTime: Int
    var engagedAt: Double
}

struct LidHelperStatus {
    var installed: Bool = false
    var currentSleepDisabled: Bool?
    var state: LidHelperStateInfo?
    var ownerAlive: Bool = false
}

/// 合盖助手（本地特权助手，方案 B）的 App 侧桥接：
/// - 安装 / 卸载：走一次 `osascript ... with administrator privileges`（弹管理员密码）
/// - 运行时开关：走 sudoers 里的 NOPASSWD 规则 `sudo -n /Library/PrivilegedHelperTools/app.tango.helper ...`（不再弹窗）
/// - 状态查询：直接执行已安装的 helper `status`（只读，无需 root）
enum LidHelper {
    static let helperPath = "/Library/PrivilegedHelperTools/app.tango.helper"
    static let sudoersPath = "/etc/sudoers.d/tango-helper"
    static let plistPath = "/Library/LaunchDaemons/app.tango.helper.plist"

    static var bundledPath: String? {
        Bundle.main.path(forResource: "tango-helper", ofType: nil)
    }

    static func isInstalled() -> Bool {
        FileManager.default.isExecutableFile(atPath: helperPath)
            && FileManager.default.fileExists(atPath: sudoersPath)
            && FileManager.default.fileExists(atPath: plistPath)
    }

    // MARK: 进程执行

    private static func run(_ path: String, _ args: [String]) -> (code: Int32, out: String, err: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let o = Pipe(), e = Pipe()
        p.standardOutput = o
        p.standardError = e
        do { try p.run() } catch { return (-1, "", error.localizedDescription) }
        let od = o.fileHandleForReading.readDataToEndOfFile()
        let ed = e.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: od, encoding: .utf8) ?? "", String(data: ed, encoding: .utf8) ?? "")
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 让 osascript 以管理员身份执行一条 shell 命令（图形化密码弹窗，仅安装/卸载时用）
    private static func adminShell(_ command: String) -> (code: Int32, out: String, err: String) {
        let esc = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return run("/usr/bin/osascript", ["-e", "do shell script \"\(esc)\" with administrator privileges"])
    }

    private static func cleanErr(_ r: (code: Int32, out: String, err: String)) -> String {
        let t = (r.err + "\n" + r.out)
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if t.isEmpty { return "未知错误（退出码 \(r.code)）" }
        if t.contains("-128") || t.localizedCaseInsensitiveContains("User canceled") { return "已取消（需要管理员授权才能安装）" }
        return t
    }

    // MARK: 公开操作（全部阻塞式，调用方放到后台队列）

    /// 安装助手（会弹一次管理员密码）。返回 nil 表示成功。
    static func install() -> String? {
        guard let src = bundledPath else { return "应用内缺少助手程序 tango-helper，请重新构建 Tango" }
        let r = adminShell("\(shellQuote(src)) install")
        if r.code == 0 && isInstalled() { return nil }
        return cleanErr(r)
    }

    /// 卸载助手（会弹一次管理员密码）。返回 nil 表示成功。
    static func uninstall() -> String? {
        guard FileManager.default.isExecutableFile(atPath: helperPath) else { return nil }
        let r = adminShell("\(shellQuote(helperPath)) uninstall")
        let gone = !FileManager.default.fileExists(atPath: helperPath) && !FileManager.default.fileExists(atPath: sudoersPath)
        if r.code == 0 && gone { return nil }
        return cleanErr(r)
    }

    /// 开启 / 恢复合盖保持唤醒（已安装后无需密码）。返回 nil 表示成功。
    static func setLidAwake(_ on: Bool, pid: Int32 = getpid()) -> String? {
        guard isInstalled() else { return "合盖助手未安装：请先点「安装助手」" }
        let args = on ? ["set-sleep", "1", "--pid", "\(pid)"] : ["set-sleep", "0"]
        let r = run("/usr/bin/sudo", ["-n", helperPath] + args)
        if r.code == 0 { return nil }
        let e = (r.err + "\n" + r.out).trimmingCharacters(in: .whitespacesAndNewlines)
        if e.contains("a password is required") || e.contains("not allowed") {
            return "助手授权已失效：请点「卸载助手」后重新安装助手"
        }
        return e.isEmpty ? "助手执行失败（退出码 \(r.code)）" : e
    }

    /// 只读状态查询（直接调用已安装的 helper status）
    static func status() -> LidHelperStatus {
        var s = LidHelperStatus()
        s.installed = isInstalled()
        guard FileManager.default.isExecutableFile(atPath: helperPath) else { return s }
        let r = run(helperPath, ["status"])
        guard r.code == 0,
              let data = r.out.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return s }
        if let c = obj["current"] as? Int { s.currentSleepDisabled = c != 0 }
        s.ownerAlive = (obj["ownerAlive"] as? Bool) ?? false
        if let st = obj["state"] as? [String: Any] {
            s.state = LidHelperStateInfo(
                prior: (st["prior"] as? Bool) ?? false,
                ownerPid: Int32((st["ownerPid"] as? Int) ?? 0),
                bootTime: (st["bootTime"] as? Int) ?? 0,
                engagedAt: (st["engagedAt"] as? Double) ?? 0
            )
        }
        return s
    }
}
