const rawBinaryReceiveProtocolName = 'raw_binary_receive.lua';

const rawBinaryReceiveLuaSource = r'''--[[protocol-config
{
  "display_name": "raw_binary_receive.lua",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "file_receive",
  "required_capabilities": ["output.file", "link.raw"]
}
]]
-- 原始二进制文件直收协议：无握手与协议帧封装，持续接收原始字节流，静默超时后落盘完成。
local FIRST_BYTE_TIMEOUT_MS = 30000 -- 等待首字节超时（毫秒）
local IDLE_TIMEOUT_MS = 2000        -- 接收中静默判结束超时（毫秒）
local READ_CHUNK_BYTES = 4096       -- 流式单次读取上限（字节）
local DEFAULT_FILE_NAME = 'received.bin'

local function run(ctx)
  local out = ctx.outputs.file
  local link_info = ctx.link:info()
  local is_datagram = link_info.datagram == true
  local reader = ctx.link:reader({mode = is_datagram and 'packet' or 'stream'})

  local function read_next(timeout_ms)
    local deadline = ctx.time:after(timeout_ms)
    local ok, result
    if is_datagram then
      ok, result = pcall(reader.next, reader, {deadline = deadline})
      if ok then return result.bytes end
    else
      ok, result = pcall(reader.read_some, reader, READ_CHUNK_BYTES, {deadline = deadline})
      if ok then return result end
    end
    if type(result) == 'table' and result.code == 'Timeout' then
      return nil
    end
    error(result, 0)
  end

  ctx:log('info', '等待对端发送二进制数据...')
  local first = read_next(FIRST_BYTE_TIMEOUT_MS)
  if not first or #first == 0 then
    ctx:fail('ReceiveTimeout', '等待首字节超时，未收到任何数据')
  end

  local created = out:create(DEFAULT_FILE_NAME)
  local saved_name = created.file_name or DEFAULT_FILE_NAME
  out:write(first)
  local received = #first
  local last_report_bytes = received
  local last_report_ms = ctx.time:now().milliseconds
  ctx:log('info', '开始接收文件：' .. saved_name)
  ctx:progress({completed = received, stage = 'transfer'})

  while true do
    ctx:check_cancelled()
    local chunk = read_next(IDLE_TIMEOUT_MS)
    if not chunk then break end
    if #chunk > 0 then
      out:write(chunk)
      received = received + #chunk
      local now = ctx.time:now().milliseconds
      if received - last_report_bytes >= 8192 or now - last_report_ms >= 100 then
        last_report_bytes = received
        last_report_ms = now
        ctx:progress({completed = received, stage = 'transfer'})
      end
    end
  end

  local finished = out:finish()
  ctx:log('info', '接收完成，共写入 ' .. tostring(received) .. ' 字节')
  ctx:progress({
    completed = received,
    total = received,
    stage = 'complete',
    message = '二进制文件接收完成',
  })
  return {
    status = 'success',
    bytes_received = received,
    file_name = saved_name,
    saved_path = finished.path,
  }
end

return {run = run}
''';
