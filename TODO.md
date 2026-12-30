# Tango — 待办 / 已定事项

## 已定、待做

- [x] **品牌字体：Instrument Sans**（SIL OFL）：已拷入 `Resources/Fonts/InstrumentSans.ttf` + `OFL.txt`；
      `build.sh` 打包进 `Contents/Resources/Fonts`，Info.plist `ATSApplicationFontsPath=Fonts`，另在 `FontRegistrar` 里用
      `CTFontManagerRegisterFontsForURL` 显式注册（实测 `NSFont(name:"Instrument Sans")` 可用）。
      用于 `Brand.wordmark()`、Hero 翻页钟/大数字、HeroLabel、SectionTitle（`.custom("Instrument Sans", size:).weight(...)`）。
- [x] **应用图标**：采用用户提供的「橙色折叠 T」图标。已裁切透明边距（bbox 1199→920 居中到 1024）→
      `Resources/AppIcon.icns` + `Resources/AppIcon-1024.png`，build.sh 已打包并写 `CFBundleIconFile=AppIcon`。
      （备用：黑色丝带剪影 `t/黑色折叠丝带T图标.png` 可做菜单栏 template 图标，待定）
- [ ] **音效工程**：外包给同事 —— 需求文档 + 参考图已打包在 `docs/sfx/`（`需求文档.md`、`参考-音效命名对照.md`、`参考图/`），等交付后接入 `SoundCenter`（P0 11 个：ui-click / switch-on/off / fader-step/tick / rotary-step / lever-throw / shot-shutter / key-copy / key-pin / key-save）。
- [x] **合盖助手（方案 B，v1.7.0）**：`Sources/Helper/main.swift` → `tango-helper`（打包在 `Contents/Resources/tango-helper`）。
      安装（一次管理员授权）：`/Library/PrivilegedHelperTools/app.tango.helper` + `/etc/sudoers.d/tango-helper`（%admin NOPASSWD 仅限该 helper）+
      `/Library/LaunchDaemons/app.tango.helper.plist`（RunAtLoad + StartInterval 20 → `watch`）。
      运行时 `sudo -n helper set-sleep 1 --pid <Tango pid>`：记 prior → `pmset -a disablesleep 1`（macOS 26 的 pmset 在 `/usr/bin/pmset`）→ 写 `/Library/Application Support/Tango/helper-state.json`（prior/ownerPid/bootTime）。
      恢复路径三选一：App 正常退出 `applicationWillTerminate` 立即 `set-sleep 0`；崩溃/强杀由 `watch` 20s 内恢复；重启后 bootTime 不匹配 → RunAtLoad `watch` 恢复 prior。
      已实测：engage → pmset SleepDisabled=1；watch 不误恢复；kill -9 后 2s 恢复；正常退出立即恢复；重启后自恢复（bootTime 逻辑）。`status` 免 root 只读。
- [ ] **合盖后内建显示器保持点亮**：待「合盖保持唤醒」实机验证（合盖）后单独验证；参考的 `AppleClamshellCausesSleep` 走私有 `IOPMSetSystemPowerSetting`，不保证有效。
- [ ] **充电上限（CHTE 写入 + 维护循环）**：需要复用合盖助手（root）；本机只有 CHTE（ui32），写入+10s 维护循环 + SOC 上下限待做。
- [ ] 自动更新（Sparkle 或轻量检查）：未实现，「自动检查更新 / 有新版本时」目前仅保存偏好。
- [ ] 多语言（7 语言）：`language` 偏好未生效。
- [x] GitHub 同步已恢复（2026-12-30 网络恢复后）：main 推到 v1.5.0，v1.2.0–v1.5.0 的 tag 已推，
      v1.2.0–v1.5.0 共 10 个 Release 已补发（zip 资产齐全）。注意：git push 走 `-c http.version=HTTP/1.1` 更稳。

## 已完成（近况）

- 截屏：选区/放大镜/像素级/标注编辑器/钉图/权限修复（v1.2.x）
- 电源：SMC 80 字节层、PowerFlow 遥测、深色 STATUS 仪表盘（AWAKE 翻页钟 + 充电流 + 节点详情）、AUTOMATION 自动化（v1.3–1.4）
- UI：HeroCard 网格/高光/阴影、标签按钮重做、自绘控件（IconModePicker / SoundKnob / ExitLever / TickSlider）
