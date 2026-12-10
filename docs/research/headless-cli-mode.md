# CloveCOM 应用无头模式（应用 CLI）实现方案调研

> **调研日期**：2026-12-09  
> **一手资料来源**：CloveCOM 仓库源码与 ADR（0004/0006/0008/0009/0010/0011）、本地 Flutter Windows C++ 头文件（`flutter_engine.h` / `dart_project.h`）、[Dart 官方文档（`dart build` / `hooks` / Pub Workspaces / `dart:io`）](https://dart.dev/)、[Microsoft Learn Win32 文档](https://learn.microsoft.com/en-us/windows/win32/)、[Flutter 源码仓库](https://github.com/flutter/flutter)  
> **目标环境**：CloveCOM Windows 桌面应用（Dart `^3.14.0` / Flutter `>=3.50.1`，`hooks: 2.2.0`、`code_assets: 2.1.0`，强制 Impeller 渲染后端，NSIS / Portable / MSIX 分发）

---

## 摘要与核心结论

1. **CloveCOM 核心业务天然适合无头化**：经盘点 `lib/` 全部非展示层文件，核心领域算法（`lib/shared/binary/`、`lib/shared/checksum/`、`lib/shared/transport/`、`lib/shared/scripting/`）与 Lua 执行引擎（`lib/features/lua/application/lua_runtime.dart`）**零依赖 Flutter SDK**；`communication`、`lua`、`protocol_editor` 应用层仅 12 个文件因使用 `ChangeNotifier` / `ValueNotifier` / `VoidCallback` 而导入 `package:flutter/foundation.dart`，剥离成本极低。
2. **不建议采用单 Flutter 二进制双模式作为主方案**：虽然 Flutter Windows C++ 封装层提供了无窗口的 `flutter::FlutterEngine`（`flutter_engine.h#L22-L52`），但该路径仍须加载 Flutter 引擎与 Impeller 渲染管线（本仓库禁止回退 Skia），且 `clovecom.exe` 为 `IMAGE_SUBSYSTEM_WINDOWS_GUI` 子系统，在 CMD/PowerShell/CI 管道中通过 `AttachConsole` 存在提示符交错、退出码不同步、重定向句柄冲突等固有缺陷。
3. **推荐采用「方案 A 为主干 + 预留方案 C 演进（A → A+C）」**：
   - **主干（方案 A）**：利用 Dart Pub Workspaces（`resolution: workspace`）抽离纯 Dart 核心包（`packages/clovecom_core`）与独立 CUI 子系统 CLI 包（`packages/clovecom_cli`），通过 `dart build cli` 构建原生可执行文件并采用 **`bin/clovecom.exe` 目录隔离方案**分发（`<安装目录>/clovecom.exe` 为 GUI、`<安装目录>/bin/clovecom.exe` 为 CLI，仅将 `bin/` 作为可选勾选项写入用户 `PATH`），同时将 `native_serial_loop.cpp` 拆为独立共享 DLL，并复用现有 `lua/clovecom_lua_runner.exe`（兼容 `../lua/` 查找）与 `%APPDATA%\com.example\clovecom` 数据目录。
   - **后续扩展（+C）**：待基础无头 CLI 稳定后，按需在 GUI 侧增加本地 Named Pipe / Loopback RPC 服务端，通过 `--attach` 让 CLI 附着到运行中的 GUI 实例以共享独占串口或联动会话。

---

## 1. 代码库一手盘点

### 1.1 `lib/` 非 UI 核心模块对 Flutter SDK 的实际依赖

基于 ADR-0010 建立的功能边界（`lib/features/<feature>/{domain,application,presentation}`）与 ADR-0011 沉淀的无 UI 契约，对 `lib/` 下所有非 `presentation/`、非 `design_system/` 的 Dart 文件执行全量 `import` 扫描，结果如下：

| 目录（排除 `presentation/` 与 `design_system/`） | 含 Flutter/插件 import 文件数 / 总文件数 | 具体依赖项与耦合性质 |
| --- | --- | --- |
| `lib/shared/` | `2 / 22` | 仅 `platform/file_dialogs.dart#L1-L2`（`file_selector`、`cross_file`）和 `workbench/status_bar_service.dart#L1`（`material_ui`）。`shared/binary/`、`shared/checksum/`、`shared/transport/`、`shared/scripting/`、`shared/platform/configuration_file.dart`、`shared/platform/windows_async_wait.dart` **全部纯 Dart**。 |
| `lib/src/` | `0 / 3` | `third_party/windows_winsock.g.dart`、`ghostty_vt.g.dart` 等 FFI 绑定 **全部纯 Dart**。 |
| `lib/features/lua/` | `2 / 16` | 仅 `application/lua_script_store.dart#L5`、`application/lua_workspace_service.dart#L3` 为 `ChangeNotifier` 导入 `package:flutter/foundation.dart`。核心执行器 `application/lua_runtime.dart` **零依赖 Flutter**。 |
| `lib/features/protocol_editor/` | `1 / 13` | 仅 `application/protocol_library.dart#L5` 为 `ChangeNotifier`/`VoidCallback` 导入 `package:flutter/foundation.dart`。解析协议模型与流式编解码器 **零依赖 Flutter**。 |
| `lib/features/communication/` | `12 / 54` | 10 个文件仅因 `ChangeNotifier`/`ValueNotifier`/`VoidCallback` 导入 `package:flutter/foundation.dart`；2 个存储类导入 `path_provider`（均已预留目录注入参数）；`serial/serial_port_catalog.dart#L6` 仅热插拔监听导入 `package:flutter/services.dart`；`terminal/ghostty_key_mapper.dart#L1` 属终端按键映射，CLI 不需要。 |
| `lib/features/toolbox/` | `4 / 17` | 3 个 ViewModel（`bin_link_viewmodel.dart`、`crc_viewmodel.dart`、`hxe_viewmodel.dart`）与 `toolbox_file_pool.dart` 属 UI 状态层；BIN 拼接规划、Intel HEX 与 CRC 算法已沉淀至纯 Dart 的 `lib/shared/binary/` 与 `lib/shared/checksum/`。 |
| `lib/features/ch34x/` | `1 / 10` | 仅 `application/i2c_tool_viewmodel.dart#L12` 导入 `material_ui`；底层 `application/ch341_dll.dart#L68,L88` 为纯 Dart FFI（`DynamicLibrary.open('CH341DLLA64.dll')`）。 |

**关键耦合清单（精确到文件与行号）**：

1. **轻量观察者耦合（12 处，可机械替换）**：
   - `lib/features/communication/application/communication_runtime.dart#L18,L40,L352`
   - `lib/features/communication/application/communication_protocol_task.dart#L5,L73`
   - `lib/features/communication/application/communication_sessions.dart#L6,L331`
   - `lib/features/communication/application/connection_channel.dart#L4,L101`
   - `lib/features/communication/application/debug_session_controller.dart#L3,L30`
   - `lib/features/communication/application/quick_command_catalog.dart#L3,L146`
   - `lib/features/communication/application/quick_command_runner.dart#L4,L37`
   - `lib/features/communication/application/session_send_controller.dart#L4,L48`
   - `lib/features/lua/application/lua_script_store.dart#L5,L20`
   - `lib/features/lua/application/lua_workspace_service.dart#L3,L30`
   - `lib/features/protocol_editor/application/protocol_library.dart#L5,L44,L109`
   - `lib/features/toolbox/application/toolbox_file_pool.dart#L3,L80`
   > 上述文件均未调用任何 Widget/RenderObject/Engine API，仅复用 `ChangeNotifier`/`ValueNotifier`/`VoidCallback`。在纯 Dart 核心包中引入轻量 `Listenable` / `Stream` 或微内核可观察基类（GUI 侧再由薄适配器桥接至 Flutter `ChangeNotifier`），即可彻底解耦。
2. **串口热插拔通道耦合（1 处，CLI 可绕过）**：
   - `lib/features/communication/application/serial/serial_port_catalog.dart#L28-L41` 仅在 `watchChanges()` 中注册 `MethodChannel('clovecom/serial_ports')` 接收原生 `WM_DEVICECHANGE` 通知；而实际的接口扫描 `scan()` 调用 `Isolate.run(scanWin32SerialPorts)` 与 `Isolate.run(scanWin32SerialPortsFallback)`（`#L76-L80`），完全是纯 Dart Win32 FFI。
3. **路径解析插件耦合（4 处，均已预留注入缝）**：
   - `lib/main.dart#L71,L206`
   - `lib/features/communication/application/communication_configuration_store.dart#L3,L19`（支持注入 `directoryProvider`）
   - `lib/features/communication/application/quick_commands_store.dart#L4,L18,L23`（支持注入 `resolveFile`）
   - `lib/shared/design_system/theme/app_theme_controller.dart#L6,L58`（仅 GUI 主题，CLI 不需要）

### 1.2 原生代码、FFI、Code Assets 与 `windows/runner/` 现状

CloveCOM 当前存在 **4 类原生集成机制**，对无头 CLI 的影响各不相同：

| 原生组件 | 源码与构建位置 | 加载与分发机制 | 独立纯 Dart CLI 兼容性评估 |
| --- | --- | --- | --- |
| **Winsock & Ghostty VT（Dart Code Assets）** | `hook/build.dart#L1-L33`（`hooks: 2.2.0`、`code_assets: 2.1.0`） | `ws2_32.dll` 通过 `DynamicLoadingSystem` 声明系统 DLL；`third_party/ghostty_vt/bin/ghostty-vt.dll` 通过 `DynamicLoadingBundled` 随应用打包（`windows/CMakeLists.txt#L92-L95`）。 | **兼容，但须用 `dart build cli`**。若核心包仅依赖 `ws2_32.dll` 而不依赖终端 VT，可将 `ghostty-vt.dll` 保留在 GUI 侧，进一步减小 CLI 产物依赖。 |
| **Lua 5.4 原生工作进程** | `native/lua_runner/CMakeLists.txt#L1-L18`、`windows/CMakeLists.txt#L54,L112-L114` | CMake 将 `third_party/lua` 静态编入独立可执行文件 `clovecom_lua_runner.exe`，同 `host_sdk.lua` 安装至 `<安装目录>/lua/`。`lua_runtime.dart#L151-L183` 按 `File(Platform.resolvedExecutable).parent.path + '/lua/clovecom_lua_runner.exe'` 查找。 | **天然兼容，零改造复用**。只要 CLI 二进制位于 `<安装目录>`（与 `clovecom.exe` 同级），`LuaRuntime.paths` 即可直接定位同一份 `lua/clovecom_lua_runner.exe` 与 `host_sdk.lua`；同时支持传入显式 `executable` / `sdk` 覆盖。 |
| **Win32 串口核心驱动与高频发送循环** | 纯 Dart FFI：`win32_serial_driver.dart#L1-L120`；C++ 加速：`windows/runner/native_serial_loop.cpp` | 常规串口收发、超时、流控、调制解调器引脚全为纯 Dart `package:win32` + `package:ffi`。`native_serial_loop.dart#L29-L33` 通过 `DynamicLibrary.executable()` 探测 `CloveSerialLoopDrainShared`，仅用于 1ms–20ms 超高频精确周期发送加速。 | **自动优雅降级**。在独立 CLI 进程中 `providesSymbol('CloveSerialLoopDrainShared')` 返回 `false`，`NativeSerialLoop.available` 为 `false`，`Win32SerialDriver` 无缝使用纯 Dart FFI 路径。若未来 CLI 也需要 1–20ms 高频硬件定时发送，可将 `native_serial_loop.cpp` 编为独立 DLL 通过 `code_assets` 共享。 |
| **Win32 启动器、热插拔与更新通道** | `windows/runner/main.cpp`、`flutter_window.cpp`、`serial_ports.cpp`、`app_update.cpp` | `windows/runner/CMakeLists.txt#L9` 使用 `add_executable(${BINARY_NAME} WIN32 ...)`（GUI 子系统）；`main.cpp#L31` 强制 `project.set_impeller_switch(flutter::ImpellerSwitch::Enabled)`；`flutter_window.cpp#L29-L32` 注册串口热插拔与应用更新 MethodChannel。 | **仅属 GUI 宿主**。CLI 无需窗口、无需应用内更新弹窗，一次性扫描或轮询均不依赖 `HWND` 消息循环。 |

### 1.3 应用持久化目录现状与 CLI/GUI 共享问题

1. **当前目录定位机制**：
   - GUI 通过 `path_provider` 的 `getApplicationSupportDirectory()` 获取根目录（`lib/main.dart#L71`、`communication_configuration_store.dart#L19`、`quick_commands_store.dart#L23`）。
   - 根据 `path_provider_windows` 实现（调用 Win32 `SHGetKnownFolderPath(FOLDERID_RoamingAppData)` 并读取 EXE `VERSIONINFO` 资源中的 `CompanyName` 与 `ProductName`）以及 `windows/runner/Runner.rc#L92,L98`（`CompanyName = "com.example"`、`ProductName = "clovecom"`），当前实际持久化目录为：
     ```text
     %APPDATA%\com.example\clovecom\
     ├── communication_connections-v3.json   # 通信连接定义与会话布局
     ├── quick_commands.json                 # 快捷指令（version: 1）
     ├── protocols/
     │   └── library-v7.json                 # 解析协议库（version: 7，ADR-0011）
     └── scripts/
         ├── manifest.json                   # 统一 Lua 脚本清单（交互协议 + 通用脚本）
         └── <id>.lua                        # 独立 Lua 脚本源码
     ```
2. **CLI 与 GUI 共享同一份数据目录必须解决的 4 个问题**：
   - **纯 Dart 路径解析一致性**：独立 CLI 不引入 `path_provider`，需在 `clovecom_core` 中提供纯 Dart `AppDataDirectoryResolver`：通过 Win32 FFI 调用 `SHGetKnownFolderPath(FOLDERID_RoamingAppData)`（回退 `Platform.environment['APPDATA']`）并显式拼接 `com.example\clovecom`，保证与 GUI 指向完全一致的目录；同时支持 `--data-dir <path>` 与环境变量 `CLOVECOM_DATA_DIR` 覆盖（便于 CI、自动化测试与多工作区隔离）。
   - **跨进程并发写保护**：现有 `replaceConfigurationFile`（`lib/shared/platform/configuration_file.dart#L18-L33`）已实现“同目录临时文件 + 原子 `rename`”，避免了写入中断导致 JSON 损坏，但**缺少跨进程互斥锁**。当 CLI 与 GUI 同时写入 `manifest.json` 或 `library-v7.json` 时，会发生“后写覆盖先写（Last-Write-Wins）”。建议引入基于锁文件（或 Windows Named Mutex）的轻量跨进程写锁，并在写入前校验文件修改时间/摘要。
   - **运行中 GUI 的内存缓存同步**：GUI 启动时将 `LuaScriptStore`、`ProtocolLibrary`、`CommunicationRuntime` 加载至内存。若 CLI 在后台增删改了脚本或协议，运行中的 GUI 不会自动感知。短期可在 CLI 写操作完成后提示“如 GUI 正在运行请重新加载”，中期结合方案 C 或 `Directory.watch` 实现变更热重载。
   - **串口物理资源的 OS 级独占**：`Win32SerialDriver.open`（`win32_serial_driver.dart#L43-L51`）以 `FILE_SHARE_MODE(0)` 独占打开 `\\.\COMx`。`PhysicalResourceLock` 仅仲裁单进程内的连接；若 GUI 已打开 `COM3`，独立 CLI 打开 `COM3` 将收到 Win32 `ERROR_ACCESS_DENIED (5)`。CLI 必须将该错误映射为清晰的领域语义提示（如“通信接口 COM3 已被其他进程（可能为正在运行的 CloveCOM 窗口）占用”）并返回明确的非零退出码。

---

## 2. 一手外部权威资料核验

### 2.1 Dart CLI 编译与原生资产（`dart build cli` vs `dart compile exe`）

- **官方规范**：
  - [Dart 官方文档：`dart compile`](https://dart.dev/tools/dart-compile)：`dart compile exe` 将单个 Dart 入口编译为独立原生可执行文件，但**不执行 build hooks**；当包或其传递依赖包含 `hook/build.dart` 或 `code_assets` 时，`dart compile exe` 与 `dart compile aot-snapshot` 会报错失败。
  - [Dart 官方文档：`dart build` 与 Build Hooks](https://dart.dev/tools/hooks) / [`code_assets`](https://pub.dev/packages/code_assets)：`dart build cli` 专为包含 build hooks / 原生代码资产（`code_assets`）的 CLI 应用设计，会自动执行项目及依赖的 `hook/build.dart`，输出包含 `bundle/bin/<executable>` 与 `bundle/lib/<native_libs>` 的完整分发目录（默认位于 `build/cli/_/`，支持 `-o` 指定输出目录与 `-t` 指定入口）。
- **对 CloveCOM 的直接含义**：
  - CloveCOM 当前使用 Dart `^3.14.0`、`hooks: 2.2.0`、`code_assets: 2.1.0`（`pubspec.yaml#L22,L73-L74`）并在 `hook/build.dart` 中注册了 `ws2_32.dll` 与 `ghostty-vt.dll`。
  - 因此，独立 CLI **必须采用 `dart build cli` 构建**（而非 `dart compile exe`）；若仅将 `ws2_32.dll`（`DynamicLoadingSystem`）放入核心包 hook，而将 `ghostty-vt.dll` 留在 GUI 包，则 CLI 构建产物无需携带 `ghostty-vt.dll`，目录极其精简。

### 2.2 Dart Pub Workspaces（同仓共享核心包）

- **官方规范**：[Dart 官方文档：Pub Workspaces](https://dart.dev/tools/pub/workspaces)
  - 自 Dart 3.6 / Flutter 3.27 起原生支持，要求所有参与包声明 `sdk: ^3.6.0` 以上（CloveCOM 当前为 `^3.14.0`，完全满足）。
  - 仓库根目录 `pubspec.yaml` 通过 `workspace:` 列表声明子包路径，各成员包在 `environment:` 下声明 `resolution: workspace`。
  - 全工作区共享**单一 `pubspec.lock`**（与现有 `package.ps1#L31-L49` 的 `--enforce-lockfile` 离线校验流无缝兼容）和**单一 Dart Analyzer 上下文**，避免 Flutter GUI 与纯 Dart CLI 之间出现 `win32`、`ffi`、`path`、`crypto` 等共享依赖的版本漂移。
  - **关键约束**：Flutter 依赖（`flutter: sdk: flutter`、`path_provider`、`window_manager` 等）必须隔离在 GUI 包的 `pubspec.yaml` 中，**不得**进入纯 Dart 核心包或 CLI 包，否则 `dart build cli` 会因无法解析 Flutter SDK 而失败。

### 2.3 Windows 子系统（GUI vs CUI）、`AttachConsole` 与 `.com`+`.exe` 模式

- **PE 子系统差异**：根据 [Microsoft Learn：`/SUBSYSTEM` 链接器选项](https://learn.microsoft.com/en-us/cpp/build/reference/subsystem-specify-subsystem) 与 [PE Format (`IMAGE_SUBSYSTEM_*`)](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format#windows-subsystem)：
  - `clovecom.exe` 使用 `add_executable(... WIN32)`（`windows/runner/CMakeLists.txt#L9`），编译为 `IMAGE_SUBSYSTEM_WINDOWS_GUI`。Windows 不会为其分配控制台；从资源管理器双击时不会闪现黑窗。
  - 控制台程序编译为 `IMAGE_SUBSYSTEM_WINDOWS_CUI`（`dart build cli` 默认产出），由 CMD/PowerShell/CI 同步等待执行完毕，原生继承标准句柄（`stdin`/`stdout`/`stderr`）与管道重定向，并可靠返回退出码。
- **`AttachConsole(ATTACH_PARENT_PROCESS)` 的固有缺陷**：根据 [Microsoft Learn：`AttachConsole`](https://learn.microsoft.com/en-us/windows/console/attachconsole) 与社区长期验证的 Win32 行为：
  1. **Shell 不等待退出**：CMD（以及部分非重定向调用场景）启动 GUI 子系统程序后会**立即返回并打印下一个提示符**，导致程序输出与命令提示符交错，且脚本/CI 无法同步获取真实退出码（`%ERRORLEVEL%`）。
  2. **管道与重定向失效**：当调用方执行 `clovecom ... > out.json`、`clovecom ... | jq` 或由 AI Agent / CI 通过匿名管道捕获 `stdout`/`stderr` 时，父进程可能根本没有关联控制台（`AttachConsole` 返回 `FALSE`）；即便成功，用 `freopen("CONOUT$", ...)` 也会绕过重定向管道直接写到终端屏幕，彻底破坏机器可读输出。
- **`.com` + `.exe` 双子系统模式**：根据 [Microsoft Learn：`devenv` 命令行参考](https://learn.microsoft.com/en-us/visualstudio/ide/reference/devenv-command-line-switches)：
  - Windows 的 `PATHEXT` 环境变量默认将 `.COM` 排在 `.EXE` 之前。Visual Studio 在同目录放置 `devenv.com`（实为 PE 格式的 CUI 子系统可执行文件）与 `devenv.exe`（GUI 子系统）：用户在命令行输入 `devenv` 时优先命中 `devenv.com`，从而获得同步等待、标准流管道和退出码；双击快捷方式则直接指向 `devenv.exe`。
  - **启示**：若 CloveCOM 需要用户直接敲 `clovecom <subcommand>` 而非单独记 `clovecom-cli <subcommand>`，可以将独立构建的纯 Dart CLI 命名为 `clovecom.com`（或安装 `clovecom-cli.exe` 并提供别名/shim）；当无参运行 `clovecom` 时，直接拉起同目录 `clovecom.exe` 并立刻退出，有参时则直接在当前纯 Dart CUI 进程内完成无头执行，**既保留统一命令心智，又避免双进程 I/O 转发开销**。

### 2.4 Flutter Desktop 无头运行可行性与 Impeller 规则

- **本地一手源码核验**：查阅本机 Flutter SDK 头文件 `windows/flutter/ephemeral/cpp_client_wrapper/include/flutter/flutter_engine.h#L22-L60` 与 `dart_project.h#L50-L90`：
  - `flutter::FlutterEngine` 注释明确说明：*"For now it is only used in the rare case where you need a headless Flutter engine."*（`flutter_engine.h#L26-L27`）。它确实允许在不创建 `FlutterViewController` / Win32 `HWND` 窗口的情况下调用 `engine.Run("cliMain")`，并通过宿主的 `ProcessMessages()` 循环驱动 Dart Isolate。
  - 同时，Flutter 引擎源码 `flutter_windows_engine.h` 也指出未绑定 `FlutterView` 时引擎以无头模式运行（[flutter/flutter](https://github.com/flutter/flutter)）。
- **为什么在 CloveCOM 中不适合作为 CLI 主方案**：
  1. **与强制 Impeller 规则及无 GPU 环境存在张力**：本仓库 `AGENTS.md` 硬性规定「Flutter 构建、运行和性能验收统一使用 Impeller 渲染后端。Windows 启动器须显式启用 Impeller，禁止切换或回退到 Skia」（`windows/runner/main.cpp#L31`）。即便不创建窗口，启动 `flutter::FlutterEngine` 仍会加载 `flutter_windows.dll`（含图形后端初始化路径）、`icudtl.dat` 与 `app.so`。在无显卡/无图形会话的 Windows CI runner、远程 SSH/WinRM 会话中，Impeller 初始化存在不确定性与失败风险，且绝不允许通过禁用 Impeller 来规避。
  2. **冷启动与内存开销**：CLI 工具（尤其是被 CI 脚本或 AI Agent 高频调用的 `interface scan`、`bin link`、`crc`、`lua run`）期望 10–50ms 级冷启动与极低内存占用；启动完整 Flutter 引擎与插件注册表需要数百毫秒且常驻数十 MB 内存。
  3. **插件假设 `HWND` 存在**：现有 `RegisterPlugins` 会初始化 `window_manager`、`desktop_drop`、`file_selector_windows` 等桌面插件，无头模式必须维护一套独立的精简插件注册分支。
  4. **对比纯 Dart CLI**：独立纯 Dart CLI **根本不加载 Flutter 引擎**，不涉及任何图形渲染后端，100% 遵守仓库的 Impeller 规则，且在任意 Windows 终端、SSH、CI 容器中均稳定运行。

### 2.5 Dart CLI 工程实践

- **命令解析**：采用官方 `package:args`（`CommandRunner<int>` + `Command<int>`），使用 `results.flag()` / `results.option()` / `results.multiOption()` 类型安全读取参数，并将 `bin/` 保持为极薄入口，全部命令实现放入 `lib/src/` 以支持毫秒级内存单元测试。
- **退出码规范**：采用 POSIX `/usr/include/sysexits.h`（推荐 `package:io` 的 `ExitCode`）：`0` 成功、`64` 参数用法错误（`EX_USAGE`）、`65` 输入数据/格式错误（`EX_DATAERR`）、`70` 内部错误（`EX_SOFTWARE`）、`78` 配置/环境缺失（`EX_CONFIG`）；并可扩展业务退出码（如串口被占用、协议校验失败、超时）。避免在常规路径直接调用 `dart:io` 的 `exit()`，而是设置 `exitCode` 让 `main()` 自然返回以确保 `stdout`/`stderr` 刷盘与资源释放。
- **流与输出约定**：业务结果与 `--json` 严格写入 `stdout`，错误、警告、进度日志和参数错误用法提示严格写入 `stderr`；仅在 `stdout.hasTerminal && stdout.supportsAnsiEscapes && !Platform.environment.containsKey('NO_COLOR')` 时输出 ANSI 颜色。
- **Windows 信号处理**：根据 [Dart API 文档：`ProcessSignal`](https://api.dart.dev/stable/dart-io/ProcessSignal-class.html)，Windows **仅支持 `ProcessSignal.sigint`**（Ctrl+C），调用 `ProcessSignal.sigterm.watch()` 会抛出 `UnsupportedError`，必须使用 `if (!Platform.isWindows)` 守卫；捕获 `SIGINT` 时须优雅关闭串口句柄、停止 `clovecom_lua_runner.exe` 子进程并释放协议租约。

---

## 3. 候选架构方案对比与推荐

### 3.1 三种候选方案系统对比

| 维度 | 方案 A：Pub Workspace 抽离纯 Dart 核心包 + 独立 CUI CLI（`dart build cli`） | 方案 B：单 Flutter 二进制双模式（`FlutterEngine` 无头 + `AttachConsole` 或伴生 `.com`） | 方案 C：本地 IPC / Daemon 控制模式（CLI 通过 Named Pipe / Loopback RPC 控制 GUI 或后台服务） |
| --- | --- | --- | --- |
| **架构形态** | 同仓多包：`packages/clovecom_core`（纯 Dart）+ `packages/clovecom_cli`（CUI）+ 根 Flutter GUI；共享 `lua_runner` 与数据目录。 | 复用 `clovecom.exe`（或额外加 `clovecom.com` CUI 转发器），C++ 解析参数后走无窗口 `FlutterEngine::Run("cliMain")`。 | CLI 作为轻量客户端，发现并连接运行中的 GUI（或按需拉起无头核心 Daemon）转发命令。 |
| **Windows 控制台 / 管道 / 退出码** | **原生完美**：标准 CUI 子系统，CMD/PowerShell/CI 同步等待，管道重定向与退出码 100% 可靠。 | 若仅靠 `AttachConsole` 则**存在致命缺陷**；必须额外编写 C++ `.com` 转发器并代理双向管道，工程复杂度高。 | **原生完美**（CLI 客户端为标准 CUI 子系统）。 |
| **冷启动速度与资源占用** | **极快（~20–50ms）**，内存占用极低，适合高频脚本与 AI Agent 调用。 | 较慢（数百毫秒，需加载 `flutter_windows.dll` + `icudtl.dat` + `app.so`）。 | 若 GUI 已运行则极快；冷启动时仍需拉起后台进程（若拉起无头纯 Dart 服务，本质依赖方案 A 的纯 Dart 核心）。 |
| **无 GPU / CI / SSH 环境兼容性** | **100% 兼容**，完全不触发 Flutter/Impeller 初始化。 | **存在风险**，须初始化带 Impeller 的 Flutter 引擎且禁止回退 Skia。 | 若仅依赖运行中 GUI，则**无法在无桌面 CI 环境中独立使用**；必须配合方案 A 才能真正无头。 |
| **串口独占与运行中 GUI 协同** | 独立运行，与 GUI 各自通过 OS 独占串口；GUI 已占用时 CLI 明确报错提示。 | 与方案 A 相同（独立进程仍受 OS 串口独占限制）。 | **核心优势**：可直接复用 GUI 已打开的通信连接，在 GUI 会话视图中同步观察 CLI 触发的收发数据。 |
| **原生资产复用（Win32 FFI / Lua）** | 100% 复用 Win32 串口 FFI 与 `lua/clovecom_lua_runner.exe`；`native_serial_loop` 自动降级（需要时可拆 DLL）。 | 自动复用全部 C++ 代码（含 `native_serial_loop`）。 | 复用被控端（GUI 或核心 Daemon）的原生资产。 |
| **安装包体积增量** | 约 +6–10 MB（纯 Dart AOT CLI 可执行文件，经 NSIS LZMA 压缩后约 +2–3 MB）。 | 几乎 0 增量（加 `.com` 转发器约 +0.1 MB）。 | 轻量 CLI 客户端约 +5–8 MB（若基于 Dart）或更小。 |
| **代码重构成本** | **中等偏低**：仅需剥离 12 个文件的 `ChangeNotifier` 依赖与 2 处 `path_provider` 默认值，符合长期架构演进。 | 低（无需拆分包），但 C++ `windows/runner/` 维护负担重，且会固化核心层对 Flutter 的耦合。 | 高（需设计 RPC 协议、认证/权限隔离、生命周期管理、GUI 侧路由与流式推送）。 |

### 3.2 推荐方案与选型依据：方案 A 为主干，预留 A + C 演进路线

**明确推荐：优先落地「方案 A（Pub Workspace 纯 Dart 核心包 + 独立 CUI CLI）」，并在后续按需演进为「A + C 混合模式」。**

选型依据紧密结合 CloveCOM 的工程与领域特征：

1. **完美契合 CI / 自动化测试 / AI Agent 场景**：嵌入式研发中，CLI 的最高频价值是固件构建后自动执行 `BIN 拼接规划`、计算校验和、跑 `通用脚本`、对硬件测试架执行 `交互协议` 烧录/验收，以及供 AI Agent 通过终端工具调用并解析 `--json` 输出。这要求 100% 可靠的 `stdout`/`stderr` 分离、退出码同步和无 GPU CI 兼容性——只有独立 CUI 子系统的纯 Dart CLI（方案 A）能彻底满足。
2. **顺应 CloveCOM 既有代码演进方向**：ADR-0010 与 ADR-0011 已经将核心算法（`shared/binary`、`shared/checksum`）和无 UI 契约（`CommGateway`、`LuaScriptStoreContract`）抽离得非常干净，剩余 12 处 `ChangeNotifier` 耦合是纯机械解耦。借机建立 Pub Workspace，既能产出 CLI，还能在编译期强制守住“核心领域/应用层零依赖 Flutter UI”的架构红线，并大幅加速核心单元测试（纯 `dart test` 无需起 Flutter 测试引擎）。
3. **原生资产与分发成本可控**：`clovecom_lua_runner.exe` 本就是独立 C 可执行文件，`Win32SerialDriver` 本就是纯 Dart FFI；将 `native_serial_loop.cpp` 抽离为独立 DLL 并经 `code_assets` 共享后，GUI 与 CLI 均可获得 1–20ms 高频周期发送加速。安装布局采用 **`bin/clovecom.exe` 目录隔离**（`$LOCALAPPDATA\Programs\CloveCOM\clovecom.exe` 为 GUI、`$LOCALAPPDATA\Programs\CloveCOM\bin\clovecom.exe` 为 CUI CLI，见 `scripts/packaging/setup.nsi#L33`），`LuaRuntime.paths` 兼容探测同级 `lua/` 与上级 `../lua/`；NSIS 安装器提供可选勾选项，勾选后仅将 `<安装目录>\bin` 写入当前用户 `PATH`，全 Shell 统一敲 `clovecom <subcommand>` 且零冲突。
4. **为什么将方案 C 留作第二阶段扩展**：方案 C 解决的是“CLI 与已打开 GUI 共享同一物理串口/实时联动会话”的进阶体验，但无法替代独立无头执行（CI 无 GUI 进程）。先通过方案 A 把纯 Dart 核心与无头命令体系建好，再在 GUI 侧暴露本地 IPC 端点并给 CLI 增加 `--attach` 开关，两条路线完全正交、无返工。

### 3.3 与既有 ADR 的兼容性与冲突检查

| 既有 ADR | 状态 | 与推荐方案（A → A+C）的兼容性及注意事项 |
| --- | --- | --- |
| **ADR-0004**（统一传输抽象与自研管理层） | 已接受（部分被 0006/0008 取代） | **完全兼容**。串口与 TCP/UDP 传输均基于 `dart:io` 与纯 Dart FFI 实现 `CommunicationTransport` 缝，可直接迁入 `clovecom_core`。 |
| **ADR-0006**（应用级通信管理） | 已被 ADR-0008 取代 | 无冲突，不以旧决定为约束。 |
| **ADR-0008**（通信会话直接管理连接） | 已接受 | **兼容，需明确边界**。ADR-0008 约定 GUI 内“一条通信连接对应一个会话”；无头 CLI 中无需维护标签/会话组 UI 布局，只需复用底层 `CommunicationRuntime` / `CommGateway` 执行临时连接（`openEphemeral`）或按已保存连接名称打开连接，且不覆盖 GUI 的会话布局字段。 |
| **ADR-0009**（协议库作为全应用唯一协议来源） | 已接受 | **完全兼容**。CLI 通过 `clovecom_core` 中的 `ProtocolLibrary` 读取同一份 `protocols/library-v7.json` 与 `scripts/`，严格遵守协议租约与 `validatedDigest` 校验缓存规则，不另起炉灶。 |
| **ADR-0010**（按功能组织代码和公开入口） | 已接受 | **局部范围扩展（需新增 ADR 补充）**。ADR-0010 将代码边界定在单包 `lib/features/<feature>/` 与 `lib/shared/` 下；引入 Pub Workspace 后，纯 Dart 领域/应用代码将上移至 `packages/clovecom_core/`，GUI 侧 `lib/features/` 保留展示层与轻量 Flutter 状态适配，同时同步更新依赖回归检查脚本覆盖跨包边界。 |
| **ADR-0011**（Lua 工作页、统一脚本存储与跨页无 UI 契约） | 已接受 | **高度契合，直接受益**。ADR-0011 沉淀的 `LuaScriptStore`、`CommGateway`、`lib/shared/binary/` 与 `clovecom_lua_runner --run-general` 正是 CLI 复用的核心底座。 |

---

## 4. CloveCOM CLI 命令设计与交互规范草案

命令命名严格遵循 `GLOSSARY.md` 与 `CONTEXT.md` 的领域概念，采用 `<binary> <domain> <action> [options]` 层次结构。可执行文件部署于 `<安装目录>/bin/clovecom.exe`（仅将 `bin/` 目录可选加入用户 `PATH`），用户在 CMD、PowerShell、Git Bash、WSL 等任意终端均统一输入 `clovecom <subcommand>`：

### 4.1 命令树草案

```text
clovecom [全局选项] <command> [子命令选项]

全局选项：
  --data-dir <path>      覆盖应用数据目录（默认读取 CLOVECOM_DATA_DIR，否则 %APPDATA%\com.example\clovecom）
  --json                 以结构化 JSON（单对象或 NDJSON 事件流）输出至 stdout
  --quiet / -q           静默非必要日志（stderr）
  --verbose / -v         输出调试诊断与压缩堆栈至 stderr
  --version              打印版本号（与 pubspec.yaml 单源同步）
  --help / -h            打印帮助信息

1. interface（通信接口与接口扫描）
   ├── interface scan [--kind serial|network|all]     # 执行接口扫描，列出本地可用串口与网卡（本地IP）

2. comm（通信连接与定向收发）
   ├── comm list                                      # 列出已保存的通信连接配置
   ├── comm send <target> (--hex <bytes> | --text <str> | --file <path>) [连接参数]
   │                                                  # 打开临时或已保存通信连接发送数据，可选等待应答 (--wait-ms / --expect-hex)
   └── comm watch <target> [--protocol <id|name>] [--format hex|text|decoded] [--duration <ms>]
                                                      # 持续监听通信接口原始数据，或挂接解析协议执行实时断帧解码（Ctrl+C 优雅退出）

3. protocol（协议库：解析协议与交互协议）
   ├── protocol list [--type parser|interaction|all]  # 列出协议库中已保存的解析协议与交互协议快照
   ├── protocol validate <id|name|file>               # 校验交互协议 Lua 语法与 protocol-config 契约
   ├── protocol decode <id|name> (--hex <bytes> | --file <path>)
   │                                                  # 使用解析协议对原始字节流执行离线断帧解码
   ├── protocol encode <id|name> --fields <json|@file>
   │                                                  # 按解析协议结构构帧输出十六进制或二进制文件
   └── protocol run <id|name> --target <COMx|conn-name|tcp://...> [--input <file>] [--output <file>] [--param k=v]
                                                      # 在指定通信连接上执行交互协议任务（如内置 YMODEM 收发、原始二进制发送、固件升级）

4. lua（通用脚本）
   ├── lua list                                       # 列出统一脚本存储中的通用脚本
   ├── lua validate <id|name|file>                    # 校验通用脚本语法
   └── lua run <id|name|file> [--arg <val>...] [--allow-comm] [--timeout <ms>]
                                                      # 通过 clovecom_lua_runner --run-general 运行通用脚本并实时流式输出日志

5. bin（二进制处理、BIN 拼接规划与校验）
   ├── bin link --config <plan.json> -o <out.bin> [--check-only]
   │                                                  # 执行 BIN 拼接规划（地址冲突检测、对齐填充）并导出合并 BIN
   ├── bin hex2bin <in.hex> -o <out.bin> [--fill <0xFF>]
   ├── bin bin2hex <in.bin> -o <out.hex> [--base-addr <0x08000000>]
   └── bin crc (--algo <name> | --width ... --poly ...) (--file <path> | --hex <bytes>)
                                                      # 复用 shared/checksum 执行 CRC 校验计算
```

### 4.2 输出契约与退出码约定

- **人类模式（默认）**：表格/简洁文本输出到 `stdout`，进度与诊断写到 `stderr`；自动检测 `stdout.hasTerminal`、`stdout.supportsAnsiEscapes` 与 `NO_COLOR`。
- **机器模式（`--json`）**：
  - 一次性命令（`interface scan`、`protocol decode`、`bin crc`）输出单个合法 JSON 对象至 `stdout`。
  - 流式/长时命令（`comm watch`、`protocol run`、`lua run`）输出 **NDJSON（每行一条 JSON 事件）**，包含事件类型（`rx`、`decoded`、`progress`、`log`、`result`、`error`）与时间戳，便于 CI 日志收集与 AI Agent 流式解析。
- **统一退出码**：
  - `0`：成功（`ExitCode.success`）
  - `64`：命令行参数或子命令用法错误（`EX_USAGE`）
  - `65`：输入数据格式错误、解析协议断帧/校验失败、BIN 拼接规划地址冲突（`EX_DATAERR`）
  - `70`：内部软件异常（`EX_SOFTWARE`）
  - `74`：I/O 或通信接口错误（如串口被其他进程占用、打开失败、读写超时，对应 `EX_IOERR`）
  - `78`：环境/配置缺失（如缺少 `clovecom_lua_runner.exe` 或数据目录配置版本不兼容，对应 `EX_CONFIG`）
  - `130`：用户通过 `SIGINT`（Ctrl+C）取消

---

## 5. 分阶段实施路线图

建议按 4 个可独立验收的阶段渐进落地，避免一次性大重构影响 GUI 正常迭代：

### 阶段 0：架构决策与依赖解耦准备（1–2 天）
- 撰写新 ADR（记录引入 Pub Workspaces、纯 Dart 核心包边界及对 ADR-0010 的补充）。
- 在现有仓库内先将 12 个非 UI 应用层文件的 `ChangeNotifier`/`ValueNotifier` 替换为纯 Dart 可观察抽象（GUI 侧提供轻量 `ChangeNotifier` 桥接），并引入纯 Dart `AppDataDirectoryResolver`。
- 验证所有现有 `flutter test` 与 `flutter build windows --release` 全绿，零行为回归。

### 阶段 1：建立 Pub Workspace 与 `packages/clovecom_core`（2–3 天）
- 根 `pubspec.yaml` 启用 `workspace:`，创建 `packages/clovecom_core`（声明 `resolution: workspace`），将 `shared/binary`、`shared/checksum`、`shared/transport`、`shared/scripting`、串口/网络传输、`LuaRuntime`、`LuaScriptStore`、`ProtocolLibrary`、`CommunicationRuntime` 迁入其中。
- 原生资产归属拆分：
  - 将 `ws2_32.dll` 的 `hook/build.dart` 归属至 `clovecom_core`；
  - 将 `windows/runner/native_serial_loop.cpp` 抽离为独立原生 DLL（如 `clovecom_serial_loop.dll`），通过 `clovecom_core` 的 `code_assets` 构建钩子同时供给 GUI 与 CLI，确保 CLI 同样具备 1–20ms 高精度周期发送能力；
  - `ghostty-vt.dll` 保留在 GUI 侧 hook。
- `LuaRuntime.paths` 扩展兼容查找 `<exeDir>/lua/` 与 `<exeDir>/../lua/`，以适配 `bin/clovecom.exe` 目录隔离布局。
- 更新依赖边界回归检查测试，增加纯 `dart test` 覆盖核心包。

### 阶段 2：实现 `packages/clovecom_cli` 并接入打包分发（3–5 天）
- 创建 `packages/clovecom_cli`（依赖 `clovecom_core`、`args`、`io`、`stack_trace`），按薄 `bin/` + 可测 `lib/src/` 结构一次性交付包含**离线工具链与在线硬件交互**的完整 MVP 命令集：`interface scan`、`comm list/send/watch`、`protocol list/validate/decode/encode/run`、`lua list/validate/run`、`bin link/crc/hex2bin/bin2hex`。
- 实现跨进程写锁（保护 `manifest.json` / `library-v7.json` / `communication_connections-v3.json` 并发写入）与 `SIGINT` 优雅清理。
- 验证 `dart build cli` 构建产出，接入 `package.ps1`、`scripts/packaging/copy-clean-payload.ps1`、`setup.nsi`、`portable.nsi`：
  - 产出 `<安装目录>/bin/clovecom.exe`（及随附 `code_assets` 共享 DLL），与根目录 `<安装目录>/clovecom.exe`（GUI）物理隔离；
  - `setup.nsi` 新增可选勾选项，勾选后仅将 `<安装目录>\bin` 写入当前用户 `PATH`（卸载时同步清理）。
- 补充 `test_process` 端到端集成测试，验证 `--json`/NDJSON 输出、管道重定向、退出码与高频串口发送路径。

### 阶段 3（可选演进）：本地 IPC 附着运行中 GUI（A + C 混合模式）
- 当明确出现“CLI 复用 GUI 已打开串口”或“CLI 触发 GUI 会话刷新”需求时，在 GUI 侧增加基于当前用户权限隔离的本地 Named Pipe / Loopback JSON-RPC 服务端。
- CLI 增加 `--attach` 选项：发现同数据目录的活跃 GUI 实例后将 `comm` / `protocol run` 请求委派给 GUI 的 `CommGateway` 执行，实时流式回传结果并在 GUI 会话视图中可见。

---

## 6. 已确认决策点

以下 4 项产品与工程决策已于 2026-12-09 确认，作为后续 ADR 撰写与分阶段实施的基线约束：

1. **CLI 可执行文件命名与调用形态**：采用 **`bin/clovecom.exe` 目录隔离 + 仅将 `bin/` 加入 `PATH`** 方案。
   - `<安装目录>/clovecom.exe`：Flutter GUI（桌面/开始菜单快捷方式指向此处，不加入 `PATH`）；
   - `<安装目录>/bin/clovecom.exe`：独立纯 Dart CUI CLI（仅把 `bin/` 写入 `PATH`，全 Shell 统一敲 `clovecom <subcommand>`；`LuaRuntime` 查找 `lua/` 时兼容 `../lua/`）。
2. **安装包 PATH 行为**：NSIS 安装器设为**可选勾选项**（用户勾选时将 `<安装目录>\bin` 写入当前用户 `PATH`，卸载时同步清理）。
3. **MVP 首批命令范围**：**同步包含在线硬件交互**，一次性覆盖离线工具链（`bin`、`lua`、`protocol decode/encode`）与在线硬件交互（`interface scan`、`comm`、`protocol run`）。
4. **高频串口周期发送（1–20ms）**：**需要**。在阶段 1 将 `windows/runner/native_serial_loop.cpp` 抽离为独立原生 DLL，通过 `clovecom_core` 的 `code_assets` 构建钩子同时供 GUI 与 CLI 共享。
