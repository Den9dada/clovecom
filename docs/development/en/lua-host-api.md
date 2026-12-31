# Lua Host API Reference (Lua 5.4.9)

Applies to CloveCOM's built-in Lua 5.4.9 native worker process (Host API `1.0`). `Bytes` is an immutable binary value; offsets for `Bytes` and files are `0`-based, while Lua lists and `unpack` `values` are `1`-based. All durations are in milliseconds. `opts?` denotes an optional options table, and `deadline?` is a deadline handle returned by `ctx.time:after(ms)`.

## Runtime Modes & Environment Differences

| Aspect | Interactive Protocol (`interaction`) | General Script (`general`) |
| --- | --- | --- |
| Script Format | Must start with `--[[protocol-config ...]]` and return `{run = run}` | Standard top-level Lua 5.4 script; no config header or `return {run}` required |
| Execution Context | Bound to a Connection in **Interfaces** (protected by a Protocol Lease) | Run current draft directly in **Lua** (`F5`) |
| Standard Library | Restricted sandbox (`math` / `string` without `dump` / `table` / `utf8`; `io`/`os`/`package`/`debug`/`require` disabled) | Full Lua 5.4 standard library (`io`/`os`/`package`/`require`/`coroutine`/`debug`/`load`/`dofile`/`loadfile`) |
| Host Extensions | `bytes.*`, `checksum.*`, `print(...)`, `ctx.*` | `bytes.*`, `checksum.*`, `print(...)`, `io.write(...)` (routed to Console output) |
| Modules & Paths | No local filesystem access; files go exclusively through `ctx.inputs.file` / `ctx.outputs.file` | `package.path` prioritizes the script directory so sibling modules can be `require`d directly |

## Byte Construction, Numeric Reads & Checksums (Shared)

Both `bytes.*` and `checksum.*` are implemented in native C and available to General Scripts and Interactive Protocols alike.

| Signature | Summary | Arguments / Return |
| --- | --- | --- |
| `bytes.from_string(s)` / `from_utf8(s)` | Construct from raw string or UTF-8 text | `s: string` → `Bytes` |
| `bytes.from_hex(s)` / `from_base64(s)` | Construct from HEX (whitespace allowed) or Base64 | `s: string` → `Bytes` |
| `bytes.concat(parts)` | Concatenate a list of `Bytes` (total ≤ 1 MiB) | `parts: {Bytes...}` → `Bytes` |
| `bytes.pack(fmt, ...)` | Pack values (`fmt` must start with `<` or `>`, forbids `=/j/J/T/n`) | `fmt, ...` → `Bytes` |
| `bytes.unpack(fmt, data, offset?)` | Unpack values (`offset` defaults to `0`) | `{values=list, next_offset=int}` |
| `data:len()` / `#data` | Byte length | `integer` |
| `data:slice(offset, length)` | Slice without out-of-bounds access | `Bytes` |
| `data:equals(other)` | Byte-wise equality comparison | `boolean` |
| `data:to_string()` / `to_utf8()` / `to_hex()` / `to_base64()` | Export raw string or text (`to_hex` is uppercase without spaces) | `string` |
| `data:u8/i8/u16_le/u16_be/i16_le/i16_be(off)` | Read 8/16-bit integer | `integer` |
| `data:u32_le/u32_be/i32_le/i32_be/u64_le/u64_be/i64_le/i64_be(off)` | Read 32/64-bit integer (`u64` preserves bit pattern) | `integer` |
| `data:f32_le/f32_be/f64_le/f64_be(off)` | Read 32/64-bit IEEE-754 float | `number` |
| `checksum.compute(profile, data)` | Native table-driven checksum: `crc16_modbus` / `crc16_xmodem` / `crc32` / `sum8` / `xor8` | `integer` |
| `checksum.verify(profile, data, expected)` | Verify checksum against expected value | `boolean` |

## Interactive Protocol Entry, Time & Feedback

| Signature | Summary | Arguments / Return |
| --- | --- | --- |
| `run(ctx)` | Protocol entry point; return table must include `status="success"` (≤ 64 KiB) | `ctx` → result table (receive tasks may include `file_name`, `saved_path`) |
| `ctx.api_version` / `ctx.target` / `ctx.limits` / `ctx.capabilities` | Read-only API version, target session, resource limits, and capability snapshot | Read-only value/table |
| `ctx.inputs` / `ctx.outputs` | Input/output handle collections (contains `file` when granted, otherwise empty) | Read-only table |
| `ctx:sleep(ms, opts?)` / `ctx:yield()` | Cancellable delay (`0..86400000`) / cooperative yield | None |
| `ctx:check_cancelled()` / `ctx:is_cancelled()` | Check cancellation (`check_cancelled` throws; `is_cancelled` returns boolean) | None / `boolean` |
| `ctx:has_capability(name)` / `ctx:require_capability(name)` | Query or enforce capability (throws `CapabilityDenied` if missing) | `boolean` / None |
| `ctx.time:now()` | Native C monotonic clock (zero IPC, not a deadline) | `{milliseconds=int}` |
| `ctx.time:after(ms)` / `remaining_ms(d)` / `min(a, b)` | Create deadline, query remaining ms, or pick earlier deadline | `Deadline` / `integer` |
| `ctx:progress({completed, total?, stage?, message?})` | Report progress (shows percentage with `total`, byte count without) | None |
| `ctx:log(level, msg, fields?)` / `print(...)` | Emit millisecond-timestamped log (rate-limited at 1000/s, entry ≤ 4096 B) | None |
| `ctx:log_bytes(level, label, data, opts?)` | Emit bounded HEX dump (`opts.max_bytes?` defaults to 256) | `{logged_bytes, truncated}` |
| `ctx:fail(code, msg, details?)` | Latch irreversible failure and revoke runtime permissions (cannot be undone by `pcall`) | Never returns |

## Raw Link & Framed Channel (Interactive Protocol)

Each run may create either a `reader` or a `channel`, not both. Creating a second throws `OwnershipConflict`; `close()` does not reset ownership.

| Signature | Summary | Arguments / Return |
| --- | --- | --- |
| `ctx.link:info()` | Query link snapshot (`transport`/`session_id`/`datagram`/`peer`) | Read-only table |
| `ctx.link:reader(opts?)` | Create raw reader (`opts.mode`: `stream`/`packet`; UDP requires `packet`) | `Reader` |
| `ctx.link:send(data, opts?)` / `drain(opts?)` | Send raw bytes (≤ 65536 B; requires an active `reader`) / wait for host queue flush | `WriteReceipt` / status table |
| `reader:read_some(n, opts?)` / `read_exact(n, opts?)` | Stream read up to or exact `n` bytes (partial data preserved on timeout) | `Bytes` |
| `reader:read_until(delim, opts?)` | Read until delimiter (`max_bytes?`, `include_delimiter?` defaults to `true`) | `Bytes` |
| `reader:next(opts?)` | Read one datagram in packet mode | `Packet` |
| `reader:discard_buffer({reason})` / `close()` | Discard buffered data with explicit reason / close reader | `{bytes, packets}` / None |
| `ctx.link:channel(config)` | Create framed channel (`framer`, `max_frame_bytes?`, `checksum?`, `invalid_frame?="discard"`) | `Channel` |
| `ch:send(data, opts?)` / `next(opts?)` / `try_next(opts?)` | Send frame / read frame / read frame (returns `nil` only on `Timeout`) | `WriteReceipt` / `Frame?` |
| `ch:exchange(data, opts)` | Single-transaction request/response (`deadline`, `match(frame)` required; supports `attempt_timeout_ms?` & `retry?`) | `Frame` |
| `ch:close()` | Close channel and clear buffers (keeps physical connection open) | None |

- **Framer Kinds**: `fixed` (`size`), `length_prefix` (`width=1/2/4, endian="le"/"be"`), `length_field` (`offset, width, endian, adjustment, payload_offset?`), `delimiter` (`delimiter, include_delimiter?`), `datagram`, `custom` (`parse(buf)` returning `need_more` / `discard` / `frame`).
- **`exchange.retry`**: `max_attempts` (1–16 including initial attempt), `safety` (required for retries: `idempotent` or `deduplicated`), `backoff_ms`, `max_backoff_ms`, `jitter`.

## Interface Config, Control Lines & File I/O (Interactive Protocol)

| Signature | Summary | Arguments / Return |
| --- | --- | --- |
| `ctx.data_source:describe()` / `get_config()` | Query interface capabilities and read-only physical parameters | Read-only table |
| `ctx.data_source:get_runtime(keys?, opts?)` | Read live serial control lines (`cts`/`dsr`/`ri`/`cd`/`rts`/`dtr`) | `RuntimeState` |
| `ctx.data_source:set_runtime({serial={rts?, dtr?}}, opts?)` | Drive `rts`/`dtr` when not managed by hardware flow control (restored automatically on exit) | Receipt table |
| `ctx.inputs.file:info()` / `read(off, len, opts?)` / `chunks(opts)` | Read-only snapshot of input file (`input.file`, ≤ 16 MiB, chunk ≤ 65536 B) | File info / `Bytes` / iterator |
| `ctx.outputs.file:create(name, expected_size?)` / `write(data, opts?)` / `finish()` | Managed output file (`output.file`, ≤ 16 MiB, 1 file per run, 256 KiB flush, atomic `.part` commit) | `{file_name, path, ...}` |

## Resource Limits & Common Error Codes

- **Limits (`ctx.limits`)**: Source & single `Bytes` ≤ `1 MiB`; single frame/read/write ≤ `65536 B`; input/output file ≤ `16 MiB`; receive buffer ≤ `1 MiB` / `4096` items; result table ≤ `64 KiB`; worker memory `128 MiB`, continuous interactive compute `20M` instructions, max `4` concurrent workers (reaped via Windows Job Object).
- **Error Codes**: `Timeout`, `OutcomeUnknown`, `Cancelled` / `SessionLost`, `CapabilityDenied` / `DestinationUnavailable`, `ProtocolViolation`, `ConfigReadOnly` / `SettingReadOnly` / `SettingManagedByDriver` / `UnsupportedSetting`, `BufferOverflow` / `ResourceLimit`, `ChecksumMismatch` / `InvalidFrame` / `MatcherError`, `OwnershipConflict`, `RangeError` / `InvalidArgument`, `RuntimeUnavailable` / `ScriptError` / `HostError`.
