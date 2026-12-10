import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';

import '../cli_context.dart';
import '../daemon/daemon_client.dart';
import '../daemon/daemon_protocol.dart';
import '../exit_codes.dart';

/// `clovecom comm scan`：执行接口扫描，列出本地可用串口与网卡（本地IP）及占用状态。
class CommScanCommand extends Command<int> {
  CommScanCommand(this._contextProvider) {
    argParser
      ..addOption(
        'kind',
        abbr: 'k',
        allowed: const ['all', 'serial', 'network'],
        defaultsTo: 'all',
        help: '筛选扫描的通信接口类型。',
      )
      ..addFlag(
        'check-busy',
        defaultsTo: true,
        help: '默认开启 Win32 串口占用探测（传 --no-check-busy 可跳过底层试探）。',
      );
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'scan';

  @override
  String get description => '执行接口扫描，列出本地可用串口与网卡（本地IP）及占用状态。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final kind = argResults!.option('kind')!;
    final checkBusy = argResults!.flag('check-busy');
    final includeSerial = kind == 'all' || kind == 'serial';
    final includeNetwork = kind == 'all' || kind == 'network';

    final result = await scanInterfaceEndpoints(const SerialPortScanner());
    final serials = includeSerial ? result.serialPorts : const <PortDetailInfo>[];
    final nics = includeNetwork ? result.nics : const <NicEndpoint>[];

    // 无侵入查询当前已运行的无头守护进程，获取 CLI 自身占用的串口与网卡连接。
    final cliSerialOwners = <String, String>{};
    final cliNicCounts = <String, int>{};
    final dataDir = await ctx.resolveDataDir();
    final daemon = await DaemonClient.tryConnectExisting(dataDir);
    if (daemon != null) {
      try {
        final st = await daemon.status(ctx.sessionId);
        for (final DaemonConnectionSummary c in st.connections) {
          if (c.serialPort != null && c.serialPort!.isNotEmpty) {
            cliSerialOwners[c.serialPort!.toUpperCase()] = c.alias;
          }
          if (c.nicKey != null) {
            final key = c.nicKey!.isEmpty ? '0.0.0.0' : c.nicKey!;
            cliNicCounts[key] = (cliNicCounts[key] ?? 0) + 1;
          }
        }
      } catch (_) {
        // 守护进程查询失败不影响扫描
      } finally {
        daemon.close();
      }
    }

    final serialEntries = <Map<String, Object?>>[];
    for (final port in serials) {
      final upper = port.portName.toUpperCase();
      final cliOwner = cliSerialOwners[upper];
      String status;
      bool inUse;
      String? occupiedBy;
      String statusLabel;

      if (cliOwner != null) {
        status = 'in_use';
        inUse = true;
        occupiedBy = 'cli:$cliOwner';
        statusLabel = '已占用 (CLI: $cliOwner)';
      } else if (checkBusy && Platform.isWindows) {
        final probe = probeWin32SerialPortOccupancy(upper);
        switch (probe.status) {
          case SerialPortOccupancy.available:
            status = 'available';
            inUse = false;
            occupiedBy = null;
            statusLabel = '空闲';
          case SerialPortOccupancy.inUse:
            status = 'in_use';
            inUse = true;
            occupiedBy = 'external';
            statusLabel = '已占用 (外部程序)';
          case SerialPortOccupancy.unavailable:
            status = 'unavailable';
            inUse = false;
            occupiedBy = null;
            statusLabel = '不可用 (err=${probe.errorCode})';
        }
      } else {
        status = 'unknown';
        inUse = false;
        occupiedBy = null;
        statusLabel = '未探测';
      }

      serialEntries.add({
        'portName': port.portName,
        'displayText': port.displayText,
        'friendlyName': port.friendlyName,
        'status': status,
        'inUse': inUse,
        'occupiedBy': ?occupiedBy,
        'statusLabel': statusLabel,
      });
    }

    final nicEntries = <Map<String, Object?>>[];
    for (final nic in nics) {
      final activeCount =
          (cliNicCounts[nic.ip] ?? 0) + (cliNicCounts['0.0.0.0'] ?? 0);
      nicEntries.add({
        'ip': nic.ip,
        'name': nic.name,
        'label': nic.label,
        'activeCliConnections': activeCount,
        'statusLabel': activeCount > 0 ? 'CLI 活跃连接: $activeCount' : '空闲',
      });
    }

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'kind': kind,
        'serialPorts': serialEntries,
        'nics': nicEntries,
        if (includeSerial && result.serialWarning != null)
          'serialWarning': result.serialWarning,
        if (includeNetwork && result.nicWarning != null)
          'nicWarning': result.nicWarning,
      });
      return CliExitCodes.success;
    }

    if (includeSerial) {
      ctx.output.writeln('串口接口（${serialEntries.length}）：');
      if (serialEntries.isEmpty) {
        ctx.output.writeln('  （无可用串口）');
      } else {
        for (final item in serialEntries) {
          final portName = (item['portName'] as String).padRight(8);
          final statusLabel = (item['statusLabel'] as String).padRight(18);
          ctx.output.writeln('  $portName $statusLabel ${item['displayText']}');
        }
      }
      if (result.serialWarning != null) {
        ctx.output.log('警告：${result.serialWarning}');
      }
    }
    if (includeNetwork) {
      ctx.output.writeln('网卡接口（${nicEntries.length}）：');
      if (nicEntries.isEmpty) {
        ctx.output.writeln('  （无可用网卡）');
      } else {
        for (final item in nicEntries) {
          final ip = (item['ip'] as String).padRight(16);
          final statusLabel = (item['statusLabel'] as String).padRight(16);
          ctx.output.writeln('  $ip $statusLabel ${item['label']}');
        }
      }
      if (result.nicWarning != null) {
        ctx.output.log('警告：${result.nicWarning}');
      }
    }
    return CliExitCodes.success;
  }
}
