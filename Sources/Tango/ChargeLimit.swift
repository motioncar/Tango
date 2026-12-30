import Foundation
import IOKit

/// SMC 直访：充电上限（BCLM 键）。
/// 读取通常无需 root；写入在多数机型需要特权（M4 合盖助手提供特权通道），失败会返回错误。
enum SMCError: Error {
    case cannotOpen
    case keyNotFound
    case readFailed
    case writeDenied
}

/// smc.c 的 SMCParamStruct 布局（key/result/status/data8/data32/dataSize(16)/dataType(32)/data[32]）
private struct SMCParam {
    var key: UInt32 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt8 = 0
    var dataSize: UInt16 = 0
    var dataType: UInt32 = 0
    var data: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) = (0, 0, 0, 0, 0, 0, 0, 0,
                                                                          0, 0, 0, 0, 0, 0, 0, 0,
                                                                          0, 0, 0, 0, 0, 0, 0, 0,
                                                                          0, 0, 0, 0, 0, 0, 0, 0)
}

private let KERNEL_INDEX_SMC_READ: UInt32 = 5
private let KERNEL_INDEX_SMC_WRITE: UInt32 = 6
private let SMC_CMD_READ_KEYINFO: UInt8 = 9
private let SMC_CMD_READ_BYTES: UInt8 = 5
private let SMC_CMD_WRITE_BYTES: UInt8 = 6

private func fourCC(_ key: String) -> UInt32 {
    let bytes = Array(key.utf8.prefix(4))
    var v: UInt32 = 0
    for b in bytes { v = (v << 8) | UInt32(b) }
    return v
}

final class SMCConnection {
    private var conn: io_connect_t = 0

    static func open() -> SMCConnection? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { return nil }
        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS, conn != 0 else {
            IOObjectRelease(service)
            return nil
        }
        IOObjectRelease(service)
        return SMCConnection(conn: conn)
    }

    private init(conn: io_connect_t) {
        self.conn = conn
    }

    deinit {
        if conn != 0 { IOServiceClose(conn) }
    }

    private func call(selector: UInt32, _ p: SMCParam) throws -> SMCParam {
        var input = p
        var output = SMCParam()
        var outputSize = MemoryLayout<SMCParam>.size
        let kr = IOConnectCallStructMethod(conn, selector, &input,
                                           MemoryLayout<SMCParam>.size,
                                           &output, &outputSize)
        guard kr == KERN_SUCCESS else { throw SMCError.readFailed }
        return output
    }

    /// 读取键值（先查 key info，再读 bytes）
    func readBytes(key: String) throws -> [UInt8] {
        var info = SMCParam()
        info.key = fourCC(key)
        info.data8 = SMC_CMD_READ_KEYINFO
        let infoOut = try call(selector: KERNEL_INDEX_SMC_READ, info)
        let size = Int(infoOut.dataSize)
        guard size > 0, size <= 32 else { throw SMCError.keyNotFound }

        var read = SMCParam()
        read.key = fourCC(key)
        read.data8 = SMC_CMD_READ_BYTES
        read.dataSize = UInt16(size)
        let out = try call(selector: KERNEL_INDEX_SMC_READ, read)
        let mirror = Mirror(reflecting: out.data)
        return mirror.children.compactMap { $0.value as? UInt8 }.prefix(size).map { $0 }
    }

    /// 写入单字节键值
    func writeUInt8(key: String, value: UInt8) throws {
        var p = SMCParam()
        p.key = fourCC(key)
        p.data8 = SMC_CMD_WRITE_BYTES
        p.dataSize = 1
        p.data.0 = value
        _ = try call(selector: KERNEL_INDEX_SMC_WRITE, p)
    }
}

enum ChargeLimit {
    /// 当前充电上限（BCLM，0–100）。读取失败返回 nil。
    static func readCurrent() -> Int? {
        guard let smc = SMCConnection.open() else { return nil }
        guard let bytes = try? smc.readBytes(key: "BCLM"), let v = bytes.first, v >= 5, v <= 100 else { return nil }
        return Int(v)
    }

    /// 设置充电上限（50–100）。写入通常需要特权，失败时抛错。
    static func set(_ percent: Int) throws {
        let p = min(100, max(50, percent))
        guard let smc = SMCConnection.open() else { throw SMCError.cannotOpen }
        do {
            try smc.writeUInt8(key: "BCLM", value: UInt8(p))
        } catch {
            throw SMCError.writeDenied
        }
    }
}
