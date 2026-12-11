# `clovecom bin` — BIN 拼接、Intel HEX 互转与 CRC 校验

## 子命令速查

| 命令 | 用途与关键选项 |
| :--- | :--- |
| `bin link -c <plan.json> [-o <out.bin>]` | 执行多段 BIN 拼接规划、对齐填充与冲突检测；`--check-only` 仅校验不写文件（否则 `-o` 必填）；地址冲突返回 `65` |
| `bin hex2bin <in.hex> -o <out.bin>` | Intel HEX 转原始 BIN（输出解析出的基址与大小） |
| `bin bin2hex <in.bin> -o <out.hex>` | 原始 BIN 转 Intel HEX；`--base-addr <addr>` 默认 `0x0`（支持十进制或 `0x` 十六进制） |
| `bin crc` | 计算 CRC；`-a <algo>` 默认 `CRC-32`；须恰好指定 `-f <file>` / `--hex <bytes>` / `--text <utf8>` 之一；`--list-algos` 查看全部内置预设 |

## `bin link` 配置 JSON 结构

```json
{
  "fillByte": "0xFF",
  "segments": [
    { "name": "boot", "address": "0x08000000", "file": "boot.bin", "alignment": 0, "enabled": true },
    { "name": "tag",  "address": "0x08004000", "hex": "AA 55 01 02" }
  ]
}
```

- `fillByte`（别名 `fill`）、`address`、`alignment` 均支持整数或 `"0x..."` 字符串；默认 `fillByte=0xFF`、`alignment=0`、`enabled=true`。
- 每个 segment 须指定 `file`（相对路径以配置文件所在目录为基准解析）或 `hex` 之一。
