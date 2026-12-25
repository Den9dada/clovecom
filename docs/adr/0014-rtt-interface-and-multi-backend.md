# ADR-0014：引入 RTT 通信接口与多后端驱动架构

- **状态**：已接受（2026-12-25）
- **关联决定**：延伸 [ADR-0005](0005-interface-binary-model-retire-usb-tab.md)、[ADR-0008](0008-session-owned-communication.md)、[ADR-0013](0013-headless-cli-and-workspace-core.md)

## 背景

嵌入式开发中 SEGGER RTT（Real-Time Transfer）因其微秒级目标端开销、不停机后台读写与 ANSI 彩色日志/交互 Shell 能力，是串口之外的核心调试通道。Windows 平台存在两类典型约束：

1. `probe-rs` / `OpenOCD` 等开源多探针栈在 Windows 上通过 WinUSB 访问 J-Link，与 SEGGER 官方 USB 驱动互斥（用 Zadig 换驱动会破坏 Keil / IAR / Ozone / J-Link Commander）。
2. 当用户正在 IDE 中单步断点调试时，调试探针被 IDE 独占，只能通过本地 RTT Server（如 `127.0.0.1:19021`）伴随连接。

## 决定

1. **统一纳入接口通信模型（延伸 ADR-0005）**：新增第三类通信接口 `InterfaceKind.rtt` 与内置驱动 `rtt`（注册于 `InterfaceRegistry.standard`），不新建独立页模块。RTT 会话自动复用 `CommunicationSessionWorkspace`、`GhosttyTerminalEngine`（`libghostty-vt`）、调试视图、快捷指令、Lua 交互协议与 `clovecom_cli`。
2. **三后端可插拔架构**：
   - `J-Link DLL 直连`（`jlinkDll`）：运行时动态探测并加载用户本机已安装的 `JLink_x64.dll`（不随安装包分发专有 DLL），在专用后台 `Isolate` 中轮询，实现 J-Link 零驱动冲突；
   - `probe-rs 多探针`（`probeRs`）：开源 MIT/Apache-2.0 引擎（Phase 2 以独立 Sidecar + Win32 Job Object 接入），覆盖 CMSIS-DAP / DAPLink / ST-Link / ESP-USB-JTAG / WCH-Link 等探针；
   - `本地 RTT Server (TCP)`（`tcpServer`）：纯 Dart `Socket` 连接 `127.0.0.1:19021` / OpenOCD 端口，支持 IDE 伴随调试与自动重连。
3. **窄分屏友好的工具栏收纳**：`SessionToolbar` 严格维持 `28px` 高度。仅对 RTT 会话在连接按钮旁展示 1 枚紧凑下拉胶囊，点击展开 `FluentFlyout` 浮层，集中承载控制块摘要、Up/Down 通道切换、Channel 0 虚拟终端（`T0–T15` + `All`）过滤与目标控制（`Reset` / `Halt` / `重扫 CB`），确保在 `_kMinPaneWidth = 360px` 窄分屏下零溢出且不遮挡 `RX / TX` 速率。

## 后果

- 串口与网络会话的既有持久化、工具栏布局与交互逻辑保持零破坏。
- `clovecom_core` 与 `clovecom_cli` 继续保持零 Flutter 依赖，无头 CLI 可直接复用同一 `RttInterfaceDriver`。
- **完整芯片目标库权衡（2026-12-25 架构专项确认）**：`clovecom_rtt_probe.exe` 刻意保留 `probe-rs` 内置全量芯片目标库（`builtin-targets`，约 3.67 MB），以离线开箱即用覆盖全量芯片优先于包体裁剪；由声明式打包清单与 `RuntimeArtifactLocator` 统一供 GUI 与 CLI 共享分发。
