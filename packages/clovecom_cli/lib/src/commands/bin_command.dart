import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;

import '../cli_context.dart';
import '../exit_codes.dart';
import '../hex_utils.dart';

/// `clovecom bin`：二进制文件处理、BIN 拼接规划、Intel HEX 互转与 CRC 校验。
class BinCommand extends Command<int> {
  BinCommand(this._contextProvider) {
    addSubcommand(_BinLinkCommand(_contextProvider));
    addSubcommand(_BinHex2BinCommand(_contextProvider));
    addSubcommand(_BinBin2HexCommand(_contextProvider));
    addSubcommand(_BinCrcCommand(_contextProvider));
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'bin';

  @override
  String get description => '二进制文件处理、BIN 拼接规划、Intel HEX 互转与 CRC 校验。';
}

class _BinLinkCommand extends Command<int> {
  _BinLinkCommand(this._contextProvider) {
    argParser
      ..addOption('config', abbr: 'c', mandatory: true, help: 'BIN 拼接规划 JSON 配置文件路径。')
      ..addOption('output', abbr: 'o', help: '合并后的 BIN 输出路径（--check-only 时可省略）。')
      ..addFlag('check-only', negatable: false, help: '仅检查地址冲突与布局，不写出文件。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'link';

  @override
  String get description => '按配置执行 BIN 拼接规划（地址冲突检测、对齐填充）并导出合并 BIN。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final configPath = argResults!.option('config')!;
    final outputPath = argResults!.option('output');
    final checkOnly = argResults!.flag('check-only');
    if (!checkOnly && (outputPath == null || outputPath.trim().isEmpty)) {
      throw CliException(
        '非 --check-only 模式必须指定 --output/-o 输出路径',
        exitCode: CliExitCodes.usage,
        code: 'missing_output',
      );
    }

    final configFile = File(configPath);
    if (!await configFile.exists()) {
      throw CliException(
        '拼接配置文件不存在：$configPath',
        exitCode: CliExitCodes.ioErr,
        code: 'file_not_found',
      );
    }

    final raw = jsonDecode(await configFile.readAsString());
    if (raw is! Map<String, dynamic>) {
      throw CliException(
        '拼接配置文件必须是 JSON 对象',
        exitCode: CliExitCodes.dataErr,
        code: 'invalid_plan',
      );
    }
    final fillByteRaw = raw['fillByte'] ?? raw['fill'] ?? 0xFF;
    final fillByte = fillByteRaw is int
        ? fillByteRaw
        : parseIntLiteral('$fillByteRaw', name: 'fillByte');
    final segList = raw['segments'];
    if (segList is! List) {
      throw CliException(
        '拼接配置缺少 segments 数组',
        exitCode: CliExitCodes.dataErr,
        code: 'invalid_plan',
      );
    }

    final baseDir = configFile.parent.path;
    final segments = <BinLinkSegment>[];
    for (var i = 0; i < segList.length; i++) {
      final item = segList[i];
      if (item is! Map) {
        throw CliException(
          'segments[$i] 必须是 JSON 对象',
          exitCode: CliExitCodes.dataErr,
          code: 'invalid_plan',
        );
      }
      final map = Map<String, dynamic>.from(item);
      final name = (map['name'] as String?) ?? 'segment-$i';
      final addrRaw = map['address'] ?? 0;
      final address = addrRaw is int
          ? addrRaw
          : parseIntLiteral('$addrRaw', name: 'segments[$i].address');
      final alignmentRaw = map['alignment'] ?? 0;
      final alignment = alignmentRaw is int
          ? alignmentRaw
          : parseIntLiteral('$alignmentRaw', name: 'segments[$i].alignment');
      final enabled = (map['enabled'] as bool?) ?? true;

      List<int> bytes;
      if (map['file'] is String && (map['file'] as String).isNotEmpty) {
        final rawFilePath = map['file'] as String;
        final resolved = p.isAbsolute(rawFilePath)
            ? rawFilePath
            : p.normalize(p.join(baseDir, rawFilePath));
        final f = File(resolved);
        if (!await f.exists()) {
          throw CliException(
            '片段 "$name" 文件不存在：$resolved',
            exitCode: CliExitCodes.ioErr,
            code: 'file_not_found',
          );
        }
        bytes = await f.readAsBytes();
      } else if (map['hex'] is String) {
        bytes = parseHexBytes(map['hex'] as String);
      } else {
        throw CliException(
          '片段 "$name" 必须指定 file 或 hex 字段',
          exitCode: CliExitCodes.dataErr,
          code: 'invalid_plan',
        );
      }

      segments.add(
        BinLinkSegment(
          name: name,
          address: address,
          bytes: bytes,
          enabled: enabled,
          alignment: alignment,
        ),
      );
    }

    final plan = BinLinkService.plan(segments, fillByte: fillByte);
    if (!plan.canExport) {
      final detail = {
        'error': plan.error ?? '无可导出片段',
        'overlappingPairs': [
          for (final pair in plan.overlappingPairs)
            {'first': pair.i, 'second': pair.j},
        ],
      };
      throw CliException(
        'BIN 拼接规划无效：${plan.error ?? '无启用片段'}',
        exitCode: CliExitCodes.dataErr,
        code: 'bin_link_conflict',
        details: detail,
      );
    }

    if (!checkOnly) {
      final outFile = File(outputPath!);
      await outFile.parent.create(recursive: true);
      final sink = outFile.openWrite();
      try {
        await plan.image.writeToSink(sink);
        await sink.flush();
      } finally {
        await sink.close();
      }
    }

    final crcHex = plan.outputCrc32 == null
        ? null
        : '0x${plan.outputCrc32!.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'checkOnly': checkOnly,
        if (!checkOnly) 'output': p.normalize(outputPath!),
        'baseAddress':
            '0x${plan.baseAddress.toRadixString(16).toUpperCase()}',
        'layoutEndAddress':
            '0x${plan.layoutEndAddress.toRadixString(16).toUpperCase()}',
        'enabledCount': plan.enabledCount,
        'originalSize': plan.originalSize,
        'paddingBytes': plan.paddingBytes,
        'outputSize': plan.image.length,
        'crc32': crcHex,
      });
    } else {
      ctx.output.writeln(
        '${checkOnly ? 'BIN 拼接规划校验通过' : 'BIN 拼接导出完成：$outputPath'}'
        '（基址 0x${plan.baseAddress.toRadixString(16).toUpperCase()}，'
        '输出 ${plan.image.length} B，填充 ${plan.paddingBytes} B，CRC32=$crcHex）',
      );
    }
    return CliExitCodes.success;
  }
}

class _BinHex2BinCommand extends Command<int> {
  _BinHex2BinCommand(this._contextProvider) {
    argParser.addOption('output', abbr: 'o', mandatory: true, help: '输出 BIN 文件路径。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'hex2bin';

  @override
  String get description => '将 Intel HEX 文件转换为原始二进制 BIN 文件。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom bin hex2bin <input.hex> -o <output.bin>',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final inFile = File(rest.first);
    if (!await inFile.exists()) {
      throw CliException(
        '输入 HEX 文件不存在：${rest.first}',
        exitCode: CliExitCodes.ioErr,
        code: 'file_not_found',
      );
    }
    final outPath = argResults!.option('output')!;
    final parsed = IntelHexParser.parse(await inFile.readAsString());
    final outFile = File(outPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsBytes(parsed.bytes, flush: true);

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'input': p.normalize(inFile.path),
        'output': p.normalize(outFile.path),
        'baseAddress':
            '0x${parsed.baseAddress.toRadixString(16).toUpperCase()}',
        'size': parsed.bytes.length,
      });
    } else {
      ctx.output.writeln(
        '转换完成：$outPath（基址 0x${parsed.baseAddress.toRadixString(16).toUpperCase()}，${parsed.bytes.length} B）',
      );
    }
    return CliExitCodes.success;
  }
}

class _BinBin2HexCommand extends Command<int> {
  _BinBin2HexCommand(this._contextProvider) {
    argParser
      ..addOption('output', abbr: 'o', mandatory: true, help: '输出 Intel HEX 文件路径。')
      ..addOption('base-addr', defaultsTo: '0x0', help: '起始基地址（支持十进制或 0x 十六进制）。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'bin2hex';

  @override
  String get description => '将原始二进制 BIN 文件转换为 Intel HEX 文件。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom bin bin2hex <input.bin> -o <output.hex> [--base-addr 0x08000000]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final inFile = File(rest.first);
    if (!await inFile.exists()) {
      throw CliException(
        '输入 BIN 文件不存在：${rest.first}',
        exitCode: CliExitCodes.ioErr,
        code: 'file_not_found',
      );
    }
    final baseAddr = parseIntLiteral(
      argResults!.option('base-addr')!,
      name: '--base-addr',
    );
    final outPath = argResults!.option('output')!;
    final bytes = await inFile.readAsBytes();
    final hexText = HexWriter.bytesToHex(bytes, baseAddress: baseAddr);
    final outFile = File(outPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsString(hexText, flush: true);

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'input': p.normalize(inFile.path),
        'output': p.normalize(outFile.path),
        'baseAddress': '0x${baseAddr.toRadixString(16).toUpperCase()}',
        'size': bytes.length,
      });
    } else {
      ctx.output.writeln(
        '转换完成：$outPath（基址 0x${baseAddr.toRadixString(16).toUpperCase()}，${bytes.length} B）',
      );
    }
    return CliExitCodes.success;
  }
}

class _BinCrcCommand extends Command<int> {
  _BinCrcCommand(this._contextProvider) {
    argParser
      ..addOption('algo', abbr: 'a', defaultsTo: 'CRC-32', help: '预设算法名称（如 CRC-32、CRC-16/MODBUS、CRC-8）。')
      ..addOption('file', abbr: 'f', help: '待校验文件路径。')
      ..addOption('hex', help: '待校验十六进制字节串。')
      ..addOption('text', help: '待校验 UTF-8 文本。')
      ..addFlag('list-algos', negatable: false, help: '列出所有内置 CRC 预设算法。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'crc';

  @override
  String get description => '计算文件、十六进制或文本数据的 CRC 校验值。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    if (argResults!.flag('list-algos')) {
      final names = [for (final preset in CrcPresets.all) preset.name];
      if (ctx.output.jsonMode) {
        ctx.output.writeJson({'ok': true, 'algorithms': names});
      } else {
        for (final name in names) {
          ctx.output.writeln(name);
        }
      }
      return CliExitCodes.success;
    }

    final algoName = argResults!.option('algo')!;
    final preset = CrcPresets.all
        .where((e) => e.name.toLowerCase() == algoName.toLowerCase())
        .firstOrNull;
    if (preset == null) {
      throw CliException(
        '未知 CRC 算法：$algoName（可用 --list-algos 查看全部预设）',
        exitCode: CliExitCodes.usage,
        code: 'unknown_crc_algo',
      );
    }

    final filePath = argResults!.option('file');
    final hexText = argResults!.option('hex');
    final plainText = argResults!.option('text');
    final specified = [filePath, hexText, plainText].whereType<String>().length;
    if (specified != 1) {
      throw CliException(
        '请恰好指定 --file、--hex、--text 中的一项输入',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    List<int> data;
    if (filePath != null) {
      final file = File(filePath);
      if (!await file.exists()) {
        throw CliException(
          '输入文件不存在：$filePath',
          exitCode: CliExitCodes.ioErr,
          code: 'file_not_found',
        );
      }
      data = await file.readAsBytes();
    } else if (hexText != null) {
      data = parseHexBytes(hexText);
    } else {
      data = utf8.encode(plainText!);
    }

    final value = CrcCalculator.calculate(data, preset.params);
    final hexDigits = (preset.params.width + 3) ~/ 4;
    final hexValue =
        '0x${value.toRadixString(16).padLeft(hexDigits, '0').toUpperCase()}';

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'algorithm': preset.name,
        'width': preset.params.width,
        'inputBytes': data.length,
        'value': value,
        'hex': hexValue,
      });
    } else {
      ctx.output.writeln('${preset.name} (${data.length} B): $hexValue');
    }
    return CliExitCodes.success;
  }
}
