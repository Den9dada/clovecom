import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';

import '../cli_context.dart';
import '../daemon/daemon_client.dart';
import '../exit_codes.dart';
import '../hex_utils.dart';
import '../target_parser.dart';
import 'comm_scan_command.dart';

/// `clovecom comm`：通信连接持久会话管理（connect/disconnect/status/use）、定向收发与实时监听。
class CommCommand extends Command<int> {
  CommCommand(this._contextProvider) {
    addSubcommand(CommScanCommand(_contextProvider));
    addSubcommand(_CommConnectCommand(_contextProvider));
    addSubcommand(_CommDisconnectCommand(_contextProvider));
    addSubcommand(_CommStatusCommand(_contextProvider));
    addSubcommand(_CommUseCommand(_contextProvider));
    addSubcommand(_CommSavedCommand(_contextProvider));
    addSubcommand(_CommSendCommand(_contextProvider));
    addSubcommand(_CommWatchCommand(_contextProvider));
    addSubcommand(_CommSendFileCommand(_contextProvider));
    addSubcommand(_CommRecvFileCommand(_contextProvider));
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'comm';

  @override
  String get description => '通信接口连接管理（持久会话）、定向收发（含高频定时发送）与实时监听。';
}

class _CommConnectCommand extends Command<int> {
  _CommConnectCommand(this._contextProvider) {
    argParser
      ..addMultiOption('as', help: '为连接指定简短别名（多目标时可重复传入 --as，与目标按顺序一一对应）。')
      ..addOption('baud', defaultsTo: '115200', help: '串口波特率。')
      ..addOption('data-bits', defaultsTo: '8', help: '串口数据位（5/6/7/8）。')
      ..addOption('stop-bits', defaultsTo: '1', help: '串口停止位（1/2）。')
      ..addOption(
        'parity',
        defaultsTo: 'none',
        allowed: const ['none', 'odd', 'even', 'mark', 'space'],
        help: '串口校验位。',
      )
      ..addOption(
        'flow-control',
        defaultsTo: 'none',
        allowed: const ['none', 'rts_cts', 'dtr_dsr', 'xon_xoff'],
        help: '串口流控模式。',
      )
      ..addOption('local-ip', help: '网卡本地IP（可选，留空为自动）。')
      ..addOption('local-port', help: '本地端口（可选，0 或留空为自动分配）。')
      ..addFlag('auto-reconnect', negatable: false, help: 'TCP客户端启用自动重连。')
      ..addOption(
        'udp-mode',
        defaultsTo: 'unicast',
        allowed: const ['unicast', 'broadcast'],
        help: 'UDP 通信模式（单播/广播）。',
      );
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'connect';

  @override
  List<String> get aliases => const ['open'];

  @override
  String get description =>
      '建立持久通信连接并设为当前终端会话默认目标（支持多目标与行内参数，如 COM18@115200,8N1 COM9@9600,8E1）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.isEmpty) {
      throw CliException(
        '用法：clovecom comm connect <target1> [target2 ...] [--baud 115200] [--as 别名]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final aliases = argResults!.multiOption('as');
    if (aliases.isNotEmpty && aliases.length != rest.length) {
      throw CliException(
        '指定 --as 时，别名数量（${aliases.length}）必须与目标数量（${rest.length}）一致',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final baud = _parsePositiveInt(argResults!.option('baud')!, '--baud');
    final dataBits = _parsePositiveInt(
      argResults!.option('data-bits')!,
      '--data-bits',
    );
    final stopBits = _parsePositiveInt(
      argResults!.option('stop-bits')!,
      '--stop-bits',
    );
    final parity = argResults!.option('parity')!;
    final flowControl = argResults!.option('flow-control')!;
    final localIp = argResults!.option('local-ip');
    final localPortRaw = argResults!.option('local-port');
    final autoReconnect = argResults!.flag('auto-reconnect');
    final udpMode = argResults!.option('udp-mode')!;
    final localPort = localPortRaw == null
        ? null
        : int.tryParse(localPortRaw);
    if (localPortRaw != null &&
        (localPort == null || localPort < 0 || localPort > 65535)) {
      throw CliException(
        '--local-port 必须是 0..65535 的整数：$localPortRaw',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final runtime = await ctx.loadCommunicationRuntime();
    final daemon = await ctx.connectOrStartCommHost();
    try {
      // 单目标保持原有返回结构，完全向后兼容。
      if (rest.length == 1) {
        final resolved = resolveCommunicationTarget(
          rest.first,
          runtime: runtime,
          baudRate: baud,
          dataBits: dataBits,
          stopBits: stopBits,
          parity: parity,
          flowControl: flowControl,
          localIp: localIp,
          localPort: localPort,
          autoReconnect: autoReconnect,
          udpMode: udpMode,
        );
        final result = await daemon.connect(
          session: ctx.sessionId,
          target: resolved.label,
          definition: resolved.definition,
          alias: aliases.isEmpty ? null : aliases.first,
        );
        final conn = DaemonConnectionSummary.fromJson(
          Map<String, dynamic>.from(result['connection'] as Map),
        );
        if (ctx.output.jsonMode) {
          ctx.output.writeJson(result);
        } else {
          final prefix = ctx.attachGui ? '[GUI] ' : '';
          ctx.output.writeln(
            '$prefix已连接 [${conn.alias}] ${conn.target}（${conn.paramsSummary}）并设为当前活动连接 (*)',
          );
        }
        return CliExitCodes.success;
      }

      // 多目标批量连接：逐条执行并汇总成功/失败明细。
      final results = <Map<String, Object?>>[];
      var hasError = false;
      String? lastActiveAlias;
      for (var i = 0; i < rest.length; i++) {
        final rawTarget = rest[i];
        final alias = aliases.isEmpty ? null : aliases[i];
        try {
          final resolved = resolveCommunicationTarget(
            rawTarget,
            runtime: runtime,
            baudRate: baud,
            dataBits: dataBits,
            stopBits: stopBits,
            parity: parity,
            flowControl: flowControl,
            localIp: localIp,
            localPort: localPort,
          );
          final res = await daemon.connect(
            session: ctx.sessionId,
            target: resolved.label,
            definition: resolved.definition,
            alias: alias,
          );
          final conn = DaemonConnectionSummary.fromJson(
            Map<String, dynamic>.from(res['connection'] as Map),
          );
          lastActiveAlias = conn.alias;
          results.add({'ok': true, 'target': rawTarget, 'connection': conn.toJson()});
          if (!ctx.output.jsonMode) {
            final prefix = ctx.attachGui ? '[GUI] ' : '';
            ctx.output.writeln(
              '$prefix已连接 [${conn.alias}] ${conn.target}（${conn.paramsSummary}）',
            );
          }
        } catch (error) {
          hasError = true;
          results.add({'ok': false, 'target': rawTarget, 'error': '$error'});
          if (!ctx.output.jsonMode) {
            ctx.output.err.writeln('连接失败 [$rawTarget]：$error');
          }
        }
      }

      if (ctx.output.jsonMode) {
        ctx.output.writeJson({
          'ok': !hasError,
          'session': ctx.sessionId,
          'activeAlias': lastActiveAlias,
          'results': results,
        });
      } else if (lastActiveAlias != null) {
        ctx.output.writeln('当前活动连接 (*)：$lastActiveAlias');
      }
      return hasError ? CliExitCodes.ioErr : CliExitCodes.success;
    } finally {
      daemon.close();
    }
  }
}

class _CommDisconnectCommand extends Command<int> {
  _CommDisconnectCommand(this._contextProvider) {
    argParser.addFlag('all', abbr: 'a', negatable: false, help: '断开全部活跃通信连接。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'disconnect';

  @override
  List<String> get aliases => const ['close'];

  @override
  String get description => '断开当前活动连接、指定别名连接或全部活跃连接（全部断开后守护进程自动退出）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final all = argResults!.flag('all');
    final rest = argResults!.rest;
    if (all && rest.isNotEmpty) {
      throw CliException(
        '--all 不能与指定目标同时使用',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final daemon = await ctx.tryConnectCommHost();
    if (daemon == null) {
      if (ctx.output.jsonMode) {
        ctx.output.writeJson({
          'ok': true,
          'disconnected': const <String>[],
          'activeAlias': null,
          'remainingCount': 0,
        });
      } else {
        ctx.output.writeln('当前没有活跃的通信连接。');
      }
      return CliExitCodes.success;
    }
    try {
      final result = await daemon.disconnect(
        session: ctx.sessionId,
        targets: rest.isEmpty ? null : rest,
        all: all,
      );
      final notFound = (result['notFound'] as List?)?.cast<String>() ?? const <String>[];
      if (ctx.output.jsonMode) {
        ctx.output.writeJson(result);
      } else {
        final closed = (result['disconnected'] as List).cast<String>();
        final next = result['activeAlias'] as String?;
        if (closed.isNotEmpty) {
          ctx.output.writeln('已断开连接：${closed.join(', ')}');
        }
        if (notFound.isNotEmpty) {
          ctx.output.err.writeln('未找到活跃连接：${notFound.join(', ')}');
        }
        if (next != null) {
          ctx.output.writeln('当前活动连接已自动切换为：* $next');
        }
      }
      return notFound.isEmpty ? CliExitCodes.success : CliExitCodes.usage;
    } finally {
      daemon.close();
    }
  }
}

class _CommStatusCommand extends Command<int> {
  _CommStatusCommand(this._contextProvider) {
    argParser.addFlag('saved', negatable: false, help: '同时列出已保存的通信连接配置预设。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'status';

  @override
  List<String> get aliases => const ['ps'];

  @override
  String get description => '查看当前所有活跃通信连接状态（用 * 标出本终端默认活动连接），可加 --saved 一并查看已保存配置。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final includeSaved = argResults!.flag('saved');
    final daemon = await ctx.tryConnectCommHost();
    DaemonStatusResponse? status;
    if (daemon != null) {
      try {
        status = await daemon.status(ctx.sessionId);
      } finally {
        daemon.close();
      }
    }

    final runtime = await ctx.loadCommunicationRuntime();
    final savedConnections = runtime.snapshot.connections;

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'mode': status?.mode ?? (ctx.attachGui ? 'gui' : 'daemon'),
        if (status != null) 'pid': status.pid,
        'session': status?.session ?? ctx.sessionId,
        'activeAlias': status?.activeAlias,
        'connections': [
          for (final c in status?.connections ?? const <DaemonConnectionSummary>[])
            c.toJson(),
        ],
        'savedCount': savedConnections.length,
        if (includeSaved)
          'savedConnections': [
            for (final c in savedConnections) _savedConnectionToJson(c),
          ],
      });
      return CliExitCodes.success;
    }

    final activeList = status?.connections ?? const <DaemonConnectionSummary>[];
    if (activeList.isEmpty) {
      ctx.output.writeln(
        ctx.attachGui
            ? 'GUI 中当前没有已打开的通信连接（可在 GUI 中打开，或执行 clovecom --attach comm connect <target>）。'
            : '当前没有活跃的通信连接（可用 clovecom comm connect <target> 建立连接）。',
      );
    } else {
      if (ctx.attachGui) {
        ctx.output.writeln('当前模式：GUI 附着模式（PID ${status?.pid ?? '-'}）');
      }
      ctx.output.writeln(
        'CUR  ${'ALIAS'.padRight(14)} ${'TARGET'.padRight(22)} ${'PARAMS'.padRight(18)} ${'STATUS'.padRight(10)} TX / RX',
      );
      for (final c in activeList) {
        final cur = c.alias == status?.activeAlias ? '*  ' : '   ';
        ctx.output.writeln(
          '$cur  ${c.alias.padRight(14)} ${c.target.padRight(22)} '
          '${c.paramsSummary.padRight(18)} ${c.phase.padRight(10)} '
          '${_formatBytes(c.txBytes)} / ${_formatBytes(c.rxBytes)}',
        );
      }
    }

    if (includeSaved) {
      ctx.output.writeln('');
      _printSavedConnections(ctx, savedConnections);
    } else if (savedConnections.isNotEmpty) {
      ctx.output.writeln(
        '提示：另有 ${savedConnections.length} 个已保存的连接配置，可执行 clovecom comm saved 或 clovecom comm status --saved 查看。',
      );
    }
    return CliExitCodes.success;
  }
}

class _CommUseCommand extends Command<int> {
  _CommUseCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => 'use';

  @override
  String get description => '切换当前终端会话的默认活动通信连接（*）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom comm use <别名|目标>',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final daemon = await ctx.tryConnectCommHost();
    if (daemon == null) {
      throw CliException(
        '当前没有活跃的通信连接，请先执行 clovecom comm connect <target>',
        exitCode: CliExitCodes.usage,
        code: 'no_active_connection',
      );
    }
    try {
      final result = await daemon.use(
        session: ctx.sessionId,
        target: rest.first,
      );
      final conn = DaemonConnectionSummary.fromJson(
        Map<String, dynamic>.from(result['connection'] as Map),
      );
      if (ctx.output.jsonMode) {
        ctx.output.writeJson(result);
      } else {
        ctx.output.writeln(
          '当前终端活动连接已切换为：* [${conn.alias}] ${conn.target}（${conn.paramsSummary}）',
        );
      }
      return CliExitCodes.success;
    } finally {
      daemon.close();
    }
  }
}

class _CommSavedCommand extends Command<int> {
  _CommSavedCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => 'saved';

  @override
  List<String> get aliases => const ['profiles'];

  @override
  String get description => '列出已保存的通信连接配置预设（与 GUI 共享，可直接用于 comm connect <名称>）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final runtime = await ctx.loadCommunicationRuntime();
    final connections = runtime.snapshot.connections;

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'connections': [for (final c in connections) _savedConnectionToJson(c)],
      });
      return CliExitCodes.success;
    }

    _printSavedConnections(ctx, connections);
    return CliExitCodes.success;
  }
}

Map<String, Object?> _savedConnectionToJson(ConnectionSnapshot c) => {
  'id': c.id,
  'name': c.name,
  'driverId': c.definition.driverId,
  'paramsSummary': describeConnectionParams(c.definition),
  if (c.definition.serial != null)
    'serial': {
      'port': c.definition.serial!.serialPort,
      'baudRate': c.definition.serial!.baudRate,
      'dataBits': c.definition.serial!.dataBits,
      'stopBits': c.definition.serial!.stopBits,
      'parity': c.definition.serial!.parity,
    },
  if (c.definition.protocol == InterfaceProtocol.tcpClient)
    'tcpClient': c.definition.tcpClient.toJson(),
  if (c.definition.protocol == InterfaceProtocol.tcpServer)
    'tcpServer': c.definition.tcpServer.toJson(),
  if (c.definition.protocol == InterfaceProtocol.udp)
    'udp': c.definition.udp.toJson(),
};

void _printSavedConnections(
  CliContext ctx,
  List<ConnectionSnapshot> connections,
) {
  ctx.output.writeln('已保存的通信连接配置（${connections.length}）：');
  if (connections.isEmpty) {
    ctx.output.writeln('  （暂无已保存的通信连接配置）');
    return;
  }
  for (final c in connections) {
    final params = describeConnectionParams(c.definition);
    ctx.output.writeln('  ${c.name.padRight(20)} [${c.definition.driverId}]  $params');
  }
}

class _CommSendCommand extends Command<int> {
  _CommSendCommand(this._contextProvider) {
    argParser
      ..addMultiOption('target', abbr: 't', help: '可选：指定一个或多个已连接目标别名/端口（省略时默认使用当前活动连接 *）。')
      ..addOption('hex', help: '发送十六进制字节串（如 "AA 55 01"）。')
      ..addOption('text', help: '发送 UTF-8 文本。')
      ..addOption('file', abbr: 'f', help: '发送文件内容。')
      ..addOption('period-ms', help: '可选：周期发送间隔（毫秒；1-20ms 串口自动启用共享原生高频发送循环）。')
      ..addOption('count', help: '周期发送次数（与 --period-ms 搭配使用）。')
      ..addOption('duration', help: '周期发送持续时间（毫秒，与 --period-ms 搭配使用）。')
      ..addOption('wait-ms', defaultsTo: '0', help: '发送后等待接收应答的毫秒数（0 表示不等待）。')
      ..addOption('expect-hex', help: '可选：期望应答包含的十六进制字节序列，未匹配时返回退出码 65。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'send';

  @override
  String get description => '向已连接的当前活动目标（或指定的一个/多个已连接目标）发送数据，未 connect 时不可发送。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final targets = <String>[
      ...argResults!.multiOption('target').where((t) => t.trim().isNotEmpty),
      ...argResults!.rest.where((t) => t.trim().isNotEmpty),
    ];

    final payload = await _loadSendPayload();
    final periodMsRaw = argResults!.option('period-ms');
    final periodMs = periodMsRaw == null ? null : int.tryParse(periodMsRaw);
    if (periodMsRaw != null && (periodMs == null || periodMs <= 0)) {
      throw CliException(
        '--period-ms 必须是正整数毫秒值：$periodMsRaw',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final countRaw = argResults!.option('count');
    final targetCount = countRaw == null ? null : int.tryParse(countRaw);
    final durationRaw = argResults!.option('duration');
    final durationMs = durationRaw == null ? null : int.tryParse(durationRaw);
    final waitMs = int.tryParse(argResults!.option('wait-ms')!) ?? 0;
    final expectHexRaw = argResults!.option('expect-hex');
    final expectBytes = expectHexRaw == null ? null : parseHexBytes(expectHexRaw);

    final daemon = await ctx.tryConnectCommHost();
    if (daemon == null) {
      final hint = targets.isEmpty ? '<target>' : targets.join(' ');
      throw CliException(
        '当前没有已连接的通信接口，请先执行 clovecom comm connect $hint',
        exitCode: CliExitCodes.usage,
        code: 'not_connected',
      );
    }

    // 多目标群发模式：并发发送到全部已连接目标并汇总结果。
    if (targets.length > 1) {
      return _runMultiSend(
        ctx,
        daemon,
        targets,
        payload,
        periodMs: periodMs,
        targetCount: targetCount,
        durationMs: durationMs,
        waitMs: waitMs,
        expectBytes: expectBytes,
      );
    }

    final targetArg = targets.isEmpty ? null : targets.first;
    try {
      final res = await daemon.send(
        session: ctx.sessionId,
        target: targetArg,
        bytes: payload,
        periodMs: periodMs,
        count: targetCount,
        durationMs: durationMs,
        waitMs: waitMs,
        expectBytes: expectBytes,
      );
      if (ctx.output.jsonMode) {
        ctx.output.writeJson(res);
      } else if (periodMs != null) {
        final accel = res['nativeSerialLoop'] == true;
        ctx.output.writeln(
          '周期发送完成：[${res['alias']}] ${res['target']}（间隔 ${periodMs}ms，发送 ${res['sentRounds']} 轮'
          '${accel ? '，已启用共享原生高频发送循环' : ''}）',
        );
      } else {
        ctx.output.writeln(
          '已发送 ${res['sentBytes']} B 到 [${res['alias']}] ${res['target']}',
        );
        final rxHex = res['receivedHex'] as String?;
        if (rxHex != null && rxHex.isNotEmpty) {
          ctx.output.writeln('收到 ${res['receivedBytes']} B：$rxHex');
        }
        if (res['expectMatched'] == false) {
          ctx.output.err.writeln(
            '未匹配期望应答：${formatHexBytes(expectBytes!)}',
          );
        }
      }
      return res['ok'] == true ? CliExitCodes.success : CliExitCodes.dataErr;
    } finally {
      daemon.close();
    }
  }

  Future<int> _runMultiSend(
    CliContext ctx,
    DaemonClient daemon,
    List<String> targets,
    Uint8List payload, {
    required int? periodMs,
    required int? targetCount,
    required int? durationMs,
    required int waitMs,
    required Uint8List? expectBytes,
  }) async {
    final results = <Map<String, Object?>>[];
    var exitStatus = CliExitCodes.success;
    try {
      final futures = targets.map((rawTarget) async {
        try {
          final res = await daemon.send(
            session: ctx.sessionId,
            target: rawTarget,
            bytes: payload,
            periodMs: periodMs,
            count: targetCount,
            durationMs: durationMs,
            waitMs: waitMs,
            expectBytes: expectBytes,
          );
          return (
            code: res['ok'] == true ? 0 : CliExitCodes.dataErr,
            data: res,
          );
        } catch (error) {
          return (
            code: error is CliException ? error.exitCode : CliExitCodes.ioErr,
            data: <String, dynamic>{
              'ok': false,
              'target': rawTarget,
              'error': '$error',
            },
          );
        }
      });

      final settled = await Future.wait(futures);
      for (final item in settled) {
        results.add(item.data);
        if (item.code != CliExitCodes.success &&
            exitStatus == CliExitCodes.success) {
          exitStatus = item.code;
        }
        if (!ctx.output.jsonMode) {
          final label = item.data['alias'] ?? item.data['target'];
          if (item.data['ok'] == true) {
            if (periodMs != null) {
              ctx.output.writeln(
                '[$label] 周期发送完成（${item.data['sentRounds']} 轮）',
              );
            } else {
              final rxHex = item.data['receivedHex'] as String?;
              ctx.output.writeln(
                '[$label] 已发送 ${item.data['sentBytes']} B'
                '${rxHex != null && rxHex.isNotEmpty ? ' | 收到 ${item.data['receivedBytes']} B：$rxHex' : ''}',
              );
            }
          } else {
            ctx.output.err.writeln(
              '[$label] 失败：${item.data['error'] ?? '未匹配期望应答'}',
            );
          }
        }
      }
    } finally {
      daemon.close();
    }

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': exitStatus == CliExitCodes.success,
        'results': results,
      });
    }
    return exitStatus;
  }

  Future<Uint8List> _loadSendPayload() async {
    final hexArg = argResults!.option('hex');
    final textArg = argResults!.option('text');
    final fileArg = argResults!.option('file');
    final count = [hexArg, textArg, fileArg].whereType<String>().length;
    if (count != 1) {
      throw CliException(
        '请恰好指定 --hex、--text、--file 中的一项发送内容',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    if (hexArg != null) return parseHexBytes(hexArg);
    if (textArg != null) return Uint8List.fromList(utf8.encode(textArg));
    final file = File(fileArg!);
    if (!await file.exists()) {
      throw CliException(
        '发送文件不存在：$fileArg',
        exitCode: CliExitCodes.ioErr,
        code: 'file_not_found',
      );
    }
    return file.readAsBytes();
  }
}

class _CommWatchCommand extends Command<int> {
  _CommWatchCommand(this._contextProvider) {
    argParser
      ..addMultiOption('target', abbr: 't', help: '可选：指定一个或多个已连接目标别名/端口（省略时默认监听当前活动连接 *）。')
      ..addFlag('all', abbr: 'a', negatable: false, help: '同时监听所有活跃连接，并按 [别名] 前缀合流输出。')
      ..addOption('protocol', abbr: 'p', help: '可选：挂接已保存的解析协议 ID 或名称执行实时断帧解码。')
      ..addOption(
        'format',
        allowed: const ['hex', 'text', 'decoded'],
        defaultsTo: 'hex',
        help: '输出格式（指定 --protocol 时默认 decoded）。',
      )
      ..addOption('duration', help: '可选：监听持续时间（毫秒），留空则持续监听直至 Ctrl+C。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'watch';

  @override
  String get description => '持续监听已连接的当前活动目标、指定多个目标或全部连接（--all），未 connect 时不可监听。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final watchAll = argResults!.flag('all');
    final targets = <String>[
      ...argResults!.multiOption('target').where((t) => t.trim().isNotEmpty),
      ...argResults!.rest.where((t) => t.trim().isNotEmpty),
    ];
    if (watchAll && targets.isNotEmpty) {
      throw CliException(
        '--all 不能与指定目标同时使用',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final protocolTarget = argResults!.option('protocol');
    final format = protocolTarget != null && !argResults!.wasParsed('format')
        ? 'decoded'
        : argResults!.option('format')!;
    final durationRaw = argResults!.option('duration');
    final durationMs = durationRaw == null ? null : int.tryParse(durationRaw);

    ProtocolDefinition? protocolDef;
    if (protocolTarget != null) {
      final library = await ctx.loadProtocolLibrary();
      protocolDef = library.savedProtocols
          .where((p) => p.id == protocolTarget || p.name == protocolTarget)
          .firstOrNull;
      if (protocolDef == null) {
        throw CliException(
          '未找到已保存的解析协议：$protocolTarget',
          exitCode: CliExitCodes.usage,
          code: 'protocol_not_found',
        );
      }
    }

    final daemon = await ctx.tryConnectCommHost();
    if (daemon == null) {
      final hint = targets.isEmpty ? '<target>' : targets.join(' ');
      throw CliException(
        '当前没有已连接的通信接口，请先执行 clovecom comm connect $hint',
        exitCode: CliExitCodes.usage,
        code: 'not_connected',
      );
    }

    try {
      return await _watchViaDaemon(
        ctx,
        daemon,
        targets: targets,
        watchAll: watchAll,
        format: format,
        protocolDef: protocolDef,
        durationMs: durationMs,
      );
    } finally {
      daemon.close();
    }
  }

  Future<int> _watchViaDaemon(
    CliContext ctx,
    DaemonClient daemon, {
    required List<String> targets,
    required bool watchAll,
    required String format,
    required ProtocolDefinition? protocolDef,
    required int? durationMs,
  }) async {
    final stream = await daemon.watch(
      session: ctx.sessionId,
      targets: targets.isEmpty ? null : targets,
      all: watchAll,
    );
    final showAliasPrefix = watchAll || targets.length > 1;
    final decoders = <String, FrameDecoder>{};
    final stop = Completer<void>();
    Timer? timer;
    if (durationMs != null && durationMs > 0) {
      timer = Timer(Duration(milliseconds: durationMs), () {
        if (!stop.isCompleted) stop.complete();
      });
    }
    ctx.signals.registerCleanup(() async {
      daemon.close();
      if (!stop.isCompleted) stop.complete();
    });

    final sub = stream.listen(
      (event) {
        final alias = event['alias'] as String? ?? '';
        final base64Str = event['base64'] as String? ?? '';
        final bytes = base64Decode(base64Str);
        final decoder = protocolDef == null
            ? null
            : decoders.putIfAbsent(alias, () => FrameDecoder(protocolDef));
        _emitWatchPacket(
          ctx,
          bytes,
          format: format,
          decoder: decoder,
          aliasPrefix: showAliasPrefix ? alias : null,
          aliasMeta: alias,
          targetMeta: event['target'] as String?,
        );
      },
      onDone: () {
        if (!stop.isCompleted) stop.complete();
      },
      onError: (_) {
        if (!stop.isCompleted) stop.complete();
      },
    );

    try {
      await Future.any<void>([stop.future, ctx.signals.onCancelled]);
    } finally {
      timer?.cancel();
      await sub.cancel();
    }
    return ctx.signals.isCancelled ? CliExitCodes.sigint : CliExitCodes.success;
  }

  void _emitWatchPacket(
    CliContext ctx,
    Uint8List bytes, {
    required String format,
    required FrameDecoder? decoder,
    String? aliasPrefix,
    String? aliasMeta,
    String? targetMeta,
  }) {
    final prefix = aliasPrefix == null || aliasPrefix.isEmpty
        ? ''
        : '[$aliasPrefix] ';
    if (decoder != null) {
      final batch = decoder.add(bytes);
      for (final frame in batch.frames) {
        if (ctx.output.jsonMode) {
          ctx.output.writeNdjson('decoded', {
            if (aliasMeta != null && aliasMeta.isNotEmpty) 'alias': aliasMeta,
            if (targetMeta != null && targetMeta.isNotEmpty)
              'target': targetMeta,
            'messageType': frame.messageTypeName,
            'hex': formatHexBytes(frame.bytes),
            'values': {
              for (final e in frame.values.entries) e.key: '${e.value}',
            },
          });
        } else {
          ctx.output.writeln('$prefix[${frame.messageTypeName}] ${frame.values}');
        }
      }
      return;
    }
    final formatted = format == 'text'
        ? utf8.decode(bytes, allowMalformed: true)
        : formatHexBytes(bytes);
    if (ctx.output.jsonMode) {
      ctx.output.writeNdjson('rx', {
        if (aliasMeta != null && aliasMeta.isNotEmpty) 'alias': aliasMeta,
        if (targetMeta != null && targetMeta.isNotEmpty) 'target': targetMeta,
        'bytes': bytes.length,
        'hex': formatHexBytes(bytes),
        if (format == 'text') 'text': formatted,
      });
    } else {
      ctx.output.writeln('$prefix$formatted');
    }
  }
}

class _CommSendFileCommand extends Command<int> {
  _CommSendFileCommand(this._contextProvider) {
    argParser
      ..addOption('target', abbr: 't', help: '可选：指定已连接的目标别名/端口（省略时默认使用当前活动连接 *）。')
      ..addOption('file', abbr: 'f', help: '待发送文件路径（也可作为位置参数传入）。')
      ..addOption(
        'protocol',
        abbr: 'p',
        defaultsTo: rawBinaryProtocolName,
        help: '协议 Lua 脚本文件名（默认 $rawBinaryProtocolName，可选 ymodem_send.lua 等）或本地 .lua 文件路径。',
      )
      ..addOption('timeout', help: '可选：传输超时时间（毫秒）。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'send-file';

  @override
  String get description =>
      '在已连接通信接口上发送文件（默认 $rawBinaryProtocolName，支持脚本文件名或本地 .lua 路径）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final optTarget = argResults!.option('target');
    final optFile = argResults!.option('file');
    final rest = argResults!.rest;

    String? target = optTarget;
    String? filePath = optFile;
    if (filePath == null) {
      if (rest.length == 1) {
        filePath = rest.first;
      } else if (rest.length == 2 && target == null) {
        target = rest[0];
        filePath = rest[1];
      } else {
        throw CliException(
          '用法：clovecom comm send-file [target] <file> [--protocol ymodem|raw|<协议>]',
          exitCode: CliExitCodes.usage,
          code: 'usage',
        );
      }
    } else if (rest.length == 1 && target == null) {
      target = rest.first;
    } else if (rest.isNotEmpty) {
      throw CliException(
        '用法：clovecom comm send-file [target] --file <file> [--protocol ymodem|raw|<协议>]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final absoluteFile = File(filePath).absolute.path;
    if (!File(absoluteFile).existsSync()) {
      throw CliException(
        '待发送文件不存在：$filePath',
        exitCode: CliExitCodes.ioErr,
        code: 'file_not_found',
      );
    }

    final timeoutRaw = argResults!.option('timeout');
    final timeoutMs = timeoutRaw == null ? null : _parsePositiveInt(timeoutRaw, '--timeout');

    final rawProtocol = argResults!.option('protocol')!;
    final protocolSpec = File(rawProtocol).existsSync()
        ? File(rawProtocol).absolute.path
        : rawProtocol;

    return _runDaemonTransfer(
      ctx,
      target: target,
      direction: 'send',
      protocol: protocolSpec,
      inputFile: absoluteFile,
      timeoutMs: timeoutMs,
    );
  }
}

class _CommRecvFileCommand extends Command<int> {
  _CommRecvFileCommand(this._contextProvider) {
    argParser
      ..addOption('target', abbr: 't', help: '可选：指定已连接的目标别名/端口（省略时默认使用当前活动连接 *）。')
      ..addOption('output', abbr: 'o', defaultsTo: '.', help: '接收文件保存目录（默认当前目录）。')
      ..addOption(
        'protocol',
        abbr: 'p',
        defaultsTo: rawBinaryReceiveProtocolName,
        help: '协议 Lua 脚本文件名（默认 $rawBinaryReceiveProtocolName，可选 ymodem_receive.lua 等）或本地 .lua 文件路径。',
      )
      ..addOption('timeout', help: '可选：传输超时时间（毫秒）。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'recv-file';

  @override
  String get description =>
      '在已连接通信接口上接收文件（默认 $rawBinaryReceiveProtocolName，支持脚本文件名或本地 .lua 路径）。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final optTarget = argResults!.option('target');
    final rest = argResults!.rest;
    if (rest.length > 1 || (rest.isNotEmpty && optTarget != null)) {
      throw CliException(
        '用法：clovecom comm recv-file [target] [--output <dir>] [--protocol ymodem|raw|<协议>]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final target = optTarget ?? (rest.isEmpty ? null : rest.first);
    final outDir = Directory(argResults!.option('output')!).absolute.path;
    final timeoutRaw = argResults!.option('timeout');
    final timeoutMs = timeoutRaw == null ? null : _parsePositiveInt(timeoutRaw, '--timeout');

    final rawProtocol = argResults!.option('protocol')!;
    final protocolSpec = File(rawProtocol).existsSync()
        ? File(rawProtocol).absolute.path
        : rawProtocol;

    return _runDaemonTransfer(
      ctx,
      target: target,
      direction: 'recv',
      protocol: protocolSpec,
      outputDir: outDir,
      timeoutMs: timeoutMs,
    );
  }
}

Future<int> _runDaemonTransfer(
  CliContext ctx, {
  required String? target,
  required String direction,
  required String protocol,
  String? inputFile,
  String? outputDir,
  int? timeoutMs,
}) async {
  final daemon = await ctx.tryConnectCommHost();
  if (daemon == null) {
    final hint = (target == null || target.isEmpty) ? '<target>' : target;
    throw CliException(
      '当前没有已连接的通信接口，请先执行 clovecom comm connect $hint',
      exitCode: CliExitCodes.usage,
      code: 'not_connected',
    );
  }

  ctx.signals.registerCleanup(() async => daemon.close());
  Map<String, dynamic>? finalResult;
  try {
    final stream = await daemon.transfer(
      session: ctx.sessionId,
      target: target,
      direction: direction,
      protocol: protocol,
      inputFile: inputFile,
      outputDir: outputDir,
      timeoutMs: timeoutMs,
    );

    await for (final event in stream) {
      final type = event['event'] as String? ?? '';
      if (type == 'log') {
        final msg = event['message'] as String? ?? '';
        if (ctx.output.jsonMode) {
          ctx.output.writeNdjson('log', {'message': msg});
        } else {
          ctx.output.log(msg);
        }
      } else if (type == 'progress') {
        final progress = event['progress'];
        final transferred = event['transferredBytes'];
        if (ctx.output.jsonMode) {
          ctx.output.writeNdjson('progress', {
            'progress': ?progress,
            'transferredBytes': ?transferred,
          });
        } else {
          final pct = progress != null ? '$progress%' : '--%';
          final bytesStr = transferred is num ? '（${_formatBytes(transferred.toInt())}）' : '';
          ctx.output.log('传输进度：$pct$bytesStr');
        }
      } else if (type == 'result') {
        finalResult = event;
        if (ctx.output.jsonMode) {
          ctx.output.writeNdjson('result', {
            for (final e in event.entries)
              if (e.key != 'event') e.key: e.value,
          });
        }
      }
    }
  } finally {
    daemon.close();
  }

  if (ctx.signals.isCancelled) return CliExitCodes.sigint;
  if (finalResult == null) {
    throw CliException(
      '文件传输异常中断，未收到终态回执',
      exitCode: CliExitCodes.ioErr,
      code: 'transfer_interrupted',
    );
  }

  final ok = finalResult['ok'] == true;
  if (!ctx.output.jsonMode) {
    final alias = finalResult['alias'] ?? target ?? '';
    final protoName = finalResult['protocol'] ?? protocol;
    final elapsedMs = finalResult['elapsedMs'];
    if (ok) {
      final sizeInfo = finalResult['fileSize'] is num
          ? '，大小 ${_formatBytes((finalResult['fileSize'] as num).toInt())}'
          : (finalResult['transferredBytes'] is num
              ? '，已传 ${_formatBytes((finalResult['transferredBytes'] as num).toInt())}'
              : '');
      final dirInfo = finalResult['outputDir'] != null
          ? '，保存目录：${finalResult['outputDir']}'
          : '';
      ctx.output.writeln(
        '文件${direction == 'send' ? '发送' : '接收'}完成 [$alias]（协议：$protoName$sizeInfo，耗时 ${elapsedMs ?? 0}ms$dirInfo）',
      );
    } else {
      ctx.output.err.writeln(
        '文件${direction == 'send' ? '发送' : '接收'}失败 [$alias]：${finalResult['error'] ?? finalResult['terminal']}',
      );
    }
  }

  if (ok) return CliExitCodes.success;
  if (finalResult['terminal'] == 'timeout') return CliExitCodes.ioErr;
  return CliExitCodes.software;
}

int _parsePositiveInt(String raw, String flagName) {
  final value = int.tryParse(raw.trim());
  if (value == null || value <= 0) {
    throw CliException(
      '$flagName 必须是正整数：$raw',
      exitCode: CliExitCodes.usage,
      code: 'usage',
    );
  }
  return value;
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
