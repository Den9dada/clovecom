# Lua 宿主 API 说明（Lua 5.4.9）

适用 CloveCOM 内置 Lua 5.4.9 原生工作进程（宿主接口 `1.0`）。`Bytes` 为不可变二进制值；`Bytes` 与文件偏移均从 `0` 开始，Lua 列表与 `unpack` 的 `values` 从 `1` 开始；时间单位均为毫秒；`opts?` 表示可省略选项表，`deadline?` 为 `ctx.time:after(ms)` 返回的期限句柄。

## 运行模式与环境差异

| 维度 | 交互协议（`interaction`） | 通用脚本（`general`） |
| --- | --- | --- |
| 脚本格式 | 须含前导 `--[[protocol-config ...]]` 并返回 `{run = run}` | 标准 Lua 5.4 顶层脚本，无需协议头与 `return {run}` |
| 运行位置 | 在「接口通信」会话中绑定连接执行（受协议租约保护） | 在「Lua」页直接运行当前草稿（`F5`） |
| 标准库 | 受限沙箱（仅 `math`/`string`(无 `dump`)/`table`/`utf8`，禁用 `io`/`os`/`package`/`debug`/`require`） | 开放完整 Lua 5.4 标准库（含 `io`/`os`/`package`/`require`/`coroutine`/`debug`/`load`/`dofile`/`loadfile`） |
| 宿主扩展 | `bytes.*`、`checksum.*`、`print(...)`、`ctx.*` | `bytes.*`、`checksum.*`、`print(...)`、`io.write(...)`（路由至控制台输出） |
| 模块与工作目录 | 禁止本地路径访问，文件仅经 `ctx.inputs.file` / `ctx.outputs.file` | `package.path` 自动优先搜索脚本目录，可直接 `require` 同目录脚本 |

## 字节构造、数值读取与校验（通用 / 交互共用）

以下 `bytes.*` 与 `checksum.*` 均由原生 C 实现，通用脚本与交互协议均可直接调用。

| 声明 | 简介 | 参数 / 返回 |
| --- | --- | --- |
| `bytes.from_string(s)` / `from_utf8(s)` | 从二进制串或 UTF-8 文本构造 | `s: string` → `Bytes` |
| `bytes.from_hex(s)` / `from_base64(s)` | 从 Hex（允许空白）或 Base64 构造 | `s: string` → `Bytes` |
| `bytes.concat(parts)` | 拼接 `Bytes` 列表（总长 ≤ 1 MiB） | `parts: {Bytes...}` → `Bytes` |
| `bytes.pack(fmt, ...)` | 打包（`fmt` 须以 `<` 或 `>` 开头，禁 `=/j/J/T/n`） | `fmt, ...` → `Bytes` |
| `bytes.unpack(fmt, data, offset?)` | 解包（`offset` 默认 `0`） | 返回 `{values=list, next_offset=int}` |
| `data:len()` / `#data` | 字节长度 | `integer` |
| `data:slice(offset, length)` | 切片（不越界） | `Bytes` |
| `data:equals(other)` | 内容相等比较 | `boolean` |
| `data:to_string()` / `to_utf8()` / `to_hex()` / `to_base64()` | 导出文本或原始串（`to_hex` 大写无空格） | `string` |
| `data:u8/i8/u16_le/u16_be/i16_le/i16_be(off)` | 读取 8/16 位整数 | `integer` |
| `data:u32_le/u32_be/i32_le/i32_be/u64_le/u64_be/i64_le/i64_be(off)` | 读取 32/64 位整数（`u64` 保持位模式） | `integer` |
| `data:f32_le/f32_be/f64_le/f64_be(off)` | 读取 32/64 位浮点 | `number` |
| `checksum.compute(profile, data)` | 原生查表校验：`crc16_modbus` / `crc16_xmodem` / `crc32` / `sum8` / `xor8` | `integer` |
| `checksum.verify(profile, data, expected)` | 验证校验值 | `boolean` |

## 交互协议入口、时间与反馈

| 声明 | 简介 | 参数 / 返回 |
| --- | --- | --- |
| `run(ctx)` | 交互协议入口；返回表须含 `status="success"`（上限 64 KiB） | `ctx` → 结果表（接收可附 `file_name`、`saved_path`） |
| `ctx.api_version` / `ctx.target` / `ctx.limits` / `ctx.capabilities` | 只读版本、目标会话、资源限额与能力快照 | 只读值/表 |
| `ctx.inputs` / `ctx.outputs` | 输入/输出句柄集合（含 `file` 时可用，否则空表） | 只读表 |
| `ctx:sleep(ms, opts?)` / `ctx:yield()` | 可取消延时（`0~86400000`）/ 让出调度 | 无 |
| `ctx:check_cancelled()` / `ctx:is_cancelled()` | 检查取消（前者抛错，后者返回布尔） | 无 / `boolean` |
| `ctx:has_capability(name)` / `ctx:require_capability(name)` | 查询或强制要求能力（缺失抛 `CapabilityDenied`） | `boolean` / 无 |
| `ctx.time:now()` | 原生 C 本地单调时钟（零 IPC，非 deadline） | `{milliseconds=int}` |
| `ctx.time:after(ms)` / `remaining_ms(d)` / `min(a, b)` | 期限构造、剩余毫秒查询与取较小期限 | `Deadline` / `integer` |
| `ctx:progress({completed, total?, stage?, message?})` | 上报进度（带 `total` 显示百分比，无 `total` 显示已传字节） | 无 |
| `ctx:log(level, msg, fields?)` / `print(...)` | 输出毫秒级时间戳日志（独立限流 1000 条/秒，单项 ≤ 4096B） | 无 |
| `ctx:log_bytes(level, label, data, opts?)` | 输出有界 Hex 日志（`opts.max_bytes?` 默认 256） | `{logged_bytes, truncated}` |
| `ctx:fail(code, msg, details?)` | 锁存不可逆失败并撤销运行权限（不可被 `pcall` 撤销） | 不返回 |

## 原始链路与成帧通道（交互协议）

单次运行只允许创建 `reader` 或 `channel` 之一，重复创建抛 `OwnershipConflict`，`close` 不重置所有权。

| 声明 | 简介 | 参数 / 返回 |
| --- | --- | --- |
| `ctx.link:info()` | 查询链路快照（`transport`/`session_id`/`datagram`/`peer`） | 只读表 |
| `ctx.link:reader(opts?)` | 创建原始读取器（`opts.mode`: `stream`/`packet`，UDP 仅 `packet`） | `Reader` |
| `ctx.link:send(data, opts?)` / `drain(opts?)` | 原始模式发送（≤ 65536B，须先创建 `reader`）/ 等待宿主队列刷出 | `WriteReceipt` / 状态表 |
| `reader:read_some(n, opts?)` / `read_exact(n, opts?)` | 流式读取部分或精确 `n` 字节（超时保留半包） | `Bytes` |
| `reader:read_until(delim, opts?)` | 读到分隔符（`max_bytes?`、`include_delimiter?` 默认 `true`） | `Bytes` |
| `reader:next(opts?)` | 数据报模式读一包 | `Packet` |
| `reader:discard_buffer({reason})` / `close()` | 显式说明原因丢弃缓冲 / 关闭读取器 | `{bytes, packets}` / 无 |
| `ctx.link:channel(config)` | 创建成帧通道（`framer`、`max_frame_bytes?`、`checksum?`、`invalid_frame?="discard"`） | `Channel` |
| `ch:send(data, opts?)` / `next(opts?)` / `try_next(opts?)` | 通道发送 / 读帧 / 读帧（仅 `Timeout` 返回 `nil`） | `WriteReceipt` / `Frame?` |
| `ch:exchange(data, opts)` | 单事务请求应答（`deadline`、`match(frame)` 必填；支持 `attempt_timeout_ms?` 与 `retry?`） | `Frame` |
| `ch:close()` | 关闭通道并清缓存（不断开物理连接） | 无 |

- **Framer 类型**：`fixed`（`size`）、`length_prefix`（`width=1/2/4, endian="le"/"be"`）、`length_field`（`offset, width, endian, adjustment, payload_offset?`）、`delimiter`（`delimiter, include_delimiter?`）、`datagram`、`custom`（`parse(buf)` 返回 `need_more` / `discard` / `frame`）。
- **`exchange.retry`**：`max_attempts`（1~16，含首次）、`safety`（多次必填 `idempotent` 或 `deduplicated`）、`backoff_ms`、`max_backoff_ms`、`jitter`。

## 接口配置、控制线与文件读写（交互协议）

| 声明 | 简介 | 参数 / 返回 |
| --- | --- | --- |
| `ctx.data_source:describe()` / `get_config()` | 查询接口能力与只读物理参数 | 只读表 |
| `ctx.data_source:get_runtime(keys?, opts?)` | 读取串口 `cts`/`dsr`/`ri`/`cd`/`rts`/`dtr` 实时状态 | `RuntimeState` |
| `ctx.data_source:set_runtime({serial={rts?, dtr?}}, opts?)` | 控制未被硬件流控接管的 `rts`/`dtr`（任务结束自动恢复基线） | 设置收据 |
| `ctx.inputs.file:info()` / `read(off, len, opts?)` / `chunks(opts)` | 只读待发送文件快照（能力 `input.file`，≤ 16 MiB，单块 ≤ 65536B） | 文件信息 / `Bytes` / 迭代器 |
| `ctx.outputs.file:create(name, expected_size?)` / `write(data, opts?)` / `finish()` | 受控输出文件（能力 `output.file`，≤ 16 MiB，单次仅 1 文件，256 KiB 自动刷盘，`.part` 原子落盘） | `{file_name, path, ...}` |

## 资源限制与常见错误码

- **限额（`ctx.limits`）**：源码与单 `Bytes` ≤ `1 MiB`；单帧/单次读写 ≤ `65536 B`；单文件输入/输出 ≤ `16 MiB`；接收缓冲 ≤ `1 MiB` / `4096` 项；结果表 ≤ `64 KiB`；工作进程内存 `128 MiB`、交互连续计算 `2000 万` 指令、并发进程上限 `4`（Windows Job Object 兜底回收）。
- **错误码**：`Timeout`、`OutcomeUnknown`、`Cancelled` / `SessionLost`、`CapabilityDenied` / `DestinationUnavailable`、`ProtocolViolation`、`ConfigReadOnly` / `SettingReadOnly` / `SettingManagedByDriver` / `UnsupportedSetting`、`BufferOverflow` / `ResourceLimit`、`ChecksumMismatch` / `InvalidFrame` / `MatcherError`、`OwnershipConflict`、`RangeError` / `InvalidArgument`、`RuntimeUnavailable` / `ScriptError` / `HostError`。
