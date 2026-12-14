-- 私有工作进程 SDK。协议只获得末尾构造的受限环境，不获得此文件的 IO/调试能力。
local host_new, host_raw, host_is = __host_bytes_new, __host_bytes_raw, __host_bytes_is
local host_methods, host_equals = __host_bytes_methods, __host_bytes_equals
local host_slice, host_concat = __host_bytes_slice, __host_bytes_concat
local host_from_hex, host_to_hex = __host_bytes_from_hex, __host_bytes_to_hex
local host_from_b64, host_to_b64 = __host_bytes_from_base64, __host_bytes_to_base64
local host_checksum, host_time_now = __host_checksum, __host_time_now
local host_buf_new = __host_buf_new
local ipc_send, ipc_recv = __host_ipc_send, __host_ipc_recv
local host_mode = __host_mode

local FRAME_JSON_REQ = 0x01
local FRAME_JSON_RESP = 0x02
local FRAME_SEND_REQ = 0x10
local FRAME_RECV_REQ = 0x11
local FRAME_RECV_RESP = 0x12
local FRAME_FILE_READ_REQ = 0x13
local FRAME_BYTES_RESP = 0x14
local FRAME_OUTPUT_WRITE_REQ = 0x15
local FRAME_ERROR_RESP = 0x16
local FRAME_RECV_STREAM_REQ = 0x17
local FRAME_VALIDATE_REQ = 0x20
local FRAME_VALIDATE_RESP = 0x21

local json = {}
local null = {}
local function encode(v, seen)
  local t = type(v)
  if v == nil or v == null then return "null" end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    assert(v == v and v ~= math.huge and v ~= -math.huge, "JSON 数值必须有限")
    assert(math.abs(v) <= 9007199254740991, "JSON 整数超出精度范围")
    return tostring(v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%z\1-\31\\"]', function(c)
      return ({['"']='\\"', ['\\']='\\\\', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t'})[c]
        or string.format('\\u%04x', c:byte())
    end) .. '"'
  end
  if host_is(v) then
    return encode({type="bytes",hex=host_to_hex(v)}, seen)
  end
  assert(t == "table", "结果包含不可序列化的值")
  seen = seen or {}; assert(not seen[v], "结果包含循环引用"); seen[v] = true
  local count, array = 0, true
  for k in pairs(v) do count=count+1; if type(k)~="number" or k<1 or k%1~=0 then array=false end end
  array = array and count > 0 and count == #v
  local out = {}
  if array then for i=1,#v do out[#out+1]=encode(v[i],seen) end
  else for k,x in pairs(v) do assert(type(k)=="string", "结果对象键必须为字符串"); out[#out+1]=encode(k)..":"..encode(x,seen) end end
  seen[v] = nil
  return (array and "[" or "{") .. table.concat(out,",") .. (array and "]" or "}")
end
json.encode = encode
function json.decode(s)
  local p, depth = 1, 0
  local function ws() local _,b=s:find('^[ \t\r\n]*',p); p=(b or p-1)+1 end
  local value
  local function str()
    assert(s:sub(p,p)=='"'); p=p+1; local out={}
    while p<=#s do
      local c=s:sub(p,p); p=p+1
      if c=='"' then return table.concat(out) end
      if c=='\\' then
        local e=s:sub(p,p); p=p+1
        local map={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
        if e=='u' then
          local h=s:sub(p,p+3); assert(h:match('^%x%x%x%x$'),"无效 Unicode 转义")
          local n=tonumber(h,16); p=p+4
          if n>=0xD800 and n<=0xDBFF then
            assert(s:sub(p,p+1)=='\\u',"缺少低代理项"); p=p+2
            local low=tonumber(s:sub(p,p+3),16); p=p+4
            assert(low and low>=0xDC00 and low<=0xDFFF,"无效低代理项")
            n=0x10000+(n-0xD800)*1024+low-0xDC00
          end
          assert(n<0xD800 or n>0xDFFF,"孤立代理项"); out[#out+1]=utf8.char(n)
        else assert(map[e],"无效 JSON 转义"); out[#out+1]=map[e] end
      else assert(c:byte()>=32,"JSON 字符串含控制字符"); out[#out+1]=c end
    end
    error("JSON 字符串未结束")
  end
  value=function()
    ws(); depth=depth+1; assert(depth<=64,"JSON 嵌套过深")
    local c=s:sub(p,p); local result
    if c=='"' then result=str()
    elseif c=='{' or c=='[' then
      p=p+1; result={}; ws(); local close=c=='{' and '}' or ']'
      if s:sub(p,p)~=close then
        repeat
          local key
          if c=='{' then ws(); key=str(); ws(); assert(s:sub(p,p)==':'); p=p+1 end
          local x=value(); if c=='{' then result[key]=x else result[#result+1]=x end
          ws(); local sep=s:sub(p,p); if sep~=',' then break end; p=p+1
        until false
      end
      assert(s:sub(p,p)==close,"JSON 缺少结束符"); p=p+1
    elseif s:sub(p,p+3)=='true' then result=true; p=p+4
    elseif s:sub(p,p+4)=='false' then result=false; p=p+5
    elseif s:sub(p,p+3)=='null' then result=null; p=p+4
    else
      local n=s:match('^-?%d+%.?%d*[eE]?[+-]?%d*',p)
      assert(n and tonumber(n),"无效 JSON 值"); result=tonumber(n); p=p+#n
    end
    depth=depth-1; return result
  end
  local result=value(); ws(); assert(p>#s,"JSON 存在尾随内容"); return result
end

-- 常驻只读语法校验服务：仅编译不执行用户代码，避免每次编辑器防抖冷启动 OS 进程。
if host_mode == 'check_server' then
  local empty_env = {}
  while true do
    local ftype, fid, body = ipc_recv()
    if not ftype then return end
    if ftype ~= FRAME_VALIDATE_REQ then
      ipc_send(FRAME_ERROR_RESP, fid, json.encode({code='ProtocolViolation',message='无效校验帧'}))
    else
      local source = (body or ''):gsub('^\239\187\191', '')
      local chunk, syntax = load(source, '@protocol.lua', 't', empty_env)
      ipc_send(FRAME_VALIDATE_RESP, fid, json.encode({valid=chunk~=nil, error=syntax}))
    end
  end
end

local init_type, init_id, init_body = ipc_recv()
assert(init_type == FRAME_JSON_RESP, "缺少运行输入")
local initial = json.decode(init_body)

if host_mode == 'check' then
  local user_source = (initial.source or ''):gsub('^\239\187\191', '')
  local chunk, syntax = load(user_source, '@protocol.lua', 't', {})
  ipc_send(FRAME_VALIDATE_RESP, init_id or 0, json.encode({valid=chunk~=nil, error=syntax}))
  return
end

local function raise(code,message,details)
  error({code=code,message=message,details=details},0)
end
local function integer(n,name,min,max)
  if type(n)~="number" or n%1~=0 or n<(min or 0) or n>(max or 9007199254740991) then
    raise("InvalidArgument",(name or "数值").." 超出范围")
  end
  return n
end
local function readonly(v)
  if v==null then return nil end
  if type(v)~="table" then return v end
  local backing={}; for k,x in pairs(v) do backing[k]=readonly(x) end
  return setmetatable({}, {__index=backing,__newindex=function() raise("InvalidArgument","值只读") end,
    __pairs=function() return next,backing,nil end,__len=function() return #backing end,__metatable=false})
end

local operations, work = 0, 0
local function expect_reply(expected_id)
  local ftype, fid, body, extra = ipc_recv()
  if not ftype then raise("Cancelled","宿主已关闭运行") end
  assert(fid == expected_id, "IPC 请求编号不一致")
  if ftype == FRAME_ERROR_RESP then
    error(json.decode(body), 0)
  end
  return ftype, body, extra
end

local function request(op, args, reset_work)
  operations = operations + 1
  if reset_work then work = 0 end
  ipc_send(FRAME_JSON_REQ, operations, json.encode({op=op, args=args or {}}))
  local ftype, body = expect_reply(operations)
  assert(ftype == FRAME_JSON_RESP, "IPC 响应类型不匹配")
  local reply = json.decode(body)
  if not reply.ok then error(reply.error, 0) end
  if reply.value == null then return nil end
  return reply.value
end

local function instruction_hook()
  work = work + 10000
  if work > 20000000 then raise("ResourceLimit","脚本连续计算超过指令预算") end
end

local bytes, methods = {}, {}
function bytes.from_string(s) assert(type(s)=="string","需要二进制字符串"); return host_new(s) end
function bytes.from_utf8(s) assert(utf8.len(s),"无效 UTF-8"); return host_new(s) end
function bytes.from_hex(s)
  assert(type(s)=="string","Hex 必须为文本")
  local ok, result = pcall(host_from_hex, s)
  if not ok then raise("InvalidArgument", "无效 Hex") end
  return result
end
function bytes.from_base64(s)
  assert(type(s)=='string', "无效 Base64")
  local ok, result = pcall(host_from_b64, s)
  if not ok then raise("InvalidArgument", "无效 Base64") end
  return result
end
function bytes.concat(parts)
  assert(type(parts)=="table","需要 Bytes 列表")
  return host_concat(parts)
end
local function format_check(f)
  assert(type(f)=="string" and (f:sub(1,1)=='<' or f:sub(1,1)=='>'),"格式必须显式指定大小端")
  assert(not f:find('[=jJTn]'),"禁止平台相关打包格式")
end
function bytes.pack(f,...) format_check(f); return host_new(string.pack(f,...)) end
function bytes.unpack(f,b,offset)
  format_check(f); offset=integer(offset or 0,"偏移",0,#b)
  local values={string.unpack(f,host_raw(b),offset+1)}; local next_offset=table.remove(values)-1
  return {values=values,next_offset=next_offset}
end
function methods:len() return #self end
function methods:to_string() return host_raw(self) end
function methods:to_utf8() local s=host_raw(self); assert(utf8.len(s),"无效 UTF-8"); return s end
function methods:to_hex() return host_to_hex(self) end
function methods:to_base64() return host_to_b64(self) end
function methods:slice(offset,length)
  integer(offset,"偏移",0,#self); integer(length,"长度",0,#self-offset)
  return host_slice(self, offset, length)
end
function methods:equals(b) return host_equals(self, b) end
local formats={u8='I1',i8='i1',u16_le='<I2',u16_be='>I2',u32_le='<I4',u32_be='>I4',
  i64_le='<i8',i64_be='>i8',u64_le='<I8',u64_be='>I8',
  i16_le='<i2',i16_be='>i2',i32_le='<i4',i32_be='>i4',f32_le='<f',f32_be='>f',f64_le='<d',f64_be='>d'}
for name,f in pairs(formats) do
  methods[name]=function(b,offset)
    integer(offset,"偏移",0,#b-string.packsize(f)); local v=string.unpack(f,host_raw(b),offset+1); return v
  end
end
host_methods(methods)

local checksum={}
function checksum.compute(profile, b)
  assert(type(profile)=="string", "不支持的校验 profile")
  return host_checksum(profile, b)
end
function checksum.verify(profile, b, expected) return checksum.compute(profile, b) == expected end

-- 通用 Lua 脚本运行模式：开放完整 Lua 5.4 标准库与 bytes/checksum 扩展库，
-- 通过独立子进程与二进制 IPC 隔离控制台输出，避免污染 stdout 协议帧。
if host_mode == 'run_general' then
  for _, internal_name in ipairs({
    '__host_bytes_new', '__host_bytes_raw', '__host_bytes_is', '__host_bytes_methods',
    '__host_bytes_equals', '__host_bytes_slice', '__host_bytes_concat',
    '__host_bytes_from_hex', '__host_bytes_to_hex', '__host_bytes_from_base64',
    '__host_bytes_to_base64', '__host_checksum', '__host_time_now',
    '__host_buf_new', '__host_ipc_send', '__host_ipc_recv', '__host_mode',
  }) do
    _G[internal_name] = nil
  end
  _G.bytes = bytes
  _G.checksum = checksum
  if type(initial.working_dir) == 'string' and #initial.working_dir > 0 then
    local dir = initial.working_dir:gsub('[/\\]+$', '')
    package.path = dir .. '/?.lua;' .. dir .. '/?/init.lua;' .. package.path
  end
  local function emit_output(text)
    ipc_send(FRAME_JSON_REQ, 0, json.encode({event='log', level='info', message=text}))
  end
  _G.print = function(...)
    local parts = {}
    for i = 1, select('#', ...) do
      parts[i] = tostring(select(i, ...))
    end
    emit_output(table.concat(parts, '\t'))
  end
  if io and io.write then
    io.write = function(...)
      local parts = {}
      for i = 1, select('#', ...) do
        parts[i] = tostring(select(i, ...))
      end
      emit_output(table.concat(parts, ''))
      return io.stdout
    end
  end
  local user_source = (initial.source or ''):gsub('^\239\187\191', '')
  local chunk, syntax = load(user_source, '@script.lua', 't', _G)
  local ok, result = xpcall(function()
    if not chunk then error(syntax, 0) end
    return chunk()
  end, function(e)
    return {code='ScriptError', message=tostring(e), stack=debug.traceback('', 2)}
  end)
  ipc_send(FRAME_JSON_REQ, 0, json.encode({
    event='result',
    ok=ok,
    error=not ok and result or nil,
  }))
  return
end

-- 单调时钟全部本地 C 完成，零跨进程 IPC。
local deadlines = setmetatable({}, {__mode='k'})
local time = {}
function time:now()
  return readonly({milliseconds=host_time_now()})
end
function time:after(ms)
  integer(ms, "延时", 0, 86400000)
  local d = {}
  deadlines[d] = host_time_now() + ms
  return d
end
function time:remaining_ms(d)
  assert(deadlines[d], "无效 deadline")
  return math.max(0, deadlines[d] - host_time_now())
end
function time:min(a, b)
  assert(deadlines[a] and deadlines[b], "无效 deadline")
  return deadlines[a] <= deadlines[b] and a or b
end

-- 将绝对期限转为剩余超时毫秒数传给宿主，消除父子进程时钟偏移；无期限传 -1。
local function timeout_ms(opts)
  opts = opts or {}
  if opts.deadline then
    assert(deadlines[opts.deadline], "无效 deadline")
    return math.max(0, deadlines[opts.deadline] - host_time_now())
  end
  return -1
end

local link, owner = {}, nil
function link:info() return readonly(initial.link) end

local function send_raw(data, opts)
  assert(host_is(data), "发送数据必须为 Bytes")
  local rem = timeout_ms(opts)
  operations = operations + 1
  work = 0
  ipc_send(FRAME_SEND_REQ, operations, string.pack('<i8', rem), data)
  local ftype, body = expect_reply(operations)
  assert(ftype == FRAME_JSON_RESP, "IPC 响应类型不匹配")
  local reply = json.decode(body)
  if not reply.ok then error(reply.error, 0) end
  return reply.value
end

function link:send(data, opts)
  assert(owner == 'reader', "send 仅用于原始读取模式")
  return send_raw(data, opts)
end
function link:send_to(data, peer, opts)
  assert(owner == 'reader', "send_to 仅用于原始读取模式")
  if peer ~= nil then
    raise('CapabilityDenied', '首期只允许向固定对端发送')
  end
  return send_raw(data, opts)
end
function link:drain(opts)
  return readonly(request('drain', {timeout_ms=timeout_ms(opts)}, true))
end

local function packet(opts)
  local rem = timeout_ms(opts)
  operations = operations + 1
  work = 0
  ipc_send(FRAME_RECV_REQ, operations, string.pack('<i8', rem))
  local ftype, meta_json, raw_bytes = expect_reply(operations)
  assert(ftype == FRAME_RECV_RESP, "IPC 接收响应类型不匹配")
  local p = json.decode(meta_json)
  p.bytes = raw_bytes
  return p
end

local function stream_chunk(opts, max_bytes)
  local rem = timeout_ms(opts)
  operations = operations + 1
  work = 0
  local limit = max_bytes or initial.limits.max_frame_bytes
  if limit < 1 then limit = 1 end
  ipc_send(FRAME_RECV_STREAM_REQ, operations, string.pack('<i8I4', rem, limit))
  local ftype, raw_bytes = expect_reply(operations)
  assert(ftype == FRAME_BYTES_RESP, "IPC 流式接收响应类型不匹配")
  return raw_bytes
end

function link:reader(opts)
  if owner then raise('OwnershipConflict','本次运行已选择接收所有者') end
  owner='reader'; opts=opts or {}; local mode=opts.mode or (initial.link.datagram and 'packet' or 'stream')
  assert(mode=='packet' or mode=='stream','无效读取模式')
  assert(not initial.link.datagram or mode=='packet','UDP 只能按数据报读取')
  local buf = host_buf_new(initial.limits.max_rx_bytes)
  local closed = false
  local r = {}
  local function open() assert(not closed, '读取器已关闭') end
  local function fill(o)
    open()
    local capacity_left = initial.limits.max_rx_bytes - buf:len()
    local limit = math.min(initial.limits.max_frame_bytes, math.max(1, capacity_left))
    local raw = stream_chunk(o, limit)
    if not buf:append(raw) then raise('BufferOverflow', '读取缓冲超限') end
  end
  function r:next(o) open(); assert(mode=='packet','不能混用读取族'); return readonly(packet(o)) end
  function r:read_some(n,o)
    open(); assert(mode=='stream','不能混用读取族'); integer(n,'长度',1,initial.limits.max_rx_bytes)
    if buf:len() == 0 then fill(o) end
    local count = math.min(n, buf:len())
    return buf:take(count)
  end
  function r:read_exact(n,o)
    open(); assert(mode=='stream','不能混用读取族'); integer(n,'长度',0,initial.limits.max_rx_bytes)
    while buf:len() < n do fill(o) end
    return buf:take(n)
  end
  function r:read_until(delimiter,o)
    open(); assert(mode=='stream','不能混用读取族'); o=o or {}
    assert(host_is(delimiter) and #delimiter>0,'分隔符不能为空')
    local max = integer(o.max_bytes or initial.limits.max_frame_bytes,'上限',1,initial.limits.max_rx_bytes)
    local sep_len = #delimiter
    while true do
      local pos = buf:find(delimiter)
      if pos then
        local end_pos = pos + sep_len
        if end_pos > max then raise('BufferOverflow','分隔帧超限') end
        local take_len = o.include_delimiter == false and pos or end_pos
        return buf:slice_take(0, take_len, end_pos)
      end
      if buf:len() >= max then raise('BufferOverflow','分隔帧超限') end
      fill(o)
    end
  end
  function r:discard_buffer(o)
    open(); assert(o and o.reason,'丢弃必须说明原因')
    local result = request('discard', {reason=o.reason}, false)
    result.bytes = result.bytes + buf:len()
    buf:clear()
    return result
  end
  function r:close() closed = true; buf:clear() end
  return readonly(r)
end

local function checksum_width(profile)
  if profile == 'crc32' then return 4 end
  if profile == 'crc16_modbus' or profile == 'crc16_xmodem' then return 2 end
  return 1
end

function link:channel(config)
  if owner then raise('OwnershipConflict','本次运行已选择接收所有者') end
  owner='channel'; config=config or {}; local f=config.framer or {kind='datagram'}
  local max=integer(config.max_frame_bytes or initial.limits.max_frame_bytes,'帧上限',1,initial.limits.max_frame_bytes)
  local max_buffer=integer(config.max_buffer_bytes or initial.limits.max_rx_bytes,'缓存上限',max,initial.limits.max_rx_bytes)
  local check=config.checksum
  local trailer=check and checksum_width(check.profile) or 0
  local buf=host_buf_new(max_buffer)
  local first,frames,closed=nil,{},false
  local assembly,queued_bytes,invalid_count=nil,0,0
  local busy=false
  local function pack_int(v,width,endian) return string.pack((endian=='be' and '>' or '<')..'I'..width,v) end
  local function read_int(s,offset,width,endian) return string.unpack((endian=='be' and '>' or '<')..'I'..width,s,offset+1) end
  local function append_check(data_bytes)
    if not check then return data_bytes end
    local sum = checksum.compute(check.profile, data_bytes)
    return host_concat({data_bytes, host_new(pack_int(sum, trailer, check.wire_endian))})
  end
  local function extract_payload(frame_bytes)
    if trailer > 0 then
      local flen = #frame_bytes
      if flen < trailer then raise('InvalidFrame','帧短于校验字段') end
      local body = host_slice(frame_bytes, 0, flen - trailer)
      local tail = host_raw(host_slice(frame_bytes, flen - trailer, trailer))
      local expected = read_int(tail, 0, trailer, check.wire_endian)
      if not checksum.verify(check.profile, body, expected) then raise('ChecksumMismatch','校验不一致') end
      return body
    end
    return frame_bytes
  end
  local function emit(frame_bytes, p)
    local body = extract_payload(frame_bytes)
    if f.kind=='length_field' and f.payload_offset then
      body = host_slice(body, f.payload_offset, #body - f.payload_offset)
    end
    frames[#frames+1]={data=body,rx_seq=p.rx_seq,first_rx_seq=first and first.rx_seq or p.rx_seq,
      first_received_at=first and first.first_received_at or p.first_received_at,last_received_at=p.last_received_at,peer=p.peer,session_id=p.session_id}
    if #frames>initial.limits.max_queued_frames then raise('BufferOverflow','帧队列超限') end
    queued_bytes=queued_bytes+#body
    if queued_bytes>initial.limits.max_rx_bytes then raise('BufferOverflow','帧队列总字节超限') end
  end
  local function feed(p)
    if f.kind=='datagram' then
      assert(p.datagram,'需要数据报链路'); assert(#p.bytes<=max,'帧超限')
      first=p; emit(p.bytes, p); first=nil; return
    end
    assert(not p.datagram,'流式成帧不能合并 UDP 数据报')
    if buf:len()==0 then first=p end
    if not buf:append(p.bytes) then raise('BufferOverflow','成帧缓存超限') end
    while buf:len() > 0 do
      local n, skip, custom_body
      local cur_len = buf:len()
      if f.kind=='fixed' then
        n = integer(f.size,'固定帧长',1,max)
      elseif f.kind=='length_prefix' then
        local width=integer(f.width,'长度宽度',1,4); assert(width==1 or width==2 or width==4,'长度宽度不支持')
        if cur_len < width then break end
        skip = width
        n = buf:peek_uint(0, width, f.endian=='be') + width
        assert(n >= width + trailer, '长度值过小')
      elseif f.kind=='length_field' then
        local offset=integer(f.offset,'长度偏移',0,max); local width=integer(f.width,'长度宽度',1,4)
        if cur_len < offset + width then break end
        n = buf:peek_uint(offset, width, f.endian=='be') + (f.adjustment or 0)
        assert(n >= offset + width + trailer, '无效总帧长')
      elseif f.kind=='delimiter' then
        assert(host_is(f.delimiter) and #f.delimiter>0,'分隔符不能为空')
        local pos = buf:find(f.delimiter)
        if not pos then
          if cur_len >= max then raise('BufferOverflow','分隔帧超限') end
          break
        end
        n = pos + #f.delimiter
        if n > max then raise('BufferOverflow','帧长度超限') end
        local take_len = f.include_delimiter == false and pos or n
        custom_body = buf:slice_take(0, take_len, n)
      elseif f.kind=='custom' then
        local result = f.parse(buf:peek_bytes())
        if result.kind == 'need_more' then break end
        n = integer(result.consumed, '消耗字节', 1, cur_len)
        if result.kind == 'discard' then
          buf:discard(n); first = buf:len()>0 and p or nil; goto continue
        end
        assert(result.kind=='frame','无效解析器结果')
        assert(host_is(result.payload),'解析器 payload 必须为 Bytes')
        custom_body = result.payload
        buf:discard(n)
      else
        raise('InvalidArgument','不支持的 framer')
      end
      if not custom_body then
        if n > max then raise('BufferOverflow','帧长度超限') end
        if cur_len < n then break end
        local start_skip = skip or 0
        custom_body = buf:slice_take(start_skip, n - start_skip, n)
      end
      local ok, err = pcall(emit, custom_body, p)
      if not ok then
        invalid_count = invalid_count + 1
        if config.invalid_frame~='discard' or invalid_count>128 then error(err,0) end
      else
        invalid_count = 0
      end
      first = buf:len()>0 and p or nil
      assembly = nil
      ::continue::
    end
  end
  local ch={}
  function ch:send(data,o)
    assert(not closed,'通道已关闭'); assert(host_is(data),'发送数据必须为 Bytes')
    local out = data
    if f.kind=='length_field' then
      local width=f.width; local total=#out+trailer; local offset=f.offset
      assert(offset+width<=#out,'长度字段越界')
      local raw = host_raw(out)
      out = host_new(raw:sub(1,offset)..pack_int(total-(f.adjustment or 0),width,f.endian)..raw:sub(offset+width+1))
    end
    out = append_check(out)
    if f.kind=='length_prefix' then
      out = host_concat({host_new(pack_int(#out, f.width, f.endian)), out})
    elseif f.kind=='delimiter' then
      out = host_concat({out, f.delimiter})
    elseif f.kind=='fixed' then
      assert(#out==f.size,'固定帧长不符')
    end
    if #out>max then raise('BufferOverflow','发送帧超限') end
    return send_raw(out, o)
  end
  local function next_frame(o)
    assert(not closed,'通道已关闭')
    while #frames==0 do
      local opts=o
      if buf:len()>0 then
        assembly=assembly or time:after(config.assembly_timeout_ms or 10000)
        opts={deadline=o and o.deadline and time:min(o.deadline,assembly) or assembly}
      end
      feed(packet(opts))
    end
    local result=table.remove(frames,1)
    queued_bytes=queued_bytes-#result.data
    return result
  end
  function ch:next(o) assert(not busy,'事务占用中'); return readonly(next_frame(o)) end
  function ch:try_next(o)
    local ok,v=pcall(ch.next,ch,o); if ok then return v end
    if type(v)=='table' and v.code=='Timeout' then return nil end; error(v,0)
  end
  function ch:exchange(data,o)
    assert(not busy and not closed,'事务占用或通道关闭'); assert(o and o.deadline and type(o.match)=='function','需要期限和匹配器')
    local retry=o.retry or {}; local attempts=integer(retry.max_attempts or 1,'尝试次数',1,16)
    if attempts>1 then assert(retry.safety=='idempotent' or retry.safety=='deduplicated','重试必须声明幂等或去重保证') end
    busy=true; local stash={}; local stash_bytes=0; local receipt
    local ok,result=pcall(function()
      local watermark=request('mark', {}, false)
      for attempt=1,attempts do
        if time:remaining_ms(o.deadline)==0 then break end
        local attempt_end=time:min(o.deadline,time:after(o.attempt_timeout_ms or 10000))
        receipt=ch:send(data,{deadline=attempt_end})
        while true do
          local got,frame=pcall(next_frame,{deadline=attempt_end})
          if not got then
            if type(frame)=='table' and frame.code=='Timeout' then break end
            error(frame,0)
          end
          local matches=false
          if frame.first_rx_seq>watermark then
            local worked,v=pcall(o.match,readonly(frame)); if not worked then raise('MatcherError',tostring(v)) end
            assert(type(v)=='boolean','匹配器必须返回布尔值'); matches=v
          end
          if matches then return frame end
          stash[#stash+1]=frame
          stash_bytes=stash_bytes+#frame.data
          if stash_bytes+queued_bytes>initial.limits.max_rx_bytes then raise('BufferOverflow','未请求帧总字节超限') end
          if #stash>initial.limits.max_queued_frames then raise('BufferOverflow','未请求帧队列超限') end
        end
        if attempt<attempts then
          local pause=math.min((retry.backoff_ms or 0)*(1<<(attempt-1)),retry.max_backoff_ms or 10000)
          if retry.jitter then pause=math.floor(pause*math.random()) end
          request('sleep',{ms=pause,timeout_ms=timeout_ms(o)},true)
        end
      end
      if receipt then raise('OutcomeUnknown','已发送请求，但应答等待超时',{write_receipt=receipt,cause='Timeout'}) end
      raise('Timeout','发送前总期限已到',{write_state='none'})
    end)
    for i=#stash,1,-1 do table.insert(frames,1,stash[i]); queued_bytes=queued_bytes+#stash[i].data end
    busy=false
    if not ok then error(result,0) end
    return readonly(result)
  end
  function ch:close() closed=true; frames={}; buf:clear() end
  return readonly(ch)
end

local source={}
function source:describe() return readonly(request('source_describe', {}, false)) end
function source:get_config() return readonly(initial.source_config) end
function source:get_runtime(keys,o) return readonly(request('source_get',{keys=keys,timeout_ms=timeout_ms(o)},true)) end
function source:set_runtime(patch,o) return readonly(request('source_set',{patch=patch,timeout_ms=timeout_ms(o)},true)) end

local input_file={}
function input_file:info() assert(initial.input_file,'本流程没有文件输入'); return readonly(initial.input_file) end
function input_file:read(offset,length,o)
  assert(initial.input_file,'本流程没有文件输入')
  integer(offset,'文件偏移',0,initial.input_file.size); integer(length,'长度',0,initial.input_file.size-offset)
  local rem = timeout_ms(o)
  operations = operations + 1
  work = 0
  ipc_send(FRAME_FILE_READ_REQ, operations, string.pack('<i8i8I4', rem, offset, length))
  local ftype, data_bytes = expect_reply(operations)
  assert(ftype == FRAME_BYTES_RESP, "IPC 文件读取响应类型不匹配")
  return data_bytes
end
function input_file:chunks(o)
  assert(initial.input_file,'本流程没有文件输入')
  o=o or {}; local offset=o.offset or 0; local stop=offset+(o.length or initial.input_file.size-offset)
  integer(stop,'末端',offset,initial.input_file.size); local count=integer(o.chunk_bytes,'块长度',1,initial.limits.max_artifact_read_bytes)
  return function() if offset>=stop then return nil end; local at=offset; local n=math.min(count,stop-offset); local b=self:read(at,n,o); offset=offset+n; return {offset=at,data=b} end
end

local output_file={}
function output_file:create(name,expected_size)
  assert(initial.output_file,'本流程没有文件输出目录')
  assert(type(name)=='string' and #name>0,'文件名不能为空')
  if expected_size~=nil then integer(expected_size,'文件大小',0,initial.limits.max_file_bytes) end
  return readonly(request('output_create',{name=name,expected_size=expected_size},true))
end
function output_file:write(data,o)
  assert(initial.output_file,'本流程没有文件输出目录')
  assert(host_is(data),'写入数据必须为 Bytes')
  local rem = timeout_ms(o)
  operations = operations + 1
  work = 0
  ipc_send(FRAME_OUTPUT_WRITE_REQ, operations, string.pack('<i8', rem), data)
  local ftype, body = expect_reply(operations)
  assert(ftype == FRAME_JSON_RESP, "IPC 输出写入响应类型不匹配")
  local reply = json.decode(body)
  if not reply.ok then error(reply.error, 0) end
  return readonly(reply.value)
end
function output_file:finish()
  assert(initial.output_file,'本流程没有文件输出目录')
  return readonly(request('output_finish',{},true))
end

local ctx={api_version='1.0',link=readonly(link),data_source=readonly(source),time=readonly(time),
  limits=readonly(initial.limits),target=readonly(initial.target or {}),
  inputs=readonly(initial.input_file and {file=input_file} or {}),
  outputs=readonly(initial.output_file and {file=output_file} or {}),
  capabilities=readonly(initial.capabilities)}
function ctx:has_capability(name) return initial.capabilities[name]==true end
function ctx:require_capability(name) if not self:has_capability(name) then raise('CapabilityDenied','缺少能力：'..name) end end
function ctx:sleep(ms,o) integer(ms,'延时',0,86400000); return request('sleep',{ms=ms,timeout_ms=timeout_ms(o)},true) end
function ctx:yield() return request('sleep',{ms=0,timeout_ms=-1},true) end
function ctx:check_cancelled() request('check', {}, false) end
function ctx:is_cancelled() local ok=pcall(request,'check',{},false); return not ok end
function ctx:progress(v) request('progress', v, false) end
function ctx:log(level,message,fields) request('log',{level=level,message=message,fields=fields},false) end
function ctx:log_bytes(level,label,data,o)
  local count=math.min(#data,(o and o.max_bytes) or 256,initial.limits.max_log_entry_bytes//2)
  request('log',{level=level,message=label,fields={hex=host_to_hex(host_slice(data,0,count)),truncated=count<#data}},false)
  return {logged_bytes=count,truncated=count<#data}
end
function ctx:fail(code,message,details) request('fail',{code=code,message=message,details=details},false); raise(code,message,details) end

local safe_string={}; for k,v in pairs(string) do if k~='dump' then safe_string[k]=v end end
local env={assert=assert,error=error,ipairs=ipairs,next=next,pairs=pairs,pcall=pcall,xpcall=xpcall,
  select=select,tonumber=tonumber,tostring=tostring,type=type,rawequal=rawequal,
  math=readonly(math),string=readonly(safe_string),table=readonly(table),utf8=readonly(utf8),
  bytes=readonly(bytes),checksum=readonly(checksum),_VERSION=_VERSION}
env.print=function(...) local a={}; for i=1,select('#',...) do a[#a+1]=tostring(select(i,...)) end; ctx:log('info',table.concat(a,'\t')) end
env._G=readonly(env)

local user_source=(initial.source or ''):gsub('^\239\187\191','')
local chunk,syntax=load(user_source, '@protocol.lua','t',readonly(env))
local function report_error(e)
  local err=type(e)=='table' and e or {code='ScriptError',message=tostring(e)}
  err.stack=debug.traceback('',2); return err
end
debug.sethook(instruction_hook,'',10000)
local ok,result=xpcall(function()
  if not chunk then raise('ScriptError',syntax) end
  local definition=chunk()
  assert(type(definition)=='table' and type(definition.run)=='function','脚本必须返回包含 run(ctx) 的表')
  return definition.run(readonly(ctx))
end,report_error)
debug.sethook()
if ok and (type(result)~='table' or result.status~='success') then ok=false; result={code='ProtocolViolation',message='脚本未明确返回成功结果'} end
local encoded,err=pcall(function()
  ipc_send(FRAME_JSON_REQ, 0, json.encode({event='result',ok=ok,value=ok and result or nil,error=not ok and result or nil}))
end)
if not encoded then
  ipc_send(FRAME_JSON_REQ, 0, json.encode({event='result',ok=false,error={code='ScriptError',message=tostring(err)}}))
end
