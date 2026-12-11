# `clovecom comm` — 接口扫描、持久连接与收发

## 状态模型（关键）

- `send`、`watch`、`send-file`、`recv-file` **必须先执行 `comm connect`** 建立持久连接（自动拉起后台守护进程，或加顶层 `--attach` 复用运行中 GUI 连接），否则返回退出码 `64`（`not_connected`）。
- 每次 `connect` 会将新连接设为当前终端会话默认活动连接（`*`）；全部连接 `disconnect` 后，无头守护进程自动退出。
- 物理串口独占：若已被 GUI 占用，应加全局 `--attach` 复用，或先在 GUI 释放。

## 目标表达式

- 串口：`COMx` 或行内参数 `COMx@<baud>[,<5-8><N|O|E|M|S><1-2>[,<flow>]]`（如 `COM18@115200,8N1,rts_cts`）
- 网络：`tcp://host:port`、`tcp-server://[ip]:port`、`udp://host:port`（均支持查询参数 `?local_ip=&local_port=&reconnect=true&mode=broadcast`）
- 已保存配置：`comm saved` 中的连接名称或 ID

## 子命令速查

| 命令 | 用途与关键选项 |
| :--- | :--- |
| `comm scan` | 扫描串口（含 Win32 占用探测）与网卡；`-k all\|serial\|network`，`--no-check-busy` |
| `comm connect <t1> [t2...]` | 别名 `open`；支持多目标、`--as <别名>`（多目标时数量须一致）、`--baud`、`--parity`、`--flow-control`、`--auto-reconnect`、`--udp-mode` |
| `comm status` | 别名 `ps`；查看活跃连接与 `*` 活动目标；`--saved` 一并列出已保存预设 |
| `comm use <alias\|target>` | 切换当前终端会话默认活动连接（`*`） |
| `comm disconnect [t...]` | 别名 `close`；省略目标断开 `*`，`-a`/`--all` 断开全部 |
| `comm saved` | 别名 `profiles`；列出与 GUI 共享的已保存通信连接配置 |
| `comm send` | 须恰好指定 `--hex`/`--text`/`-f <file>` 之一；`-t` 可重复传多目标群发；`--period-ms`（串口 1–20ms 自动启用原生高频发送循环）配合 `--count`/`--duration`；`--wait-ms` + `--expect-hex` 做应答断言（未匹配返回 `65`） |
| `comm watch` | 实时监听（`--json` 输出 NDJSON）；`-t` 指定单/多目标或 `-a` 全部合流；`-p <解析协议>` 实时断帧解码；`--format hex\|text\|decoded`；AI 调用务必加 `--duration <ms>` 避免无限阻塞 |
| `comm send-file [t] <file>` | 发送文件（NDJSON）；`-p` 默认 `raw_binary_send.lua`，可选 `ymodem_send.lua` 或本地 `.lua`；支持 `--timeout <ms>` |
| `comm recv-file [t]` | 接收文件（NDJSON）；`-o <dir>` 默认 `.`；`-p` 默认 `raw_binary_receive.lua`，可选 `ymodem_receive.lua` 或本地 `.lua`；支持 `--timeout <ms>` |
