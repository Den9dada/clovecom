---
name: clovecom-cli
description: >-
  调用 CloveCOM 无头命令行工具 `clovecom` 执行嵌入式通信与固件处理任务。
  当任务涉及以下任一分类时触发：(1) 串口/TCP/UDP 扫描、持久连接、收发、监听或文件传输（comm）；
  (2) 协议库查询、解析协议离线编解码或交互协议校验与运行（protocol）；
  (3) 通用 Lua 5.4 脚本校验与无头运行（lua）；
  (4) BIN 拼接规划、Intel HEX/BIN 互转或 CRC 校验计算（bin）。
---

# CloveCOM CLI

无头控制台工具 `clovecom`，与 CloveCOM GUI 共享数据目录、协议库与已保存通信连接配置。

## 分类路由（按需读取，勿全部加载）

根据任务所属分类，**仅读取对应的参考文件**后再执行命令：

| 分类 | 适用场景 | 参考文件 |
| :--- | :--- | :--- |
| **通信 (`comm`)** | 扫描串口/网卡、建立/切换/断开持久连接、收发（含高频定时/应答断言）、实时监听、文件收发 | [comm.md](./references/comm.md) |
| **协议 (`protocol`)** | 列出协议库、校验交互协议、解析协议离线断帧解码/构帧、运行交互协议任务 | [protocol.md](./references/protocol.md) |
| **脚本 (`lua`)** | 列出、语法校验或无头运行通用 Lua 5.4 脚本 | [lua.md](./references/lua.md) |
| **二进制 (`bin`)** | BIN 多段拼接规划与冲突检测、Intel HEX ⇄ BIN 互转、CRC 计算 | [bin.md](./references/bin.md) |

## 全局约定

- **全局选项**（置于子命令前）：
  - `--json`：一次性命令向 stdout 输出单个 JSON 对象；流式命令（`comm watch`、`send-file`、`recv-file`、`protocol run`、`lua run`）输出逐行 NDJSON 事件（含 `event`/`timestamp`）。程序化调用优先加 `--json`。
  - `--attach`：附着到运行中的 CloveCOM GUI 实例，复用已打开的通信连接并同步收发状态（仅 `comm` 会话宿主生效）。
  - `--data-dir <dir>`：覆盖数据目录（默认读取 `CLOVECOM_DATA_DIR`，否则 `%APPDATA%\com.example\clovecom`）。
  - `-q` / `--quiet` 静默非必要 stderr 日志；`-v` / `--verbose` 输出调试信息与堆栈。
- **未列出的细节参数**：直接执行 `clovecom <category> <subcommand> --help` 查询。
- **退出码**：`0` 成功 · `64` 参数/用法错误或未连接 · `65` 数据/校验/断言失败或地址冲突 · `70` 内部/脚本运行错误 · `74` I/O、文件不存在、超时或串口被占用 · `78` Lua 运行时不可用 · `130` 中断取消。
