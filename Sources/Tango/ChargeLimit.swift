import Foundation

enum SMCError: Error {
    case cannotOpen
    case keyNotFound
    case readFailed
    case writeDenied
}

/// 充电上限：Intel 机型读/写 BCLM（ui8）。
/// 本机（Apple Silicon M1 / macOS 26）实测没有 BCLM 键（0x84），Tahoe 的充电控制键是 CHTE，
/// 且写入需要 root —— 所以这些机型上 readCurrent() 返回 nil，写入会失败，界面如实提示。
enum ChargeLimit {
    /// 当前充电上限（BCLM，5–100）。读取失败/机型不支持返回 nil。
    static func readCurrent() -> Int? {
        guard let smc = SMCConnection.open() else { return nil }
        guard let v = smc.readUInt8("BCLM"), (5...100).contains(Int(v)) else { return nil }
        return Int(v)
    }

    /// 本机是否存在充电控制键（用于给用户更准确的提示）
    static func controlKeyAvailable() -> Bool {
        guard let smc = SMCConnection.open() else { return false }
        return smc.exists("BCLM") || smc.exists("CHTE")
    }

    /// 设置充电上限（50–100）。写入受限，非 root 会失败。
    static func set(_ percent: Int) throws {
        let p = min(100, max(50, percent))
        guard let smc = SMCConnection.open() else { throw SMCError.cannotOpen }
        guard smc.exists("BCLM") else { throw SMCError.keyNotFound }
        guard smc.write("BCLM", bytes: [UInt8(p)]) else { throw SMCError.writeDenied }
    }
}
