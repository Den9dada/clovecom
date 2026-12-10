import 'dart:io';

import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('CoreValueNotifier 在值变更时通知并支持取消订阅', () {
    final notifier = CoreValueNotifier<int>(0);
    var count = 0;
    void listener() => count++;
    notifier.addListener(listener);
    notifier.value = 0;
    expect(count, 0);
    notifier.value = 1;
    expect(count, 1);
    notifier.removeListener(listener);
    notifier.value = 2;
    expect(count, 1);
    notifier.dispose();
  });

  test('resolveClovecomDataDirectory 支持显式覆盖路径并自动建目录', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-core-data-');
    addTearDown(() => temp.delete(recursive: true));
    final override = p.join(temp.path, 'custom-data');
    final resolved = await resolveClovecomDataDirectory(overridePath: override);
    expect(resolved.existsSync(), isTrue);
    expect(p.normalize(resolved.path), p.normalize(override));
  });

  test('withCrossProcessFileLock 串行化并发写入', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-core-lock-');
    addTearDown(() => temp.delete(recursive: true));
    final target = File(p.join(temp.path, 'state.json'));

    var active = 0;
    var maxConcurrent = 0;
    await Future.wait(
      List.generate(6, (index) async {
        await withCrossProcessFileLock(target, () async {
          active++;
          if (active > maxConcurrent) maxConcurrent = active;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await target.writeAsString('write-$index', flush: true);
          active--;
        });
      }),
    );

    expect(maxConcurrent, 1);
    expect(target.existsSync(), isTrue);
  });

  test(
    'Windows 下共享原生串口循环 DLL 可通过 code_assets 正常加载',
    () {
      expect(NativeSerialLoop.available, isTrue);
      expect(NativeSerialLoop.supportsPeriod(5000), isTrue);
      expect(NativeSerialLoop.supportsPeriod(500), isFalse);
    },
    skip: !Platform.isWindows,
  );
}
