# Lua 使用说明

CloveCOM 内置独立 **「Lua」** 开发工具页（左侧导航 `开发工具 → Lua`，快捷键 `Ctrl+5`），统一管理两类 Lua 5.4.9 脚本：**交互协议** 与 **通用脚本**；完整函数清单见 [API说明](lua-host-api.md)。

## 脚本分类与存储管理

- **左侧双分组列表**：分为「交互协议」与「通用」两个可折叠分组，类别在创建或导入时确定，不支持互转。
- **统一脚本存储**：所有脚本以独立 `.lua` 文件加 `manifest.json` 持久化在应用数据目录的 `scripts/` 下；首次初始化自动预置 4 份交互协议（YMODEM 收发、原始二进制收发）和 1 份通用示例脚本。
- **自动归类导入**：点击「导入脚本」选择 `.lua` 文件时，若头部包含 `--[[protocol-config` 自动归入「交互协议」，否则归入「通用」。
- **编辑器快捷键**：`Ctrl+S` 保存、`Ctrl+F` / `Ctrl+H` 查找与替换、`Ctrl+Z` / `Ctrl+Y` 撤销重做、`Tab` / `Shift+Tab` 缩进与反缩进、通用脚本按 `F5` 直接运行当前草稿。

## 编写与运行「通用脚本」

通用脚本用于本地数据处理、帧拼装测试、校验计算、文件批处理等，无需 `protocol-config` 头部和 `return {run = run}`：

1. 在「Lua」页点击「新建脚本 → 通用脚本」。
2. 直接编写顶层 Lua 5.4 代码，可使用完整标准库（`io`/`os`/`package`/`require`/`coroutine`/`debug` 等）以及原生 `bytes.*`、`checksum.*`。
3. 点击工具栏 **「运行」**（或 `F5`）可直接执行**当前未保存草稿**，下方「输出」面板实时展示带时间戳的 `print` / `io.write` 与异常信息；点击「停止」可立即终止独立子进程。

```lua
local frame = bytes.from_hex("AA 55 01 04 11 22 33 44")
local crc = checksum.compute("crc16_modbus", frame)
print("原始帧:", frame:to_hex(), string.format("CRC16=0x%04X", crc))
```

## 编写、校验与执行「交互协议」

交互协议由 `ProtocolLibrary` 统一托管，面向全通信接口（串口、TCP 客户端/服务端、UDP）执行协议交互或文件传输：

1. 在「Lua」页新建「交互协议（普通交互 / 文件发送 / 文件接收）」，头部必须包含静态可解析的 `--[[protocol-config ...]]` JSON 元信息，末尾返回 `{run = run}`，成功必须显式返回 `{status = "success", ...}`。
2. 编辑并点击 **「保存」**；「校验」通过常驻进程静态检查 Lua 语法与头部配置，通过后缓存校验摘要（未改动免重复校验）。
3. 切到 **「接口通信」** 页打开连接，在底部扩展区切换到「文件传输」模式并选择类型（文件发送 / 文件接收 / 协议交互）与对应协议点击执行；运行期间持有协议租约（禁止删除，且草稿修改不影响在途任务），点击「日志」可查看毫秒级实时日志。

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
return {run = function(ctx)
  local reader = ctx.link:reader({mode = "stream"})
  ctx.link:send(bytes.from_hex("01 02"))
  local reply = reader:read_exact(4, {deadline = ctx.time:after(1000)})
  ctx:log_bytes("info", "应答", reply)
  return {status = "success", reply = reply:to_hex()}
end}
```

## 交互协议关键实践

- **头部字段**：`purpose` 必填（`control` / `file_send` / `file_receive`）；`runtime` 固定 `"lua54"`、`host_api` 固定 `"1.0"`；`required_capabilities` 按需声明 `link.raw`、`link.channel`、`input.file`、`output.file`、`data_source.*`；参数直接写为脚本顶部 `local` 常量，不支持 `ctx.params`。
- **接收所有者二选一**：单次运行只能用 `ctx.link:reader(...)` 或 `ctx.link:channel(...)` 之一；串口/TCP 默认 `stream`，UDP 必须 `packet` 或 `datagram` 通道；结构化协议优先用 `channel` + `exchange`。
- **文件收发与进度**：发送用 `ctx.inputs.file:chunks({chunk_bytes=1024})`；接收用 `ctx.outputs.file:create / write / finish` 并在返回表中附 `file_name`、`saved_path`；按确认进度调用 `ctx:progress`，总量未知时仅传 `completed`。
- **错误处理与取消**：`pcall` 捕获异常后仅对 `type(err)=="table" and err.code=="Timeout"` 等可恢复错误重试，其余继续 `error(err, 0)`；循环中定期调用 `ctx:check_cancelled()`；`ctx:fail` 不可被 `pcall` 撤销。
