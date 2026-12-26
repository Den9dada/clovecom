import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/clovecom_core.dart';
import 'package:clovecom_core/features/communication/application/rtt/rtt_elf.dart';
import 'package:test/test.dart';

// 最小 ARM ELF32，包含空节、符号表、字符串表和 .bss。
Uint8List firmware({bool defined = true}) {
  const sections = 52;
  const symbols = sections + 4 * 40;
  const strings = symbols + 32;
  final names = ascii.encode('\x00_SEGGER_RTT\x00');
  final data = ByteData(strings + names.length);
  final bytes = data.buffer.asUint8List();
  void u16(int offset, int value) =>
      data.setUint16(offset, value, Endian.little);
  void u32(int offset, int value) =>
      data.setUint32(offset, value, Endian.little);
  bytes.setAll(0, [0x7f, 69, 76, 70, 1, 1, 1]);
  u16(16, 2);
  u16(18, 40);
  u32(20, 1);
  u32(32, sections);
  u16(40, 52);
  u16(46, 40);
  u16(48, 4);
  u16(50, 2); // 节名与符号名共用字符串表。
  const symtab = sections + 40;
  u32(symtab + 4, 2);
  u32(symtab + 16, symbols);
  u32(symtab + 20, 32);
  u32(symtab + 24, 2);
  u32(symtab + 28, 1);
  u32(symtab + 36, 16);
  const strtab = sections + 80;
  u32(strtab + 4, 3);
  u32(strtab + 16, strings);
  u32(strtab + 20, names.length);
  const bss = sections + 120;
  u32(bss + 4, 8);
  u32(bss + 12, 0x200012AC);
  u32(bss + 20, 128);
  u32(symbols + 16, 1);
  u32(symbols + 20, defined ? 0x200012AC : 0);
  data.setUint8(symbols + 28, 0x11);
  u16(symbols + 30, defined ? 3 : 0);
  bytes.setAll(strings, names);
  return bytes;
}

void main() {
  late File file;
  late RttInterfaceParams params;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('clovecom-elf-');
    addTearDown(() => dir.delete(recursive: true));
    file = File.fromUri(dir.uri.resolve('固件 1.elf'));
    params = RttInterfaceParams(
      backend: RttBackendKind.jlinkDll,
      targetDevice: 'STM32F407VG',
      controlBlockMode: RttControlBlockMode.elf,
      elfPath: file.path,
    );
  });

  test('J-Link 从 ELF 取得固定地址，保留原始配置', () async {
    await file.writeAsBytes(firmware());
    final result = await resolveRttControlBlock(params);
    expect(result.controlBlockMode, RttControlBlockMode.exact);
    expect(result.controlBlockAddress, '0x200012AC');
    expect(result.backend, RttBackendKind.jlinkDll);
    expect(params.controlBlockMode, RttControlBlockMode.elf);
  });

  test('TCP 只发送 ELF 解析出的地址，运行时显示同一地址', () async {
    await file.writeAsBytes(firmware());
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final peer = server.first;
    final transport = await RttSessionTransport.open(
      params.copyWith(backend: RttBackendKind.tcpServer, tcpPort: server.port),
    );
    addTearDown(transport.close);
    final socket = await peer;
    addTearDown(socket.destroy);
    final line = await socket
        .cast<List<int>>()
        .transform(ascii.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 3));
    expect(line, 'SetRTTAddr;0x200012AC');
    expect(
      (await transport.readRuntime())['controlBlockAddress'],
      '0x200012AC',
    );
  });

  test('ELF 缺失、格式损坏或仅有未定义符号时拒绝打开，不回退扫描', () async {
    for (final backend in [RttBackendKind.jlinkDll, RttBackendKind.tcpServer]) {
      if (await file.exists()) await file.delete();
      Future<void> check(String message) => expectLater(
        RttSessionTransport.open(params.copyWith(backend: backend)),
        throwsA(
          isA<StateError>().having((e) => e.message, '原因', contains(message)),
        ),
      );
      await check('读取 ELF');
      await file.writeAsString('invalid');
      await check('解析 ELF');
      await file.writeAsBytes(firmware(defined: false));
      await check('_SEGGER_RTT');
    }
  });
}
