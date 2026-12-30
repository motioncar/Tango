import AppKit
import Foundation

// tango-helper —— Tango 合盖助手（本地特权助手，方案 B）
//
// 管理员授权一次后安装三样东西：
//   1) 二进制  /Library/PrivilegedHelperTools/app.tango.helper   (root:wheel 755)
//   2) sudoers /etc/sudoers.d/tango-helper                       (%admin NOPASSWD，仅限上面的 helper)
//   3) 守护    /Library/LaunchDaemons/app.tango.helper.plist     (RunAtLoad + 每 20s watch)
//
// 职责（最小化）：写/恢复 `pmset -a disablesleep`（系统电源设置 SleepDisabled），
// 并把「进入前的原值 + 持有者 PID + 启动时间」记到状态文件；崩溃 / 重启后 watch 自动还原。
//
// 子命令：
//   status                             打印一行 JSON 状态（无需 root）
//   set-sleep 1 --pid <app pid>        接管：记录 prior → disablesleep 1 → 写状态
//   set-sleep 0                        释放：恢复 prior → 删状态
//   watch                              自愈（launchd 定期/开机调用）：owner 不在了就恢复
//   install / uninstall                安装 / 卸载（需要 root，由 App 通过 osascript 管理员授权调用）
//   version

let helperDest = "/Library/PrivilegedHelperTools/app.tango.helper"
let sudoersPath = "/etc/sudoers.d/tango-helper"
let plistPath = "/Library/LaunchDaemons/app.tango.helper.plist"
let label = "app.tango.helper"
let stateDir = "/Library/Application Support/Tango"
let statePath = stateDir + "/helper-state.json"
// macOS 26 上 pmset 位于 /usr/bin，老系统在 /usr/sbin：两处都探测
let pmsetPath: String = FileManager.default.isExecutableFile(atPath: "/usr/bin/pmset") ? "/usr/bin/pmset" : "/usr/sbin/pmset"
let launchctlPath = "/bin/launchctl"
let visudoPath = "/usr/sbin/visudo"
let helperVersion = "1.0.0"

func err(_ s: String) {
    FileHandle.standardError.write((s + "\n").data(using: .utf8)!)
}

func out(_ s: String) { print(s) }

struct State: Codable {
    var prior: Bool        // 进入前的 SleepDisabled 原值
    var ownerPid: Int32    // 持有者（Tango 主进程）PID
    var bootTime: Int      // 记录时的开机时间（区分不同启动会话，防 PID 复用误判）
    var engagedAt: Double  // 接管时间戳
    var version: String
}

func isRoot() -> Bool { geteuid() == 0 }

@discardableResult
func run(_ path: String, _ args: [String]) -> (code: Int32, out: String, err: String) {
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

func bootTime() -> Int {
    var tv = timeval()
    var size = MemoryLayout<timeval>.stride
    var mib = [CTL_KERN, KERN_BOOTTIME]
    if sysctl(&mib, 2, &tv, &size, nil, 0) == 0 { return Int(tv.tv_sec) }
    return 0
}

/// 读当前 SleepDisabled（解析 `pmset -g` 的 System-wide power settings 段）
func currentSleepDisabled() -> Bool? {
    let r = run(pmsetPath, ["-g"])
    for line in r.out.split(separator: "\n") {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("SleepDisabled") {
            let parts = t.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            if parts.count >= 2, let v = Int(parts[1]) { return v != 0 }
        }
    }
    return nil
}

/// 写 SleepDisabled 并回读校验
func applySleepDisabled(_ v: Bool) -> Bool {
    let r = run(pmsetPath, ["-a", "disablesleep", v ? "1" : "0"])
    if r.code != 0 { err("pmset failed(\(r.code)): \(r.err.trimmingCharacters(in: .whitespacesAndNewlines))") }
    return currentSleepDisabled() == v
}

func loadState() -> State? {
    guard let data = FileManager.default.contents(atPath: statePath) else { return nil }
    return try? JSONDecoder().decode(State.self, from: data)
}

func saveState(_ s: State) -> Bool {
    do {
        try FileManager.default.createDirectory(
            atPath: stateDir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o755, .ownerAccountID: 0, .groupOwnerAccountID: 0])
        let data = try JSONEncoder().encode(s)
        try data.write(to: URL(fileURLWithPath: statePath), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: statePath)
        return true
    } catch {
        err("state write failed: \(error.localizedDescription)")
        return false
    }
}

func removeState() { try? FileManager.default.removeItem(atPath: statePath) }

/// 持有者是否仍是活着的 Tango 主进程（按 bundle 标识/可执行路径确认，避免 PID 复用误判）
func ownerAlive(_ pid: Int32) -> Bool {
    guard pid > 0, let app = NSRunningApplication(processIdentifier: pid) else { return false }
    if app.bundleIdentifier == "app.tango.Tango" { return true }
    if let url = app.executableURL?.path, url.contains("Tango.app/Contents/MacOS/Tango") { return true }
    return false
}

func chownRoot(_ path: String, mode: Int) {
    try? FileManager.default.setAttributes(
        [.ownerAccountID: 0, .groupOwnerAccountID: 0, .posixPermissions: mode],
        ofItemAtPath: path)
}

// MARK: - 子命令

func cmdSetSleep(_ on: Bool, pid: Int32) -> Int32 {
    guard isRoot() else { err("set-sleep requires root"); return 2 }
    if on {
        guard let cur = currentSleepDisabled() else { err("cannot read SleepDisabled"); return 1 }
        // 若已有状态记录（重复开启 / 上一个 Tango 崩溃遗留）：沿用最早的 prior，避免把 1 记成 prior
        let prior = loadState()?.prior ?? cur
        guard applySleepDisabled(true) else { err("failed to set SleepDisabled=1"); return 1 }
        let st = State(prior: prior, ownerPid: pid, bootTime: bootTime(),
                       engagedAt: Date().timeIntervalSince1970, version: helperVersion)
        guard saveState(st) else {
            _ = applySleepDisabled(prior) // 回滚，不留下无法恢复的 1
            return 1
        }
        out("OK engaged prior=\(prior ? 1 : 0) owner=\(pid)")
        return 0
    } else {
        guard let st = loadState() else { out("noop"); return 0 }
        let ok = applySleepDisabled(st.prior)
        guard ok else { err("failed to restore SleepDisabled=\(st.prior ? 1 : 0)"); return 1 }
        removeState()
        out("OK restored prior=\(st.prior ? 1 : 0)")
        return 0
    }
}

func cmdWatch() -> Int32 {
    guard isRoot() else { err("watch requires root"); return 2 }
    guard let st = loadState() else { return 0 }
    // 1) 跨重启遗留：记录的开机时间与本次不同 → 恢复 prior
    if st.bootTime != bootTime() {
        let ok = applySleepDisabled(st.prior)
        removeState()
        out("watch: reboot leftover -> restored prior=\(st.prior ? 1 : 0) ok=\(ok)")
        return ok ? 0 : 1
    }
    // 2) 持有者已不在（崩溃 / 被强杀）→ 恢复 prior
    if !ownerAlive(st.ownerPid) {
        let ok = applySleepDisabled(st.prior)
        removeState()
        out("watch: owner \(st.ownerPid) gone -> restored prior=\(st.prior ? 1 : 0) ok=\(ok)")
        return ok ? 0 : 1
    }
    // 3) 持有者还活着，但 SleepDisabled 被外部改回 0：尊重手动修改，放弃状态记录
    if currentSleepDisabled() == false {
        removeState()
        out("watch: externally cleared -> dropped state")
    }
    return 0
}

func cmdStatus() -> Int32 {
    var obj: [String: Any] = [
        "version": helperVersion,
        "root": isRoot(),
        "installed": FileManager.default.isExecutableFile(atPath: helperDest)
            && FileManager.default.fileExists(atPath: sudoersPath),
    ]
    if let cur = currentSleepDisabled() { obj["current"] = cur ? 1 : 0 } else { obj["current"] = NSNull() }
    if let st = loadState() {
        obj["state"] = [
            "prior": st.prior,
            "ownerPid": Int(st.ownerPid),
            "bootTime": st.bootTime,
            "engagedAt": st.engagedAt,
        ]
        obj["ownerAlive"] = ownerAlive(st.ownerPid)
    } else {
        obj["state"] = NSNull()
        obj["ownerAlive"] = false
    }
    if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
       let s = String(data: data, encoding: .utf8) {
        out(s)
    }
    return 0
}

func cmdInstall() -> Int32 {
    guard isRoot() else { err("install requires root"); return 2 }
    let fm = FileManager.default

    // 1) 复制自身
    let src = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().path
    try? fm.createDirectory(atPath: "/Library/PrivilegedHelperTools", withIntermediateDirectories: true)
    if src != helperDest {
        try? fm.removeItem(atPath: helperDest)
        do { try fm.copyItem(atPath: src, toPath: helperDest) }
        catch { err("copy helper failed: \(error.localizedDescription)"); return 1 }
    }
    chownRoot(helperDest, mode: 0o755)

    // 2) sudoers（先写临时文件，visudo 校验通过再落位）
    let sudoLine = "%admin ALL=(root) NOPASSWD: \(helperDest)\n"
    let tmp = "/etc/sudoers.d/.tango-helper.tmp"
    do { try sudoLine.write(toFile: tmp, atomically: true, encoding: .utf8) }
    catch { err("write sudoers tmp failed: \(error.localizedDescription)"); return 1 }
    chownRoot(tmp, mode: 0o440)
    let chk = run(visudoPath, ["-cf", tmp])
    guard chk.code == 0 else {
        try? fm.removeItem(atPath: tmp)
        err("visudo check failed: \(chk.err)\(chk.out)")
        return 1
    }
    _ = run("/bin/mv", ["-f", tmp, sudoersPath])
    chownRoot(sudoersPath, mode: 0o440)

    // 3) LaunchDaemon plist（RunAtLoad + 每 20s watch：开机自检、崩溃自愈）
    let plist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>\(label)</string>
      <key>ProgramArguments</key>
      <array>
        <string>\(helperDest)</string>
        <string>watch</string>
      </array>
      <key>RunAtLoad</key><true/>
      <key>StartInterval</key><integer>20</integer>
      <key>ProcessType</key><string>Background</string>
    </dict>
    </plist>
    """
    do { try plist.write(toFile: plistPath, atomically: true, encoding: .utf8) }
    catch { err("write plist failed: \(error.localizedDescription)"); return 1 }
    chownRoot(plistPath, mode: 0o644)

    // 4) 注册 launchd（已加载则先 bootout）
    _ = run(launchctlPath, ["bootout", "system/\(label)"])
    let boot = run(launchctlPath, ["bootstrap", "system", plistPath])
    if boot.code != 0 { _ = run(launchctlPath, ["load", "-w", plistPath]) }
    let loaded = run(launchctlPath, ["print", "system/\(label)"])
    guard loaded.code == 0 else {
        // 回滚：不留半安装状态
        try? fm.removeItem(atPath: plistPath)
        try? fm.removeItem(atPath: sudoersPath)
        try? fm.removeItem(atPath: helperDest)
        err("launchd load failed: \(boot.err)\(loaded.err)")
        return 1
    }
    out("installed \(helperDest)")
    return 0
}

func cmdUninstall() -> Int32 {
    guard isRoot() else { err("uninstall requires root"); return 2 }
    let fm = FileManager.default
    if let st = loadState() {
        _ = applySleepDisabled(st.prior)
        removeState()
    }
    _ = run(launchctlPath, ["bootout", "system/\(label)"])
    _ = run(launchctlPath, ["remove", label])
    try? fm.removeItem(atPath: plistPath)
    try? fm.removeItem(atPath: sudoersPath)
    try? fm.removeItem(atPath: statePath)
    try? fm.removeItem(atPath: stateDir)
    try? fm.removeItem(atPath: helperDest)
    out("uninstalled")
    return 0
}

// MARK: - 入口

let arguments = Array(CommandLine.arguments.dropFirst())
guard let cmd = arguments.first else {
    err("usage: tango-helper <status | set-sleep 0|1 --pid N | watch | install | uninstall | version>")
    exit(64)
}

switch cmd {
case "status":
    exit(cmdStatus())
case "set-sleep":
    guard arguments.count >= 2, let v = Int(arguments[1]), v == 0 || v == 1 else {
        err("set-sleep needs 0|1")
        exit(64)
    }
    var pid: Int32 = 0
    if let i = arguments.firstIndex(of: "--pid"), i + 1 < arguments.count, let p = Int32(arguments[i + 1]) {
        pid = p
    }
    exit(cmdSetSleep(v == 1, pid: pid))
case "watch":
    exit(cmdWatch())
case "install":
    exit(cmdInstall())
case "uninstall":
    exit(cmdUninstall())
case "version":
    out("tango-helper \(helperVersion)")
    exit(0)
default:
    err("unknown command \(cmd)")
    exit(64)
}
