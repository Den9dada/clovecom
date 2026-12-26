import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../../shared/transport/rtt_params.dart';
import 'rtt_probe_scanner.dart';

/// probe-rs 在 attach 时解析 ELF；其他后端仅在本次连接中使用解析出的固定地址。
Future<RttInterfaceParams> resolveRttControlBlock(
  RttInterfaceParams params,
) async {
  if (params.controlBlockMode != RttControlBlockMode.elf ||
      params.backend == RttBackendKind.probeRs) {
    return params;
  }
  final exe = resolveProbeRsSidecarPath();
  if (exe == null) {
    throw StateError('ELF 定位需要 clovecom_rtt_probe.exe，请检查安装目录');
  }
  final process = await Process.start(exe, [
    'resolve-elf',
    params.elfPath.trim(),
  ]);
  try {
    final output = process.stdout.transform(utf8.decoder).join();
    final drain = process.stderr.drain<void>();
    final (code, text, _) = await (
      process.exitCode,
      output,
      drain,
    ).wait.timeout(const Duration(seconds: 15));
    if (text.trim().isEmpty) {
      throw StateError('ELF 解析程序未返回结果（退出码 $code）');
    }
    final result = jsonDecode(text) as Map<String, dynamic>;
    final address = result['address'];
    if (code != 0 ||
        address is! String ||
        !RegExp(r'^0x[0-9A-Fa-f]{1,16}$').hasMatch(address)) {
      throw StateError(result['message'] ?? '未能解析 _SEGGER_RTT 地址');
    }
    return params.copyWith(
      controlBlockMode: RttControlBlockMode.exact,
      controlBlockAddress: address,
    );
  } on TimeoutException {
    process.kill();
    throw TimeoutException('解析 RTT 控制块 ELF 符号超时');
  }
}
