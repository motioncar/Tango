import Foundation
import IOKit

/// AppleSMC 用户客户端 —— 正确的 80 字节 SMCParamStruct（Apple Silicon / 新 macOS）。
/// 布局（经实测对齐）：key@0, vers@4, pLimit@8, keyInfo.dataSize@28, dataType@32,
/// result@40, status@41, data8@42, data32@44, bytes@48..79。
/// selector 2（kSMCHandleYPCEvent）；data8 命令：9=读 key info、5=读值、6=写值。
/// 实测（MacBookAir10,1 / macOS 26.2）：VD0R/ID0R/PDTR/CHTE/TB0T 可无特权读取；写需 root。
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

    private init(conn: io_connect_t) { self.conn = conn }

    deinit { if conn != 0 { IOServiceClose(conn) } }

    // MARK: - 读 / 写

    struct KeyInfo {
        let size: Int
        let type: String
    }

    func keyInfo(_ key: String) -> KeyInfo? {
        var p = SMCParam()
        p.key = SMCParam.fourCC(key)
        p.data8 = 9
        let (kr, out) = call(p)
        guard kr == KERN_SUCCESS, out.result == 0, out.dataSize > 0, out.dataSize <= 32 else { return nil }
        return KeyInfo(size: Int(out.dataSize), type: SMCParam.fourCCString(out.dataType))
    }

    func exists(_ key: String) -> Bool { keyInfo(key) != nil }

    func read(_ key: String) -> [UInt8]? {
        guard let info = keyInfo(key) else { return nil }
        var p = SMCParam()
        p.key = SMCParam.fourCC(key)
        p.data8 = 5
        p.dataSize = UInt32(info.size)
        let (kr, out) = call(p)
        guard kr == KERN_SUCCESS, out.result == 0 else { return nil }
        return withUnsafeBytes(of: out.bytes) { Array($0.prefix(info.size)) }
    }

    /// Apple Silicon 上数值键多为 4 字节小端 float（类型 "flt "）
    func readFloat(_ key: String) -> Float? {
        guard let b = read(key), b.count >= 4 else { return nil }
        let raw = b.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        return Float(bitPattern: UInt32(littleEndian: raw))
    }

    func readUInt8(_ key: String) -> UInt8? { read(key)?.first }

    func readUInt16(_ key: String) -> UInt16? {
        guard let b = read(key), b.count >= 2 else { return nil }
        return UInt16(b[0]) | (UInt16(b[1]) << 8)
    }

    /// 写字节。受限键在非 root 下会失败（返回 false）。
    @discardableResult
    func write(_ key: String, bytes: [UInt8]) -> Bool {
        guard let info = keyInfo(key), bytes.count <= max(1, info.size) else { return false }
        var p = SMCParam()
        p.key = SMCParam.fourCC(key)
        p.data8 = 6
        p.dataSize = UInt32(bytes.count)
        withUnsafeMutableBytes(of: &p.bytes) { dst in
            for (i, b) in bytes.prefix(32).enumerated() { dst[i] = b }
        }
        let (kr, out) = call(p)
        return kr == KERN_SUCCESS && out.result == 0
    }

    /// SMC 键总数（#KEY，大端 ui32）
    func keyCount() -> Int? {
        guard let b = read("#KEY"), b.count == 4 else { return nil }
        return Int(UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]))
    }

    /// 按序号取键名（命令 8）
    func keyName(at index: Int) -> String? {
        var p = SMCParam()
        p.data8 = 8
        p.data32 = UInt32(index)
        let (kr, out) = call(p)
        guard kr == KERN_SUCCESS, out.result == 0 else { return nil }
        let name = SMCParam.fourCCString(out.key)
        return name.count == 4 ? name : nil
    }

    // MARK: - 通信底层

    private func call(_ p: SMCParam) -> (Int32, SMCParam) {
        var input = p
        var output = SMCParam()
        var outSize = MemoryLayout<SMCParam>.size
        let kr = IOConnectCallStructMethod(conn, UInt32(2), &input, MemoryLayout<SMCParam>.size, &output, &outSize)
        return (kr, output)
    }
}

/// 与 AppleSMC 结构对齐的 80 字节参数块（不要改字段顺序）
private struct SMCParam {
    var key: UInt32 = 0
    var vers: (UInt8, UInt8, UInt8, UInt8, UInt16) = (0, 0, 0, 0, 0) // 6 bytes @4
    var pLimitVersion: UInt16 = 0                                   // @10
    var pLimitLength: UInt16 = 0                                    // @12
    var cpuPLimit: UInt32 = 0                                       // @16
    var gpuPLimit: UInt32 = 0                                       // @20
    var memPLimit: UInt32 = 0                                       // @24
    var dataSize: UInt32 = 0                                        // @28
    var dataType: UInt32 = 0                                        // @32
    var dataAttributes: UInt8 = 0                                   // @36
    var pad1: (UInt8, UInt8, UInt8) = (0, 0, 0)                     // @37
    var result: UInt8 = 0                                           // @40
    var status: UInt8 = 0                                           // @41
    var data8: UInt8 = 0                                            // @42
    var pad2: UInt8 = 0                                             // @43
    var data32: UInt32 = 0                                          // @44
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )                                                               // @48..79

    static func fourCC(_ key: String) -> UInt32 {
        var v: UInt32 = 0
        for b in key.utf8.prefix(4) { v = (v << 8) | UInt32(b) }
        return v
    }

    static func fourCCString(_ v: UInt32) -> String {
        let b: [UInt8] = [UInt8((v >> 24) & 255), UInt8((v >> 16) & 255), UInt8((v >> 8) & 255), UInt8(v & 255)]
        return String(bytes: b, encoding: .ascii) ?? "????"
    }
}
