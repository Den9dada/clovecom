import 'package:clovecom/main.dart';
import 'package:clovecom/features/ch34x/domain/ch341_device_info.dart';
import 'package:clovecom/features/ch34x/application/ch341_service_win32.dart';
import 'package:clovecom/shared/workbench/status_bar_service.dart';
import 'package:clovecom/shared/workbench/page_module_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

class _FakeCh341 extends Ch341ServiceWin32 {
  _FakeCh341(this.devices);

  final List<Ch341DeviceInfo> devices;
  int loads = 0;
  int scans = 0;
  int disposals = 0;

  @override
  bool loadDriver() {
    loads++;
    return true;
  }

  @override
  List<Ch341DeviceInfo> enumerateDevices() {
    scans++;
    return devices;
  }

  @override
  void unloadDriver() {}

  @override
  void dispose() {
    disposals++;
  }
}

void main() {
  testWidgets('应用实例隔离状态栏和 CH341 驱动，并由页面释放驱动', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final firstStatus = StatusBarService();
    final secondStatus = StatusBarService();
    addTearDown(firstStatus.dispose);
    addTearDown(secondStatus.dispose);
    final first = _FakeCh341([
      Ch341DeviceInfo(
        deviceIndex: 0,
        description: '测试 CH341',
        vid: 0x1a86,
        pid: 0x5512,
      ),
    ]);
    final second = _FakeCh341([]);

    Future<void> mount(StatusBarService status, _FakeCh341 device) async {
      await tester.pumpWidget(
        MyApp(statusBar: status, createCh341Service: () => device),
      );
      await tester.pumpAndSettle();
      expect(device.loads, 0);
      await tester.tap(find.text('CH34x 调试'));
      await tester.pumpAndSettle();
      expect(device.loads, 1);
      expect(device.scans, 1);
    }

    await mount(firstStatus, first);
    expect(firstStatus.statusFor(PageModuleId.ch34x).text, contains('1 个设备'));
    expect(secondStatus.statusFor(PageModuleId.ch34x), StatusBarInfo.empty);
    expect(second.loads, 0);
    await tester.pumpWidget(const SizedBox());
    expect(first.disposals, 1);

    await mount(secondStatus, second);
    expect(secondStatus.statusFor(PageModuleId.ch34x).text, contains('未检测到设备'));
    expect(firstStatus.statusFor(PageModuleId.ch34x).text, contains('1 个设备'));
    await tester.pumpWidget(const SizedBox());
    expect(second.disposals, 1);
    expect(tester.takeException(), isNull);
  });
}
