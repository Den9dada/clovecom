const rawBinaryProtocolName = 'raw_binary_send.lua';

const rawBinaryLuaSource = r'''--[[protocol-config
{
  "display_name": "raw_binary_send.lua",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "file_send",
  "required_capabilities": ["input.file", "link.raw"]
}
]]
-- 原始二进制文件直传协议：无握手与协议帧封装，按固定块大小顺序发送原始字节流。
local CHUNK_BYTES = 1024
local SEND_TIMEOUT_MS = 10000

local function run(ctx)
  local file = ctx.inputs.file
  local info = file:info()
  local size = info.size
  local name = (info.display_name or ''):gsub('\\', '/'):match('([^/]+)$') or 'data.bin'
  ctx.link:reader()

  ctx:log('info', '开始二进制直传：' .. name .. '（' .. tostring(size) .. ' 字节）')
  local offset = 0
  while offset < size do
    local count = math.min(CHUNK_BYTES, size - offset)
    local chunk = file:read(offset, count)
    ctx.link:send(chunk, {deadline = ctx.time:after(SEND_TIMEOUT_MS)})
    offset = offset + count
    ctx:progress({completed = offset, total = size, stage = 'transfer'})
  end

  ctx.link:drain({deadline = ctx.time:after(SEND_TIMEOUT_MS)})
  ctx:progress({completed = size, total = size, stage = 'complete', message = '二进制文件传输完成'})
  return {status = 'success', bytes_sent = size, file_name = name}
end

return {run = run}
''';
