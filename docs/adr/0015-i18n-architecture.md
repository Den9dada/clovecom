# ADR-0015：中英双语国际化架构与跨包文案解耦

- **状态**：已接受（2026-12-29）
- **关联决定**：延伸 [ADR-0012](0012-winc-theme-architecture.md)、[ADR-0013](0013-headless-cli-and-workspace-core.md)

## 背景

CloveCOM 需要支持简体中文（`zh`）与英文（`en`）双语切换，并在国际化之前先将既有中文文案统一到 `GLOSSARY.md` / `CONTEXT.md` 领域用语与专业工程工具风格。应用存在三处架构约束：

1. GUI 根组件 `FluentApp` 基于纯 `WidgetsApp` 封装（零 Material 依赖），此前硬编码 `DefaultWidgetsLocalizations.delegate`。
2. 核心包 `packages/clovecom_core` 为纯 Dart 包（无 Flutter 依赖，同时被 GUI 与 `packages/clovecom_cli` 共用），内部包含大量枚举显示名与领域校验/传输/运行时错误消息。
3. 内置 Lua 开发文档与 AI 提示词（`docs/development/lua-*.md`）直接作为资源资产在 UI 的 `LuaApiPanel` 中渲染展示。

## 决定

1. **Flutter 官方 `gen-l10n` + ARB 作为唯一 UI 翻译源**：
   - 启用 `flutter_localizations`（仅注册 `GlobalWidgetsLocalizations.delegate` 与生成的 `AppLocalizations.delegate`，继续保持零 Material UI 依赖）与 `intl`。
   - 以优化定稿后的中文 `lib/l10n/app_zh.arb` 为模板文件，配对 `lib/l10n/app_en.arb`，开启未翻译项检查。
   - `FluentApp` 暴露 `locale`、`supportedLocales`、`localizationsDelegates` 与 `localeResolutionCallback`。
   - 语言偏好提供三项：**跟随系统 / 简体中文 / English**，首次启动默认跟随系统（中文命中 `zh`，其余回退 `en`），持久化至应用支持目录的 `app_locale.json`（沿用原子写入），切换后即时热更新生效；入口置于设置弹窗新增的「通用 / General」页签。
2. **`clovecom_core` 跨包文案分层解耦**：
   - **枚举显示名**：由 GUI 层按枚举值通过 `AppLocalizations` 映射，`clovecom_core` 中的中文 label 仅作 CLI/默认回退。
   - **领域校验与运行时错误/状态**：在 `clovecom_core` 引入轻量的结构化消息描述（消息码 + 命名参数 + 中文回退文案），保持 `toString()` 与现有中文兼容以保障 `clovecom_cli` 与既有测试零破坏；GUI 展示层通过统一映射器将结构化消息翻译为当前语言。
   - **用户数据边界**：已持久化的用户名称与已产生的历史流水保持原样不回溯翻译；仅实时 UI 与新建默认文案随语言变化。
3. **内置 Lua 资源文档双语化**：
   - 中文文档保留在 `docs/development/lua-*.md`，英文版置于 `docs/development/en/lua-*.md` 并一并声明为 Flutter 资产；`LuaApiPanel` 随当前生效语言热切换加载对应文档与提示词。

## 后果

- `clovecom_core` 与 `clovecom_cli` 继续保持零 Flutter 依赖；CLI 本轮维持中文输出不受影响。
- 全应用 GUI 文案与穿透到 GUI 的核心层错误提示由同一套 ARB 集中托管，避免维护多套割裂的翻译字典。
- 后续扩展第三种语言只需新增对应 `app_<locale>.arb` 与可选的 `docs/development/<locale>/` 文档目录。
