# DEEIX-AI/winc 16 种内置明暗主题调研与 CloveCOM 集成方案

> **调研日期**：2026-12-08  
> **一手源码来源**：[`DEEIX-AI/winc`](https://github.com/DEEIX-AI/winc)（Rust 工作区 `crates/winc-app`、`crates/winc-config`、`crates/winc-i18n`）  
> **目标集成环境**：CloveCOM（Flutter Windows 桌面应用，Dart `^3.14.0` / Flutter `>=3.50.1`，强制 Impeller 渲染后端，`material_ui` + `AppDesignTokens` 设计系统）

---

## 1. Winc 内置 16 种明暗主题一手源码调研

### 1.1 主题总览（8 浅色 + 8 深色）

Winc 在 [`crates/winc-app/src/theme/list.rs#L103-L152`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/list.rs#L103-L152) 通过静态数组 `BUILT_INS: [BuiltIn; 16]` 注册了全部 16 套内置主题，按 `Tokens::dark` 分为 **8 套浅色主题**与 **8 套深色主题**，并分为三个系列：

1. **Winc 系列**（[`theme/winc.rs`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/winc.rs)）：两浅两深，按 OKLCH 等明度/彩度与 WCAG 对比度约束（正文 ≥ 7:1、次要文字/注释 ≥ 4.5:1、语法色 ≥ 6:1）设计，为默认系列。
2. **经典系列**（[`theme/palettes.rs`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/palettes.rs)）：四浅四深，覆盖高对比经典编辑器风格（含部分 `adjust_light` / `adjust_ember` 覆写）。
3. **「幕」系列（Veil）**（[`theme/veil.rs`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/veil.rs)）：两浅两深，专为 30% 不透明度窗口背景图透出场景设计（最坏情况下仍满足正文 ≥ 6.5:1、语法色 ≥ 4.5:1）。

多语言显示名称定义在 [`crates/winc-i18n/locales/zh-CN/settings.ftl`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-i18n/locales/zh-CN/settings.ftl) 与 [`en-US/settings.ftl`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-i18n/locales/en-US/settings.ftl)：

| 序号 | 主题 ID | 中文显示名 | 英文显示名 | 明暗分类 | 所属系列 | 源码常量 / 定义位置 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `winc-day` | Winc 晴昼 | Winc Daylight | Light（默认浅色） | Winc | `WINC_DAY` / `WINC_DAY_TOKENS` (`theme/winc.rs#L125-L173`) |
| 2 | `winc-paper` | Winc 宣纸 | Winc Rice Paper | Light | Winc | `WINC_PAPER` / `WINC_PAPER_TOKENS` (`theme/winc.rs#L178-L226`) |
| 3 | `sky` | 晴空 | Clear Sky | Light | 经典 | `LIGHT` / `LIGHT_TOKENS` + `adjust_light` (`theme/palettes.rs#L67-L124`) |
| 4 | `paper` | 素纸 | Plain Paper | Light | 经典 | `PAPER` / `PAPER_TOKENS` (`theme/palettes.rs#L248-L296`) |
| 5 | `vermilion` | 朱砂 | Vermilion | Light | 经典 | `VERMILION` / `VERMILION_TOKENS` (`theme/palettes.rs#L302-L350`) |
| 6 | `mist` | 晨雾 | Morning Mist | Light | 经典 | `MIST` / `MIST_TOKENS` (`theme/palettes.rs#L410-L458`) |
| 7 | `veil-snow` | 雪幕 | Snow Veil | Light | 幕（Veil） | `VEIL_SNOW` / `VEIL_SNOW_TOKENS` (`theme/veil.rs#L118-L166`) |
| 8 | `veil-linen` | 纱幕 | Linen Veil | Light | 幕（Veil） | `VEIL_LINEN` / `VEIL_LINEN_TOKENS` (`theme/veil.rs#L169-L217`) |
| 9 | `winc-night` | Winc 夜航 | Winc Night Flight | Dark（默认深色） | Winc | `WINC_NIGHT` / `WINC_NIGHT_TOKENS` (`theme/winc.rs#L19-L67`) |
| 10 | `winc-slate` | Winc 远山 | Winc Distant Hills | Dark | Winc | `WINC_SLATE` / `WINC_SLATE_TOKENS` (`theme/winc.rs#L71-L119`) |
| 11 | `ink` | 墨蓝 | Ink Blue | Dark | 经典 | `DARK` / `DARK_TOKENS` (`theme/palettes.rs#L13-L61`) |
| 12 | `ember` | 炭火 | Ember | Dark | 经典 | `EMBER` / `EMBER_TOKENS` + `adjust_ember` (`theme/palettes.rs#L130-L189`) |
| 13 | `midnight` | 深夜 | Midnight | Dark | 经典 | `MIDNIGHT` / `MIDNIGHT_TOKENS` (`theme/palettes.rs#L195-L243`) |
| 14 | `dusk` | 暮紫 | Dusk | Dark | 经典 | `DUSK` / `DUSK_TOKENS` (`theme/palettes.rs#L356-L404`) |
| 15 | `veil-night` | 夜幕 | Night Veil | Dark | 幕（Veil） | `VEIL_NIGHT` / `VEIL_NIGHT_TOKENS` (`theme/veil.rs#L16-L64`) |
| 16 | `veil-umber` | 檀幕 | Umber Veil | Dark | 幕（Veil） | `VEIL_UMBER` / `VEIL_UMBER_TOKENS` (`theme/veil.rs#L67-L115`) |

---

### 1.2 结构体定义与编译期派生机制

Winc 采用「**极简输入 `Tokens` → 编译期统一派生 `Palette`**」的双层结构（[`crates/winc-app/src/theme.rs`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme.rs)）：

#### (1) 输入令牌 `Tokens`（`theme.rs#L315-L358`）

每个主题只需声明 17 个基础字段，即可保证所有主题拥有一致的层次感与对比度：

- **外观标识**：`dark: bool`、`tinted_tab: bool`（当前标签是否带强调色底/边）
- **表面色**：`frame`（窗框/状态栏）、`card`（侧栏与编辑区共用卡片底色）、`popup`（菜单/快速打开/设置浮层）
- **文字色**：`text`（正文）、`text_muted`（次要文字/目录名）、`text_dim`（占位符/快捷键提示）
- **强调色**：`accent`（细线、图标、链接字）、`accent_fill`（主按钮、勾选框等整块填充，上方文字固定取纯白 `#FFFFFF`）
- **状态与 Git 色**：`error`、`warning`、`git: [Color; 4]`（修改、新增、删除、冲突）
- **编辑区基础**：`selection`（选区底色）、`gutter: [Color; 2]`（普通行号、当前行号）
- **语法高亮**：`syntax: [Color; 10]`（依次为：`[0]` 正文、`[1]` 关键字、`[2]` 类型/内建名、`[3]` 字符串、`[4]` 数字、`[5]` 注释、`[6]` 函数、`[7]` 装饰器、`[8]` 属性名、`[9]` 变量展开起止符）
- **终端调色板**：`ansi: [Color; 16]`（标准 8 色 + 高亮 8 色）

#### (2) 运行时调色板 `Palette` 与派生规则（`theme.rs#L34-L200`, `Palette::build` `#L398-L502`）

`const fn mix(fg, bg, t)`（`#L361-L368`）执行不透明线性插值，`ink` 在深色下取 `WHITE`（`#FFFFFF`）、浅色下取 `BLACK`（`#000000`）：

| `Palette` 字段 | 用途 | `Palette::build` 派生规则（Dark / Light） |
| --- | --- | --- |
| `frame_bg` / `sidebar_bg` / `editor_bg` / `popup_bg` | 窗口底、侧栏、编辑区、浮层 | 直接取 `t.frame` / `t.card` / `t.card` / `t.popup` |
| `tab_fill` / `tab_edge` | 当前标签底色与描边 | `tinted_tab=true`: `mix(accent_fill, card, 0.24 / 0.10)` 与 `0.60 / 0.45`；`false`: `mix(ink, card, 0.085 / 0.04)` 与 `0.14 / 0.11` |
| `group_bg` | 设置分组卡片底色 | `mix(ink, card, 0.035 / 0.03)` |
| `border` / `popup_border` | 分隔线 / 浮层描边 | `border`: `mix(ink, card, 0.07 / 0.09)`；`popup_border`: `ink.alpha(0.09 / 0.08)` |
| `shadow` / `scrim` / `scrim_strong` | 浮层阴影与遮罩 | `shadow`: `BLACK.alpha(0.50 / 0.14)`；`scrim`: `BLACK.alpha(0.40 / 0.08)`；`scrim_strong`: `BLACK.alpha(0.50 / 0.30)` |
| `hover` / `current_file` | 悬停底 / 当前文件行 | `hover`: `ink.alpha(0.05 / 0.045)`；`current_file`: `ink.alpha(0.08 / 0.07)` |
| `selected` / `selected_inactive` / `selected_unfocused` | 列表选中态 | `selected`: `mix(accent_fill, card, 0.32 / 0.16)`；`inactive`: `mix(ink, card, 0.12 / 0.07)`；`unfocused`: `mix(accent_fill, card, 0.16 / 0.08)` |
| `current_line` / `caret` | 当前行 / 光标竖线 | `current_line`: `ink.alpha(0.03 / 0.025)`；`caret`: `mix(WHITE, t.text, 0.4)` / `BLACK` |
| `selection` / `selection_inactive` | 选区 / 失焦选区 | `t.selection`；`mix(t.selection, mix(ink, card, 0.12 / 0.08), 0.3)` |
| `indent_guide` / `indent_guide_active` | 缩进参考线 | `ink.alpha(0.07 / 0.08)` 与 `ink.alpha(0.20 / 0.24)` |
| `search_match` / `search_current` | 查找匹配底色 | `t.git[1].alpha(0.34 / 0.24)` 与 `t.git[1].alpha(0.62 / 0.46)` |
| `match_brace` / `occurrence` | 括号匹配 / 同词高亮 | `ink.alpha(0.12 / 0.10)` 与 `t.accent.alpha(0.14 / 0.10)` |
| `scrollbar` / `scrollbar_active` | 滚动条滑块 | `ink.alpha(0.16 / 0.18)` 与 `ink.alpha(0.32 / 0.36)` |
| `diff_modified` / `diff_added` / `diff_deleted` | 差异四层着色 (`DiffShade`) | `shade(mark, card, dark)` 按 `[0.21, 0.36, 0.46, 0.75]`（深）或 `[0.16, 0.30, 0.42, 0.62]`（浅）混合；删除用中性灰 `#9DA1A8` / `#70737D` |

> **特例覆写**：
> - `sky`（`adjust_light`，`palettes.rs#L118-L124`）：`current_line = #F5F8FE`、`occurrence = #EDEBFC`。
> - `ember`（`adjust_ember`，`palettes.rs#L181-L189`）：`search_match = #32593D`、`search_current = #3F7F4E`、`match_brace = #3B514D`、`occurrence = #344134`。

---

### 1.3 全部 16 种主题精确色值表

#### A. 核心 UI 与编辑区 Token（8 浅色 + 8 深色）

| 主题 ID | `frame` | `card` | `popup` | `text` | `text_muted` | `text_dim` | `accent` | `accent_fill` | `selection` | `gutter` (普通 / 当前) | `error` | `warning` | `tinted_tab` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `winc-day` | `#E9EBEF` | `#FBFBFC` | `#FFFFFF` | `#24272E` | `#5C6370` | `#9AA0AB` | `#2B66D2` | `#2B66D2` | `#C9DCFA` | `#A4AAB5` / `#5A606B` | `#C2373A` | `#9A6200` | `true` |
| `winc-paper` | `#EAE6DE` | `#F7F4EE` | `#FCFAF6` | `#2A2824` | `#5F5A52` | `#9C968C` | `#2A62C8` | `#2A62C8` | `#D6E0EE` | `#A9A398` / `#5F5A52` | `#BB3434` | `#935C00` | `true` |
| `sky` | `#EBECF0` | `#FFFFFF` | `#FFFFFF` | `#1E1F22` | `#6C707E` | `#A8ADBD` | `#3574F0` | `#3574F0` | `#A6D2FF` | `#AEB3C2` / `#767A8A` | `#E55765` | `#C27D04` | `true` |
| `paper` | `#F0F0F0` | `#FFFFFF` | `#FFFFFF` | `#3B3B3B` | `#6E6E6E` | `#A0A0A0` | `#005FB8` | `#005FB8` | `#ADD6FF` | `#6E7681` / `#171184` | `#C72E0F` | `#BF8803` | `false` |
| `vermilion` | `#EFF2F5` | `#FFFFFF` | `#FFFFFF` | `#1F2328` | `#656D76` | `#8C959F` | `#0969DA` | `#1F883D` | `#B6DCFF` | `#8C959F` / `#1F2328` | `#CF222E` | `#9A6700` | `false` |
| `mist` | `#E8E8E9` | `#FAFAFA` | `#FFFFFF` | `#383A42` | `#696C77` | `#A0A1A7` | `#4078F2` | `#4078F2` | `#E5E5E6` | `#9D9D9F` / `#383A42` | `#E45649` | `#C18401` | `false` |
| `veil-snow` | `#EDEFF2` | `#FCFCFD` | `#FFFFFF` | `#14171C` | `#4C5462` | `#717986` | `#194DA8` | `#194DA8` | `#C4D8F7` | `#737883` / `#2C323C` | `#831C16` | `#5E3D00` | `true` |
| `veil-linen` | `#F0ECE4` | `#FDFBF7` | `#FFFFFF` | `#1C1814` | `#574E42` | `#7D7365` | `#7C4307` | `#7C4307` | `#F0DDBF` | `#80786B` / `#362F27` | `#801F16` | `#5E3D00` | `true` |
| `winc-night` | `#15171C` | `#1B1E24` | `#23272E` | `#D4D8DF` | `#959CA8` | `#656C78` | `#78AEF2` | `#3D6FC4` | `#2C4468` | `#4E5562` / `#A9B0BC` | `#F07F7F` | `#E2BA6A` | `true` |
| `winc-slate` | `#1E2127` | `#252930` | `#2C3038` | `#CED3DB` | `#99A0AC` | `#6C7380` | `#7DB2F2` | `#4472C2` | `#35496B` | `#575E6B` / `#ADB4BF` | `#F08585` | `#E2BD70` | `true` |
| `ink` | `#101114` | `#181A1E` | `#212328` | `#DFE1E5` | `#8C9098` | `#5F636B` | `#548AF7` | `#3574F0` | `#214283` | `#4B5059` / `#A1A3AB` | `#F75464` | `#F2C55C` | `true` |
| `ember` | `#313335` | `#2B2B2B` | `#3C3F41` | `#BBBBBB` | `#8C8C8C` | `#666666` | `#589DF6` | `#365880` | `#214283` | `#606366` / `#A4A3A3` | `#FF6B68` | `#BBB529` | `true` |
| `midnight` | `#181A1C` | `#121514` | `#1E2022` | `#C0C2C1` | `#8C8E90` | `#5E6163` | `#3FA2CC` | `#2A7BA3` | `#264F78` | `#6E7681` / `#CCCCCC` | `#F48771` | `#CCA700` | `false` |
| `dusk` | `#1E2227` | `#282C34` | `#2F343E` | `#ABB2BF` | `#929BAB` | `#737D8F` | `#61AFEF` | `#4D78CC` | `#3E4451` | `#5C6370` / `#ABB2BF` | `#E06C75` | `#E5C07B` | `false` |
| `veil-night` | `#0A0B0D` | `#101114` | `#1C1E23` | `#F4F5F8` | `#A8AFBC` | `#828995` | `#8DBBFF` | `#3A6FCC` | `#2B4A78` | `#848992` / `#C9CFD7` | `#FFBFBF` | `#F1C97B` | `true` |
| `veil-umber` | `#0D0B09` | `#14110E` | `#221D18` | `#F8F5EF` | `#B8AD9E` | `#91877A` | `#F0B463` | `#9A5E14` | `#4A3A22` | `#8F887D` / `#D7CDBE` | `#FFBFB7` | `#F2C96D` | `true` |

#### B. 语法高亮 `syntax[10]` Token（用于代码编辑器 / 协议脚本映射）

| 主题 ID | `text` [0] | `keyword` [1] | `builtin` [2] | `string` [3] | `number` [4] | `comment` [5] | `function` [6] | `decorator` [7] | `property` [8] | `interp` [9] |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `winc-day` | `#24272E` | `#A43E3A` | `#156686` | `#1D691A` | `#58309D` | `#6B717D` | `#0A59CA` | `#574504` | `#7E2166` | `#0A59CA` |
| `winc-paper` | `#2A2824` | `#9C3934` | `#12607E` | `#1B6318` | `#542D96` | `#6A665E` | `#0954C0` | `#524000` | `#781E5F` | `#0954C0` |
| `sky` | `#080808` | `#0033B3` | `#871094` | `#057414` | `#1750EB` | `#767676` | `#00627A` | `#736207` | `#871094` | `#0033B3` |
| `paper` | `#1F1F1F` | `#0000FF` | `#1F6B82` | `#A31515` | `#06724A` | `#008000` | `#795E26` | `#A500CE` | `#001080` | `#005FB8` |
| `vermilion` | `#1F2328` | `#C11F2A` | `#953800` | `#0A3069` | `#0550AE` | `#6E7781` | `#7547C9` | `#116329` | `#0550AE` | `#0A3069` |
| `mist` | `#383A42` | `#A325A1` | `#825800` | `#336C33` | `#9A4900` | `#737378` | `#2F5BBB` | `#016693` | `#A73D33` | `#2F5BBB` |
| `veil-snow` | `#14171C` | `#70310A` | `#064B4E` | `#164D2A` | `#602E76` | `#565E6B` | `#14408A` | `#574000` | `#792441` | `#14408A` |
| `veil-linen` | `#1C1814` | `#742D0B` | `#164B48` | `#334A13` | `#6A2D5C` | `#655C4F` | `#5C3E00` | `#1F437B` | `#7B2435` | `#5C3E00` |
| `winc-night` | `#D4D8DF` | `#D7915C` | `#6DDAD6` | `#75B18B` | `#C28EC4` | `#7F8796` | `#6FB7F0` | `#E4CF7A` | `#F9AEB9` | `#78AEF2` |
| `winc-slate` | `#CED3DB` | `#DB9763` | `#72DCD8` | `#7DB892` | `#C895CA` | `#8A92A0` | `#76BCF2` | `#E6D282` | `#F9B3BE` | `#9ECBFF` |
| `ink` | `#BCBEC4` | `#CF8E6D` | `#C77DBB` | `#6AAB73` | `#2AACB8` | `#7A7E85` | `#56A8F5` | `#B3AE60` | `#C77DBB` | `#548AF7` |
| `ember` | `#A9B7C6` | `#CC7832` | `#9876AA` | `#6A8759` | `#6897BB` | `#808080` | `#FFC66D` | `#BBB529` | `#9876AA` | `#589DF6` |
| `midnight` | `#CCCCCC` | `#569CD6` | `#4EC9B0` | `#CE9178` | `#B5CEA8` | `#6A9955` | `#DCDCAA` | `#C586C0` | `#9CDCFE` | `#3FA2CC` |
| `dusk` | `#ABB2BF` | `#C678DD` | `#E5C07B` | `#98C379` | `#D19A66` | `#8993A5` | `#61AFEF` | `#56B6C2` | `#E06C75` | `#61AFEF` |
| `veil-night` | `#F4F5F8` | `#F5C5A1` | `#7FE3DE` | `#A3DBB3` | `#E3C4E8` | `#A2A9B6` | `#A3D3FF` | `#F0D987` | `#FFBDC8` | `#8DBBFF` |
| `veil-umber` | `#F8F5EF` | `#F6C4A6` | `#9FDACB` | `#C1D79D` | `#EAC4DA` | `#B0A89C` | `#F2CE7A` | `#B7D1F2` | `#F7C3B6` | `#F0B463` |

*(注：每套主题均额外自带完整的 16 色 `ansi[16]` 终端调色板，定义于上述同一 `*_TOKENS` 常量中，可直接用于 `TerminalColorScheme.fromAnsi`。）*

---

### 1.4 主题注册、切换、持久化与渲染机制

1. **注册与加载**：[`Themes::built_in()`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/list.rs#L165-L186) 将 `BUILT_INS` 按 `tokens.dark` 拆入 `light: Vec<ThemeEntry>` 与 `dark: Vec<ThemeEntry>`（各自首项为默认主题：`winc-day` 与 `winc-night`）。[`Themes::load()`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/theme/list.rs#L195) 追加用户自定义 JSON 主题。
2. **持久化**：[`Config`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-config/src/config.rs#L180-L184) 与 [`config/fields.rs#L134-L156`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-config/src/config/fields.rs#L134-L156) 持久化三个顶层 JSON 键：
   - `"theme"`: `"auto" | "dark" | "light"`（`ThemeChoice`）
   - `"lightTheme"`: 浅色外观下选用的主题 ID（如 `"winc-day"`）
   - `"darkTheme"`: 深色外观下选用的主题 ID（如 `"winc-night"`）
   可见 Winc 的核心交互是**「明暗模式（跟随系统/浅色/深色）」与「浅色主题 / 深色主题独立选型」解耦**。
3. **切换与渲染应用**：[`App::apply_theme`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/app/lifecycle/appearance.rs#L55-L72) 与 [`App::system_theme_changed`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/app/lifecycle/appearance.rs#L88-L95) 监听系统外观变化后，通过 [`configured_theme_slot`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/app/lifecycle/appearance.rs#L334-L341) 查出 `Arc<Palette>` 并调用 [`set_theme_palette`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/app/lifecycle/appearance.rs#L121-L140)：
   - 更新 `self.palette`；
   - 调用 `self.terminal_theme_changed()`（[`app/terminal.rs#L511`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/app/terminal.rs#L511) 将 `p.ansi` 同步到终端引擎）；
   - 更新渲染器底色 `renderer.set_background(self.palette.frame_bg)` 并触发重绘 `self.request_redraw()`；
   - 绘制层 [`view.rs`](https://github.com/DEEIX-AI/winc/blob/main/crates/winc-app/src/view.rs) 直接读取 `app.palette.*` 无动画重绘。

---

## 2. CloveCOM 现状核验

### 2.1 当前主题架构与覆盖范围

CloveCOM 已建立较完整的语义化令牌架构，核心文件位于：

- **令牌体系**：[`lib/shared/design_system/theme/app_design_tokens.dart`](../../lib/shared/design_system/theme/app_design_tokens.dart)
  - 定义 `AppRadius`、`AppSpacing`、`AppControlHeight`、`CodeSyntaxTokens`（L64–L122，仅静态 `light`/`dark` 两套）及 `AppDesignTokens extends ThemeExtension<AppDesignTokens>`（L126–L477）。
  - 提供工厂 `AppDesignTokens.derive(...)`（L233–L356），从 `baseBackground`、`baseForeground`、`accent` 与可选 `sidebarBackground` 派生表面、线条、文字、交互态、校准后的 `accent*`、`status*`（硬编码独立语义色）、`shadowColor`、`dataPalette` 与 `code`。
- **配色与预设**：[`lib/shared/design_system/theme/terminal_color_schemes.dart`](../../lib/shared/design_system/theme/terminal_color_schemes.dart)
  - 内置 17 套 `TerminalColorScheme`（参考 iTerm2-Color-Schemes，5 浅色 + 12 深色）。
  - 但暴露给用户的 `AppThemePreset` 枚举（L761–L817）仅包含 **4 套成对预设**（`oneHalf` 默认、`github`、`catppuccin`、`gruvbox`，即 4 × 2 = 8 种表现）。
- **ThemeData 装配**：[`lib/shared/design_system/desktop_theme.dart`](../../lib/shared/design_system/desktop_theme.dart)
  - `_resolveUiAccentForScheme`（L176–L224）为每套 `TerminalColorScheme` 单独指定克制的 UI 强调色。
  - `buildDesktopTheme({TerminalColorScheme? scheme})`（L228–L535）使用 `_desktopThemeCache` 缓存 `ThemeData`，将 `TerminalThemeExtension(active)` 与 `AppDesignTokens` 挂载到 `ThemeData.extensions`（L331），并设置 `themeAnimationDuration: Duration.zero`（[`lib/main.dart#L302`](../../lib/main.dart#L302)）。
- **控制器与持久化**：[`lib/shared/design_system/theme/app_theme_controller.dart`](../../lib/shared/design_system/theme/app_theme_controller.dart)
  - `AppThemeController`（L17–L211）管理 `ThemeMode`（system/light/dark）与 `AppThemePreset`，通过 `AppThemeScope`（L214–L223）向下传递。
  - 持久化路径为 `${dir.path}/app_theme.json`（`getApplicationSupportDirectory()`，**未使用 SharedPreferences**），格式为 `{"version":1,"mode":"light|dark|system","preset":"one-half","scheme":"one-half-light"}`（L152–L197）。
  - 入口 UI 在 [`lib/app/presentation/desktop_title_bar.dart#L142-L167`](../../lib/app/presentation/desktop_title_bar.dart#L142-L167)，使用 `MenuAnchor` 调用 `buildThemeMenuChildren`（`app_theme_controller.dart#L226-L285`）渲染「明暗模式」与「主题」两级菜单。
- **遗留兼容文件**：[`lib/shared/design_system/theme/traework_theme.dart`](../../lib/shared/design_system/theme/traework_theme.dart)（light-only 常量类 `TraeWorkColors` 与字号常量 `TraeWorkFontSizes`，新组件已迁移至 `context.tokens`）。

### 2.2 核验发现的现有缺口

1. **Lua 编辑器未消费 `CodeSyntaxTokens`**：[`lib/features/lua/presentation/lua_code_editor_view.dart#L28-L54`](../../lib/features/lua/presentation/lua_code_editor_view.dart#L28-L54) 的 `buildHighlightTheme` 直接硬编码了 `keyword`、`string`、`number`、`builtIn`、`title`、`literal` 的 Hex 色值（仅按 `isDark` 区分），未读取 `tokens.code`，导致切换主题时代码高亮不会跟随主题色系变化。
2. **`CodeSyntaxTokens` 仅二值静态**：`AppDesignTokens.derive` 第 354 行固定赋值 `isDark ? CodeSyntaxTokens.dark : CodeSyntaxTokens.light`，且缺少 `builtin`、`decorator`/`property` 等映射槽位。
3. **成对预设限制**：`AppThemePreset` 强制绑定 `lightSchemeId` + `darkSchemeId`，无法像 Winc 那样在「浅色用 `winc-paper`，深色用 `winc-night`」之间自由组合，也无法容纳 8 浅 + 8 深的不对称主题扩展。

---

## 3. CloveCOM 集成方案设计

### 3.1 Token 映射关系表

| Winc (`Tokens` / `Palette`) | CloveCOM (`AppDesignTokens` / `ThemeData` / `TerminalColorScheme`) | 映射与派生说明 |
| --- | --- | --- |
| `t.dark` | `AppDesignTokens.isDark` / `Brightness` | 直接对应 |
| `t.frame` | `AppDesignTokens.bgCanvas` | 窗口留白、凹陷区底色 |
| `t.card` | `AppDesignTokens.bgPanel` | 主工作区、编辑器与面板底色 |
| `mix(t.frame, t.card, 0.45)` 或 `t.frame` | `AppDesignTokens.bgSidebar` | Winc 侧栏与编辑区同色（`card`），CloveCOM [`DESIGN.md`](../../DESIGN.md) 要求 `bgSidebar` 介于 `bgCanvas` 与 `bgPanel` 之间以区分导航栏，建议取 `Color.lerp(frame, card, 0.45)` |
| `t.popup` | `AppDesignTokens.bgElevated` | 浮层、弹窗、输入框底色 |
| `p.hover` / `p.selected_inactive` | `AppDesignTokens.bgHover` / `bgActive` | 建议保留 `AppDesignTokens.derive` 的透明前景色叠加（`0.06..0.14`）或直接取 `ink.withValues(alpha: ...)`，避免叠色发黑 |
| `p.border` / `ink.alpha(0.18)` / `ink.alpha(0.32)` | `borderSubtle` / `borderDefault` / `borderStrong` | `p.border` 对应 `borderSubtle`；可操作控件边框 `borderDefault` 需保持足够实色对比度（`DESIGN.md` §2.B） |
| `t.text` / `t.text_muted` / `t.text_dim` | `textPrimary` / `textSecondary` / `textMuted` | `textDisabled` 保持 `t.text.withValues(alpha: 0.38)` |
| `t.accent` / `t.accent_fill` | `accentPrimary` / `accentHover` / `accentPressed` / `accentFg` | **关键**：实心按钮/选中开关背景优先取 `t.accent_fill`（配 `#FFFFFF` `accentFg`），细线/图标/焦点框/文字强调优先取 `t.accent`；若合并为单一 `accentPrimary`，深色主题建议用 `t.accent` 作焦点/链接、`t.accent_fill` 作 `primaryContainer` 或按钮填充 |
| `p.selected` / `p.tab_edge` | `accentSubtle` / `accentBorder` | `accent.withValues(alpha: isDark ? 0.15 : 0.12)` 与 `0.42 / 0.35` |
| `t.error` / `t.warning` | `statusError` / `statusWarning`（可选） | **建议继续保持 CloveCOM 独立语义状态色**（`DESIGN.md` §2.E），仅在代码/终端错误高亮中参考 `t.error` |
| `t.selection` | `TextSelectionThemeData.selectionColor` / `CodeEditorStyle.selectionColor` | 直接映射 |
| `t.gutter[0]` / `t.gutter[1]` | `CodeSyntaxTokens.lineNumber` / 行号焦点色 | 直接映射 |
| `p.current_line` | `CodeSyntaxTokens.highlightLine` | 直接映射 |
| `t.syntax[0..9]` | `CodeSyntaxTokens`（扩展后） | `[0]→plain`, `[1]→keyword`, `[2]→type/builtIn`, `[3]→string`, `[4]→number`, `[5]→comment`, `[6]→function`, `[7]/[8]→decorator/property`, `[9]→operator` |
| `t.ansi[0..15]` + `t.card` + `t.text` | `TerminalColorScheme.fromAnsi(...)` | 直接构造，用于终端与串口日志着色 |

### 3.2 推荐集成架构

1. **引入 `WincThemeCatalog` 与 `AppThemeTokensSpec`（纯数据定义）**
   - 在 `lib/shared/design_system/theme/winc_themes.dart` 中定义 `WincThemeSpec`（字段一一对应 Winc `Tokens` + `id` + `nameZh` + `series`），收录全部 16 套 Winc 主题常量与可选覆写（`sky`、`ember`）。
   - 提供 `WincThemeSpec.toTerminalColorScheme()`（基于 `ansi[16]`、`card`、`text`、`selection`、`frame`）与 `AppDesignTokens.fromWinc(WincThemeSpec spec)` 工厂方法。
   - **重要**：`AppDesignTokens.fromWinc` 应**跳过 `_calibrateAccent`**，保留 Winc 原生 OKLCH/WCAG 校准色值；同时在 `AppDesignTokens` 中可选择性增加 `accentFill`（默认为 `accentPrimary`），使 `vermilion`、`winc-night` 等主题的「细线强调色」与「实心按钮填充色」各自精准呈现。
2. **扩展 `CodeSyntaxTokens` 并打通 `LuaCodeEditorView`**
   - 为 `CodeSyntaxTokens` 补充 `builtIn`（回退 `type`）与 `literal`（回退 `number`）字段，并在 `AppDesignTokens.fromWinc` 中由 `t.syntax[0..9]` 填充。
   - 修改 `LuaCodeEditorView.buildHighlightTheme(BuildContext context)`（`lua_code_editor_view.dart#L28-L54`），改为从 `context.tokens.code` 读取颜色，彻底消除硬编码色值。
   - 同时将 `CodeEditorStyle.selectionColor`、`highlightColor`、`backgroundColor` 与 `tokens.code.background`、`selection` 对齐。
3. **升级 `AppThemeController` 为「模式 + 浅色主题 + 深色主题」三元组（向后兼容）**
   - 保留现有 `ThemeMode`（系统/浅色/深色）。
   - 将单一 `AppThemePreset` 升级为 `lightThemeId`（默认可保留 `'one-half-light'` 或切换为 `'winc-day'`，建议默认保持 `'one-half-light'` 兼容存量用户，新装可选 `'winc-day'`）与 `darkThemeId`（如 `'winc-night'`），同时保留原有 4 套 CloveCOM 预设（`one-half`、`github`、`catppuccin`、`gruvbox`）共 20+ 可选方案。
   - `app_theme.json`（version 1 兼容扩展）：
     ```json
     {
       "version": 1,
       "mode": "system",
       "preset": "one-half",
       "lightTheme": "winc-day",
       "darkTheme": "winc-night",
       "scheme": "winc-day"
     }
     ```
     读取时若存在 `lightTheme`/`darkTheme` 则优先使用；否则按旧版 `preset` / `scheme` 自动迁移。
4. **标题栏主题菜单 UI 交互**
   - 在 `buildThemeMenuChildren`（`app_theme_controller.dart#L226`）中：
     - 保留一级菜单「明暗模式（系统 / 浅色 / 深色）」。
     - 将「主题」子菜单按**当前生效明暗**展示对应分组（或拆为「浅色主题」「深色主题」两个子菜单），内部分「经典（默认）」「Winc 系列」「幕（高对比）」，每项使用 `ThemeColorSwatch` 预览 `card` + `accent` + `syntax.keyword` 三色点，并在菜单项旁标注中文名（如 `Winc 晴昼`、`Winc 夜航`）。
5. **各功能模块适配要点**
   - **Lua 协议编辑器**：消费 `tokens.code`、`tokens.bgPanel`/`code.background`、`selection`。
   - **串口 / 终端视图（`TerminalSessionView`、`CommunicationSessionDataView`）**：通过 `TerminalThemeExtension` 自动获得 Winc 对应的 `ansi[16]` 调色板，RX/TX/Notice/Warning/Debug 自动联动，无需改业务代码。
   - **十六进制 / BIN 拼接视图**：继续使用 `tokens.dataColorAt(index)` 与 `tokens.bgPanel` / `tokens.bgSidebar`，表面层级由 `AppDesignTokens.fromWinc` 自动保证区分度。

---

## 4. 风险评估与规范冲突核查

| 维度 | 风险 / 冲突点 | 缓解与处理建议 |
| --- | --- | --- |
| **对比度与 `DESIGN.md` 冲突** | `vermilion`（朱砂）的 `accent_fill` 为绿色 `#1F883D`（主按钮），而 `accent` 为蓝色 `#0969DA`。这与 `DESIGN.md` §2.E「主强调色不得与 `statusSuccess`（绿）混淆」存在视觉接近风险。 | 保留 CloveCOM 独立 `statusSuccess/Warning/Error/Info`，并在主题选择器中对 `vermilion` 标注说明；或者在 `AppDesignTokens.fromWinc` 中对 `vermilion` 统一采用 `accent` (`#0969DA`) 作为 `accentPrimary`。 |
| **「幕」系列（`veil-*`）视觉强度** | Winc 的 `veil-*` 系列预设了 30% 透明背景图，因此深色字极亮（`#F4F5F8`）、浅色语法色极深（`#70310A`）。CloveCOM 目前为不透明纯色工作台，`veil-*` 会比 `DESIGN.md`「低疲劳、克制」的氛围更锐利。 | 作为「高对比 / 幕」分组提供给需要强对比度的嵌入式调试用户（如强光车间/投影场景），不作为默认主题。 |
| **Impeller 渲染性能** | `AGENTS.md` 强制要求 Windows 统一使用 Impeller。若切换主题触发渐变动画或频繁 `Color.lerp`，会增加光栅化开销；且透明色向 `Colors.transparent` 插值易发黑。 | 保持 `MaterialApp.themeAnimationDuration: Duration.zero`；`buildDesktopTheme` 的 `_desktopThemeCache` 按唯一主题 ID（如 `winc-night`）缓存 `ThemeData`；所有状态底色继续使用带 alpha 的前景色（`text.withValues(alpha: ...)`）或预混合不透明色。 |
| **中文界面可读性（`MiSans`）** | `text_dim` 在部分浅色主题中偏淡（如 `paper` `#A0A0A0`、`mist` `#A0A1A7` 在白底上对比度约 2.6:1），用于 11px–12px 中文说明文字会发虚。 | 严格限制 `text_dim` 仅映射到 `textDisabled` 或极次要占位符；表单标签与次要说明继续使用 `textSecondary`（对应 `t.text_muted`，对比度 ≥ 4.5:1）。 |
