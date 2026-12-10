const String generalSampleScriptName = 'general_sample.lua';

const String generalSampleLuaSource = '''-- 通用 Lua 5.4 脚本示例
-- 支持完整 Lua 5.4 标准库以及 CloveCOM 原生 bytes.* 与 checksum.* 扩展。

local payload = bytes.from_hex("AA 55 01 04 11 22 33 44")
local crc16 = checksum.compute("crc16_modbus", payload)
local crc32 = checksum.compute("crc32", payload)

print("原始帧:", payload:to_hex())
print("长度:", #payload, "字节")
print(string.format("CRC16-Modbus: 0x%04X", crc16))
print(string.format("CRC32:        0x%08X", crc32))
''';

String newGeneralScriptSource(String name) => '''-- $name
-- 通用 Lua 5.4 脚本，可直接点击「运行」执行并查看下方输出。

print("Hello from $name")
''';
