# 应用无头模式（CLI）、Pub Workspace 与纯 Dart 核心包

状态为已接受，补充 [ADR-0010](0010-feature-directory-boundaries.md)，兼容 [ADR-0004](0004-bytetransport-abstraction-selfowned-manager.md)、[ADR-0008](0008-session-owned-communication.md)、[ADR-0009](0009-protocol-library-unified-source.md) 和 [ADR-0011](0011-lua-workspace-and-unified-script-store.md)。

## 背景

CloveCOM 面向嵌入式开发提供接口通信、协议库（解析协议与交互协议）、通用脚本（Lua 5.4）与二进制文件处理（BIN 拼接规划、Intel HEX、CRC）能力。在 CI/CD 固件构建、硬件自动化测试架与 AI Agent 终端调用场景下，需要无需图形界面、具备原生 Windows 控制台子系统（CUI）同步等待、标准流重定向与可靠退出码的无头 CLI 模式；同时本仓库强制 Flutter GUI 使用 Impeller 渲染后端、禁止回退 Skia，不宜在无 GPU 的 CI 环境中拉起 Flutter 引擎。

## 关键决定

1. **Dart Pub Workspace 三包结构**：
   - 根包 `clovecom` 启用 `workspace:`，保留 Flutter Windows GUI 展示层、桌面窗口管理、设计系统与终端图形原生库（`ghostty-vt.dll`）。
   - 新增纯 Dart 核心包 `packages/clovecom_core`（`resolution: workspace`），严格禁止导入 `package:flutter/` 及任何 Flutter 插件或根 GUI 包。承载跨端复用的领域模型、二进制/校验算法、串口与 TCP/UDP 传输、接口扫描、通信网关与运行时、协议库、统一脚本存储、Lua 运行时以及纯 Dart 平台基础原语（观察者、数据目录解析、跨进程文件锁）。
   - 新增纯 Dart CLI 包 `packages/clovecom_cli`（`resolution: workspace`），作为独立 Windows CUI 子系统可执行文件，采用薄 `bin/clovecom.dart` 入口与可测 `lib/src/` 命令实现，提供 `interface`、`comm`、`protocol`、`lua`、`bin` 全量无头命令，支持 `--json`/NDJSON 结构化输出、POSIX 退出码与 `SIGINT` 优雅退出。
   - 依赖回归检查（`test/architecture/feature_dependencies_test.dart`）同步扩展至工作区全部包，强制守住纯 Dart 核心包与 CLI 包零 Flutter 依赖的架构红线。

2. **共享原生资产拆分**：
   - `ws2_32.dll` 系统绑定与高精度串口周期发送循环（原 `windows/runner/native_serial_loop.cpp` 抽离为独立原生 DLL `clovecom_serial_loop`）归属 `packages/clovecom_core/hook/build.dart`（通过 `code_assets` 与 `native_toolchain_c` 编译打包），使 GUI 与 CLI 均支持 1–20ms 高精度周期发送。
   - `ghostty-vt.dll` 仅归属根包 `hook/build.dart`，不进入 CLI 产物。
   - `lua/clovecom_lua_runner.exe` 与 `host_sdk.lua` 保持单一产物，`LuaRuntime.paths` 兼容探测 `<exeDir>/lua/` 与 `<exeDir>/../lua/`。

3. **目录隔离分发与可选用户 `PATH`**：
   - 安装目录采用 `bin/clovecom.exe` 隔离布局：根目录 `<安装目录>/clovecom.exe` 为 Flutter GUI（不加入 `PATH`），`<安装目录>/bin/clovecom.exe` 为纯 Dart CUI CLI（随附 `lib/` 原生资产）。
   - NSIS 安装器提供可选勾选项（支持静默参数 `/ADDPATH=0|1`），勾选后仅将 `<安装目录>\bin` 写入当前用户 `PATH`（卸载时同步清理），全终端统一敲 `clovecom <subcommand>` 且与 GUI 无冲突。

4. **共享用户数据目录与并发保护**：
   - GUI 与 CLI 共享同一用户数据目录（默认 `%APPDATA%\com.example\clovecom`，CLI 支持 `--data-dir` 与 `CLOVECOM_DATA_DIR` 覆盖）。
   - 跨进程写入 `manifest.json`、`protocols/library-v7.json`、`communication_connections-v3.json`、`quick_commands.json` 统一通过跨进程文件锁串行保护；同一物理串口由操作系统独占仲裁，冲突时 CLI 返回退出码 `74`（`EX_IOERR`）与明确提示。
