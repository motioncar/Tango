# Tango

Tango 是一个 macOS 菜单栏工具集（SwiftUI + AppKit，无需 Xcode 即可构建），强调色爱马仕橙 `#F37021`。
里程碑（M1）：菜单栏骨架 + Keep Awake + 设置界面。
里程碑（M2）：区域截图 + 标注编辑器 + 钉图。
里程碑（M2.1）：窗口悬停识别 + 单击截窗口。
里程碑（M3）：平滑滚动、界面音效、Dock REVEAL、摇动聚焦、充电上限（SMC）。

## 界面

- **菜单栏面板**：TANGO 标题、打开设置、窗口与 Dock 状态点、滚动（平滑/反转快速开关）、
  防休眠状态 + 0/2小时/4小时/8小时/∞ 滑块、关于、退出
- **设置窗口六标签页**：
  - 窗口：摇动聚焦、⌘Tab 预览、调度中心管理等（功能待 M3）
  - Dock：点击最小化、窗口预览、REVEAL 唤出延迟/滑出动画滑块（功能待 M3）
  - 滚动：平滑滚动/速度/反转 + MODIFIERS 修饰键（功能待 M3）
  - 截屏：快捷键、立即编辑、存储位置选择、钉图关闭动画（M2 已接入）
  - 电源：防休眠、时长滑块、屏幕常亮、电量不足自动停（已实现）；合盖项标注需 M4
  - 通用：语言、开机自启、显示图标（Dock/菜单栏）、预览动画、界面音效、自动检查更新

已实现功能绑定真实行为：防休眠（IOPMAssertion + 倒计时 + 低电量自动停）、屏幕常亮
（DisplaySleep 断言）、开机自启（SMAppService）、图标模式（ActivationPolicy 切换）。
其余开关均已持久化（UserDefaults），功能本体按里程碑接入。

## M2 已实现：截图 + 标注 + 钉图

- `ScreenshotService.swift` — 全屏冻结 + 拖框选区（多屏各自覆盖层）：
  拖拽选区 / 单击截整屏 / Esc 取消 / 实时尺寸角标；ScreenCaptureKit 抓屏
  （CGWindowListCreateImage 在新 SDK 已不可用）；Carbon 全局热键（默认 ⇧⌘S，
  设置页可改，支持 ⌘⌥⌃⇧+字母/数字/F1-F12）；首用自动引导「屏幕录制」权限。
- `AnnotationEditor.swift` — 编辑器：矩形 / 箭头 / 画笔 / 文字 / 马赛克 五工具，
  8 色调色板 + 4 档粗细 + 撤销；导出按原始分辨率合成 PNG，写入偏好目录
  并复制到剪贴板。
- `PinWindow.swift` — 钉图：置顶悬浮、拖动移动、关闭动画（简化版：
  灰尘消散=淡出，碎纸机=下滑淡出；原版粒子特效留待 M2.1）。

### 手动验证路径

1. 双击 `build/Tango.app`（或菜单面板 → 「截取屏幕 ⇧⌘S」）。
2. 首次会弹「屏幕录制」权限引导——到系统设置勾选 Tango 后重试。
3. 拖一个框 → 松开出现编辑器 → 画几个标注 → ⌘S 保存（桌面默认）+ 剪贴板可粘贴；
   或点「钉图」验证悬浮窗口与关闭动画。
4. 全局热键 ⇧⌘S 在任何 App 前面时都能触发。

## M3 已实现：滚动 / 音效 / Dock / 摇动聚焦 / 充电上限

- `SmoothScroll.swift` — CGEventTap 拦截滚轮事件：平滑（指数衰减分帧合成 90fps）、
  反转、水平/精准修饰键（⇧⌃⌥⌘）、速度偏好；行模式滚轮换算像素。**需要「输入监控」权限**，
  首次开启自动弹引导。
- `Sounds.swift` — 界面音效（0关/1轻/2正常），开关、截图、钉图处触发，用系统音效资源。
- `DockTweaks.swift` — REVEAL：唤出延迟/滑出动画五档写入系统 Dock 偏好并重启 Dock
  （需 Dock 开启自动隐藏；全局生效，与原版行为一致），提供一键重置。
- `ShakeFocus.swift` — 摇动聚焦：全局鼠标监听（无需辅助功能权限），检测快速左右甩动
  （0.7s 内 ≥4 次方向反转），命中窗口高亮、其余区域变暗 1 秒后淡出。
- `ChargeLimit.swift` — SMC 直访（AppleSMC 用户客户端，smc.c 协议）：读取 BCLM 当前
  充电上限；写入 50–100%（多数机型需要特权，失败时 UI 明示，M4 提供特权通道）。

### M2.1 窗口截图

选区覆盖层悬停时高亮窗口（accent 描边 + 局部提亮），单击命中窗口 →
ScreenCaptureKit 单窗口截图（无阴影，排除本进程窗口与桌面元素）。

## 待集中实测清单（写码阶段结束后的验收）

按此顺序逐项验证，遇到异常记录现象：

1. **基础**：启动无崩溃；菜单栏面板/六标签设置窗正常。
2. **截图**：⇧⌘S → 权限引导 → 屏幕录制授权后：拖框/单击整屏/悬停高亮+单击单窗口/
   Esc；编辑器五工具 + 撤销 + ⌘S（文件名 + 剪贴板）；钉图 + 两动画。
3. **平滑滚动**：开启 → 输入监控授权 → 网页里验证平滑/反转/⇧横向/⌥精准；速度滑杆生效。
4. **摇动聚焦**：快速左右甩鼠标，看窗口高亮 1 秒效果。
5. **音效**：uiSound=2，开关防休眠/截图/钉图时有提示音。
6. **Dock REVEAL**：开系统 Dock 自动隐藏，拉五档唤出延迟对比，重置恢复。
7. **充电上限**：电源页看当前值能否读出（Apple Silicon 上 BCLM 读不一定可用）；
   写入大概率被拒（预期内，等 M4 特权通道）。
8. **防休眠**：开关 + `pmset -g assertions | grep Tango`。

- `TangoApp.swift` — 菜单栏应用 + 设置窗口（六标签）
- `MenuPanel.swift` — 菜单栏下拉面板（window 样式）
- `Preferences.swift` — 全量偏好持久化
- `SettingsTabs.swift` / `SettingsView.swift` — 六个标签页与共享控件
- `KeepAwakeController.swift` — 防休眠/屏幕常亮/低电量停止

## M1 已实现（骨架）

## 构建

```zsh
./build.sh        # 编译二进制
./build.sh app    # 编译并打包 .app（ad-hoc 签名）
```

冒烟（无 GUI 环境下验证电源断言）：

```zsh
TANGO_AUTOSTART=1 ./build/Tango &
pmset -g assertions | grep -i "PreventUserIdleSystemSleep"
# 看到 "Tango Keep Awake" 即生效；kill 后断言消失
```

## 路线图

- M1 菜单栏骨架 + Keep Awake ✅
- M2 截图（区域/标注）+ 编辑画布 + 钉图 ✅
- M2.1 窗口悬停识别 + 单窗口截图 ✅（粒子关闭动画、长截图留 M3.5 打磨）
- M3 平滑滚动、音效、Dock REVEAL、摇动聚焦、充电上限 ✅（Dock 窗口预览留 M3.5，依赖辅助功能 API）
- M4 合盖助手（特权 Helper）、多语言、Sparkle 更新

## 已知环境问题（本机）与已做的适配

1. `/Library/Developer/CommandLineTools/usr/include/swift/` 下曾同时残留 2023-08 的旧
   `module.modulemap` 与 2025-12 的 `bridging.modulemap`（均定义 `SwiftBridging`）——
   已移走旧文件（备份为 `module.modulemap.bak`），SwiftBridging 报错消除。
2. 默认 `MacOSX.sdk` 与 6.2.3 编译器不匹配：构建脚本固定使用 `MacOSX15.4.sdk`。
3. CLT SDK 的 IOKit 模块图没有 `IOKit.power_management`（Xcode 覆盖层名称），
   代码使用等效的 `IOKit.pwr_mgt` 子模块。
4. SDK 15.4 的 Observation 宏与 6.2.3 编译器不兼容，状态管理用 `ObservableObject`
   + `@Published`（Combine）替代 `@Observable`。装 Xcode 后可两者改回。

修复方式（任选其一，需要你本机执行）：

```zsh
# 方式 A：移除残留的旧 modulemap（最小改动）
sudo mv /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap \
        /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap.bak

# 方式 B：重装 Command Line Tools（更彻底，能一并修复 SPM）
sudo rm -rf /Library/Developer/CommandLineTools
xcode-select --install
```

修复后运行 `./build.sh` 即可编译；装了 Xcode 后可把构建改为标准 `swift build` / xcodebuild。

## UI 1.0（品牌化）

- 品牌：**Tango**（Bundle ID `app.tango.Tango`），强调色**爱马仕橙 #F37021**（`Brand.swift`）
- 设置窗口（`SettingsShell.swift`）：顶部深色 STATUS 总览卡（双列 6 项功能实时状态点）+
  2×3 网格标签导航（选中态右上实心橙点）+ 内容区 + 底部字距品牌字 `T A N G O`
- 菜单面板（`MenuPanel.swift`）：字距品牌头 + 状态红点、行尾 chevron、胶囊分段控件、
  橙色刻度滑块
- 子设置行（`SubRow`）：垂直引导线 + 缩进（窗口页快捷键/再次按下行）
- 快捷键冲突检测：注册失败时设置页显示橙色警告（`HotkeyCenter.registerFailed`）

## 发布到 GitHub（每个版本）

- **版本号唯一来源**：仓库根目录 `VERSION`。`build.sh` 把它写进 `Info.plist`，UI 用
  `AppVersion.display` 读取——代码里不再出现硬编码版本号。
- **一键发布**：`./release.sh 1.1.0 "更新说明"` 或 `./release.sh --bump patch`
  （写 VERSION → 提交 → 打 tag `vX.Y.Z` → 构建 → `dist/Tango-X.Y.Z.zip` → 推送 → `gh release create`）
- **CI**：`.github/workflows/release.yml` 在 push `v*` tag 时用 macos-15 runner 构建并创建 Release
- **前置**：`gh auth login`；`git remote add origin <你的仓库 URL>`
- 首次提交：`git init -b main && git add -A && git commit -m "chore: initial commit"`

## 设计自检快照（DESIGN.md §7）

```zsh
TANGO_SNAPSHOT=$PWD/build/light.png ./build/Tango.app/Contents/MacOS/Tango
TANGO_SNAPSHOT=$PWD/build/dark.png TANGO_SNAPSHOT_DARK=1 ./build/Tango.app/Contents/MacOS/Tango
```

仅环境变量开启时生效：打开设置窗口 → 导出窗口内容 PNG → 退出。

## 产品范围（v1.2 收敛）

**保留并继续打磨**：截屏（区域/窗口/整屏/上次区域 + 标注编辑 + 钉图）、防休眠（时长/屏幕常亮/低电量自动停/合盖待做）、Dock 唤出速度（REVEAL）、充电上限（SMC）、界面音效、通用（开机自启/图标/更新）。

**暂不做（以后产品成型再决定）**：Dock 窗口预览、⌘Tab 窗口预览、平滑滚动 / 反转滚动、摇动聚焦（专注）、隐藏所有窗口（整理）。
对应代码保留在仓库，但界面入口与引擎启动已移除（SettingsShell 收敛为 截屏 / 电源 / Dock / 通用 四模式）。

**后续参考清单（来自公开更新日志）**：
- 截屏：✅ 截图后右下角卡片（复制/存储/编辑/钉图，非编辑模式）、✅ 上次区域（R）、✅ 整屏（回车）、✅ 序号标注、✅ 取景时按 5 临时关闭立即编辑、✅ ⌘ 慢速微调+放大镜；⬜ 裁切（Crop）
- 充电图：功率 / 电压 / 电流 / 瓦数，充电线、外接设备、芯片、电池详情
- 防休眠：时长 5 分钟–8 小时或不限时长；低电量 10% 自动结束；App 触发自动化
- 合盖助手（本地特权 helper，方案 B）：✅ v1.7.0 已实现 `tango-helper`（SleepDisabled 接管/恢复 + launchd 每 20s `watch` 崩溃/重启自愈 + 一键安装/卸载 + sudoers NOPASSWD 免密开关）；⬜ 合盖后内建屏点亮（待实机验证）；⬜ 充电上限 CHTE 维护循环（待做）
