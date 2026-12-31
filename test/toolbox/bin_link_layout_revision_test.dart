import 'package:clovecom/features/toolbox/application/bin_link_viewmodel.dart';
import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BinLinkViewModel vm;

  setUp(() {
    vm = BinLinkViewModel();
  });
  tearDown(() => vm.dispose());

  test('初始修订号为 0', () {
    expect(vm.layoutRevision, 0);
  });

  test('影响规划的变更自增修订号', () {
    var rev = vm.layoutRevision;
    vm.addManualHex(addressText: '0', hexText: '01 02');
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.updateSegmentAddress(0, '4');
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.updateSegmentAlignment(0, 8);
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.toggleSegmentEnabled(0);
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.setFillByteValue(0xEE);
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.addManualHex(addressText: '20', hexText: '03');
    vm.autoArrange();
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.checkConflicts();
    expect(vm.layoutRevision, greaterThan(rev));
    rev = vm.layoutRevision;

    vm.removeSegment(0);
    expect(vm.layoutRevision, greaterThan(rev));
  });

  test('改名不自增修订号（布局不渲染名字）', () {
    vm.addManualHex(addressText: '0', hexText: '01 02');
    final rev = vm.layoutRevision;
    vm.updateSegmentName(0, '新名字');
    expect(vm.layoutRevision, rev);
    expect(vm.segments.first.name, '新名字');
  });

  test('清错误不自增修订号', () {
    vm.addManualHex(addressText: '0', hexText: '01');
    vm.addManualHex(addressText: '0', hexText: '02');
    final rev = vm.layoutRevision;
    vm.clearError();
    expect(vm.layoutRevision, rev);
  });

  test('无效地址输入失败时不自增修订号', () {
    vm.addManualHex(addressText: '0', hexText: '01');
    final rev = vm.layoutRevision;
    vm.updateSegmentAddress(0, '不是数字');
    expect(vm.layoutRevision, rev);
    expect(vm.lastError, isNotNull);
  });

  test('拖拽重排片段后保留基地址并自动重新顺排地址、对齐填充与预览', () {
    vm.setFillByteValue(0xAA);
    vm.addManualHex(addressText: '0x100', hexText: '11 22');
    vm.updateSegmentName(0, 'SegA');
    vm.addManualHex(addressText: '0x200', hexText: '33 44 55');
    vm.updateSegmentName(1, 'SegB');
    vm.updateSegmentAlignment(1, 16);

    final colorA = vm.segments[0].colorIndex;
    final colorB = vm.segments[1].colorIndex;
    expect(colorA, isNot(equals(colorB)));

    final revBefore = vm.layoutRevision;
    // 将 SegB 拖到第一位（0）
    vm.reorderSegment(1, 0);

    expect(vm.layoutRevision, greaterThan(revBefore));
    expect(vm.hasConflicts, isFalse);
    expect(vm.segments[0].name, 'SegB');
    expect(vm.segments[0].colorIndex, colorB);
    expect(vm.segments[0].address, 0x100);
    // SegB 长度 3 字节且 16 字节对齐 -> alignedEndAddress = 0x110，SegA 紧随其后
    expect(vm.segments[1].name, 'SegA');
    expect(vm.segments[1].colorIndex, colorA);
    expect(vm.segments[1].address, 0x110);
    // 预览字节：0x100..0x102 为 SegB，0x103..0x10F 填充 0xAA，0x110..0x111 为 SegA
    final base = vm.previewBaseAddress;
    expect(vm.previewBytes.length, 0x112 - base);
    expect(vm.previewBytes.sublist(0x100 - base, 0x103 - base), [0x33, 0x44, 0x55]);
    expect(vm.previewBytes[0x103 - base], 0xAA);
    expect(vm.previewBytes.sublist(0x110 - base, 0x112 - base), [0x11, 0x22]);
  });

  test('地址锁定后禁止手动修改，且自动排列与拖拽重排均保持锁定地址并避让冲突', () {
    vm.addManualHex(addressText: '0x0', hexText: '01 02 03 04');
    vm.updateSegmentName(0, 'Boot');
    vm.addManualHex(addressText: '0x100', hexText: 'AA BB CC DD');
    vm.updateSegmentName(1, 'App');
    vm.addManualHex(addressText: '0x200', hexText: 'EE FF');
    vm.updateSegmentName(2, 'Cfg');

    // 锁定 App 地址为 0x100
    vm.toggleSegmentAddressLocked(1);
    expect(vm.segments[1].addressLocked, isTrue);

    // 锁定时直接修改地址无效
    vm.updateSegmentAddress(1, '0x300');
    expect(vm.segments[1].address, 0x100);

    // 自动排列：Boot 放 0x0，App 保持 0x100，Cfg 紧随 App 之后放 0x104
    vm.autoArrange();
    expect(vm.segments[0].address, 0x0);
    expect(vm.segments[1].address, 0x100);
    expect(vm.segments[2].address, 0x104);
    expect(vm.hasConflicts, isFalse);

    // 将 Cfg 拖到第一位（0），Boot 在 0x0 处未锁定，App 仍在 0x100 锁定
    vm.reorderSegment(2, 0);
    expect(vm.segments[0].name, 'Cfg');
    expect(vm.segments[0].address, 0x0);
    expect(vm.segments[1].name, 'Boot');
    expect(vm.segments[1].address, 0x2);
    expect(vm.segments[2].name, 'App');
    expect(vm.segments[2].address, 0x100);
    expect(vm.hasConflicts, isFalse);

    // 解锁后可正常修改地址
    vm.toggleSegmentAddressLocked(2);
    expect(vm.segments[2].addressLocked, isFalse);
    vm.updateSegmentAddress(2, '0x300');
    expect(vm.segments[2].address, 0x300);
  });

  test('自动排列按地址升序重排卡片，同时保持已锁定地址的卡片不动', () {
    // 故意以乱序添加：Cfg(0x200), App(0x100, 锁定), Boot(0x20)
    vm.addManualHex(addressText: '0x200', hexText: 'EE FF');
    vm.updateSegmentName(0, 'Cfg');
    vm.addManualHex(addressText: '0x100', hexText: 'AA BB CC DD');
    vm.updateSegmentName(1, 'App');
    vm.toggleSegmentAddressLocked(1);
    vm.addManualHex(addressText: '0x20', hexText: '01 02 03 04');
    vm.updateSegmentName(2, 'Boot');

    vm.autoArrange();

    expect(vm.segments.map((s) => s.name).toList(), ['Boot', 'App', 'Cfg']);
    expect(vm.segments[0].address, 0x0);
    expect(vm.segments[1].address, 0x100);
    expect(vm.segments[1].addressLocked, isTrue);
    expect(vm.segments[2].address, 0x104);
    expect(vm.hasConflicts, isFalse);
  });

  test('数据段覆盖模式允许地址重合、靠后者覆盖靠前者，且自动排列保持覆盖地址与CRC一致', () {
    // 基底段 Base：0x0..0x7 = [00, 11, 22, 33, 44, 55, 66, 77]
    vm.addManualHex(addressText: '0x0', hexText: '00 11 22 33 44 55 66 77');
    vm.updateSegmentName(0, 'Base');

    // 新增两个数据段并切换到覆盖模式，均覆盖 Base 内部区间
    vm.addEmptyDataSegment();
    vm.updateSegmentAddress(1, '0x2');
    vm.updateSegmentHexData(1, 'AA BB CC');
    vm.toggleSegmentWriteMode(1);
    expect(vm.segments[1].writeMode, BinLinkWriteMode.overwrite);

    vm.addEmptyDataSegment();
    vm.updateSegmentAddress(2, '0x3');
    vm.updateSegmentHexData(2, 'EE FF');
    vm.toggleSegmentWriteMode(2);
    expect(vm.segments[2].writeMode, BinLinkWriteMode.overwrite);

    // 覆盖模式不触发冲突，且列表靠后的段(2)覆盖靠前的段(1)
    expect(vm.hasConflicts, isFalse);
    expect(vm.canExport, isTrue);
    expect(vm.previewBytes, [0x00, 0x11, 0xAA, 0xEE, 0xFF, 0x55, 0x66, 0x77]);
    expect(
      vm.outputCrc32,
      BinLinkService.computeOutputCrc(vm.previewBytes),
    );

    // 自动排列不改变覆盖段地址，且不引入冲突
    final name1 = vm.segments[1].name;
    final name2 = vm.segments[2].name;
    vm.autoArrange();
    final patch1 = vm.segments.firstWhere((s) => s.name == name1);
    final patch2 = vm.segments.firstWhere((s) => s.name == name2);
    expect(patch1.address, 0x2);
    expect(patch2.address, 0x3);
    expect(vm.hasConflicts, isFalse);
    expect(vm.previewBytes, [0x00, 0x11, 0xAA, 0xEE, 0xFF, 0x55, 0x66, 0x77]);
  });

  test('倒序添加重叠覆盖段后，自动排列仍保留后段覆盖前段的优先级与输出字节', () {
    // 基底段 Base：0x0..0x7 = [00, 11, 22, 33, 44, 55, 66, 77]
    vm.addManualHex(addressText: '0x0', hexText: '00 11 22 33 44 55 66 77');
    vm.updateSegmentName(0, 'Base');

    // 先添加高地址覆盖段 0x03: EE FF
    vm.addEmptyDataSegment();
    vm.updateSegmentName(1, 'PatchHigh');
    vm.updateSegmentAddress(1, '0x3');
    vm.updateSegmentHexData(1, 'EE FF');
    vm.toggleSegmentWriteMode(1);

    // 再添加低地址覆盖段 0x02: AA BB CC（靠后，应覆盖 PatchHigh 的 0x03..0x04）
    vm.addEmptyDataSegment();
    vm.updateSegmentName(2, 'PatchLow');
    vm.updateSegmentAddress(2, '0x2');
    vm.updateSegmentHexData(2, 'AA BB CC');
    vm.toggleSegmentWriteMode(2);

    const expectedBytes = [0x00, 0x11, 0xAA, 0xBB, 0xCC, 0x55, 0x66, 0x77];
    final expectedCrc = BinLinkService.computeOutputCrc(expectedBytes);
    expect(vm.hasConflicts, isFalse);
    expect(vm.previewBytes, expectedBytes);
    expect(vm.outputCrc32, expectedCrc);

    // 自动排列后，覆盖段相对顺序、输出字节与 CRC 均必须保持不变
    vm.autoArrange();
    expect(vm.segments.map((s) => s.name).toList(), [
      'Base',
      'PatchHigh',
      'PatchLow',
    ]);
    expect(vm.hasConflicts, isFalse);
    expect(vm.previewBytes, expectedBytes);
    expect(vm.outputCrc32, expectedCrc);
  });

  test('数据段 HEX 输入支持自动前补0与多种分隔符格式', () {
    vm.addEmptyDataSegment();
    expect(vm.updateSegmentHexData(0, '12 22 1'), isNull);
    expect(vm.segments[0].bytes, [0x12, 0x22, 0x01]);

    expect(vm.updateSegmentHexData(0, '0x1, 0xA, 0x0F'), isNull);
    expect(vm.segments[0].bytes, [0x01, 0x0A, 0x0F]);

    expect(vm.updateSegmentHexData(0, '48-65-6c-6c-6f'), isNull);
    expect(vm.segments[0].bytes, [0x48, 0x65, 0x6C, 0x6C, 0x6F]);

    expect(vm.updateSegmentHexData(0, 'ZZ'), isNotNull);
  });
}