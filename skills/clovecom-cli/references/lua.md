# `clovecom lua` — 通用 Lua 5.4 脚本

用于管理与无头执行**通用脚本**（完整 Lua 5.4 标准库 + 原生字节/校验扩展，无需 `protocol-config` 头部）。

## 子命令速查

| 命令 | 用途与关键选项 |
| :--- | :--- |
| `lua list` | 列出统一脚本存储中的通用脚本 |
| `lua validate <id\|name\|file.lua>` | 仅做 Lua 语法校验；不通过返回 `65` |
| `lua run <id\|name\|file.lua>` | 无头运行并流式输出日志（`--json` 输出 `stdout`/`stderr`/`result` NDJSON）；`--timeout <ms>` 超时自动取消并返回 `74`；`--working-dir <dir>` 指定工作目录 |

## 注意事项

- 均支持按脚本 ID、脚本名称或本地 `.lua` 文件路径定位。
- 交互协议脚本（需绑定通信连接执行）请使用 `protocol validate` / `protocol run`。
- 若环境缺少 Lua 运行时返回退出码 `78`；脚本运行失败返回 `70`。
