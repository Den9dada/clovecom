# CloveCOM Lua 协议脚本编辑器选型调研

> **调研日期**：2026-12-07  
> **适用环境**：CloveCOM（Flutter Windows 桌面应用，Dart `^3.14.0` / Flutter `>=3.50.1`，强制 Impeller 渲染后端，已配置 `MapleMonoCN` 等宽字体与 `material_ui` 设计系统，当前未引入任何第三方代码编辑器包）  
> **调研问题**：针对 CloveCOM 交互协议的 Lua 5.4 脚本编辑场景，**有没有现成的、简洁的 Flutter 代码编辑器库**？各主流方案在维护状态、Lua 支持、桌面编辑体验、Windows 中文 IME、主题融合与扩展性上如何取舍？

---

## 1. 仓库现状与核心痛点

目前 CloveCOM 的 Lua 脚本编辑器已以纯 Flutter 方式实现在 [`lib/features/protocol_editor/presentation/interaction_editor.dart`](../../lib/features/protocol_editor/presentation/interaction_editor.dart)（1,043 行），配套接口文档面板 [`lua_api_panel.dart`](../../lib/features/protocol_editor/presentation/lua_api_panel.dart) 与语法颜色令牌 `CodeSyntaxTokens`（[`lib/shared/design_system/theme/app_design_tokens.dart`](../../lib/shared/design_system/theme/app_design_tokens.dart)）。

现有实现的核心机制与短板如下：

| 维度 | 现状实现（`interaction_editor.dart`） | 存在的问题与缺口 |
| --- | --- | --- |
| **编辑核心** | 标准 `TextField` + 自定义 `_LuaCodeController extends TextEditingController` + `UndoHistoryController` + `_LuaIndentFormatter` | 超过千行后全量 `TextSpan` 重建开销上升；缺少代码折叠、括号配对/自动闭合、行级诊断下划线等代码编辑器能力。 |
| **字体配置** | 行号栏、正文、`TextPainter` 测量均硬编码 `fontFamily: 'Consolas'`（L750、L815、L850） | 未复用已在 `pubspec.yaml` 中打包的 `MapleMonoCN` 等宽中英文字体。 |
| **Lua 语法高亮** | 单条正则 `_tokens`（L1005）匹配 `--[[...]]`、`--`、`"..."`/`'...'`、21 个关键字、简单十进制数字 | 1. 遗漏 Lua 5.4 `goto`、`::label::`、十六进制 `0x...`、科学计数法、`[[...]]` / `[=[...]=]` 长字符串与 `--[=[...]=]` 长注释；<br>2. 未区分函数名、运算符、内置库/类型（尽管 `CodeSyntaxTokens` 已定义 `function`、`operator`、`type`）；<br>3. 每次按键全量正则重扫并重建整篇 `TextSpan`。 |
| **Windows 中文 IME** | `_LuaCodeController.buildTextSpan`（L1011）未处理 `withComposing` 与 `value.composing` | 在 Windows 下使用中文输入法写注释时，**缺失组合态（composing）下划线视觉反馈**，编辑体验不自然。 |
| **行号与悬停性能** | 独立 `SingleChildScrollView` + `Text.rich(List.generate(lineCount, ...))` 同步滚动；`_hoverableCode`（L845）在 `onHover` 中高频 `setState` 且每次 `build` 新建并 `dispose` `TextPainter` | 鼠标移动即触发整块编辑器重建与行号重生成，代码稍长时容易引发多余的布局/重绘开销。 |
| **缩进与快捷键** | `CallbackShortcuts` 仅绑定 `Tab` 调用 `indent()`；`_LuaIndentFormatter` 仅在回车时匹配 `then|do|function.*)` 加 2 空格 | 1. 无 `Shift+Tab` 反缩进；<br>2. 光标折叠态按 `Tab` 会强行从行首缩进并跳到行尾，而非在光标处插入缩进；<br>3. 缺少 `Ctrl+F` 呼出查找面板、`Ctrl+/` 注释切换等常见快捷键。 |
| **查找 / 替换** | 浮动 `_findPanel`（L507）仅支持 `indexOf` 逐项 `findNext` 与全量 `replaceAll` | 无匹配计数（`3/12`）、无全文匹配高亮、无单处替换、无大小写/正则/全词选项。 |
| **错误诊断与补全** | 校验诊断显示在编辑器下方 100px `ListView`，点击仅跳转行首；无自动补全 | 无法在行号栏或代码行内直接标注错误位置；不支持 Lua 标准库及 CloveCOM 宿主 API（`ctx:*`、`ctx.time:*`、`bytes.*`、`protocol-config`）补全。 |

---

## 2. 候选方案一手调研

本节仅依据 **pub.dev 官方包页、GitHub 官方仓库 README/源码/Changelog/Issues** 进行核验，筛选纯 Flutter 简洁方案，并简要说明为何排除 WebView/Monaco 路线。

### 2.1 方案 A：`re_editor`（配合 `re_highlight`）

- **一手来源**：
  - pub.dev：[`re_editor`](https://pub.dev/packages/re_editor) / [`re_editor` versions & changelog](https://pub.dev/packages/re_editor/versions) / [`re_highlight`](https://pub.dev/packages/re_highlight)
  - GitHub：[`reqable/re-editor`](https://github.com/reqable/re-editor) / [`reqable/re-highlight`](https://github.com/reqable/re-highlight)
- **维护状态与版本**：
  - 由开源跨平台 API 调试工具 **Reqable** 团队（中文团队）主导维护，已在其桌面端产品中生产验证。
  - 最新版本：`re_editor ^0.10.0`（距今约 5 个月发布；此前 `0.9.0` 明确修复了 **Flutter 3.44.0 编译错误**、查找替换选区跳转与闭合符号删除问题；`0.8.0` 新增语法高亮插件机制、`fontFamilyFallback` 及多行 IME 粘贴修复）；`re_highlight ^0.0.3`。
- **SDK 兼容与依赖简洁度**：
  - Dart SDK `>=2.17.0`（支持 Dart 3 与空安全）。
  - **直接第三方依赖仅 2 个**：`re_highlight`、`isolate_manager`（无 `http`、`url_launcher` 等无关依赖，非常干净）。
- **核心架构与能力**：
  - **非 `TextField` 二次封装**：独立实现多行布局、视口渲染、双向滚动（支持自动换行切换）与事件分发，避免单 `RenderParagraph` 在大文件下的排版瓶颈。
  - **Lua 语法高亮**：通过 `re_highlight/languages/lua.dart`（移植自 highlight.js）原生内置 Lua 语言定义，覆盖长括号注释/字符串、关键字、数字字面量、函数声明、内置对象等；配色以 `Map<String, TextStyle>` 传入，可直接映射到 CloveCOM 的 `CodeSyntaxTokens`。
  - **开箱即用能力**：
    - 行号与折叠指示栏：`indicatorBuilder` + `DefaultCodeLineNumber` + `DefaultCodeChunkIndicator`；
    - 缩进与快捷键：内置桌面端 `Tab` 缩进、`Shift+Tab` 反缩进、撤销（`Ctrl+Z`）/重做（`Ctrl+Shift+Z`）、行操作与自定义快捷键；
    - 括号闭合与折叠：内置闭合符号自动配对与删除保护（`0.9.0` 优化），默认 `DefaultCodeChunkAnalyzer` 支持 `{}`/`[]` 折叠，并可通过 `chunkAnalyzer` 自定义 Lua `function ... end` 折叠规则；
    - 查找/替换引擎：内置 `CodeFindController`（含全量匹配高亮、导航、替换），通过 `findBuilder` **把 UI 渲染权交给业务方**，可直接用 CloveCOM 的 `DsInput`/`DsButton` 渲染面板；
    - 自动补全框架：内置 `CodeAutocomplete` + `DefaultCodeAutocompletePromptsBuilder`（支持 `language`、`directPrompts`、`relatedPrompts` 以及 `CodeKeywordPrompt`/`CodeFieldPrompt`/`CodeFunctionPrompt`），非常适合接入 `ctx:*`、`bytes.*` 等宿主 API 提示；
    - 行内扩展性：提供 `spanBuilder`（`CodeLineSpanBuilder`）可覆写单行 `TextSpan` 渲染，配合自定义 `indicatorBuilder` 即可在行号栏显示错误图标并在错误行绘制红色波浪线/背景底色（官方 Issue [#56](https://github.com/reqable/re-editor/issues/56) 讨论了该扩展模式）。
- **已知局限 / 需验证点**：
  - **按行与 IME 交互**：维护者在 Issue [#28](https://github.com/reqable/re-editor/issues/28) 中说明 `re_editor` 与 IME 按单行交互（移动端跨行全选存在限制）；Windows 桌面端中文注释输入在 `0.8.0` 后已做多行粘贴与平台异常修复，但接入时仍须在 Windows 微软拼音 / 搜狗 / 微信输入法下实测组合态与选区行为。
  - **Flutter `>=3.50.1` 实测**：`0.9.0` 已跟进至 Flutter 3.44.0，接入 CloveCOM（Flutter `>=3.50.1`）前需先用 `flutter pub get && flutter analyze` 验证有无底层 `RenderBox` / `TextInput` API 签名变更。

---

### 2.2 方案 B：`flutter_code_editor` 与 `code_text_field`

#### (1) `code_text_field`（`BertrandBev/code_field`）—— **直接淘汰**
- **一手来源**：[`pub.dev/packages/code_text_field`](https://pub.dev/packages/code_text_field)、[`github.com/BertrandBev/code_field`](https://github.com/BertrandBev/code_field)
- **淘汰原因**：
  - `pubspec.yaml` 中 Dart SDK 约束为 `>=2.12.0 <3.0.0`，**无法在 CloveCOM（Dart `^3.14.0`）中直接解析**；
  - 项目已长期停止维护，官方社区演进已转向 `flutter_code_editor`；
  - 底层依赖 2021 年后停更的 `highlight: ^0.7.0` 与 `flutter_highlight: ^0.7.0`。

#### (2) `flutter_code_editor`（`akvelon/flutter-code-editor`）—— **不推荐**
- **一手来源**：[`pub.dev/packages/flutter_code_editor`](https://pub.dev/packages/flutter_code_editor)、[`pub.dev/packages/flutter_code_editor/changelog`](https://pub.dev/packages/flutter_code_editor/changelog)、[`github.com/akvelon/flutter-code-editor`](https://github.com/akvelon/flutter-code-editor)
- **维护状态与版本**：
  - 最新版 `0.3.5`（Dart `>=2.17.0 <4.0.0`，Flutter `>=3.0.0`），由 `akvelon.com` 发布，近年仅零星合入社区 PR（如对齐修复、`UndoHistoryController` 支持）。
- **不推荐的核心原因**：
  1. **依赖过重且污染严重**：直接 `dependencies` 多达 **15 个包**，包含 `http`、`url_launcher`、`mocktail`（将测试 Mock 库放入了运行时依赖）、`scrollable_positioned_list`、`autotrie`、`tuple`、`equatable`，以及 2021 年停更的 `highlight: ^0.7.0` 和 `flutter_highlight`——与「简洁」背道而驰。
  2. **底层仍是 `TextField` 封装**：未能突破标准 `TextField` 的大文件排版瓶颈。
  3. **Lua 特性不对口**：虽可通过 `highlight/languages/lua.dart` 高亮，但内置代码折叠与分析器主要面向 Dart/Go/Java/Python/Scala；自动补全仅是基于扁平词表（`controller.autocompleter.setCustomWords`）的无结构匹配，无法做 `ctx.` / `bytes.` 级联补全；虽支持插件化 `AbstractAnalyzer` 显示行错误图标，但为了该能力引入 15 个重依赖得不偿失。

---

### 2.3 方案 C：轻量自研增强（`re_highlight` + 扩展现有 `TextEditingController`）

- **一手来源**：[`pub.dev/packages/re_highlight`](https://pub.dev/packages/re_highlight)、[`github.com/reqable/re-highlight`](https://github.com/reqable/re-highlight)、Flutter 官方 [`TextEditingController.buildTextSpan`](https://api.flutter.dev/flutter/widgets/TextEditingController/buildTextSpan.html)
- **思路**：不替换 `TextField`，仅引入 **1 个纯 Dart 包** `re_highlight: ^0.0.3`（替代老旧停更的 `highlight: ^0.7.0`），基于 CloveCOM 现有 `interaction_editor.dart` 做定向改造：
  1. 用 `re_highlight`（`langLua`）+ 令牌映射表替换 `_tokens` 正则，并增加基于文本快照的 `TextSpan` 缓存（光标移动/悬停时不重复分词）；
  2. 在 `buildTextSpan` 中正确切分 `value.composing` 区间并叠加下划线，**彻底修复 Windows 中文 IME 组合态显示**；
  3. 字体统一改为 `MapleMonoCN`；移除 `_hoverableCode` 的高频 `setState`（改为 `ValueNotifier` + `CustomPaint` 绘制当前行/悬停行/错误行底色）；
  4. 补齐 `Shift+Tab` 反缩进、光标处 `Tab` 插入、成对括号/引号自动闭合、`Ctrl+F` 快捷键、查找匹配计数与高亮、行号栏错误标记点；
  5. 若需 `ctx.`/`bytes.` 补全，可按需用 Flutter 内置 `OverlayPortal` + 约 150 行前缀匹配器实现。
- **优势**：依赖极简（仅 1 个纯 Dart 语法高亮包）、100% 沿用 Flutter 3.50+ 官方 `TextField` 的 Windows TSF IME 与原生剪贴板/选区行为、零 SDK 破坏性兼容风险、与 `material_ui` 视觉完全一致。
- **局限**：无开箱即用的代码折叠与括号折叠线；当单个 Lua 脚本超过 ~1,500–2,000 行时，标准 `TextField` 单 `RenderParagraph` 会出现输入掉帧（注：CloveCOM 交互协议脚本典型规模为 50–500 行，常规场景不会触及该上限）。

---

### 2.4 其他 pub.dev 纯 Flutter 方案简评

| 包名 | 一手来源 | 定位与特点 | 为何不作为首选 |
| --- | --- | --- | --- |
| **`code_forge`** | [`pub.dev/packages/code_forge`](https://pub.dev/packages/code_forge) / [`heckmon/code_forge`](https://github.com/heckmon/code_forge) | Rope 数据结构 + 底层 `RenderBox`/`ParagraphBuilder` + 内置通用 LSP 客户端（可接 `lua-language-server`）+ AI 补全；底层使用 `re_highlight` 支持 Lua。Dart `^3.11.5`。 | 定位偏重型 IDE（版本已快速迭代至 `9.x/10.x`），个人维护、API 演进频繁且包含 LSP/AI 等重功能，超出 CloveCOM「简洁 Lua 编辑器」边界；若未来需接入完整 LuaLS LSP 时可再评估。 |
| **`syntax_highlight`** | [`pub.dev/packages/syntax_highlight`](https://pub.dev/packages/syntax_highlight) | Serverpod 出品，基于 VS Code TextMate 语法，高亮精度极高，附带极简 `CodeEditor` 封装。 | **未内置 Lua 语法**（仅内置 Dart/JS/TS/Python/Rust/Go 等 15 种语言），需自备 `.tmLanguage.json`；编辑器本身无查找替换/折叠/补全。 |
| **`codemirror_flutter`** | [`pub.dev/packages/codemirror_flutter`](https://pub.dev/packages/codemirror_flutter) | 纯 Dart 移植的 CodeMirror 6 架构（B-Tree 文档 + Lezer 增量解析），支持多光标、折叠、查找替换。 | **未内置 Lua 语言扩展**（仅内置 JS/TS/JSON/Markdown/HTML/CSS），接入 Lua 需自行编写或移植 Lezer 语法解析器，成本过高。 |
| **`lite_code_editor`** | [`pub.dev/packages/lite_code_editor`](https://pub.dev/packages/lite_code_editor) | 零外部依赖的轻量纯 Flutter 编辑器，支持行号、自动缩进、补全条。 | 内置语法高亮面向 Dart/Flutter，**不支持 Lua**，功能较基础。 |

---

### 2.5 为何不选 WebView / Monaco Editor 方案

在 Windows 桌面端通过 `webview_windows` / `flutter_inappwebview` 嵌入 Monaco Editor 虽然能获得 VS Code 级编辑体验，但不适合 CloveCOM 当前架构：

1. **破坏纯 Flutter + Impeller 统一性**：需引入原生 WebView2 嵌入视图，涉及 HWND 合成层级（Z-order 穿透，易遮挡 `LuaApiPanel` 浮层、弹窗和 `DsToast`）、DPI 缩放不一致及焦点抢占问题；
2. **资源与启动开销过大**：单个 WebView2 + Monaco 实例常驻内存通常增加 80–150 MB+，首次切入协议编辑页存在明显加载白屏/初始化延迟；
3. **主题与交互割裂**：需维护一套独立 HTML/CSS/JS 资源包并做双端消息桥接，难以实时同步 CloveCOM 的 `material_ui` / `AppDesignTokens` 浅暗色切换、全局快捷键与 `InteractionDraft` 同步校验链路。

---

## 3. 多维度对比矩阵

| 对比维度 | 方案 A：`re_editor` + `re_highlight` | 方案 B：`flutter_code_editor` | 方案 C：`re_highlight` + 自研增强 `TextField` |
| --- | --- | --- | --- |
| **最新版本与活跃度** | `0.10.0` / `0.0.3`（活跃，近年持续适配 Flutter 3.44+） | `0.3.5`（低频维护，仅零星社区 PR） | `re_highlight 0.0.3`（纯 Dart 稳定，无 Flutter API 耦合） |
| **Dart 3.14 / Flutter 3.50+ 兼容** | 高（`0.9.0` 已适配 3.44，接入前需实测 3.50） | 中（依赖老旧包，易受 Flutter 升级牵连） | **极高**（完全基于官方 Flutter SDK 组件） |
| **直接依赖复杂度** | **极简**（2 个：`re_highlight`、`isolate_manager`） | **极重**（15 个，含 `http`、`url_launcher`、`mocktail`、停更 `highlight 0.7`） | **最简**（1 个纯 Dart 包 `re_highlight`） |
| **Impeller 兼容性** | 纯 Flutter Canvas/TextPainter 渲染，与 Impeller 兼容 | 纯 Flutter 渲染，与 Impeller 兼容 | 纯 Flutter 官方组件，100% 兼容 |
| **Lua 语法高亮** | **内置**（`langLua`，highlight.js 体系，覆盖长括号/注释/函数/数字） | 内置旧版 `highlight 0.7` Lua 定义（停更于 2021） | **内置**（`langLua`，与方案 A 同源） |
| **行号与代码折叠** | **开箱即用**（`indicatorBuilder`；Lua `end` 折叠可自定义 `chunkAnalyzer`） | 行号内置；**无 Lua 折叠规则** | 行号已有（需优化缓存）；无代码折叠 |
| **Tab / Shift+Tab / 自动缩进** | **开箱即用** | 基础缩进（Tab 行为较局限） | 需补齐 `Shift+Tab` 与光标处插入（约 40 行） |
| **括号配对 / 自动闭合** | **开箱即用**（含删除保护） | 仅分析器提示未闭合括号 | 需自写 `TextInputFormatter`（约 60 行） |
| **查找 / 替换（Ctrl+F）** | **内置控制器 + 自定义 UI**（含高亮、正则、大小写、全词） | 基础内置查找 | 需在现有 `_findPanel` 补齐快捷键/高亮/计数 |
| **撤销 / 重做** | **内置**（`Ctrl+Z` / `Ctrl+Shift+Z`） | 接入 `UndoHistoryController` | **已有**（`UndoHistoryController`） |
| **Windows 中文 IME 注释** | 支持良好（`0.8.0` 修复多行 IME；按行交互需实测 TSF） | 继承 `TextField`（但叠加自定义控制器） | **最佳**（修补 `withComposing` 后 100% 原生 TSF） |
| **大文件性能（>2000 行）** | **优秀**（独立视口布局，非 `TextField`） | 一般（底层 `TextField`） | 一般（500 行内流畅，>2000 行易掉帧） |
| **错误行提示 / 诊断标记** | 支持扩展（`spanBuilder` 画波浪线 + `indicatorBuilder` 画红点） | 内置 `AbstractAnalyzer` 行号错误图标 | 支持扩展（行背景 `CustomPaint` + 行号红点） |
| **宿主 API 补全（`ctx.*`/`bytes.*`）** | **强**（`CodeAutocomplete` + `directPrompts`/`relatedPrompts`） | 弱（仅扁平词表 `setCustomWords`） | 需自研 `OverlayPortal` 弹窗（约 150–250 行） |
| **与 `material_ui` 主题融合度** | **极高**（查找栏、补全窗、行号、语法配色全可自定义） | 中（内置样式与组件定制性一般） | **极高**（完全复用现有 `Ds*` 组件与 `CodeSyntaxTokens`） |

---

## 4. 明确结论与推荐方案

**直接回答「有没有现成的简洁的库」**：**有，且目前唯一同时满足「现成、简洁、纯 Flutter、原生支持 Lua、适合桌面端」的库是 [`re_editor`](https://pub.dev/packages/re_editor)（配合 `re_highlight`）。**

结合 CloveCOM 的工程节奏，建议按以下两种取舍择一落地：

### 推荐 1（首选：追求开箱即用的完整代码编辑体验）—— 采用 `re_editor` + `re_highlight`

- **适用判断**：希望协议编辑页一次性达到桌面 IDE 级手感（`Tab`/`Shift+Tab`、括号自动闭合、完整 `Ctrl+F` 查找替换高亮、代码折叠、`ctx:*`/`bytes.*` 宿主 API 提示弹窗、千行级脚本流畅滚动），同时保持依赖干净。
- **接入简洁度**：核心替换仅影响 `interaction_editor.dart` 内的编辑器视图层（约 150–250 行适配代码），即可删掉当前手写的 `_LuaCodeController`、`_LuaIndentFormatter`、`_hoverableCode` 与 `_gutter` 同步滚动逻辑；查找面板和补全弹窗通过 `findBuilder` / `viewBuilder` 直接复用 CloveCOM 的 `DsInput`、`DsButton`、`context.tokens`，字体直接指定 `MapleMonoCN`，语法配色直接从 `context.tokens.code`（`CodeSyntaxTokens`）映射生成 `Map<String, TextStyle>`。

### 推荐 2（极简备选：追求零 UI 编辑器库依赖、最低风险）—— 仅引入 `re_highlight`，增量打磨现有 `TextField`

- **适用判断**：若当前 Lua 交互协议脚本普遍小于 500 行、短期不需要代码折叠与补全弹窗，只想用最小改动（0 个重型 UI 依赖、半天内完成）解决当下最痛的问题。
- **最小改动清单**：
  1. 引入 `re_highlight: ^0.0.3`，替换 `_LuaCodeController` 的手写正则并映射 `CodeSyntaxTokens` 全量 10 个颜色槽位；
  2. 修复 `buildTextSpan` 对 `withComposing` / `value.composing` 的支持，恢复 Windows 中文 IME 下划线；
  3. 字体从 `'Consolas'` 统一切换为 `'MapleMonoCN'`；
  4. 补齐 `Shift+Tab` 反缩进、`Ctrl+F` 聚焦查找栏，并用 `ValueNotifier` 消除 `_hoverableCode` 的高频 `setState`。

---

## 5. 迁移与集成风险点（采用 `re_editor` 时重点关注）

1. **Flutter `>=3.50.1` / Dart `^3.14.0` 编译验证（首要门禁）**  
   `re_editor 0.10.0` 曾针对 Flutter 3.44.0 做过兼容修复，集成前应先在分支执行 `flutter pub add re_editor` + `flutter analyze` + Windows Impeller 真机运行，确认 `re_editor` 内部自定义 `RenderObject` 与 `TextInputClient` 在 Flutter 3.50+ 下无编译或运行时断言报错。
2. **Windows 中文 IME 实机回归**  
   `re_editor` 按行与 IME 交互，需在 Windows 11 下使用微软拼音、搜狗/微信输入法重点测试：在 `-- ` 注释中输入中文候选词、组合态按退格/ESC、中英文混排光标定位与跨行复制粘贴。
3. **控制器接口与现有 `InteractionDraft` 桥接**  
   `re_editor` 使用 `CodeLineEditingController`（内置撤销栈），不再使用 Flutter 的 `TextEditingController` 和 `UndoHistoryController`：
   - 切换脚本（`select(id)`）时通过 `controller.text = draft.source` 并清理撤销历史，避免跨脚本 `Ctrl+Z` 误撤销；
   - 工具栏的「撤销 / 重做」按钮直接绑定 `controller.undo()` / `controller.redo()`；
   - 诊断点击跳转直接调用 `controller.selectLine(line - 1)` 或定位到目标 `CodeLinePosition`，比现有手算 `\n` 偏移更简洁。
4. **Lua 专属体验的轻量补齐**
   - **代码折叠**：`DefaultCodeChunkAnalyzer` 默认按 `{}`/`[]` 折叠（已覆盖 Lua table）；若希望支持 `function ... end`、`if ... then ... end` 折叠，需实现一个约 50 行的自定义 `CodeChunkAnalyzer`。
   - **错误行可视化**：`re_editor` 未内置 LSP 级诊断渲染，可通过自定义 `CodeLineSpanBuilder`（在 `current.diagnostics` 对应行号叠加 `TextDecoration.underline` + `TextDecorationStyle.wavy` 错误波浪线）和自定义 `indicatorBuilder`（行号旁显示错误圆点）低成本补齐。
   - **宿主 API 补全**：从 `docs/development/lua-host-api.md` 提炼一份静态描述符（`ctx`、`ctx.time`、`bytes` 等字段与方法），注入 `DefaultCodeAutocompletePromptsBuilder` 的 `directPrompts` / `relatedPrompts`，即可实现离线零延迟补全。
5. **MapleMonoCN 字体与中英文行高对齐**  
   在 `CodeEditorStyle` 中显式配置 `fontFamily: 'MapleMonoCN'`、`fontFamilyFallback: const ['MiSans']` 与固定 `fontHeight`（如 `1.5`），确保纯 ASCII 行与含中文注释行在行号栏与正文之间严格等高对齐，避免行号漂移。
