# 电源 / 深水区 — 调研与实现计划

> 依据：参考产品公开更新日志（1.1–1.5.1）＋本机 `/Applications/PommeToys.app` 的符号/资源/helper 配置 ＋ 本机（MacBookAir10,1 / Apple M1 / macOS 26.2）实测数据。

## 0. 本机实测能拿到的数据（都已验证，均无需 root）

**IORegistry — AppleSmartBattery**（`ioreg -r -c AppleSmartBattery -w0`）：

| 数据 | 本机当前值 |
|---|---|
| `PowerTelemetryData.SystemPowerIn` | 15165 mW（≈15.2 W，输入到系统的功率） |
| `PowerTelemetryData.SystemLoad` | 15165 mW |
| `PowerTelemetryData.BatteryPower` | 0（插电满电；拔电时非 0） |
| `PowerTelemetryData.SystemVoltageIn / SystemCurrentIn` | 19931 mV / 761 mA |
| `PowerTelemetryData.Accumulated*` + `*Count` | 累积量/计数（可做滑动平均） |
| `AdapterDetails.Watts` | 60 W |
| `AdapterDetails.AdapterVoltage / Current` | 20000 mV / 3000 mA |
| `AdapterDetails.UsbHvcMenu` | 5 档：5V3A / 9V3A / 12V3A / 15V3A / 20V3A（供电档位） |
| `Voltage` / `InstantAmperage` | 12592 mV / 0 |
| `CycleCount` / `MaxCapacity` / `DesignCapacity` | 833 / 100 / 4382 |
| `Temperature` | 3127（0.01 ℃ → 31.27 ℃） |
| `IsCharging` / `ExternalConnected` / `FullyCharged` | No / Yes / Yes |

**SMC（正确 80 字节 `SMCParamStruct`，selector 2，命令 9/5/6）**：

| Key | 类型 | 本机值 | 含义 |
|---|---|---|---|
| `VD0R` | flt | 19.8 V | DC-IN 电压 |
| `ID0R` | flt | 1.25 A | DC-IN 电流 |
| `PDTR` | flt | 23.06 W | USB-C PD 输入功率 |
| `B0AC` | si16 | 0 | （满电不充时为 0） |
| `TB0T` | flt | 40.7 ℃ | 电池温度 |
| `CHTE` | ui32 | 0 | Tahoe 充电控制键（写需 root） |
| `BCLM` | — | **不存在（0x84）** | 本机没有这个键 |
| `CH0B/CH0C/CH0I/CH0J/ACLC/ACEN` | — | 都不存在 | |
| `BRSC` | ui8 | 100 | |

**参考产品二进制里出现的相关符号/字符串**：`ChargingFlow*`（Averager / SMCReader / Interpreter / Cable / Link / Closeup / ExternalRows…）、`KeepAwakeAutomation`、`LidGuard*`、`IOPMSetSystemPowerSetting`、`AppleClamshellState`、`AppleClamshellCausesSleep`、`Contents/Library/LaunchDaemons/*.plist`（`SMAppService.daemon(plistName:)` 形态）、`Contents/MacOS/*LidHelper`（XPC `MachServices`，同一标识符四处同名）、`/lid-helper.state`（持有者 PID 列表、priorValue，崩溃后 RunAtLoad 自检恢复）。

---

## 1. 分项可行性

| 功能 | 可行性 | 依赖 | 说明 |
|---|---|---|---|
| **防休眠完善**：5 分钟–8 小时或不限时长、拖到最左松手结束、屏幕常亮默认开、低电量 10% 自动停 | ✅ 直接做 | 无 | 现有断言代码可用，只改档位/默认值/UI |
| **防休眠自动化**（某 App 运行时自动开启） | ✅ 直接做 | 无 | `NSWorkspace.didLaunch/didTerminate` + 初始运行 App 列表；每个 App 单独设置屏幕常亮/合盖/时长 |
| **充电图**（输入功率、系统功率、电池功率、电压/电流/瓦数/充电器信息、供电档位、拔电反向） | ✅ 直接做 | 无（IORegistry + 上述 SMC 键） | 本机数据全部验证可读 |
| 充电图·**电池详情**（功率/电压/电流/循环次数/最大容量/状态） | ✅ 直接做 | 无 | 上表数据已覆盖 |
| 充电图·**芯片详情**（CPU/GPU 占用、内存、swap） | ✅ 直接做 | 无 | `host_processor_info` / `host_statistics64` / `sysctl vm.swapusage` |
| 充电图·**芯片温度** | ⚠️ 部分 | 机型相关 SMC 键 | `Tp09/Tp0T/Tc0P` 等本机都不存在；可枚举 SMC 里 `Tp*/Tc*` 的 float 键做探测，读不到就显示「不可用」 |
| 充电图·**外接设备**（USB-C 供电到 iPhone 等：名称/功率/协议/速度/线缆） | ⚠️ 部分 | IOKit USB + 私有 SMC/端口数据 | 名称/速度/协议（IOUSBHostDevice）可做；**每口功率**未找到公开可靠 API（参考用了 `PDTR` 与端口控制器数据），可能只能显示「—」 |
| **合盖后保持唤醒 / 合盖后内建显示器保持点亮** | ⚠️ 需特权 | root 写 `SleepDisabled`（`pmset -a disablesleep 1` / `IOPMSetSystemPowerSetting`） | 参考用 `SMAppService.daemon` 特权 helper；**该路径要求 Developer ID 签名（自签名无效）**。我们无开发者账号 → 只能走替代方案（见 §2） |
| **充电上限 / 充电控制** | ⚠️ 需特权 | root 写 SMC（本机 `CHTE`；`BCLM` 不存在）＋ 常驻维护循环 | 现有 `ChargeLimit.swift` 用的 48 字节 Intel 结构在 Apple Silicon 读不了（实测返回错误），必须重写成 80 字节结构 |
| 当前 `ChargeLimit.swift` SMC 读 | ❌ 已坏 | — | 需重写（方案已验证，见 §0 表） |

---

## 2. 特权功能的路线选择（需要你拍板）

| 方案 | 做法 | 优点 | 缺点 |
|---|---|---|---|
| A. 官方 SMAppService 特权 helper（参考做法） | bundle 内 `Library/LaunchDaemons` plist + helper 二进制，XPC 通信 | 最正规、可随 App 分发 | **需要 Apple Developer ID（$99/年）**；自签名无效 |
| B. 管理员授权安装本地 LaunchDaemon（无开发者账号可行） | 首次开启时 `osascript` 弹一次管理员密码，把 helper（脚本/二进制）装进 `/Library/LaunchDaemons`，之后走 launchd | 不花钱、一次授权长期可用 | 需写系统目录；要处理安装/卸载/升级/状态恢复；体验不如 A 正规 |
| C. 每次操作直接 `osascript ... with administrator privileges` 执行 `pmset -a disablesleep 1/0` | 零安装 | 最简单 | **每次开关都弹密码**，体验差；充电上限需要常驻循环 → 不适合 |
| D. 先不做特权项 | 只做无特权部分 | 零风险 | 合盖 / 充电上限做不了 |

**安全约定（选 B 时）**：`SleepDisabled` 会写进系统电源偏好并跨重启保留，所以 helper 必须：
- 记录 priorValue 与持有者 PID（参考的 `/lid-helper.state` 做法）；
- App 退出/崩溃后由 launchd 拉起做自检并恢复原值（RunAtLoad）；
- 提供「恢复默认」按钮，安装时可一键卸载。
- 充电上限若做：需要 root 循环（每 10 s 读 SOC，过上限停充、低于下限恢复），或复用同一 helper。

---

## 3. 建议的执行顺序

1. **P1 防休眠完善**（无特权）：时长档位（5min/10min/30min/1h/2h/4h/8h/∞ 或更少）、默认屏幕常亮开、滑块到最左端松手即结束、低电量 10% 文案。
2. **P2 防休眠自动化**（无特权）：AUTOMATION 区 + App 选择器 + 启停监听。
3. **P3 充电图**（无特权）：数据层（IORegistry 解析 + 滑动平均 + 方向判断：AC 输入 / 拔电电池供电）+ 视图（充电线流动动画 + 功率读数）+ 四个详情（充电器/设备/芯片/电池）。
4. **重写 SMC 层**（80 字节结构，已验证能读）：作为充电上限 / 温度 / PDTR 的基础。
5. **P4 特权项**（等你选 B 还是 D）：合盖保持唤醒 → 内建显示器点亮 → 充电上限维护循环。

## 4. 明确做不了 / 有风险的

- **不花钱、不装任何特权组件** → 合盖相关与充电上限做不了（只能显示为只读/规划中）。
- **外接设备每口功率**：未找到公开 API，可能只能给名称/速度/协议，功率显示「—」。
- **芯片温度**：SMC 温度键依机型，可能需要枚举探测；读不到就降级。
- **充电器名称**：`AdapterDetails` 只有 FamilyCode/Watts/电压/电流；「苹果 60W/96W」这类名称只能按 FamilyCode 映射常见 Apple 适配器，第三方适配器只能显示瓦数。
- **合盖后内建显示器点亮**：`SleepDisabled` 下背光/显示行为需实机验证，可能只能近似（调暗不熄）。
