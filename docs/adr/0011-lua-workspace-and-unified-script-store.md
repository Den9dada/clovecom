# Lua 独立开发工具页、统一脚本存储与跨页无 UI 能力契约

状态为已接受，补充 [ADR-0008](0008-session-owned-communication.md)、[ADR-0009](0009-protocol-library-unified-source.md) 和 [ADR-0010](0010-feature-directory-boundaries.md)。

将 Lua 从「协议编辑」页的子标签独立为新的「Lua」开发工具页（`lib/features/lua/`，`PageModuleId.lua`，`Ctrl+5`），同时梳理并沉淀跨页无 UI 服务契约，使接口通信、协议编辑、Lua 与工具箱在保持页面独立的前提下安全互供标准能力。

## 关键决定

- **统一脚本磁盘存储与协议库交接**：所有 Lua 脚本（`交互协议` 与 `通用` 两类）统一存储于 `${supportDir}/scripts/`，以独立 `<id>.lua` 文件配合 `manifest.json` 持久化（`LuaScriptStore`）。`ProtocolLibrary` 组合 `LuaScriptStore` 继续对外托管 `交互协议` 的快照、校验摘要缓存、协议租约与删除引用联动，保持 ADR-0009 的单一协议交互来源契约；`protocols/library-v7.json`（版本 7）仅持久化解析协议，不做向旧版本 `library-v6.json` 的迁移。
- **两类脚本的执行边界分离**：`交互协议` 维持受限沙箱环境与 `protocol-config` 头部契约，在接口通信会话内按租约执行；`通用脚本` 无需 `protocol-config` 头，通过原生工作进程 `--run-general` 模式开放完整 Lua 5.4 标准库与 `bytes.*`/`checksum.*` 扩展，支持在 Lua 页内直接运行草稿并实时查看控制台输出，进程仍受 Windows Job Object 托管与随时取消保护。
- **跨页无 UI 契约与共享基础库**：在 `lib/shared/transport/comm_gateway.dart` 定义 `CommGateway` / `CommLinkLease`（由 `CommunicationRuntime` 实现，经 `PhysicalResourceLock` 统一仲裁串口与网络端口占用），在 `lib/shared/scripting/lua_script_contract.dart` 定义脚本存储与运行契约，并将纯 Dart 的 Intel HEX 编解码与 BIN 拼接规划算法沉淀至 `lib/shared/binary/`，避免功能模块间循环依赖。
- **桌面代码编辑器升级**：Lua 编辑区采用 `re_editor` + `re_highlight`（`langLua`），统一使用打包字体 `MapleMonoCN` 与 CloveCOM 明暗主题令牌，开箱提供行号、代码折叠、缩进/反缩进、括号闭合、Undo/Redo 与定制查找替换栏（调研依据见 [flutter-lua-code-editor.md](../research/flutter-lua-code-editor.md)）。
