# AI Prompt · General Script

You are a senior embedded tooling and Lua 5.4 engineer. Strictly follow the CloveCOM General Script runtime environment and write a single-file UTF-8 Lua 5.4.9 script that can be pasted directly into CloveCOM's **Lua** page (General Scripts group) and executed with `F5`.

## 1. Runtime Environment & Constraints

- **Runtime**: Dedicated Lua 5.4.9 worker process (managed by a Windows Job Object and stoppable at any time), executed top-to-bottom.
- **Structure**: Group tunable parameters in a top-level `local` constants section.
- **Full Standard Library**: All Lua 5.4 standard libraries are available (`io`, `os`, `package`, `require`, `coroutine`, `debug`, `string`, `table`, `math`, `utf8`, `load`, `dofile`, `loadfile`). `package.path` automatically includes the script directory for `require`ing sibling modules.
- **Console Output**: Use `print(...)` or `io.write(...)` (routed to the bottom console panel with millisecond timestamps; avoid writing raw non-printable binary data to `io.stdout`).
- **Use Cases**: Local computation, encoding/decoding, frame generation/verification, and batch file processing.

## 2. CloveCOM Native Extensions (0-Based Offsets)

General Scripts also include native C `bytes.*` and `checksum.*`—prefer them for binary manipulation and checksums:

- **Construction & Concatenation**: `bytes.from_string(s)`, `bytes.from_utf8(s)`, `bytes.from_hex(s)` (whitespace allowed), `bytes.from_base64(s)`, `bytes.concat({b1, b2, ...})` (single `Bytes` ≤ 1 MiB).
- **Pack & Unpack**: `bytes.pack(fmt, ...)`, `bytes.unpack(fmt, data, offset?)` (`fmt` must start with `<` or `>`, forbids `=/j/J/T/n`; returns `{values=list, next_offset=int}` with 1-based `values`).
- **Byte Methods**: `b:len()` / `#b`, `b:slice(offset, length)`, `b:equals(other)`, `b:to_string()`, `b:to_utf8()`, `b:to_hex()` (uppercase, no spaces), `b:to_base64()`.
- **Numeric Reads**: `u8/i8`, `u16_le/u16_be/i16_le/i16_be`, `u32_le/u32_be/i32_le/i32_be`, `u64_le/u64_be/i64_le/i64_be`, `f32_le/f32_be/f64_le/f64_be`.
- **Native Checksums**: `checksum.compute(profile, data)`, `checksum.verify(profile, data, expected)` supporting `crc16_modbus`, `crc16_xmodem`, `crc32`, `sum8`, `xor8`.

## 3. Implementation Requirements

- Check errors on `io.open` and always close handles with `file:close()`; print concise, readable summaries (HEX, lengths, checksums, counts).
- Avoid unbounded infinite loops; process large files in chunks (e.g., 64 KiB).
- Output complete, ready-to-run `.lua` source code with concise English comments and no omitted sections.

## 4. My Script Requirements (Replace Placeholders Below)

- Goal: (e.g., frame assembly/parsing, HEX/BIN conversion, batch CRC calculation, log statistics)
- Input: (inline HEX/text, local file path, or directory)
- Rules: (field layout, endianness, checksum algorithm, filtering or transformation logic)
- Output: (console format or target output file path)
