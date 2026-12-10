import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;

import '../cli_context.dart';
import '../exit_codes.dart';
import '../hex_utils.dart';
import '../target_parser.dart';

/// `clovecom protocol`：协议库（解析协议与交互协议）查询、校验、离线编解码与在线执行。
class ProtocolCommand extends Command<int> {
  ProtocolCommand(this._contextProvider) {
    addSubcommand(_ProtocolListCommand(_contextProvider));
    addSubcommand(_ProtocolValidateCommand(_contextProvider));
    addSubcommand(_ProtocolDecodeCommand(_contextProvider));
    addSubcommand(_ProtocolEncodeCommand(_contextProvider));
    addSubcommand(_ProtocolRunCommand(_contextProvider));
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'protocol';

  @override
  String get description => '协议库（解析协议与交互协议）查询、校验、构帧、解码与在线运行。';
}

class _ProtocolListCommand extends Command<int> {
  _ProtocolListCommand(this._contextProvider) {
    argParser.addOption(
      'type',
      abbr: 't',
      allowed: const ['all', 'parser', 'interaction'],
      defaultsTo: 'all',
      help: '筛选协议类型。',
    );
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'list';

  @override
  String get description => '列出协议库中已保存的解析协议与交互协议快照。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final type = argResults!.option('type')!;
    final library = await ctx.loadProtocolLibrary();
    final parsers = (type == 'all' || type == 'parser')
        ? library.savedProtocols
        : const <ProtocolDefinition>[];
    final interactions = (type == 'all' || type == 'interaction')
        ? library.savedInteractions
        : const <InteractionProtocol>[];

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'parsers': [
          for (final item in parsers)
            {
              'id': item.id,
              'name': item.name,
              'messageTypes': [
                for (final m in item.messageTypes)
                  {'id': m.id, 'name': m.name},
              ],
            },
        ],
        'interactions': [
          for (final item in interactions)
            {
              'id': item.id,
              'name': item.name,
              'purpose': _safePurpose(item),
              'digest': item.digest,
            },
        ],
      });
      return CliExitCodes.success;
    }

    if (type == 'all' || type == 'parser') {
      ctx.output.writeln('解析协议（${parsers.length}）：');
      for (final item in parsers) {
        ctx.output.writeln('  ${item.id}\t${item.name}');
      }
    }
    if (type == 'all' || type == 'interaction') {
      ctx.output.writeln('交互协议（${interactions.length}）：');
      for (final item in interactions) {
        ctx.output.writeln('  ${item.id}\t${item.name}\t[${_safePurpose(item)}]');
      }
    }
    return CliExitCodes.success;
  }
}

class _ProtocolValidateCommand extends Command<int> {
  _ProtocolValidateCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => 'validate';

  @override
  String get description => '校验交互协议（按 ID、名称或本地 .lua 文件）的语法与 protocol-config 契约。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom protocol validate <id|name|file.lua>',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final library = await ctx.loadProtocolLibrary();
    final layout = await ctx.resolveDataLayout();
    late final InteractionProtocol protocol;
    try {
      protocol = (await library.resolveInteractionSpec(
        rest.first,
        scriptsDirectory: layout.scriptsDirectory,
      )).protocol;
    } on ArgumentError catch (error) {
      throw CliException(
        '${error.message}',
        exitCode: CliExitCodes.usage,
        code: 'protocol_not_found',
      );
    }
    final diagnostics = await library.runtime.validate(protocol);
    final valid = diagnostics.isEmpty;

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': valid,
        'protocol': {'id': protocol.id, 'name': protocol.name},
        'diagnostics': [
          for (final d in diagnostics) {'line': d.line, 'message': d.message},
        ],
      });
    } else if (valid) {
      ctx.output.writeln('交互协议校验通过：${protocol.name}');
    } else {
      for (final d in diagnostics) {
        final loc = d.line == null ? '' : '第 ${d.line} 行：';
        ctx.output.err.writeln('$loc${d.message}');
      }
    }
    return valid ? CliExitCodes.success : CliExitCodes.dataErr;
  }
}

class _ProtocolDecodeCommand extends Command<int> {
  _ProtocolDecodeCommand(this._contextProvider) {
    argParser
      ..addOption('hex', help: '待解码十六进制字节串。')
      ..addOption('file', abbr: 'f', help: '待解码原始二进制文件路径。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'decode';

  @override
  String get description => '使用已保存的解析协议对字节流执行离线断帧解码。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom protocol decode <id|name> (--hex <bytes> | --file <path>)',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final hexArg = argResults!.option('hex');
    final fileArg = argResults!.option('file');
    if ((hexArg == null) == (fileArg == null)) {
      throw CliException(
        '请恰好指定 --hex 或 --file 中的一项',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final bytes = hexArg != null
        ? parseHexBytes(hexArg)
        : await _readRequiredFile(fileArg!);

    final library = await ctx.loadProtocolLibrary();
    final definition = _resolveParserProtocol(library, rest.first);
    final decoder = FrameDecoder(definition);
    final batch = decoder.add(bytes, endOfDatagram: true);

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': batch.errorCount == 0,
        'protocol': {'id': definition.id, 'name': definition.name},
        'frames': [
          for (final frame in batch.frames)
            {
              'messageType': frame.messageTypeName,
              'hex': formatHexBytes(frame.bytes),
              'values': {
                for (final entry in frame.values.entries)
                  entry.key: _jsonSafeValue(entry.value),
              },
            },
        ],
        'errors': batch.errors,
        'bufferedBytes': decoder.bufferedBytes,
      });
    } else {
      ctx.output.writeln(
        '解码完成：${batch.frames.length} 帧，错误 ${batch.errorCount} 条，剩余缓冲 ${decoder.bufferedBytes} B',
      );
      for (var i = 0; i < batch.frames.length; i++) {
        final frame = batch.frames[i];
        ctx.output.writeln(
          '  [$i] ${frame.messageTypeName} (${frame.bytes.length} B): ${frame.values}',
        );
      }
      for (final err in batch.errors) {
        ctx.output.err.writeln('  解码错误：$err');
      }
    }
    return batch.errorCount == 0 ? CliExitCodes.success : CliExitCodes.dataErr;
  }
}

class _ProtocolEncodeCommand extends Command<int> {
  _ProtocolEncodeCommand(this._contextProvider) {
    argParser
      ..addOption('message-type', abbr: 'm', help: '消息类型 ID（多消息协议可选）。')
      ..addOption('fields', defaultsTo: '{}', help: '字段值 JSON 字符串或 @path.json 文件。')
      ..addOption('output', abbr: 'o', help: '可选：将构帧结果直接写入二进制文件。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'encode';

  @override
  String get description => '按解析协议结构构帧输出十六进制或二进制文件。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom protocol encode <id|name> [--fields \'{"k":"v"}\'] [-o out.bin]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final fieldsArg = argResults!.option('fields')!;
    final fieldsText = fieldsArg.startsWith('@')
        ? await _readRequiredTextFile(fieldsArg.substring(1))
        : fieldsArg;
    final decoded = jsonDecode(fieldsText);
    if (decoded is! Map) {
      throw CliException(
        '--fields 必须是 JSON 对象',
        exitCode: CliExitCodes.dataErr,
        code: 'invalid_fields',
      );
    }
    final fieldValues = <String, String>{
      for (final entry in decoded.entries) '${entry.key}': '${entry.value}',
    };

    final library = await ctx.loadProtocolLibrary();
    final definition = _resolveParserProtocol(library, rest.first);
    final result = library.tryEncodeFrame(
      definition.id,
      messageTypeId: argResults!.option('message-type'),
      fieldValues: fieldValues,
    );
    if (result.error != null || result.bytes == null) {
      throw CliException(
        '构帧失败：${result.error}',
        exitCode: CliExitCodes.dataErr,
        code: 'encode_failed',
      );
    }

    final outputPath = argResults!.option('output');
    if (outputPath != null && outputPath.isNotEmpty) {
      final outFile = File(outputPath);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(result.bytes!, flush: true);
    }

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'protocol': {'id': definition.id, 'name': definition.name},
        'size': result.bytes!.length,
        'hex': result.hexPreview,
        if (outputPath != null && outputPath.isNotEmpty)
          'output': p.normalize(outputPath),
      });
    } else {
      ctx.output.writeln(result.hexPreview!);
    }
    return CliExitCodes.success;
  }
}

class _ProtocolRunCommand extends Command<int> {
  _ProtocolRunCommand(this._contextProvider) {
    argParser
      ..addOption('target', abbr: 't', mandatory: true, help: '通信目标（COMx、tcp://host:port、udp://host:port 或已保存连接名）。')
      ..addOption('baud', defaultsTo: '115200', help: '串口波特率（仅目标为 COMx 时有效）。')
      ..addOption('input', abbr: 'i', help: '可选：待发送的输入文件路径。')
      ..addOption('output', abbr: 'o', help: '可选：文件接收输出目录。')
      ..addOption('timeout', help: '可选：任务超时时间（毫秒）。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'run';

  @override
  String get description => '在指定通信连接上执行交互协议任务（如 YMODEM、原始二进制传输等）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom protocol run <id|name|file.lua> --target <target> [--input <file>] [--output <dir>]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final baud = int.tryParse(argResults!.option('baud')!) ?? 115200;
    final timeoutRaw = argResults!.option('timeout');
    final timeoutMs = timeoutRaw == null ? null : int.tryParse(timeoutRaw);

    final library = await ctx.loadProtocolLibrary();
    final layout = await ctx.resolveDataLayout();
    late final ({String? savedId, InteractionProtocol protocol}) resolved;
    try {
      resolved = await library.resolveInteractionSpec(
        rest.first,
        scriptsDirectory: layout.scriptsDirectory,
      );
    } on ArgumentError catch (error) {
      throw CliException(
        '${error.message}',
        exitCode: CliExitCodes.usage,
        code: 'protocol_not_found',
      );
    }
    final runtime = await ctx.loadCommunicationRuntime();
    final resolvedTarget = resolveCommunicationTarget(
      argResults!.option('target')!,
      runtime: runtime,
      baudRate: baud,
    );

    Uint8List? inputBytes;
    String inputName = 'data.bin';
    final inputPath = argResults!.option('input');
    if (inputPath != null && inputPath.isNotEmpty) {
      final f = File(inputPath);
      if (!await f.exists()) {
        throw CliException(
          '输入文件不存在：$inputPath',
          exitCode: CliExitCodes.ioErr,
          code: 'file_not_found',
        );
      }
      inputBytes = await f.readAsBytes();
      inputName = p.basename(f.path);
    }

    final outputDir = argResults!.option('output');
    if (outputDir != null && outputDir.isNotEmpty) {
      await Directory(outputDir).create(recursive: true);
    }

    final kind = inputBytes != null
        ? ProtocolTaskKind.fileSend
        : outputDir != null
        ? ProtocolTaskKind.fileReceive
        : ProtocolTaskKind.interaction;

    late final ProtocolTaskSnapshot snapshot;
    try {
      snapshot = await runtime.protocolTasks.runOnEphemeral(
        definition: resolvedTarget.definition,
        kind: kind,
        library: library,
        protocolId: resolved.savedId,
        adhocProtocol: resolved.savedId == null ? resolved.protocol : null,
        loadInput: inputBytes != null ? () async => inputBytes! : null,
        inputName: inputName,
        outputDirectory: outputDir == null ? null : Directory(outputDir),
        timeout: timeoutMs != null && timeoutMs > 0
            ? Duration(milliseconds: timeoutMs)
            : null,
        onStarted: (cancelTask) => ctx.signals.registerCleanup(cancelTask),
        onEvent: (event) {
          if (event.log != null) {
            if (ctx.output.jsonMode) {
              ctx.output.writeNdjson('log', {'message': event.log});
            } else {
              ctx.output.log(event.log!);
            }
          }
          if (event.progress != null || event.transferredBytes != null) {
            if (ctx.output.jsonMode) {
              ctx.output.writeNdjson('progress', {
                if (event.progress != null) 'progress': event.progress,
                if (event.transferredBytes != null)
                  'transferredBytes': event.transferredBytes,
              });
            } else {
              ctx.output.log(
                '进度：${event.progress ?? '--'}%'
                '${event.transferredBytes != null ? '（${event.transferredBytes} B）' : ''}',
              );
            }
          }
        },
      );
    } catch (error) {
      throw CliException(
        '打开通信目标 ${resolvedTarget.label} 失败（若串口正被 CloveCOM GUI 或其他程序占用请先释放）：$error',
        exitCode: CliExitCodes.ioErr,
        code: 'comm_open_failed',
      );
    }

    if (ctx.signals.isCancelled) {
      if (ctx.output.jsonMode) {
        ctx.output.writeNdjson('result', {'ok': false, 'terminal': 'cancelled'});
      }
      return CliExitCodes.sigint;
    }
    if (snapshot.timedOut) {
      throw CliException(
        '交互协议任务执行超时（${timeoutMs}ms）',
        exitCode: CliExitCodes.ioErr,
        code: 'timeout',
      );
    }

    final ok = snapshot.phase == ProtocolTaskPhase.succeeded;
    final terminalName = switch (snapshot.phase) {
      ProtocolTaskPhase.succeeded => 'done',
      ProtocolTaskPhase.cancelled => 'cancelled',
      _ => 'failed',
    };
    if (ctx.output.jsonMode) {
      ctx.output.writeNdjson('result', {
        'ok': ok,
        'protocol': resolved.protocol.name,
        'target': resolvedTarget.label,
        'terminal': terminalName,
        if (!ok && snapshot.reason != null) 'error': snapshot.reason,
      });
    } else if (ok) {
      ctx.output.writeln(
        '交互协议执行完成：${resolved.protocol.name} -> ${resolvedTarget.label}',
      );
    } else {
      ctx.output.err.writeln(
        '交互协议执行失败：${snapshot.reason ?? terminalName}',
      );
    }
    return ok ? CliExitCodes.success : CliExitCodes.software;
  }
}

ProtocolDefinition _resolveParserProtocol(
  ProtocolLibrary library,
  String target,
) {
  try {
    return library.resolveParserSpec(target);
  } on ArgumentError catch (error) {
    throw CliException(
      '${error.message}',
      exitCode: CliExitCodes.usage,
      code: 'protocol_not_found',
    );
  }
}

Future<Uint8List> _readRequiredFile(String path) async {
  final f = File(path);
  if (!await f.exists()) {
    throw CliException(
      '文件不存在：$path',
      exitCode: CliExitCodes.ioErr,
      code: 'file_not_found',
    );
  }
  return f.readAsBytes();
}

Future<String> _readRequiredTextFile(String path) async {
  final f = File(path);
  if (!await f.exists()) {
    throw CliException(
      '文件不存在：$path',
      exitCode: CliExitCodes.ioErr,
      code: 'file_not_found',
    );
  }
  return f.readAsString();
}

Object? _jsonSafeValue(Object value) {
  if (value is Uint8List) return formatHexBytes(value);
  if (value is List<int>) return formatHexBytes(value);
  return value;
}

String _safePurpose(InteractionProtocol protocol) {
  try {
    return protocol.metadata.purpose.name;
  } catch (_) {
    return 'unknown';
  }
}
