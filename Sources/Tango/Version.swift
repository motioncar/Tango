import Foundation

/// 版本号的唯一读取入口：来自 Info.plist 的 CFBundleShortVersionString / CFBundleVersion，
/// 由 build.sh 从仓库根目录的 VERSION 文件写入，避免 UI 里出现第二份硬编码版本号。
enum AppVersion {
    static var short: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    static var display: String { "\(short) (\(build))" }
}
