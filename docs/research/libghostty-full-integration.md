# CloveCOM 集成 Libghostty 完整功能可行性调研

> **调研日期**：2026-11-26  
> **适用环境**：CloveCOM（Flutter Windows 桌面应用，Dart `^3.14.0` / Flutter `>=3.50.1`，已集成 `libghostty-vt 1.0.1` 预编译 Windows DLL、`ffi: ^2.2.0`、`ffigen: 23.0.0`、`hooks: 2.2.0`、`code_assets: 2.1.0`）  
> **术语基准**：遵循 [`GLOSSARY.md`](../../GLOSSARY.md)、[`CONTEXT.md`](../../CONTEXT.md) 及 [`ADR-0008`](../adr/0008-session-owned-communication.md)（统一使用“通信会话”、“通信连接”、“通信接口”、“会话组”等规范术语）。

---

## 核心结论摘要

对于问题**「CloveCOM 可以集成 Libghostty 的完整功能吗？」**，必须先区分 Ghostty 生态中两个边界截然不同的产物，答案也因此分为两层：

1. **完整版 `libghostty`（含官方 GPU 渲染器、`ghostty_surface`、字体排版、原生输入与 PTY 运行时）**：**当前不可行，且在架构上不适合 CloveCOM。**
   - **上游发布与平台限制**：截至 2026 年 11 月，上游 `ghostty-org/ghostty` 仅将 **`libghostty-vt`** 发布为 1.0 / 1.0.1 稳定 C ABI 库并提供 Windows 预编译包；完整版 `libghostty`（`include/ghostty.h`）仍是主要服务于 Ghostty 自有 macOS/iOS 应用的未稳定内部 API，其 `ghostty_platform_e` 仅定义了 `MACOS` 与 `IOS`，官方渲染后端仅覆盖 macOS（Metal）与 Linux（OpenGL/GTK），**尚无官方稳定的 Windows 渲染后端（Direct3D/DirectWrite）与预编译二进制**。
   - **Flutter Windows 嵌入与领域失配**：即便未来上游补齐 Windows 原生渲染，在 Flutter Windows 中嵌入原生渲染表面也面临严重的 Airspace/Z-order 遮挡问题（原生子窗口 `HWND` 会盖住 CloveCOM 的右键菜单、查找条、Toast 与弹窗）或极高复杂度的 D3D11/DXGI 共享纹理 + IME 桥接成本；更根本的是，完整版 `libghostty` 的 `Surface`/`termio` 面向本地 PTY 子进程模型，而 CloveCOM 的**通信会话**承载的是无 PTY 的串口与裸网络原始字节流，且需与调试模式共享 `OpenCommunicationSession` 底层数据并实现不断连瞬时切换。
2. **`libghostty-vt` 的完整功能（1.0.1 全部 VT 状态机、协议编解码、搜索、选区、格式化与图形协议状态）+ Flutter 自绘层补齐完整终端体验**：**完全可行，且是 CloveCOM 最具性价比的演进路线。**
   - CloveCOM 已落地了 `libghostty-vt 1.0.1` 的 Windows 预编译 DLL（`third_party/ghostty_vt/bin/ghostty-vt.dll`）与 `RenderTerminal` 自绘管线，但目前在 `tool/ffigen.dart` 中仅绑定了全部 **214 个 `GHOSTTY_API` 导出函数中的 30 个**（约 14%）。
   - 现有集成尚未启用 `libghostty-vt` 已内建的高价值能力，如 **Terminal Effects 回调（`WRITE_PTY` 终端查询自动应答、同步输出防撕裂 `RENDER_HOLD`、标题/响铃/OSC 52 剪贴板）**、**原生键盘/鼠标编码器**、**跨回滚历史搜索（`GhosttySearch`）**、**跟踪式选区与手势（`GhosttySelection` / `GhosttyTrackedGridRef`）** 以及 **Formatter 导出**。在现有 Dart FFI + Flutter `RenderTerminal` 架构下，这些能力均可零额外原生依赖、分阶段增量补齐。

---

## 1. Libghostty 生态边界与官方一手现状（截至 2026 年 11 月）

### 1.1 `libghostty` 与 `libghostty-vt` 的架构划分

在 Ghostty 官方仓库（`github.com/ghostty-org/ghostty`）与官方文档（`lib.ghostty.org`、`ghostty.org`、`mitchellh.com`）中，“libghostty”实际上是一个模块化演进家族，其中**完整版 `libghostty`** 与 **`libghostty-vt`** 的职责边界、发布成熟度与平台支持截然不同：

| 维度 | 完整版 `libghostty`（`include/ghostty.h`） | `libghostty-vt`（`include/ghostty/vt.h`） |
| :--- | :--- | :--- |
| **定位与职责** | 完整嵌入式终端运行时：包含 `ghostty_app_t`、`ghostty_surface_t`、GPU 渲染器（`src/renderer/`）、字体发现与字形图集、原生输入处理、配置系统及 PTY/子进程 I/O（`src/termio/`）。 | 零依赖（甚至不强依赖 `libc`）的独立 VT 解析与终端状态机库：负责 ANSI/VT/xterm/Kitty 序列解析、屏幕网格、回滚缓冲、Reflow、渲染状态快照、键鼠编码、搜索、选区、格式化与 Kitty 图形状态存储；**不包含 GPU 渲染与 PTY**（见 `third_party/ghostty_vt/include/ghostty/vt/terminal.h#L36-L37`：*"It doesn't draw and it doesn't talk to a pty. Both of those are yours."*）。 |
| **官方发布状态** | **尚未发布独立稳定 C API / 预编译分发包**。目前主要作为 Ghostty 自有 SwiftUI（macOS/iOS）前端的嵌入式核心使用（源码内部曾称 `libghostty-internal`）。 | **已于 2026 年 11 月 6 日正式发布 1.0（当前最新补丁 1.0.1）稳定 C ABI**，遵循严格 SemVer 与 `SONAME` 兼容承诺，已被 JetBrains IDEs、Neovim 等大规模生产采用。 |
| **授权协议** | MIT License（同 Ghostty 主仓库）。 | MIT License（见本仓库 `third_party/ghostty_vt/LICENSE#L1-L21`）。 |
| **Windows 支持** | **官方不支持**。`include/ghostty.h` 中的 `ghostty_platform_e` 仅包含 `GHOSTTY_PLATFORM_INVALID`、`GHOSTTY_PLATFORM_MACOS`、`GHOSTTY_PLATFORM_IOS`；无官方 Windows 渲染与字体后端。 | **官方一级支持**。CI 覆盖 Windows `x86_64` 与 `aarch64`，官方直接发布预编译 `.dll` / `.pdb` / `.lib` ZIP 压缩包（`ghostty-vt-VERSION-x86_64-windows-gnu.zip` 等）。 |

### 1.2 完整版 `libghostty` 在 Windows 上的渲染、工具链与依赖现状

1. **渲染与字体后端现状**：
   - Ghostty 上游官方目前仅维护 **macOS（Metal + CoreText）** 与 **Linux（OpenGL 4.3+ / GTK + Fontconfig/FreeType/HarfBuzz）** 两套渲染与字体栈。
   - 在官方 Windows 跟踪议题（`ghostty-org/ghostty` #437 / #2563）中，维护者明确拒绝将 Linux GTK 运行时强行移植到 Windows，规划方向为原生 Direct3D 渲染后端与 DirectWrite 字体栈；截至 2026 年 11 月，上游仍未交付官方开箱即用的 Windows 原生渲染后端，现有 Windows 终端尝试均属社区第三方封装（大多同样基于 `libghostty-vt` 自建渲染层）。
2. **构建工具链与 ABI 细节**：
   - 从源码编译 Ghostty / `libghostty-vt` 需要 **Zig 0.17** 工具链；
   - 依据本仓库随官方发布包引入的 `third_party/ghostty_vt/README.md#L9-L23` 与 `#L57-L61`：官方 Windows 预编译产物采用 **GNU ABI** 构建：
     - 动态库 `ghostty-vt.dll` **无需额外运行时安装包（redistributable）**，仅依赖 Windows 系统自带的 `ntdll`、`kernel32` 和 Universal C Runtime（UCRT），可被 MSVC、clang、mingw 以及 Dart FFI 直接加载；
     - 静态库 `ghostty-vt-static.lib` 使用了 mingw 运行时符号与对象节，**不兼容 MSVC `link.exe`**（Flutter Windows 桌面端默认使用 MSVC 工具链，因此在 CloveCOM 中采用 DLL 动态加载是最优且唯一兼容路径）。

### 1.3 在 Flutter Windows 中嵌入完整版 `libghostty` 原生渲染的技术路径与核心障碍

假设未来上游发布了支持 Windows 的完整版 `libghostty`，在 CloveCOM（Flutter Windows 桌面应用）中嵌入其原生渲染表面也仅有两条技术路径，且均存在显著结构性障碍：

```mermaid
flowchart LR
    subgraph PathA["路径 A：原生子窗口 HWND (PlatformView)"]
        A1["Win32 CreateWindowEx(WS_CHILD)"] --> A2["覆盖在 Flutter 主 HWND 之上"]
        A2 --> A3["Airspace 冲突：强制遮挡 Flutter 菜单/弹窗/Toast"]
    end
    subgraph PathB["路径 B：Flutter TextureRegistrar + D3D11/DXGI 共享纹理"]
        B1["原生离屏渲染至 ID3D11Texture2D / DXGI Shared Handle"] --> B2["FlutterWindowsTextureRegistrar 注册纹理 ID"]
        B2 --> B3["Dart Texture Widget 参与正常合成，但需重做全套输入/IME/焦点桥接"]
    end
```

具体障碍对比：

| 障碍维度 | 原生子窗口 `HWND` 方案 | `TextureRegistrar` + D3D11/DXGI 方案 | CloveCOM 现有 `libghostty-vt` + Flutter `RenderTerminal` |
| :--- | :--- | :--- | :--- |
| **合成层级 / Flutter UI 叠加** | **致命冲突（Airspace 问题）**：Windows 原生子窗口独立于 Flutter 合成器，始终浮于最顶层，会直接遮挡 CloveCOM 的右键 `MenuAnchor` 子菜单、悬浮查找条、`回到最新` 胶囊、`DsToast` 提示以及多会话分屏拖拽反馈。 | 无 Airspace 冲突，可正常叠加 Flutter UI 与裁剪缩放。 | **原生无缝**：完全在 Flutter 渲染管线内，任何叠加层、主题切换与分屏动画零障碍。 |
| **焦点与 Windows 中文 IME** | 原生 `HWND` 持有 Win32 焦点与 TSF 上下文，与 Flutter `FocusNode` 树、`Shortcuts`、外层工具栏/标签页切换产生双焦点系统竞争，极易出现快捷键劫持或焦点丢失。 | 纹理本身无输入能力，仍须在 Flutter 侧通过 `text_input_plugin.cc` 与 `DeltaTextInputClient` 自行实现焦点与 IME 候选窗坐标回传，且要把事件二次封送给原生层。 | **已跑通**：`TerminalSessionView`（`lib/widgets/terminal/terminal_session_view.dart#L138-L196`）已用 Flutter 3.50+ `View.of(context).viewId` 与 `setCaretRect`/`setComposingRect` 稳定控制 Windows TSF 候选窗。 |
| **高分屏 DPI 与动态分屏缩放** | 跨显示器 DPI 变化或 `SessionSplit` 拖拽分屏时，Win32 子窗口位置/大小同步滞后于 Flutter 帧节拍，易出现白边/闪烁。 | 每次窗口尺寸变化需重建 D3D11 离屏交换纹理并处理设备丢失（`DXGI_ERROR_DEVICE_REMOVED`）。 | `RenderTerminalBox.performLayout` 同帧完成布局与 `ghostty_terminal_resize` 重排。 |
| **非 PTY 通信流适配（CloveCOM 领域核心）** | **根本失配**：完整版 `libghostty` 的 `ghostty_surface` 强绑定 `src/termio/`（本地 PTY 子进程 `Exec.zig`、工作目录、`TIOCSWINSZ`）。CloveCOM 的**通信会话**数据源是串口（Win32 后台 Isolate）与 TCP/UDP（`ByteTransport`）原始字节流，且按 ADR-0008 需与调试模式共享 `OpenCommunicationSession`、`SessionHistory` 和串口传输任务独占锁，强行绕过 PTY 接入反而得不偿失。 | 同左（若只复用其渲染器而不使用 PTY，实际上等于自行拆解 `libghostty` 内部未稳定模块）。 | **天然契合**：`TerminalSessionController` 直接订阅 `session.packets` 流，喂入 `ghostty_terminal_vt_write`，与调试模式共享唯一原始字节事实。 |

---

## 2. CloveCOM 现有集成盘点与 `libghostty-vt 1.0.1` 能力全量对比

### 2.1 本仓库现有集成现状

通过核查本仓库源码，CloveCOM 已完成 `libghostty-vt` 的工程底座与最小可用终端模式（M1 阶段）：

- **原生库版本与打包**：
  - 版本：`libghostty-vt 1.0.1`（`third_party/ghostty_vt/include/ghostty/vt/version.h#L35-L60`），MIT 协议（`third_party/ghostty_vt/LICENSE`）。
  - 打包方式：`hook/build.dart#L20-L31` 通过 Dart Native Assets (`hooks` + `code_assets`) 将预编译 `third_party/ghostty_vt/bin/ghostty-vt.dll` 以 `DynamicLoadingBundled()` 随应用分发。
  - FFI 绑定生成：`tool/ffigen.dart#L147-L265`（`dart run tool/ffigen.dart --ghostty-vt`）解析 `third_party/ghostty_vt/include/ghostty/vt.h`，生成 `lib/src/third_party/ghostty_vt.g.dart`。
- **现有 Dart 终端层**：
  - `lib/src/terminal/ghostty_terminal_engine.dart`：封装 `GhosttyTerminal`、`GhosttyRenderState`、行列迭代器、脏行增量读取（基于 128-bit `GhosttyRenderStateRowId`）、滚动条查询、粘贴安全检查与编码、以及**纯 Dart 侧临时实现的视口内选区提取与视口内查找**。
  - `lib/src/terminal/terminal_session_controller.dart`：绑定 `OpenCommunicationSession`，首次切入回放热区最近 64 KB RX 字节，后台持续吸收 RX 字节，按 VSync 帧回调合批同步渲染状态，支持本地回显与 LF→CRLF 补全。
  - `lib/widgets/terminal/render_terminal.dart`：单 `LeafRenderObjectWidget` + `Canvas` 高性能终端画布，强制使用随应用打包的 2:1 等宽字体 **`MapleMonoCN`**（`pubspec.yaml#L106-L111`），支持行级 `ui.Paragraph` LRU 缓存（512 项）、纯 ASCII 快路径、CJK 网格精确定位、256 色/真彩色、光标样式与 IME 预编辑预览。
  - `lib/widgets/terminal/terminal_session_view.dart`：交互层，包含 Windows TSF IME 桥接、焦点防逃逸、`Ctrl+C`/`Ctrl+V` 二义性治理、多行粘贴二次确认、悬浮查找条、粘滞滚底胶囊与右键 `MenuAnchor` 菜单。

### 2.2 `libghostty-vt 1.0.1` 全部头文件官方能力清单 vs CloveCOM 集成状态

`third_party/ghostty_vt/include/ghostty/vt.h#L166-L196` 共引入 31 个子头文件（连同总入口 `vt.h` 及 `key/`、`mouse/` 子目录共 36 个头文件），导出 **214 个 `GHOSTTY_API` 函数**。而 `tool/ffigen.dart#L155-L186` 当前仅白名单引入了 **30 个函数**。下表严格对照头文件逐模块盘点差距：

| 能力模块（头文件） | 导出 API 数 | 官方核心能力 | CloveCOM 当前集成状态 | 现有差距与具体表现 |
| :--- | :---: | :--- | :--- | :--- |
| **Terminal 核心与 Effects** (`vt/terminal.h`, `vt/device.h`, `vt/io.h`) | 18 | 终端状态机创建/重置/缩放/写入、`vt_write_until` 控制串边界暂停、**48 项 `GHOSTTY_TERMINAL_OPT_*` 配置与回调**（含 `WRITE_PTY` 设备查询回包、`BELL`、`TITLE_CHANGED`、`PWD_CHANGED`、`CLIPBOARD_READ/WRITE` OSC 52、`RENDER_HOLD` Mode 2026 同步输出、`SEMANTIC_PROMPT` OSC 133、`PROGRESS_REPORT`、`DESKTOP_NOTIFICATION`、`SCROLLBACK_MAX_BYTES/LINES`、`UNKNOWN_SEQUENCE` 等）、42 项 `GHOSTTY_TERMINAL_DATA_*` 状态查询、回滚空闲压缩（`terminal_compress`）。 | **部分已集成**（8/18 函数） | 仅调用 `new`/`free`/`reset`/`resize`/`vt_write`/`scroll_viewport` 与 `get(SCROLLBAR)`；**完全未接入 `terminal_set` 任何回调与限制项**！导致：① 设备发 DSR (`CSI 6n` 查询光标) 或 DA (`CSI c`) 时无自动回包（`WRITE_PTY` 未接）；② 未设置 `SCROLLBACK_MAX_BYTES/LINES`；③ 未处理 `RENDER_HOLD`（同步输出防撕裂）；④ 忽略响铃、窗口标题、OSC 52 剪贴板与 OSC 133 提示符标记。 |
| **RenderState 渲染快照** (`vt/render.h`, `vt/screen.h`, `vt/style.h`) | 33 | 帧级脏状态、脏行增量迭代、128-bit `RowId`、单元格 Grapheme UTF-8、样式与下划线细分（单/双/波浪/点/虚线）与下划线独立颜色、`GHOSTTY_RENDER_STATE_DATA_COLORS`（含 OSC 4/10/11/12 动态改色）、`OVERSCAN` 预扫描行、`CURSOR_PASSWORD_INPUT`、批量查询 `*_get_multi`、`ImageIterator` 图像放置列表。 | **大部分已集成**（19/33 函数） | 已跑通脏行增量、Grapheme、基本样式与光标；**未集成**：`COLORS`（设备通过 OSC 10/11/4 动态修改的调色板/默认色）、`underline_color` 与下划线样式细分（仅画了单一实线）、`overline`、`blink` 动画、`get_multi`（可减少单格多次 FFI 往返）、`ImageIterator` 与 `OVERSCAN`。 |
| **键盘编码器** (`vt/key/encoder.h`, `vt/key/event.h`) | 21 | `ghostty_key_encoder_set_from_terminal` 自动同步终端当前模式（DECCKM 应用光标键 Mode 1、DECNKM 小键盘模式 Mode 66、Alt ESC 前缀 Mode 1036、Backarrow Mode、xterm `modifyOtherKeys`、**Kitty Keyboard Protocol** 5 个标志位），将标准化按键事件编码为标准 VT 字节序列。 | **未集成**（0/21） | 目前在 `terminal_session_view.dart#L310-L333` 手写 `_mapSpecialKey`，**仅硬编码了基础键**，不支持 DECCKM（导致部分 `vim`/`less`/嵌入式菜单方向键失效）、缺少 F5-F12、缺少 `Alt+键`、`Shift/Ctrl+方向键`、不支持 Kitty 键盘协议。 |
| **鼠标编码器** (`vt/mouse/encoder.h`, `vt/mouse/event.h`) | 17 | `ghostty_mouse_encoder_set_from_terminal` 自动同步终端鼠标追踪模式（X10 / Normal / Button / Any）与上报格式（X10 / UTF-8 / SGR / URXVT / SGR Pixels），内置像素→网格转换与移动去重。 | **未集成**（0/17） | 目前完全不支持终端鼠标上报，对端运行 `htop`/`vim`/`tmux`/`mc`/`menuconfig`（带鼠标支持）时无法点击或滚轮操作。 |
| **全回滚搜索** (`vt/search.h`) | 10 | 绑定 `GhosttyTerminal` 的增量式全文搜索引擎：覆盖主屏与备用屏的**全部回滚历史 + 活动区**，支持 `tick`/`feed` 分片异步驱动、视口匹配高亮提取、上一处/下一处导航及自动滚屏定位（`GHOSTTY_SEARCH_SCROLL_IF_NEEDED`）。 | **未集成**（0/10） | 目前在 `ghostty_terminal_engine.dart#L740-L780` 纯 Dart 实现的 `searchViewport` **只能搜当前可见视口几十行**，滚出屏幕的历史日志无法搜到，也无法自动滚动跳转。 |
| **选区、网格引用与手势** (`vt/selection.h`, `vt/grid_ref.h`, `vt/grid_ref_tracked.h`, `vt/point.h`) | 29 | 线性选区与**矩形块选区**、`TrackedGridRef`（跨滚屏/回滚淘汰自动锚定）、`SelectionGesture` 手势状态机（单击/双击选词/三击选行/拖拽扩选）、语义命令输出选区（`select_output` 基于 OSC 133）、以及单元格 **OSC 8 超链接 URI 读取**（`ghostty_grid_ref_hyperlink_uri`）。 | **未集成**（0/29） | 目前仅在 Dart 侧用视口相对坐标 `_selStart`/`_selEnd` 实现简单线性拖拽，**滚屏时选区不随文本移动**，不支持双击选词、三击选行、矩形块选区与 OSC 8 超链接点击。 |
| **格式化导出** (`vt/formatter.h`) | 7 | 将整个终端或指定 `GhosttySelection` 格式化为 **纯文本（支持 `UNWRAP` 还原软换行与 `TRIM`）**、**带完整 ANSI/VT 序列**（含 12 项 `EXTRA_*` 状态还原）或 **HTML**。 | **未集成**（0/7） | 目前选区复制用 Dart 手工拼接视口行（软换行会被强行拆成 `\n`），且缺少“导出终端内容为纯文本/带颜色 VT/HTML”能力。 |
| **粘贴编码与状态机** (`vt/paste.h`) | 3 | `ghostty_terminal_paste`（自动读取终端当前 Mode 2004 括号粘贴与 Mode 5522 Kitty 剪贴板协议状态，并通过 `WRITE_PTY` 流式输出），以及无状态的 `ghostty_paste_is_safe` / `ghostty_paste_encode`。 | **部分已集成**（2/3） | 已用无状态的 `is_safe` 与 `encode`，但**未自动读取对端实际开启的 Mode 2004 状态**，而是依赖用户手动勾选右键菜单中的 `terminalBracketedPaste` 开关。 |
| **Kitty 图形协议** (`vt/kitty_graphics.h`) | 17 | 完整的 Kitty Graphics Protocol 图像存储、Placement 布局/层级（Below BG / Below Text / Above Text）、像素数据（RGB/RGBA/Gray）与帧动画时钟驱动（`animation_tick`）。注：PNG 解码需宿主通过 `sys.h` 注册 PNG 解码回调。 | **未集成**（0/17） | 暂未接入图像协议；终端收到 Kitty 图形序列不会渲染图片。 |
| **终端快照与状态序列化** (`vt/snapshot.h`) | 12 | 将完整终端状态（屏幕、样式、模式、压缩回滚页）编码为二进制快照，并支持一次性或**按页流式解码恢复**。 | **未集成**（0/12） | 目前重启应用或重新打开会话时仅回放最近 64 KB 原始 RX，无二进制终端快照持久化。 |
| **独立协议编解码与工具** (`osc.h`, `sgr.h`, `color.h`, `focus.h`, `modes.h`, `color_scheme.h`, `size_report.h`, `unicode.h`, `build_info.h`, `sys.h`, `types.h`, `allocator.h`, `wasm.h`) | 47 | 独立 OSC/SGR 解析器、X11/RGB 颜色解析与对比度计算、焦点事件编码（Mode 1004 `CSI I`/`CSI O`）、DECRPM 模式报告、浅/深色主题上报（`CSI ? 996 n`）、带内尺寸上报（Mode 2048）、Unicode 字符宽度、构建信息与版本校验、类型反射、自定义分配器与日志/PNG 回调。 | **未集成**（0/47） | 未做启动时 `ghostty_version()` / `ghostty_build_info()` 版本与特性校验；未接入焦点上报（Mode 1004）与浅/深色主题自动上报（Mode 996）。 |

### 2.3 `libghostty-vt` 能力边界与 Flutter 侧配合职责

由于 `libghostty-vt` 严格聚焦于 VT 状态机与协议编解码，要达成与原生 Ghostty 接近的“完整终端体验”，以下职责需要 Flutter 侧（`RenderTerminal` / `TerminalSessionView`）配合实现：

| 体验维度 | `libghostty-vt` 提供的能力 | Flutter 侧需要配合的实现 |
| :--- | :--- | :--- |
| **字体、连字与宽字符对齐** | 提供字符码点、Grapheme 簇 UTF-8、`GhosttyCellWide`（宽字符主格/尾占位/软换行头占位）及 `unicode.h` 宽度计算。 | `RenderTerminal` 已打包 `MapleMonoCN` 2:1 等宽字体并实现按格定位；如需进一步完善，可补齐：斜体/粗斜体字重变体、连字（OpenType `calt` 可选开关）、**双下划线/波浪下划线（curly）/点线/虚线**及独立下划线颜色、上划线（overline）与闪烁光标定时动画。 |
| **动态配色与光标颜色** | 通过 `GHOSTTY_RENDER_STATE_DATA_COLORS` 输出应用通过 OSC 4/10/11/12 动态覆盖后的前景色、背景色、光标色与 256 调色板；通过 `GHOSTTY_TERMINAL_OPT_COLOR_*` 注入宿主主题默认色。 | `RenderTerminalBox` 将 `TerminalColorScheme` 同步写入 `ghostty_terminal_set`，绘制时优先读取 `RenderStateColors` 与光标显式颜色，使设备端 `neovim`/`tmux` 动态改色生效。 |
| **键盘/鼠标/焦点/粘贴交互** | 提供 `KeyEncoder`、`MouseEncoder`、`focus_encode`、`terminal_paste` 及 `GHOSTTY_TERMINAL_DATA_MOUSE_SHAPE`。 | Flutter 侧将 `KeyEvent`（物理键/逻辑键/修饰键/字符）映射为 `GhosttyKeyEvent`；在鼠标追踪开启时拦截 `Listener` 指针事件并转发给 `MouseEncoder`（按住 `Shift` 时旁路回本地选区）；根据 `MOUSE_SHAPE` 动态切换 `MouseRegion.cursor`；处理 Windows TSF IME 组合态防重发。 |
| **跨回滚选区与 OSC 8 超链接** | 提供 `SelectionGesture`、`TrackedGridRef`、矩形块选区、以及 `ghostty_grid_ref_hyperlink_uri`。 | 鼠标单击/双击/三击/Alt+拖拽透传给 `SelectionGesture`；`Ctrl+悬停` 查询单元格超链接 URI 并绘制下划线与 Tooltip，点击调用系统浏览器打开（需校验安全协议白名单如 `http`/`https`）。 |
| **剪贴板（含 OSC 52）** | 解析 OSC 52 并触发 `CLIPBOARD_WRITE` / `CLIPBOARD_READ` 回调。 | Flutter `Clipboard.setData` / `Clipboard.getData` 桥接，并在配置层落实安全策略（例如默认允许写入、读取需弹窗或显式授权开关，防止恶意串口/远端窃取剪贴板）。 |
| **Kitty 图形协议渲染** | 解析协议、维护图像存储、计算每个 Placement 的像素位置、裁剪源矩形、Z 层级与动画帧。 | 若启用：通过 `ghostty_sys_set` 注册 PNG 解码器（可用 Dart/Flutter 侧或轻量化 C 解码器），将 RGBA 像素通过 `ui.decodeImageFromPixels` 缓存为 `ui.Image`，在 `RenderTerminalBox.paint` 中按 Z 层级（背景后 / 文本下 / 文本上）绘制 `canvas.drawImageRect`。 |

---

## 3. 嵌入式通信调试场景价值评估与分阶段路线建议

### 3.1 面向 CloveCOM 场景的功能价值分级

CloveCOM 的核心用户是**嵌入式开发工程师**（调试对象为 MCU 串口 Shell 如 RT-Thread FinSH/MSH、Zephyr Shell、ESP-IDF Console、MicroPython REPL、U-Boot、Linux 嵌入式开发板 SSH/串口控制台，以及工业网络设备）。并非所有桌面通用终端特性都具备同等价值：

| 优先级 | 能力项 | 对嵌入式通信调试的价值说明 |
| :---: | :--- | :--- |
| **P0（高价值·应优先补齐）** | 1. **`WRITE_PTY` 回调 + `SCROLLBACK_MAX_BYTES/LINES` + `RENDER_HOLD`（Mode 2026）**<br>2. **原生 `KeyEncoder`（`key/encoder.h`）**<br>3. **原生粘贴模式自动感知（查询 Mode 2004 或 `ghostty_terminal_paste`）**<br>4. **`build_info` / `ghostty_version()` 启动校验** | - **解决真实兼容性 Bug**：Linux/Zephyr/现代 CLI 启动时常发 `CSI 6n`（查光标）或 `CSI c`（查设备属性），无 `WRITE_PTY` 回包会导致程序卡顿超时；无 `KeyEncoder` 会导致 `vim`/`menuconfig`/方向键在应用模式下失灵；<br>- **稳定性保障**：显式限制 scrollback 内存上限，防止高速串口长时间跑日志导致原生内存无界增长；`RENDER_HOLD` 消除 TUI 刷新闪烁。 |
| **P1（高体验收益·推荐补齐）** | 1. **原生全回滚搜索（`search.h`）**<br>2. **原生选区与手势（`selection.h` + `TrackedGridRef` + 矩形块选区）**<br>3. **原生格式化导出（`formatter.h`：unwrap 复制、导出纯文本/带 ANSI 日志）**<br>4. **原生鼠标编码器（`mouse/encoder.h`）**<br>5. **动态配色/OSC 标题/响铃提示/细化下划线样式** | - 嵌入式日志动辄数千行，当前仅搜可见视口远远不够，接入 `GhosttySearch` 即可零自研获得全回滚增量搜索与自动跳转；<br>- 滚屏期间选区锚定、双击选词（选中寄存器地址/函数名）、`Alt+拖拽` 矩形块选区（复制对齐寄存器表）与 unwrap 换行复制是高频刚需；<br>- 接入 `MouseEncoder` 后，操作开发板上的 `htop`/`vim`/`tmux`/`menuconfig` 体验跃升。 |
| **P2（按需扩展·低成本锦上添花）** | 1. **OSC 8 超链接点击（`grid_ref_hyperlink_uri`）**<br>2. **OSC 52 剪贴板写入（安全可控）**<br>3. **焦点上报（`focus.h` Mode 1004）与浅/深色主题上报（`color_scheme.h` Mode 996）**<br>4. **OSC 133 语义提示符跳转（`SCROLL_VIEWPORT_DELTA_PROMPT` / `select_output`）**<br>5. **空闲回滚压缩（`terminal_compress`）与 `*_get_multi` 性能优化** | - 现代嵌入式 Linux 工具链（如 cargo/pytest/systemd 日志）越来越多输出 OSC 8 链接与 OSC 133 标记；<br>- `*_get_multi` 可将 `GhosttyTerminalEngine._readCurrentRow` 中每单元格 4~6 次 FFI 调用合并为 1 次，显著降低多会话高吞吐下的 FFI 开销。 |
| **暂不建议 / 无需引入** | 1. **完整版 `libghostty` 原生 GPU 渲染嵌入**<br>2. **Kitty Graphics Protocol 终端内嵌图片渲染**<br>3. **终端二进制快照持久化（`snapshot.h`）** | - 完整版 `libghostty` 尚无官方 Windows 稳定支持且与 Flutter/非 PTY 架构冲突；<br>- 串口与嵌入式控制台几乎不传输 Kitty 图形协议图片（带宽也不足以支撑高帧率传图），引入 PNG 解码与纹理缓存维护成本大于收益；<br>- CloveCOM 已有 `SessionHistory` 16MB 磁盘环形原始字节持久化，热区回放已足够。 |

### 3.2 分阶段实施建议

建议沿用现有 **`libghostty-vt 1.0.1` + `tool/ffigen.dart` + `RenderTerminal`** 架构，按以下三步演进，无需引入任何新的原生编译工具链：

1. **阶段一（协议正确性与稳定性加固，对应 P0）**：
   - 扩充 `tool/ffigen.dart` 白名单，引入 `key/encoder.h`、`key/event.h`、`modes.h`、`build_info.h` 及 `terminal.h` 关键选项；
   - 在 `GhosttyTerminalEngine` 中接入 `GHOSTTY_TERMINAL_OPT_WRITE_PTY`（经由 `TerminalSessionController` 回写至已连接的通信连接，串口传输任务独占时自动静默抑制）、`SCROLLBACK_MAX_BYTES`（如默认 16 MB）与 `RENDER_HOLD`；
   - 用 `GhosttyKeyEncoder` 替换 `TerminalSessionView._mapSpecialKey` 手写映射（保留 `Enter` 自定义行尾与 `Ctrl+C`/`Ctrl+V` 桌面快捷键治理）；
   - 通过查询终端 Mode 2004（或 `ghostty_terminal_paste`）自动适配对端括号粘贴状态，而非仅依赖手动菜单开关。
2. **阶段二（完整终端交互体验补齐，对应 P1）**：
   - 接入 `search.h` 替换 `searchViewport`，实现跨全部 scrollback 的增量查找、计数与自动滚动定位；
   - 接入 `selection.h` + `grid_ref_tracked.h` + `formatter.h`，支持双击选词、三击选行、矩形块选区、滚屏锚定、自动 unwrap 复制以及“导出终端为纯文本 / ANSI / HTML”；
   - 接入 `mouse/encoder.h` + `mouse/event.h`，支持在 `vim`/`htop`/`tmux` 中进行鼠标交互（`Shift` 强制本地选区）；
   - 在 `RenderTerminalBox` 中补齐动态调色板同步、波浪/双下划线与下划线颜色、以及可选响铃视觉闪烁提示。
3. **阶段三（高吞吐 FFI 优化与现代终端扩展，对应 P2）**：
   - 用 `ghostty_render_state_row_cells_get_multi` / `ghostty_cell_get_multi` 降低每单元格 FFI 往返次数；
   - 按需启用 OSC 8 超链接悬停打开、OSC 52 受控剪贴板写入、Mode 1004 焦点上报、Mode 996 主题上报与空闲回滚压缩。

---

## 参考一手来源索引

1. **Ghostty 与 `libghostty` / `libghostty-vt` 官方来源**：
   - Ghostty 官方网站与 `libghostty-vt` 文档：https://ghostty.org 、https://lib.ghostty.org/vt/ 、https://lib.ghostty.org/vt/installing.html
   - Mitchell Hashimoto 博客（`libghostty` 路线图与 `libghostty-vt 1.0` 发布公告，2026-11-06）：https://mitchellh.com
   - Ghostty 官方源码仓库（`include/ghostty.h`、`src/Surface.zig`、`src/termio/Exec.zig`、Windows 支持跟踪议题 #437 / #2563）：https://github.com/ghostty-org/ghostty
2. **本仓库引入的 `libghostty-vt 1.0.1` 一手头文件与打包文档**：
   - 版本与许可：`third_party/ghostty_vt/include/ghostty/vt/version.h`、`third_party/ghostty_vt/LICENSE`、`third_party/ghostty_vt/README.md`
   - 总入口与核心头文件：`third_party/ghostty_vt/include/ghostty/vt.h`、`vt/terminal.h`、`vt/render.h`、`vt/key/encoder.h`、`vt/mouse/encoder.h`、`vt/search.h`、`vt/selection.h`、`vt/formatter.h`、`vt/paste.h`、`vt/kitty_graphics.h`、`vt/snapshot.h`
3. **CloveCOM 仓库现有代码与设计文档**：
   - 领域与架构：`CONTEXT.md`、`GLOSSARY.md`、`docs/adr/0008-session-owned-communication.md`、`docs/research/session-terminal-and-debug-mode.md`、`docs/design/session-dual-mode.md`
   - 构建与 FFI 绑定：`pubspec.yaml`、`hook/build.dart`、`tool/ffigen.dart`
   - 终端引擎与 UI 实现：`lib/src/terminal/ghostty_terminal_engine.dart`、`lib/src/terminal/terminal_session_controller.dart`、`lib/widgets/terminal/render_terminal.dart`、`lib/widgets/terminal/terminal_session_view.dart`
4. **Flutter Windows 平台嵌入官方文档**：
   - Flutter Windows Embedder `TextureRegistrar` / GPU Surface（`kFlutterDesktopGpuSurfaceTypeD3d11Texture2D` / `kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle`）：https://api.flutter.dev / `windows/flutter/ephemeral/cpp_client_wrapper/include/flutter/texture_registrar.h`
