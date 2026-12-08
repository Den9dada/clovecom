# 0012: 采用 Winc 主题架构与自定义主题 JSON 规范

## 状态
accepted

## 背景
CloveCOM 原有主题体系基于 `TerminalColorScheme` 与成对绑定的 `AppThemePreset`（仅 4 套成对预设，8 种表现），存在三个结构性局限：
1. 浅色与深色配色强绑定为成对预设，无法独立选配「浅色用 A、深色用 B」；
2. 主强调色需经 `_calibrateAccent` 二次校准，且未区分细线/图标强调色与实心按钮填充色；
3. 不支持用户通过外部配置文件扩展自定义主题，且 `LuaCodeEditorView` 语法高亮硬编码色值，未与主题联动。

## 决定
全面重构 CloveCOM 主题系统，直接采用 [DEEIX-AI/winc](https://github.com/DEEIX-AI/winc) 的主题设计架构与配置规范：

1. **内置 16 套 Winc 明暗主题**：以 8 套浅色（默认 `winc-day`）与 8 套深色（默认 `winc-night`）取代旧版 4 套成对预设；每套主题由 17 个核心令牌（`frame`、`card`、`popup`、`text`、`text_muted`、`text_dim`、`accent`、`accent_fill`、`error`、`warning`、`git[4]`、`selection`、`gutter[2]`、`syntax[10]`、`ansi[16]` 及 `dark`/`tinted_tab`）经统一派生规则生成完整 UI、编辑区与终端配色。
2. **全量沿用 Winc 配色**：在 `AppDesignTokens` 中引入 `accentFill` 并跳过 `_calibrateAccent`，保留 Winc 原生 OKLCH/WCAG 校准色彩；业务状态色（`statusError`/`statusWarning`/`statusSuccess`/`statusInfo`）与 `dataPalette` 均直接由 Winc 主题令牌派生，消除硬编码色值；仅 `bgSidebar` 取 `Color.lerp(frame, card, 0.45)` 以保留 CloveCOM 桌面侧栏层次感。
3. **三键解耦与版本化配置**：`app_theme.json` 升级为 `version: 2`，字段名与 Winc 对齐为 `theme`（`auto`/`light`/`dark`）、`lightTheme`、`darkTheme`，启动时自动兼容迁移旧版 `version: 1` 配置。
4. **原生兼容 Winc 自定义主题 JSON**：从 `${appSupportDir}/themes/*.json` 扫描加载用户自定义主题，直接兼容 Winc JSON 格式（支持 `snake_case` 与 `camelCase`，缺省字段回退到同明暗默认主题）；允许自定义主题覆盖同名内置主题；单个文件损坏时跳过并通过 `DSToast`（ADR-0003）提示，不阻断启动；提供导入 JSON、导出当前主题模板、打开主题目录与刷新入口。
5. **统一驱动 UI、代码编辑器与终端**：扩展 `CodeSyntaxTokens` 接入 Winc `syntax[10]`、`selection`、`gutter` 与 `current_line`，打通 `LuaCodeEditorView` 高亮与终端 `ansi[16]` 联动。

## 权衡与后果
- **放弃旧版 4 套硬编码预设**：减少菜单冗余与维护负担；旧用户升级后配置将自动平滑迁移至 `winc-day` / `winc-night`，仍需要旧配色的用户可通过自定义 JSON 主题自由导入。
- **状态色随主题变化**：`statusError`/`statusWarning`/`statusSuccess`/`statusInfo` 不再独立硬编码，统一归入 Winc 主题色系；视觉一致性更高，但也要求自定义主题作者合理配置 `error`/`warning`/`git[1]`。
- **Impeller 零动画切换**：保持 `MaterialApp.themeAnimationDuration: Duration.zero` 与主题对象按 ID+修订号缓存，避免切主题时的光栅化开销。
