import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/checksum/crc_calculator.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';
import 'package:clovecom/features/toolbox/application/bin_link_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/crc_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/hxe_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('clovecom_toolbox_');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  File file(String name) => File('${directory.path}/$name');

  test('批量导入从现有片段对齐末尾开始，并按实际长度递增地址', () async {
    final vm = BinLinkViewModel();
    addTearDown(vm.dispose);
    await vm.addManualHex(addressText: '2', hexText: '01');
    vm.updateSegmentAlignment(0, 8);
    final first = await file('one.bin').writeAsBytes([1, 2, 3]);
    final empty = await file('empty.bin').writeAsBytes([]);
    final last = await file('last.bin').writeAsBytes([4]);
    await vm.importPaths([first.path, empty.path, last.path]);
    expect(vm.segments.map((s) => s.address), [2, 8, 11, 11]);
    expect(vm.previewBytes.skip(8), [1, 2, 3, 4]);
  });

  test('CRC 合并大文件并应用最新预设，复用已解析的预览', () async {
    final bytes = Uint8List(256 * 1024)..fillRange(0, 256 * 1024, 0xAA);
    final first = await file('a.bin').writeAsBytes(bytes);
    final second = await file('b.bin').writeAsBytes([0x42]);
    final vm = CrcViewModel()..setInputMode(DataInputMode.file);
    addTearDown(vm.dispose);

    await vm.importFiles([first.path, second.path]);
    expect(vm.calculating, isTrue);
    expect(vm.result, isNull);
    vm.selectPreset('CRC-32');
    vm.selectPreset('CRC-16/MODBUS');
    await _crcFinished(vm);
    final preview = vm.currentBytes!;
    expect(preview.length, bytes.length + 1);
    expect(preview.last, 0x42);
    expect(vm.result, CrcCalculator.calculate(preview, vm.effectiveParams));

    vm.selectPreset('CRC-32');
    await _crcFinished(vm);
    expect(vm.currentBytes, same(preview));
    expect(vm.result, BinLinkService.computeOutputCrc(preview));

    vm.toggleFileSelection(0);
    expect(vm.calculating, isFalse);
    expect(vm.currentBytes, [0x42]);
    expect(vm.result, BinLinkService.computeOutputCrc([0x42]));
  });

  test('CRC 切到小输入后沿用新结果，销毁时撤销待执行计算', () async {
    final vm = CrcViewModel()..setInputMode(DataInputMode.ascii);
    final text = 'A' * (2 * 1024 * 1024);
    vm.setAsciiText(text);
    expect(vm.calculating, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 155));
    vm.setInputMode(DataInputMode.hex);
    vm.setHexText('31 32 33 34');
    expect(vm.result, 0x30BA);
    expect(vm.calculating, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(vm.result, 0x30BA);
    vm.setInputMode(DataInputMode.ascii);
    expect(vm.calculating, isTrue);
    vm.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 170));
  });

  test('并发导入同一 Intel HEX 只保留一份并完整恢复数据', () async {
    final payload = Uint8List(128 * 1024);
    for (var index = 0; index < payload.length; index++) {
      payload[index] = index & 0xFF;
    }
    const baseAddress = 0x1FFFC;
    final hex = HexWriter.bytesToHex(payload, baseAddress: baseAddress);
    final source = await file('firmware.hex').writeAsString(hex);
    final invalid = await file('invalid.hex').writeAsString(':00000001FE');
    final vm = HxeViewModel();
    addTearDown(vm.dispose);

    await Future.wait([
      vm.importPaths([source.path]),
      vm.importPaths([source.path]),
    ]);
    expect(vm.files, hasLength(1));
    expect(vm.baseAddress, baseAddress);
    expect(vm.bytes, orderedEquals(payload));

    await vm.importPaths([invalid.path]);
    expect(vm.files, hasLength(1));
    expect(vm.lastError, contains('HEX 校验和错误'));
  });

  test('Intel HEX 导入完成前销毁时丢弃后台结果', () async {
    final source = await file('firmware.hex').writeAsString(':00000001FF');
    final vm = HxeViewModel();
    final pending = vm.importPaths([source.path]);
    vm.dispose();
    await pending;
    expect(vm.files, isEmpty);
  });

  test('并发修改大 BIN 片段后预览和分段 CRC 一致', () async {
    final length = 256 * 1024 + 1;
    final source = await file('firmware.bin').writeAsBytes(Uint8List(length));
    final vm = BinLinkViewModel();
    addTearDown(vm.dispose);
    await vm.importPaths([source.path]);
    final before = vm.getSegmentCrc(0);
    vm.updateSegmentAddress(0, '2');
    expect(vm.getSegmentCrc(0), before);
    await Future.wait([
      vm.addManualHex(addressText: '3', hexText: 'AA'),
      vm.addManualHex(addressText: '4', hexText: 'BB'),
    ]);
    expect(vm.previewBytes.take(6), [0xFF, 0xFF, 0, 0xAA, 0xBB, 0]);
    expect(
      vm.getSegmentCrc(0),
      BinLinkService.computeSegmentCrc(vm.segments.single.bytes),
    );
    expect(vm.outputCrc32, BinLinkService.computeOutputCrc(vm.previewBytes));
  });
}

Future<void> _crcFinished(CrcViewModel vm) async {
  final finished = Completer<void>();
  void listener() {
    if (!vm.calculating && !finished.isCompleted) finished.complete();
  }

  vm.addListener(listener);
  listener();
  try {
    await finished.future.timeout(const Duration(seconds: 5));
    expect(vm.calculationError, isNull);
  } finally {
    vm.removeListener(listener);
  }
}
