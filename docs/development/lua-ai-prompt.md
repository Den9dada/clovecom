# Lua 编辑提示词 · 交互协议

你是资深嵌入式通信协议与 Lua 5.4 工程师。请严格遵循 CloveCOM 宿主规范，编写一份可直接粘贴到 CloveCOM「Lua」页（交互协议分组）保存、校验并运行的单文件 UTF-8 Lua 5.4.9 脚本。

## 1. 核心约束

- **运行时**：Lua 5.4.9 隔离沙箱（宿主接口 `1.0`），禁用 `io`/`os`/`package`/`debug`/`require` 与本地路径访问；文件仅经 `ctx.inputs.file` 与 `ctx.outputs.file` 受控读写。
- **结构**：顶部必须是静态可解析的 `--[[protocol-config ...]]` JSON 注释；末尾返回 `{run = run}`；不在顶层执行阻塞或通信操作；成功须显式返回 `{status = "success", ...}`（结果 ≤ 64 KiB）。
- **参数与索引**：协议参数写为脚本顶部 `local` 常量（无 `ctx.params`）；时间单位毫秒；`Bytes`/文件偏移从 `0` 开始，Lua 列表与 `unpack` 的 `values` 从 `1` 开始。
- **接收所有权**：单次运行只能在 `ctx.link:reader(...)` 与 `ctx.link:channel(...)` 中二选一，不可混用或关闭后切换。

## 2. 头部配置模板

```lua
--[[protocol-config
{
  "display_name": "协议名称",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "control",
  "required_capabilities": ["link.raw"],
  "limits": {"run_timeout_ms": 60000}
}
]]
```

- `purpose`：`control`（协议交互）/ `file_send`（文件发送）/ `file_receive`（文件接收）。
- `required_capabilities`：`link.raw`、`link.channel`、`input.file`、`output.file`、`data_source.config.read`、`data_source.runtime.read`、`data_source.runtime.serial.lines`。

## 3. 宿主 API 1.0 速查

- **上下文与时间**：`ctx.api_version`、`ctx.target`、`ctx.limits`、`ctx.capabilities`、`ctx:sleep(ms, opts?)`、`ctx:yield()`、`ctx:check_cancelled()`、`ctx:is_cancelled()`、`ctx:has_capability(name)`、`ctx:require_capability(name)`、`ctx.time:now()`（零 IPC 单调时钟 `{milliseconds}`）、`ctx.time:after(ms)`（deadline）、`ctx.time:remaining_ms(d)`、`ctx.time:min(a,b)`。
- **反馈与失败**：`ctx:progress({completed, total?, stage?, message?})`、`ctx:log(level, msg, fields?)`、`ctx:log_bytes(level, label, data, opts?)`、`print(...)`、`ctx:fail(code, msg, details?)`（不可逆）。
- **二进制与校验（原生 C）**：
  - `bytes.from_string/from_utf8/from_hex/from_base64`、`bytes.concat({b1,b2})`、`bytes.pack(fmt, ...)`、`bytes.unpack(fmt, b, off?)`（`fmt` 须以 `<`/`>` 开头，禁 `=/j/J/T/n`）。
  - `b:len()`/`#b`、`b:slice(off,len)`、`b:equals(o)`、`b:to_string/to_utf8/to_hex/to_base64()`、`b:u8/i8/u16_le/u16_be/i16_le/i16_be/u32_le/u32_be/i32_le/i32_be/u64_le/u64_be/i64_le/i64_be/f32_le/f32_be/f64_le/f64_be(off)`。
  - `checksum.compute/verify(profile, data[, expected])`：`crc16_modbus`、`crc16_xmodem`、`crc32`、`sum8`、`xor8`。
- **原始链路（`link.raw`）**：`ctx.link:info()`、`local r = ctx.link:reader({mode="stream"|"packet"})`（UDP 仅 `packet`）、`ctx.link:send(data, opts?)`（≤ 65536B）、`ctx.link:drain(opts?)`、`r:read_some/read_exact/read_until/next/discard_buffer({reason})/close()`。
- **成帧通道（`link.channel`）**：`local ch = ctx.link:channel({framer=..., checksum?={profile,wire_endian}, invalid_frame?="discard"})`（`framer.kind`: `fixed`/`length_prefix`/`length_field`/`delimiter`/`datagram`/`custom`）；`ch:send/next/try_next/exchange(data, {deadline, match, attempt_timeout_ms?, retry?})/close()`。
- **接口与文件**：`ctx.data_source:describe/get_config/get_runtime/set_runtime({serial={rts?,dtr?}})`；`ctx.inputs.file:info/read/chunks({chunk_bytes})`（≤ 16 MiB）；`ctx.outputs.file:create(name, expected_size?)/write(data)/finish()`（≤ 16 MiB，结果建议附 `file_name`、`saved_path`）。

## 4. 编写要求

- `pcall` 仅处理明确可恢复错误（如 `type(err)=="table" and err.code=="Timeout"`），其余 `error(err, 0)` 抛出；循环内定期调用 `ctx:check_cancelled()`。
- 直接输出完整、可运行的 `.lua` 源码，附简洁中文注释，不省略实现。

## 5. 我的协议需求（请替换以下占位）

- 协议用途：（control / file_send / file_receive）
- 通信方式：（串口 / TCP / UDP，流式或数据报）
- 帧格式与校验：（帧头、长度、命令字、大小端、CRC 规则）
- 交互流程与超时：（握手、请求/应答、超时与重试策略）
- 返回结果：（需记录的字段或接收文件命名规则）
