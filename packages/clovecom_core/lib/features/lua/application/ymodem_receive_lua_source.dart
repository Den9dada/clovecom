const ymodemReceiveProtocolName = 'ymodem_receive.lua';

const ymodemReceiveLuaSource = r'''--[[protocol-config
{
  "display_name": "ymodem_receive.lua",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "file_receive",
  "required_capabilities": ["output.file", "link.raw"]
}
]]
-- 标准单文件 YMODEM 批接收：发送 'C' -> 接收文件头 -> 接收数据块 -> EOT -> 空文件名结束块。
local HANDSHAKE_INTERVAL_MS = 3000
local HANDSHAKE_ATTEMPTS = 20
local BLOCK_TIMEOUT_MS = 10000
local MAX_BLOCK_RETRIES = 10
local SOH, STX, EOT, ACK, NAK, CAN, C = 1, 2, 4, 6, 21, 24, 67

local function parse_header(payload)
  local zero = payload:find('\0', 1, true)
  if not zero or zero == 1 then return '', nil end
  local name = payload:sub(1, zero - 1)
  local rest = payload:sub(zero + 1)
  local size_str = rest:match('^(%d+)')
  local size = size_str and tonumber(size_str) or nil
  return name, size
end

local function run(ctx)
  local out = ctx.outputs.file
  local reader = ctx.link:reader()

  local function send_byte(b)
    ctx.link:send(bytes.from_string(string.char(b)), {deadline=ctx.time:after(3000)})
  end

  local function read_block(timeout_ms)
    local deadline = ctx.time:after(timeout_ms)
    local can_count = 0
    while true do
      local ok, head = pcall(reader.read_exact, reader, 1, {deadline=deadline})
      if not ok then
        if type(head) == 'table' and head.code == 'Timeout' then return 'timeout' end
        error(head, 0)
      end
      local ch = head:u8(0)
      if ch == CAN then
        can_count = can_count + 1
        if can_count >= 2 then error({code='RemoteCancelled', message='发送端取消传输'}, 0) end
      elseif ch == EOT then
        return 'eot'
      elseif ch == SOH or ch == STX then
        local payload_len = ch == STX and 1024 or 128
        local ok_body, body = pcall(reader.read_exact, reader, 2 + payload_len + 2, {deadline=deadline})
        if not ok_body then
          if type(body) == 'table' and body.code == 'Timeout' then return 'bad' end
          error(body, 0)
        end
        local seq, inv = body:u8(0), body:u8(1)
        if ((seq + inv) & 0xff) ~= 0xff then return 'bad' end
        local payload_bytes = body:slice(2, payload_len)
        local expected_crc = body:u16_be(2 + payload_len)
        if not checksum.verify('crc16_xmodem', payload_bytes, expected_crc) then return 'bad' end
        return 'block', seq, payload_bytes:to_string()
      else
        can_count = 0
      end
    end
  end

  local function receive()
    ctx:log('info', '正在请求发送端发起 YMODEM 传输')
    local header_payload
    for attempt = 1, HANDSHAKE_ATTEMPTS do
      send_byte(C)
      local kind, seq, payload = read_block(HANDSHAKE_INTERVAL_MS)
      if kind == 'block' and seq == 0 then
        header_payload = payload
        break
      elseif kind == 'bad' then
        send_byte(NAK)
      end
      ctx:log('debug', '等待文件头握手', {attempt=attempt})
    end
    if not header_payload then
      error({code='HandshakeTimeout', message='未收到发送端 YMODEM 文件头'}, 0)
    end

    local file_name, expected_size = parse_header(header_payload)
    if file_name == '' then
      send_byte(ACK)
      error({code='EmptyBatch', message='发送端发送了空文件头'}, 0)
    end

    local created = out:create(file_name, expected_size)
    local saved_name = created.file_name or file_name
    ctx:log('info', '开始接收文件：' .. saved_name, {size=expected_size})
    send_byte(ACK)
    send_byte(C)

    local expected_seq = 1
    local received = 0
    local retries = 0
    while true do
      local kind, seq, payload = read_block(BLOCK_TIMEOUT_MS)
      if kind == 'eot' then
        send_byte(ACK)
        break
      elseif kind == 'block' then
        if seq == expected_seq then
          retries = 0
          local chunk = payload
          if expected_size and received + #chunk > expected_size then
            chunk = chunk:sub(1, math.max(0, expected_size - received))
          end
          if #chunk > 0 then
            out:write(bytes.from_string(chunk))
            received = received + #chunk
          end
          expected_seq = (expected_seq + 1) & 0xff
          send_byte(ACK)
          if expected_size and expected_size > 0 then
            ctx:progress({completed=received, total=expected_size, stage='transfer'})
          else
            ctx:progress({completed=received, stage='transfer'})
          end
        elseif seq == ((expected_seq - 1) & 0xff) then
          send_byte(ACK)
        else
          retries = retries + 1
          if retries > MAX_BLOCK_RETRIES then
            error({code='SequenceError', message='数据块序号错误且重试耗尽'}, 0)
          end
          send_byte(NAK)
        end
      else
        retries = retries + 1
        if retries > MAX_BLOCK_RETRIES then
          error({code='RetryExhausted', message='接收数据块超时或校验错误次数过多'}, 0)
        end
        send_byte(NAK)
      end
    end

    -- 批传输结束块：发送 'C' 等待空文件头并回复 ACK。
    send_byte(C)
    local end_kind, end_seq = read_block(BLOCK_TIMEOUT_MS)
    if end_kind == 'block' and end_seq == 0 then
      send_byte(ACK)
    end

    local finished = out:finish()
    ctx:progress({
      completed=received,
      total=expected_size or received,
      stage='complete',
      message='YMODEM 接收完成',
    })
    return {
      status='success',
      bytes_received=received,
      file_name=saved_name,
      saved_path=finished.path,
    }
  end

  local ok, result = pcall(receive)
  if not ok then
    pcall(ctx.link.send, ctx.link, bytes.from_hex('1818'), {deadline=ctx.time:after(1000)})
    if type(result) == 'table' then
      ctx:fail(result.code or 'YmodemReceiveFailed', result.message or 'YMODEM 接收失败')
    end
    ctx:fail('YmodemReceiveFailed', tostring(result))
  end
  return result
end
return {run=run}
''';
