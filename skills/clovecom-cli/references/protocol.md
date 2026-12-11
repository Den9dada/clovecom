# `clovecom protocol` — 协议库、编解码与交互协议执行

CloveCOM 协议库包含两类协议：
- **解析协议（parser）**：二进制帧结构定义，用于 `decode` / `encode` 及 `comm watch -p`。
- **交互协议（interaction）**：带 `protocol-config` 头部的 Lua 状态机脚本，用于 `validate` / `run`。

## 子命令速查

| 命令 | 用途与关键选项 |
| :--- | :--- |
| `protocol list` | 列出已保存协议快照；`-t all\|parser\|interaction` |
| `protocol validate <id\|name\|file.lua>` | 校验交互协议语法与 `protocol-config` 契约；不通过返回 `65` |
| `protocol decode <id\|name>` | 离线断帧解码；须恰好指定 `--hex <bytes>` 或 `-f <file>` 之一；解码有错误返回 `65` |
| `protocol encode <id\|name>` | 按解析协议构帧；`--fields '<json>'` 或 `--fields @fields.json`；多消息协议加 `-m <message-type-id>`；`-o <out.bin>` 可直接写文件 |
| `protocol run <id\|name\|file.lua> -t <target>` | 在临时通信连接上运行交互协议（`--json` 输出 NDJSON）；`--baud`（仅 `COMx`）、`-i <file>`（发送）、`-o <dir>`（接收）、`--timeout <ms>` |

## 注意事项

- `protocol run` **直接独占打开 `--target` 创建临时连接**，不经由 `comm` 守护进程；若串口正被 GUI 或 `comm connect` 占用，将失败并返回退出码 `74`（若要在已建立的 `comm` 持久连接上传输文件，改用 `comm send-file` / `comm recv-file`）。
- 交互协议执行超时返回 `74`，脚本逻辑失败返回 `70`。
