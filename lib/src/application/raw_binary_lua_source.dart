// 与 assets/protocols/raw_binary.lua 保持一致。
const rawBinaryProtocolName = '二进制传输协议—Lua';

const rawBinaryLuaSource = r'''--[[clovertls-config
{
  "display_name": "二进制传输协议",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "upgrade",
  "transports": ["serial", "tcp", "udp"],
  "required_capabilities": ["input.firmware", "link.raw"],
  "upgrade": {"owns_device_liveness": false, "supports_direct": true}
}
]]
-- 原始二进制文件直传协议：无握手与协议帧封装，按固定块大小顺序发送原始字节流。
local CHUNK_BYTES = 1024
local SEND_TIMEOUT_MS = 10000

local function run(ctx)
  local firmware = ctx.inputs.firmware
  local info = firmware:info()
  local size = info.size
  local name = (info.display_name or ''):gsub('\\', '/'):match('([^/]+)$') or 'data.bin'

  ctx:log('info', '开始二进制直传：' .. name .. '（' .. tostring(size) .. ' 字节）')
  local offset = 0
  while offset < size do
    local count = math.min(CHUNK_BYTES, size - offset)
    local chunk = firmware:read(offset, count)
    ctx.link:send(chunk, {deadline = ctx.time:after(SEND_TIMEOUT_MS)})
    offset = offset + count
    ctx:progress({completed = offset, total = size, stage = 'transfer'})
  end

  ctx:progress({completed = size, total = size, stage = 'complete', message = '二进制文件传输完成'})
  return {status = 'success', bytes_sent = size, file_name = name}
end

return {run = run}
''';
