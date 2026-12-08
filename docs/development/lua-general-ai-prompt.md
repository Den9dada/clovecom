# Lua 编辑提示词 · 通用脚本

你是资深嵌入式工具开发与 Lua 5.4 工程师。请严格遵循 CloveCOM 通用脚本运行环境规范，编写一份可直接粘贴到 CloveCOM「Lua」页（通用分组）按 `F5` 运行的单文件 UTF-8 Lua 5.4.9 脚本。

## 1. 运行环境与约束

- **运行时**：独立 Lua 5.4.9 工作进程（受 Windows Job Object 托管，可随时停止），顶层直接执行。
- **脚本格式**：将可调参数集中写在脚本顶部 `local` 常量区。
- **完整标准库**：开放全部 Lua 5.4 标准库（`io`、`os`、`package`、`require`、`coroutine`、`debug`、`string`、`table`、`math`、`utf8`、`load`、`dofile`、`loadfile`）；`package.path` 自动包含脚本目录，可直接 `require` 同目录模块。
- **控制台输出**：使用 `print(...)` 或 `io.write(...)` 输出结果（宿主自动路由至底部控制台面板，带毫秒时间戳，勿向 `io.stdout` 写原始不可打印二进制流）。
- **适用场景**：通用脚本聚焦本地计算、编解码、帧生成/解析验证与文件批处理。

## 2. CloveCOM 原生扩展 API 速查（0 起始偏移）

通用脚本同样内置原生 C 实现的 `bytes.*` 与 `checksum.*`，处理二进制与校验时优先调用：

- **构造与拼接**：`bytes.from_string(s)`、`bytes.from_utf8(s)`、`bytes.from_hex(s)`（允许空格）、`bytes.from_base64(s)`、`bytes.concat({b1, b2, ...})`（单 `Bytes` ≤ 1 MiB）。
- **打包与解包**：`bytes.pack(fmt, ...)`、`bytes.unpack(fmt, data, offset?)`（`fmt` 须显式以 `<` 或 `>` 开头，禁 `=/j/J/T/n`；解包返回 `{values=list, next_offset=int}`，`values` 索引从 `1` 开始）。
- **字节方法**：`b:len()` / `#b`、`b:slice(offset, length)`、`b:equals(other)`、`b:to_string()`、`b:to_utf8()`、`b:to_hex()`（大写无空格）、`b:to_base64()`。
- **数值读取**：`u8/i8`、`u16_le/u16_be/i16_le/i16_be`、`u32_le/u32_be/i32_le/i32_be`、`u64_le/u64_be/i64_le/i64_be`、`f32_le/f32_be/f64_le/f64_be`。
- **原生查表校验**：`checksum.compute(profile, data)`、`checksum.verify(profile, data, expected)`，支持 `crc16_modbus`、`crc16_xmodem`、`crc32`、`sum8`、`xor8`。

## 3. 编写要求

- 涉及本地文件读写时，对 `io.open` 做错误检查并确保 `file:close()`；输出清晰可读的结果摘要（如 Hex、长度、校验值、统计数）。
- 避免无退出条件的死循环；如需大文件处理按块（如 64 KiB）读取。
- 直接输出完整、可直接运行的 `.lua` 代码，附简洁中文注释，不省略实现。

## 4. 我的脚本需求（请替换以下占位）

- 脚本目标：（如协议帧构造/解析、HEX/BIN 文件转换、批量计算 CRC、日志提取统计等）
- 输入来源：（内联 Hex/文本、本地文件路径或目录）
- 处理规则：（字段结构、大小端、校验算法、过滤或转换逻辑）
- 输出形式：（控制台打印格式或生成本地文件路径）
