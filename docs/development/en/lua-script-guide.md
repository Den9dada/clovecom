# Lua Script Guide

CloveCOM includes a dedicated **Lua** workspace (left navigation `Tools → Lua`, shortcut `Ctrl+5`) for managing two kinds of Lua 5.4.9 scripts: **Interactive Protocols** and **General Scripts**. See the [API Reference](lua-host-api.md) for the complete function listing.

## Script Categories & Storage

- **Two-Group Sidebar**: Scripts are grouped into collapsible **Interactive Protocols** and **General Scripts** sections. Category is fixed on creation or import and cannot be converted.
- **Unified Script Store**: Scripts are persisted as individual `.lua` files alongside `manifest.json` under `scripts/` in the application data directory. First launch seeds 4 built-in Interactive Protocols (YMODEM send/receive, raw binary send/receive) and 1 sample General Script.
- **Auto-Categorized Import**: Clicking **Import Script** inspects the file header—scripts containing `--[[protocol-config` are imported as Interactive Protocols; all others as General Scripts.
- **Editor Shortcuts**: `Ctrl+S` save, `Ctrl+F` / `Ctrl+H` find and replace, `Ctrl+Z` / `Ctrl+Y` undo/redo, `Tab` / `Shift+Tab` indent/outdent, and `F5` to run the current General Script draft.

## Writing & Running General Scripts

General Scripts target local data processing, frame assembly tests, checksum computation, and batch file conversion. They do not require a `protocol-config` header or `return {run = run}`:

1. In **Lua**, click **New Script → General Script**.
2. Write standard top-level Lua 5.4 code with full standard library access (`io`/`os`/`package`/`require`/`coroutine`/`debug`) plus native `bytes.*` and `checksum.*`.
3. Click **Run** (or press `F5`) to execute the **current unsaved draft** immediately. The **Output** panel streams timestamped `print` / `io.write` lines and errors; click **Stop** to terminate the worker process immediately.

```lua
local frame = bytes.from_hex("AA 55 01 04 11 22 33 44")
local crc = checksum.compute("crc16_modbus", frame)
print("Raw frame:", frame:to_hex(), string.format("CRC16=0x%04X", crc))
```

## Writing, Validating & Running Interactive Protocols

Interactive Protocols are managed by `ProtocolLibrary` and run over any Communication Interface (Serial, TCP Client/Server, UDP, RTT) for protocol exchanges or file transfers:

1. In **Lua**, create an **Interactive Protocol** (`Control` / `File Send` / `File Receive`). The header must include a statically parseable `--[[protocol-config ...]]` JSON block, end with `return {run = run}`, and explicitly return `{status = "success", ...}` on success.
2. Edit and click **Save**. **Validate** checks Lua syntax and header metadata in a resident worker and caches the validation digest so unchanged scripts skip re-validation.
3. Open a Connection in **Interfaces**, switch the bottom drawer to **File Transfer**, pick the mode and protocol, and run. Active tasks hold a **Protocol Lease** (preventing deletion while isolating in-flight runs from draft edits); click **Log** for millisecond-level live logs.

```lua
--[[protocol-config
{
  "display_name": "Device Query",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "control",
  "required_capabilities": ["link.raw"],
  "limits": {"run_timeout_ms": 30000}
}
]]
return {run = function(ctx)
  local reader = ctx.link:reader({mode = "stream"})
  ctx.link:send(bytes.from_hex("01 02"))
  local reply = reader:read_exact(4, {deadline = ctx.time:after(1000)})
  ctx:log_bytes("info", "Reply", reply)
  return {status = "success", reply = reply:to_hex()}
end}
```

## Interactive Protocol Best Practices

- **Header Fields**: `purpose` is required (`control` / `file_send` / `file_receive`); `runtime` must be `"lua54"` and `host_api` `"1.0"`. Declare only needed `required_capabilities` (`link.raw`, `link.channel`, `input.file`, `output.file`, `data_source.*`). Define tunable parameters as top-level `local` constants (`ctx.params` is not supported).
- **Exclusive Receive Ownership**: Use either `ctx.link:reader(...)` or `ctx.link:channel(...)` per run. Serial/TCP default to `stream`; UDP requires `packet` or a `datagram` channel. Prefer `channel` + `exchange` for structured protocols.
- **File Transfers & Progress**: Send via `ctx.inputs.file:chunks({chunk_bytes=1024})`; receive via `ctx.outputs.file:create / write / finish` and return `file_name` and `saved_path`. Report confirmed progress via `ctx:progress` (omit `total` when unknown).
- **Error Handling & Cancellation**: Inside `pcall`, only retry explicitly recoverable errors such as `type(err)=="table" and err.code=="Timeout"`, rethrowing everything else via `error(err, 0)`. Poll `ctx:check_cancelled()` in loops. `ctx:fail` cannot be undone by `pcall`.
