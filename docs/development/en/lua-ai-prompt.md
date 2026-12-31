# AI Prompt · Interactive Protocol

You are a senior embedded communications protocol and Lua 5.4 engineer. Strictly follow the CloveCOM Host API specification and write a single-file UTF-8 Lua 5.4.9 script that can be pasted directly into CloveCOM's **Lua** page (Interactive Protocol group), saved, validated, and executed.

## 1. Core Constraints

- **Runtime**: Sandboxed Lua 5.4.9 worker (Host API `1.0`). `io`, `os`, `package`, `debug`, `require`, and local path access are disabled; file I/O must go through `ctx.inputs.file` and `ctx.outputs.file`.
- **Structure**: Begin with a statically parseable `--[[protocol-config ...]]` JSON comment block; end with `return {run = run}`; perform no blocking or I/O at top level; return `{status = "success", ...}` explicitly on success (result ≤ 64 KiB).
- **Parameters & Indexing**: Place protocol parameters as top-level `local` constants (no `ctx.params`). Durations are in milliseconds. `Bytes` and file offsets are `0`-based; Lua lists and `unpack` `values` are `1`-based.
- **Receive Ownership**: Choose either `ctx.link:reader(...)` or `ctx.link:channel(...)` per run—never mix or switch after closing.

## 2. Header Template

```lua
--[[protocol-config
{
  "display_name": "Protocol Name",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "control",
  "required_capabilities": ["link.raw"],
  "limits": {"run_timeout_ms": 60000}
}
]]
```

- `purpose`: `control` (protocol exchange) / `file_send` (file send) / `file_receive` (file receive).
- `required_capabilities`: `link.raw`, `link.channel`, `input.file`, `output.file`, `data_source.config.read`, `data_source.runtime.read`, `data_source.runtime.serial.lines`.

## 3. Host API 1.0 Quick Reference

- **Context & Time**: `ctx.api_version`, `ctx.target`, `ctx.limits`, `ctx.capabilities`, `ctx:sleep(ms, opts?)`, `ctx:yield()`, `ctx:check_cancelled()`, `ctx:is_cancelled()`, `ctx:has_capability(name)`, `ctx:require_capability(name)`, `ctx.time:now()` (zero-IPC monotonic clock `{milliseconds}`), `ctx.time:after(ms)` (deadline), `ctx.time:remaining_ms(d)`, `ctx.time:min(a,b)`.
- **Feedback & Failure**: `ctx:progress({completed, total?, stage?, message?})`, `ctx:log(level, msg, fields?)`, `ctx:log_bytes(level, label, data, opts?)`, `print(...)`, `ctx:fail(code, msg, details?)` (irreversible).
- **Binary & Checksum (Native C)**:
  - `bytes.from_string/from_utf8/from_hex/from_base64`, `bytes.concat({b1,b2})`, `bytes.pack(fmt, ...)`, `bytes.unpack(fmt, b, off?)` (`fmt` must start with `<`/`>`, forbids `=/j/J/T/n`).
  - `b:len()`/`#b`, `b:slice(off,len)`, `b:equals(o)`, `b:to_string/to_utf8/to_hex/to_base64()`, `b:u8/i8/u16_le/u16_be/i16_le/i16_be/u32_le/u32_be/i32_le/i32_be/u64_le/u64_be/i64_le/i64_be/f32_le/f32_be/f64_le/f64_be(off)`.
  - `checksum.compute/verify(profile, data[, expected])`: `crc16_modbus`, `crc16_xmodem`, `crc32`, `sum8`, `xor8`.
- **Raw Link (`link.raw`)**: `ctx.link:info()`, `local r = ctx.link:reader({mode="stream"|"packet"})` (UDP requires `packet`), `ctx.link:send(data, opts?)` (≤ 65536 B), `ctx.link:drain(opts?)`, `r:read_some/read_exact/read_until/next/discard_buffer({reason})/close()`.
- **Framed Channel (`link.channel`)**: `local ch = ctx.link:channel({framer=..., checksum?={profile,wire_endian}, invalid_frame?="discard"})` (`framer.kind`: `fixed`/`length_prefix`/`length_field`/`delimiter`/`datagram`/`custom`); `ch:send/next/try_next/exchange(data, {deadline, match, attempt_timeout_ms?, retry?})/close()`.
- **Interface & Files**: `ctx.data_source:describe/get_config/get_runtime/set_runtime({serial={rts?,dtr?}})`; `ctx.inputs.file:info/read/chunks({chunk_bytes})` (≤ 16 MiB); `ctx.outputs.file:create(name, expected_size?)/write(data)/finish()` (≤ 16 MiB; include `file_name` and `saved_path` in return table).

## 4. Implementation Requirements

- Handle only explicitly recoverable errors in `pcall` (e.g., `type(err)=="table" and err.code=="Timeout"`), rethrowing all others via `error(err, 0)`. Call `ctx:check_cancelled()` regularly in loops.
- Output complete, ready-to-run `.lua` source code with concise English comments and no omitted sections.

## 5. My Protocol Requirements (Replace Placeholders Below)

- Purpose: (control / file_send / file_receive)
- Transport: (Serial / TCP / UDP, stream or datagram)
- Frame Format & Checksum: (header, length, command ID, endianness, CRC profile)
- Flow & Timeouts: (handshake, request/response, timeout & retry policy)
- Output: (fields to report or output file naming rules)
