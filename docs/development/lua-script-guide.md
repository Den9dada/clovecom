# Lua 交互协议使用说明

适用 Lua 5.4.9、UTF-8 单文件协议，宿主接口版本 1.0。交互协议是面向全应用通信接口（串口、TCP 客户端、TCP 服务端、UDP）的通用收发状态机与文件传输编辑工具；函数声明、参数和返回值见[API说明](lua-host-api.md)。

## 创建、保存与运行

1. 在协议编辑页切换到“交互协议”，新建普通交互（`control`）、文件发送（`file_send`）或文件接收（`file_receive`）脚本，也可以导入 `.lua` 文件。
2. 编辑并保存脚本。“校验”通过常驻轻量语法校验进程静态检查 Lua 语法与头部 `protocol-config` JSON 元信息，不执行 `run`，不连接通信接口；校验通过后会记录校验摘要，内容未改动时免重复校验。
3. 在接口通信会话区打开连接后，将底部扩展区切换到“文件传输”模式，按类型（文件发送 / 文件接收 / 协议交互）直接从协议库选择已保存的交互协议执行；快捷指令的“文件”条目也直接复用协议库中的文件发送协议。
4. 协议运行期间独占会话的协议发送通道，同时数据视图仍可实时观察原始收发字节；点击扩展区右上角“日志”按键可查看实时毫秒级时间戳日志，双击时间戳可将调试数据区定位到相同时刻。

协议库是全应用所有交互协议的唯一持久化来源。编辑草稿与已保存快照彼此隔离；运行中的协议任务持有协议租约，租约存续期间禁止删除对应协议，且修改草稿不会影响正在执行的任务。允许保存或导出含错误的草稿，但只有通过校验的已保存协议才能执行。

## 编写完整脚本

脚本头部必须是前导 `protocol-config` JSON 注释。脚本返回含 `run` 函数的表，入口由宿主调用；不要在顶层代码执行阻塞或通信操作。流程成功必须明确返回 `status="success"`，仅打印日志或上报 100% 进度不会判定为成功。

```lua
--[[protocol-config
{
  "display_name": "设备查询",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "control",
  "required_capabilities": ["link.raw"],
  "limits": {"run_timeout_ms": 30000}
}
]]
return {run=function(ctx)
  local reader = ctx.link:reader({mode="stream"})
  ctx.link:send(bytes.from_hex("01 02"))
  local reply = reader:read_exact(4, {deadline=ctx.time:after(1000)})
  ctx:log_bytes("info", "应答", reply)
  return {status="success", reply=reply:to_hex()}
end}
```

流程参数（地址、超时、重试次数、帧格式常量等）直接写在 Lua 代码中修改，不支持界面自动生成参数表单或 `ctx.params`。脚本运行在独立隔离工作进程中，不提供 `io` / `os` / `package` / `debug` / `require`，不能直接访问任意本地路径；文件读写均通过宿主提供的 `ctx.inputs.file` 与 `ctx.outputs.file` 受控完成。

## 头部配置与能力声明

头部 `protocol-config` 仅做静态解析，不通过执行 Lua 获取元信息。关键字段说明如下：

- `purpose`：必填，支持 `control`（协议交互）、`file_send`（文件发送）与 `file_receive`（文件接收）。
- 接口适用性：交互协议默认适用于所有通信接口（串口、TCP、UDP），不再限制传输接口类型。
- `runtime` 与 `host_api`：当前固定为 `"lua54"` 与 `"1.0"`。
- `limits.run_timeout_ms`：本次流程总超时（毫秒），范围 1～86400000，默认 3600000（1 小时）。
- `required_capabilities`：声明启动前必须具备的宿主能力，包含 `link.raw`、`link.channel`、`data_source.config.read`、`data_source.runtime.read`、`data_source.runtime.serial.lines`、`input.file`、`output.file`。可选能力应在脚本内先用 `ctx:has_capability(name)` 判断。
- `data_source`：可选静态元信息（如 `runtime_initial` 声明串口运行初期的 `rts` / `dtr` 布尔控制线初值，任务结束后由宿主恢复基线）。

## 选择原始读取或通道成帧

同一运行只能创建一个接收所有者：`reader` 或 `channel`，不得同时创建或关闭后换用另一个。

串口与 TCP 可用 `stream` 读取器按需读取字节：`read_some` 返回当前可读部分，`read_exact` 等待精确长度（超时保留半包），`read_until` 读取到指定分隔符。丢弃缓冲必须显式说明原因，不应靠定期清空缓冲掩盖协议错误。

UDP 必须按 `packet` 读取或使用 `datagram` 通道，一个数据报不会与另一数据报合并。发送目标固定为当前会话连接配置的对端，不能用 `send_to` 临时切换目的地址。

常见结构化协议优先使用 `channel`：固定长度选 `fixed`；前导长度选 `length_prefix`；帧内长度字段选 `length_field`；结束分隔符选 `delimiter`；复杂帧选 `custom`。`custom` 解析器必须返回 `need_more`、`discard` 或 `frame` 及精确的 `consumed` 字节数，半包返回 `need_more` 而非误丢弃。

## 请求应答、超时和重试

```lua
local ch = ctx.link:channel({
  framer={kind="length_prefix", width=2, endian="be"}
})
local response = ch:exchange(bytes.from_hex("01 02"), {
  deadline=ctx.time:after(5000),
  attempt_timeout_ms=1000,
  retry={max_attempts=3, safety="idempotent", backoff_ms=100},
  match=function(frame) return frame.data:u8(0)==0x81 end
})
ctx:log_bytes("info", "匹配应答", response.data)
```

`exchange` 必须提供总期限和匹配器。匹配器应校验功能码、事务序号或地址等关键字段，不能仅因收到任意数据即判定成功。每个通道同时只能有一个请求应答事务。

`max_attempts` 包含首次发送，默认 1；多次尝试必须声明 `idempotent` 或 `deduplicated`。发送完成仅表示传输层接受写入，不代表对端确认；`OutcomeUnknown` 表示对端可能已执行，不能无条件重发有副作用的命令。

时间单位均为毫秒。`ctx.time:now()`、`ctx.time:after()` 与 `ctx.time:remaining_ms()` 均在原生 C 本地执行，无跨进程开销，可在循环中高频调用；但不要用 `now()` 观察值充当期限。`send` 等带 `deadline` 的操作会将剩余超时直接透传给底层传输通道。`try_next` 仅将 `Timeout` 转为 `nil`，其它错误继续抛出。

## 二进制数据与校验

所有 `Bytes` 偏移从 0 开始，长度按字节计。`Bytes` 不可变；列表与 `unpack` 返回的 `values` 使用 Lua 的 1 起始索引。

```lua
local header = bytes.pack(">I2I4", 16, 1024)
local payload = bytes.from_hex("01 02 03 04")
local body = bytes.concat({header, payload})
local crc = checksum.compute("crc16_modbus", body)
local packet = bytes.concat({body, bytes.pack("<I2", crc)})
```

`bytes.pack` / `bytes.unpack` 必须显式指定大小端（`<` 或 `>`）。`bytes` 的 Hex/Base64/切片/拼接与 `checksum.compute`（支持 `crc16_modbus`、`crc16_xmodem`、`crc32`、`sum8`、`xor8`）均由原生 C 查表实现，建议优先调用而非手写纯 Lua 循环。通道可配置 `checksum` 自动附加并校验尾部校验字段；若校验覆盖帧头或特殊范围，应在脚本内手动计算和验证。64 位整数按位模式处理，不转浮点以避免精度损失。

## 接口查询与运行时控制

可通过 `ctx.data_source:describe()` 与 `ctx.data_source:get_config()` 查询当前通信连接的类型与物理参数；脚本不能修改持久连接配置。串口会话运行时已完整接入 Win32 信号线控制，可通过 `get_runtime` 读取 `cts`/`dsr`/`ri`/`cd`/`rts`/`dtr`，并通过 `set_runtime` 控制未被硬件流控接管的 `rts`/`dtr`，任务结束后宿主会自动恢复运行前基线。

```lua
local config = ctx.data_source:get_config()
ctx:log("info", "当前接口", {kind=config.kind})
local state = ctx.data_source:get_runtime(nil, {deadline=ctx.time:after(1000)})
ctx:log("info", "运行时状态", state.values)
```

## 文件输入、文件输出与进度日志

待发送文件通过只读句柄 `ctx.inputs.file` 分块读取（能力 `input.file`）；文件接收通过受控句柄 `ctx.outputs.file` 写入宿主指定目录（能力 `output.file`）。在“协议交互”模式下，用户也可以同时提供发送文件与接收目录。

```lua
-- 文件发送示例
ctx:require_capability("input.file")
local file = ctx.inputs.file
local info = file:info()
for block in file:chunks({chunk_bytes=1024}) do
  ctx:check_cancelled()
  ctx.link:send(block.data)
  ctx:progress({completed=block.offset + #block.data, total=info.size, stage="send"})
end
```

```lua
-- 文件接收示例
ctx:require_capability("output.file")
local out = ctx.outputs.file
local created = out:create("received.bin")
out:write(bytes.from_hex("01 02 03 04"))
local saved = out:finish()
return {status="success", file_name=saved.file_name, saved_path=saved.path}
```

按对端实际确认的字节数或步骤调用 `ctx:progress`，避免逐字节高频刷日志（日志独立限流 1000 条/秒，不影响正常收发吞吐）。总量已知时同时提供整数 `completed` 与 `total` 更新百分比；总量未知时仅提供 `completed`（或 `total=0`）以已传输字节数更新流式进度。进度到 100% 后仍需确认协议结束应答再返回 `status="success"`。

```lua
ctx:progress({completed=3, total=10, stage="transfer", message="已确认 3 块"})
ctx:log("info", "等待应答", {attempt=1, seq=3})
ctx:log_bytes("debug", "接收", bytes.from_hex("01 02"), {max_bytes=128})
```

## 错误处理、停止与资源限制

宿主错误通常为 `{code, message, details}` 表，Lua 自身 `assert` / `error` 也可能产生字符串。使用 `pcall` 捕获后应先判断错误类型与 `code`，仅对明确可恢复的错误（如 `Timeout`）做重试处理，其它错误继续抛出。

```lua
local ok, result = pcall(function()
  return ch:next({deadline=ctx.time:after(1000)})
end)
if not ok then
  if type(result)=="table" and result.code=="Timeout" then
    ctx:log("warning", "等待应答超时")
  else
    error(result, 0)
  end
end
```

`ctx:fail` 会锁存不可逆失败，无法通过 `pcall` 撤销。停止任务时宿主先撤销发送权限、终止工作进程并等待在途写与控制线恢复后释放会话通道；正常完成或取消不会主动断开底层通信连接。

源码和单个 `Bytes` 最大 1 MiB；单帧、单次发送和单块文件读取最大 65536 字节；单次输入或输出文件最大 16 MiB（输出每 256 KiB 自动刷盘背压）；接收/成帧队列总字节预算 1 MiB，最多 4096 项；返回结果最大 64 KiB。工作进程采用二进制长度前缀帧与宿主通信并受 Windows Job Object 托管，内存预算 128 MiB，连续计算预算 2000 万 Lua 指令（仅阻塞/I/O 操作重置），并发执行工作进程上限 4 个。

协议库默认预置「标准 YMODEM 发送」「标准 YMODEM 接收」「原始二进制发送」「原始二进制接收」四份可参考和编辑的通用交互协议脚本，可直接复制或按实际设备协议改写。
