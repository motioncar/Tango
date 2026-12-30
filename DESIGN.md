# Tango 设计规范（DESIGN.md）

> 本文件是 Tango **前端/UI 的唯一事实来源（single source of truth）**。
> 任何新增或修改 SwiftUI 界面的工作，动手前必须先读本文件，落地时禁止使用未在本文件中登记的魔法数字。
> 选型依据：参考公开设计规范，macOS 原生工具以 **Apple HIG 为主锚点**，叠加 **Microsoft Fluent 2 的 4px 间距刻度**补齐 HIG 不给硬数字的部分。

---

## 0. 三条铁律

1. **禁止魔法数字**：padding / spacing / frame 宽高 / cornerRadius / 字号，只能用下面 §2–§5 登记的 token。
   - ❌ `Spacer().padding(.leading, 137)` ✅ `Space.lg`
   - ❌ `.cornerRadius(7)` ✅ `Radius.md`
2. **间距必须是 4 的倍数**（唯一例外见 §2 的 hairline/space 阶梯，本身也在刻度表内）。
3. **改完必须渲染自检**：见 §7 检查清单，实际截图看对齐、留白、层级、暗色模式。

---

## 1. 设计锚点与优先级

| 层级 | 来源 | 用于 |
|---|---|---|
| 主 | **Apple Human Interface Guidelines** | 原生控件、SF 字体、系统色、明暗模式、窗口/菜单栏行为 |
| 刻度 | **Fluent 2（4px 基线）** | 间距、留白、组件尺寸的统一数字刻度 |
| 品牌 | Tango 自有 | 强调色 爱马仕橙 `#F37021`、字距 wordmark |

原则：**优先用系统语义色/系统控件**（`Color(nsColor:)`、`.primary`、`.secondary`、`Toggle`/`Slider` 原生样式），只在品牌强调和自定义组件上落自己的 token。不自造颜色、不自造控件外观来"好看"——原生一致性 > 花哨。

---

## 2. 间距刻度（Spacing Scale，4px 基线）

Token 定义在 `Sources/Tango/DesignTokens.swift`。所有值为 4 的倍数：

| Token | 值 | 典型用途 |
|---|---|---|
| `space.xxs` | 2 | 图标与文字贴合、caption 微调（唯一非 4 倍数例外） |
| `space.xs`  | 4 | 行内小组件间距、chip 内 gap |
| `space.sm`  | 8 | 卡片内边距、控件间默认间距 |
| `space.md`  | 12 | 分组之间、区块内段落间距 |
| `space.lg`  | 16 | 区块之间、页面外边距（默认 content margin） |
| `space.xl`  | 24 | 大分区、页面上下留白 |
| `space.xxl` | 32 | 顶层模块间隔 |
| `space.xxxl`| 48 | 空状态/首屏呼吸区 |

规则：
- 页面/卡片外边距默认 `lg(16)`；同组控件间 `sm(8)`；组间 `md(12)` 或 `lg(16)`。
- 一个界面里出现的间距档位**不超过 4 种**，避免"到处都是不同数字"。

## 3. 布局尺寸（Layout）与组件尺寸（Icon / Stroke）

窗口与面板：

| Token | 值 | 用途 |
|---|---|---|
| `Layout.settingsWidth` | 640 | 设置窗口宽（网格标签导航布局，无侧栏） |
| `Layout.settingsHeight` | 620 | 设置窗口高 |
| `Layout.menuPanelWidth` | 300 | 菜单栏下拉面板宽 |

控件与字段：

| Token | 值 | 用途 |
|---|---|---|
| `Layout.controlFieldWidth` | 220 | 滑块常规宽 |
| `Layout.controlFieldNarrow` | 90 | 快捷键/数字输入框 |
| `Layout.pickerWide` | 320 | 6 档分段选择（修饰键） |
| `Layout.pickerMedium` | 200 | 工具/选项分段选择 |
| `Layout.pickerNarrow` | 160 | 2 档分段选择 |
| `Layout.sliderNarrow` | 150 | 次级滑块（充电上限） |
| `Layout.numberField` | 36 | 数值显示列宽 |
| `Layout.rowHeight` | 28 | 设置行最小可点击高度 |

组件尺寸：

| Token | 值 | 用途 |
|---|---|---|
| `Icon.dotSm` | 6 | 行内状态点（面板行、胶囊内圆点） |
| `Icon.dotMd` | 8 | 卡片状态点、面板头部状态点 |
| `Icon.dotLg` | 10 | 标签按钮选中圈 |
| `Icon.swatch` | 16 | 编辑器调色板色块 |
| `Stroke.hairline` | 1 | 描边/分隔线 |
| `Stroke.regular` | 1.5 | 强调描边、子设置引导线 |

## 4. 圆角（Radius）

| Token | 值 | 用途 |
|---|---|---|
| `radius.sm` | 6 | 小 chip、缩略图 |
| `radius.md` | 8 | 卡片、按钮背景块 |
| `radius.lg` | 12 | 面板、悬浮窗 |
| `radius.capsule` | — | 胶囊开关/状态点，用 `Capsule()` 不用数字 |

## 5. 字号 / 字重（Type）—— 优先用系统 Text Style

| Token | 对应 | 用途 |
|---|---|---|
| `.largeTitle/.title` | 系统 | 页面主标题 |
| `type.headline` | `.headline` | 分组标题 |
| `type.body` | `.body` | 正文/行标签 |
| `type.callout` | `.callout` | 次级说明 |
| `type.caption` | `.caption` | 辅助文字、状态、副标题 |
| `type.caption2` | `.caption2` | 角标、极小说明 |
| 数字对齐 | `.monospacedDigit()` | 所有会变动的数字（时长、百分比、坐标） |
| `Type.trackingLabel` | 1.5 | 微型分栏标签（STATUS / MODULE）的字距 |

**禁止**用手写 `.system(size:)` 去造常规字号；只有品牌 wordmark、图标等特殊场景才用固定 size（沿用 `Brand.wordmark`）。

## 5.5 深色仪表盘（Hero，电源模式头部）

`DesignTokens.swift` 的 `enum Hero`：`Hero.bg`（深色卡底 #1C1C1F）、`Hero.text / dim / faint`（白字三级）、`Hero.digitBG`（数字/节点底）、`Hero.clockFont / numberFont`（等宽数字字体）、`Hero.clockDigitWidth/Height`（翻页钟格）、`Hero.nodeWidth`（系统/电池节点宽）、`Hero.dot`（状态点）。只用于 电源模式 的 STATUS 仪表盘（`PowerHero`），其他模式继续用系统语义色的通用 STATUS 卡。

## 6. 色彩（Color）

- **强调色**：`Brand.orange` = `#F37021`（爱马仕橙）。语义：主行动、选中态、开关开启、进度。
- **强调色弱背景**：`Ink.accentBG` = `Brand.orange.opacity(0.15)`（选中标签底/开关底色）。
- **橙色文字**：小字号橙色文字用 `Ink.accentText`（随明暗自适应，浅色深橙 / 暗色亮橙，保证对比度）；图形强调（圆点/边框/开关/滑块）继续用 `Ink.accent` = #F37021。
- **语义中性色**：一律走系统 —— `.primary`（主文本）、`.secondary`（次文本）、`Color(nsColor: .windowBackgroundColor / controlBackgroundColor / underPageBackgroundColor)`（分层背景）。
- **状态点**：开=`Ink.accent`，关=`Ink.dotOff`；弱描边/引导线=`Ink.borderSubtle`。
- 不自定义 hex 中性色；暗色模式靠系统语义色自动适配，**所有新界面必须实测暗色**。
- 卡片上的文字不要硬编码 `.white`（浅色模式下没有对比度）——用 `Ink.textPrimary / .textSecondary`。

---

## 7. 视觉自检闭环（每次改 UI 后必做）

1. `./build.sh app` 编译通过、无新增警告。
2. 实际启动 `build/Tango.app`，打开被改动的窗口/面板。
3. 截图核对：
   - [ ] 对齐：同行控件基线/右侧对齐一致，无 1–3px 错位
   - [ ] 留白：间距全部来自 §2 档位，无魔法数字
   - [ ] 层级：标题/正文/辅助三级字号对比清晰
   - [ ] 明暗模式：切到暗色无脏色、无低对比文字
   - [ ] 响应式/边界：窗口拉到最小宽不破版
4. 发现问题→改 token 使用（**不要**为了迁就布局去新增一个中间值档位）→重跑截图。

## 8. 迁移说明

- 2026-12-30：`SettingsShell / MenuPanel / SettingsView / SettingsTabs / PinWindow / AnnotationEditor` 已全部迁移到 token（`DesignTokens.swift`），这六个 UI 文件中不再有散落数字；常规文本字号全部走系统 Text Style（仅 `Brand.wordmark` 按例外保留固定 size）。
- 约束：新增 UI 文件必须从第一行起就用 token；`DesignTokens.swift` 新增档位时必须同步登记到本文件 §2–§6。
- 版本号：UI 里禁止硬编码版本字符串，统一读 `AppVersion.display`（来源于 Info.plist ← 根目录 `VERSION` 文件）。
