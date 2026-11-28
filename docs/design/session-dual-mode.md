# 通信会话双模式（调试模式 / 终端模式）设计规格

> **状态**：已确认  
> **前置依据**：[ADR-0008 通信会话直接管理连接](../adr/0008-session-owned-communication.md)、[方案调研报告](../research/session-terminal-and-debug-mode.md) 及 Phase 0 原型实测结论  
> **术语基准**：遵循 [`GLOSSARY.md`](../../GLOSSARY.md) 与 [`CONTEXT.md`](../../CONTEXT.md)  
> **已确认决策**：① 新建会话默认进入**调试模式**并按会话记忆；② 首次切入终端模式时自动回放热区最近 **64 KB** RX 数据；③ 终端模式下隐藏底部大发送区，空间完全让给终端画布（后续按需扩展迷你快捷指令条）。

---

## 1. 设计目标与核心原则

1. **同一通信会话承载双模式**：一条通信连接对应一个 `OpenCommunicationSession`，**调试模式（Debug）**与**终端模式（Terminal）**是同一会话之上的两种视图投影，而非两套割裂的连接管理。
2. **切换不断连、任务不中断**：在调试模式与终端模式间切换属于纯视图层操作，不断开通信连接、不丢弃 `SessionHistory` 原始记录、不中断正在进行的串口文件传输或固件升级任务。
3. **原始字节事实唯一**：`OpenCommunicationSession` 与 `SessionHistory` 始终保存无损原始 `RawPacket`（含时间戳、RX/TX 方向、对端地址）。终端模式的 `libghostty-vt` 状态机与调试模式的分包/编码视图均只做投影，不篡改底层字节事实。
4. **统一 2:1 等宽字体**：终端模式与调试模式的数据视图统一采用随应用打包的开源字体 **`MapleMonoCN`**（不依赖系统字体回退），确保中英文、表格框线与 Hex+ASCII 对照列严格对齐。

---

## 2. 模块边界与数据架构

```mermaid
flowchart TB
    RT["CommunicationRuntime\n(连接管理 / 有界写入队列 / 协议独占)"] --> S["OpenCommunicationSession"]
    subgraph Core["会话权威数据层（模式无关）"]
        RI["_RecentInput 有界输入队列"]
        HIST["SessionHistory (16MB 磁盘环形分段)\n+ _latest (内存 400条/2MB)"]
        STAT["统一收发统计 / 速率采样"]
    end
    S --> Core

    Core -->|"原始字节流 + 确认写出"| DBG["调试模式视图\nCommunicationSessionDataView + SessionSendBar"]
    Core -->|"惰性激活 + 后台轻量喂入"| TERM["TerminalSessionController\n(libghostty-vt 1.0.1 状态机)"]
    TERM --> TUI["TerminalSessionView\n(RenderTerminal + IME + 快捷键)"]
```

### 2.1 代码模块划分

| 模块路径 | 职责 | 说明 |
| :--- | :--- | :--- |
| `lib/src/application/communication_sessions.dart` | 扩展 `SessionDisplay`（模式枚举与双模式配置）及 `OpenCommunicationSession` 速率采样与终端控制器挂载点 | 保持现有 API 向后兼容 |
| `lib/src/terminal/ghostty_terminal_engine.dart` | 从 Phase 0 原型沉淀的 `libghostty-vt` FFI 引擎封装（脏行增量、Reflow、滚动条、粘贴编码、选区文本提取） | 正式模块，替换原型目录 |
| `lib/src/terminal/terminal_session_controller.dart` | 绑定单个 `OpenCommunicationSession`：订阅原始输入并喂入 VT 引擎、处理本地回显/LF→CRLF、每帧合并脏行通知、随会话关闭释放原生句柄 | 仅在首次切入终端模式时惰性初始化 |
| `lib/widgets/terminal/render_terminal.dart` | 单 `RenderBox` + `Canvas` 高性能终端画布（行级 `ui.Paragraph` LRU、纯 ASCII 快路径、CJK 网格定位、光标与 IME 预编辑预览） | 强制使用 `MapleMonoCN` |
| `lib/widgets/terminal/terminal_session_view.dart` | 终端交互层：Windows `DeltaTextInputClient`、焦点与快捷键治理、选区拖拽、滚轮粘滞滚底、查找条、右键菜单 | 复用 `TerminalColorScheme` |
| `lib/widgets/session/session_toolbar.dart` | 双模式共享的 32px 顶部紧凑工具栏（连接/断开、`调试 \| 终端` 分段切换、模式专属高频动作、收发字节与速率） | 统一双模式操作入口 |
| `lib/widgets/communication_session_data_view.dart` | 调试模式数据区演进：投影层分包、冻结/暂停显示（带积压计数）、Win32 FFI GBK/GB18030 解码、等高虚拟滚动、Hex+ASCII 16B 视图 | 保留现有高性能底座 |
| `lib/views/serial_port/serial_port_view.dart` | `_InterfaceSessionPane` 根据 `session.display.mode` 切换承载调试视图或终端视图，统一协调协议传输任务状态 | 不影响 `CommunicationSessionWorkspace` 分屏与会话组 |

### 2.2 终端状态机生命周期（惰性初始化 + 后台连续追踪）

- **未启用时零开销**：会话处于调试模式且从未切入过终端模式时，不创建 `GhosttyTerminal` 原生句柄（零额外内存/CPU）。
- **首次切入回放**：首次切换到终端模式时初始化 `TerminalSessionController`，可选将 `_latest` 中最近的 RX 字节（如最近 64 KB）回放灌入 VT 状态机，立即呈现刚收到的启动日志或提示符。
- **切回调试模式后继续追踪**：一旦本会话激活过终端模式，临时切回调试模式查看 HEX 抓包时，终端状态机仍在后台低开销吸收新到 RX 字节（不触发 UI 渲染，实测 2Mbps 解析仅占 ~0.3% CPU），再次切回终端时画面与光标完全连续。
- **会话关闭释放**：`OpenCommunicationSession._close()` 同步调用 `terminalController?.dispose()` 释放原生句柄。

---

## 3. 持久化模型（`SessionDisplay` 扩展）

在现有 `interface_communication_sessions.json` 的 `SessionDisplay` 中增量扩展，缺省值完全兼容已有配置文件：

```dart
enum SessionViewMode { debug, terminal }
enum SessionFramingMode { raw, timeout, newline }
enum SessionTextEncoding { utf8, gbk, gb18030, ascii }
enum TerminalEnterSequence { cr, lf, crlf }
```

| 字段名 | 类型 | 默认值 | 所属模式 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `mode` | `SessionViewMode` | `debug` | 公共 | 当前会话视图模式（`debug` / `terminal`） |
| `encoding` | `SessionTextEncoding` | `utf8` | 调试 | 文本解码编码（UTF-8 / GBK / GB18030 / ASCII） |
| `framing` | `SessionFramingMode` | `raw` | 调试 | 视图投影分包策略（原始块 / 超时断帧 / 按 `\n` 断行） |
| `frameGapMs` | `int` | `20` | 调试 | 超时断帧间隔（5~1000 ms） |
| `sendBarCollapsed` | `bool` | `false` | 调试 | 底部发送区是否折叠 |
| `sendBarHeight` | `double` | `96` | 调试 | 底部发送区拖拽高度 |
| `terminalLocalEcho` | `bool` | `false` | 终端 | 本地回显开关（无回显 MCU 串口常用） |
| `terminalImplicitCrOnLf` | `bool` | `true` | 终端 | 接收侧孤立 `\n` 自动补 `\r`，防阶梯换行 |
| `terminalEnterSequence` | `TerminalEnterSequence` | `cr` | 终端 | Enter 键发送序列（`\r` / `\n` / `\r\n`） |
| `terminalFixedCols` | `int?` | `null` | 终端 | `null` 为自适应窗口宽度；可固定为 `80` / `120` 等 |
| `terminalBracketedPaste` | `bool` | `false` | 终端 | 是否启用括号粘贴封装（DEC 2004） |

---

## 4. UI/UX 交互规格

### 4.1 共享顶部 32px 工具栏

所有通信会话顶部统一为单行 32px 工具栏，左侧为公共区，中间为模式高频区，右侧为状态与低频菜单：

- **左侧（公共）**：
  - `连接 / 断开` 按钮（含连接状态色点与自动重连态提示）
  - 分段切换控件 **`调试 | 终端`**（快捷键 `Ctrl+Shift+M`）
- **中间（随模式变化）**：
  - **调试模式**：`暂停/恢复显示`（暂停时徽标显示积压条数）、`HEX / 文本 / HEX+ASCII`、`查找`、`清屏`
  - **终端模式**：`本地回显`、`LF→CRLF`、`列宽（自适应/80/120）`、`查找`、`清屏`（下拉含“清屏（保留历史）”与“重置终端”）
- **右侧（公共）**：
  - `RX 字节 (速率)` / `TX 字节 (速率)`（点击可重置计数）
  - `更多设置` 菜单（编码、分包、时间戳/行号、配色方案、导出日志、分屏布局）

### 4.2 终端模式交互规范

- **连接未打开时的按键行为**：提示当前未连接（或轻量 Toast 引导点击连接），不静默吞键也不崩溃。
- **串口传输任务独占期间**：若会话正在运行文件传输或固件升级，终端画面继续只读显示底层字节（若需要），键盘输入禁用并显示顶部任务进度条。
- **快捷键与焦点治理**：
  - 聚焦时拦截 `Tab`、方向键、`ESC`、`Home`/`End`/`PageUp`/`PageDown`/`Delete`/`Backspace`/`Enter`，杜绝焦点逃逸。
  - `Ctrl+C`：有选区时复制文本，无选区时发送 `0x03`（ETX）；`Ctrl+Shift+C` 强制复制。
  - `Ctrl+V` / `Ctrl+Shift+V`：粘贴（遵循括号粘贴设置，多行非括号粘贴前提示防误执行）。
  - `Ctrl+Shift+F`：呼出悬浮查找条；`Ctrl+` / `Ctrl-` / `Ctrl+0`：缩放字号。
- **滚动与选区**：
  - 粘滞滚底：向上滚轮即暂停自动滚底，右下角浮现 `↓ 回到最新 (下方 N 行)` 胶囊；按下任意输入键自动回底。
  - 清屏分级：默认「清屏」仅发 `CSI 2J + CSI H` 清理屏幕网格（不删 `SessionHistory`）；「重置终端」执行 `RIS` 并清空终端回滚。

### 4.3 调试模式交互规范

- **可调/可折叠发送区**：数据区与发送区之间支持拖拽分割条调整高度，支持一键折叠释放 100% 接收空间。
- **发送区增强**：
  - HEX/ASCII 模式切换直接外露，HEX 输入实时格式化与奇偶半字节校验，显示待发字节数；
  - 发送历史（`↑`/`↓` 或下拉回溯最近 50 条）；
  - 行尾（无 / `\r` / `\n` / `\r\n`）与自动附加校验（复用 `crc_calculator.dart`：CRC-16/Modbus、CRC-32、Checksum8、XOR8）内联可选；
  - 循环发送开启时内联高亮脉冲指示 + 间隔 + 已发次数 + 一键停止；
  - 可折叠快捷指令栏（预设常用指令单发/顺序批量发）。
- **接收区增强**：
  - 投影层分包（原始块 / 超时 `frameGapMs` / 换行 `\n`）；
  - 暂停显示冻结视口，后台继续落盘不丢包；
  - Win32 `MultiByteToWideChar` FFI 懒解码 GBK/GB18030；
  - 后台 Isolate 跨 16MB 磁盘历史全文搜索与视口高亮；
  - 新增 16B/行固定等高 Hex+ASCII 并排对照视图。

---

## 5. 分阶段实施顺序与清理策略

1. **里程碑 M1（终端模式正式接入）**：
   - 将 `lib/prototypes/terminal/` 沉淀重构为 `lib/src/terminal/` 与 `lib/widgets/terminal/`；
   - 实现 `TerminalSessionController`、`SessionToolbar` 与 `_InterfaceSessionPane` 双模式切换；
   - 补齐终端查找条、清屏分级、多行粘贴防误触与配置持久化；
   - 删除 `lib/prototypes/` 与临时原型入口，补充单元与 Widget 测试。
2. **里程碑 M2（调试模式核心体验与性能升级）**：
   - 调试工具栏外露高频动作 + 实时速率；
   - 视图层分包（超时/换行）+ 冻结/暂停显示（带积压计数）+ Win32 FFI GBK/GB18030 解码；
   - 发送区升级（可调/可折叠、HEX 实时格式化、发送历史、CRC 附加、循环状态高亮、快捷指令）。
3. **里程碑 M3（调试模式高级检索与 Hex+ASCII 视图）**：
   - 后台 Isolate 跨磁盘历史检索（文本/正则/HEX）与视口高亮；
   - 16B/行固定等高 Hex+ASCII 对照视图与多格式导出（`.jsonl` / `.txt` / `.bin`）。
