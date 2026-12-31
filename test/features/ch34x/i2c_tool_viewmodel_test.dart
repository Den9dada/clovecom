import 'package:clovecom/features/ch34x/application/ch341_service_base.dart';
import 'package:clovecom/features/ch34x/application/i2c_tool_viewmodel.dart';
import 'package:clovecom/features/ch34x/domain/ch341_device_info.dart';
import 'package:clovecom/features/ch34x/domain/ch341_operation_result.dart';
import 'package:clovecom/features/ch34x/domain/i2c_register_map.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCh341Service implements Ch341ServiceBase {
  bool _loaded = false;
  final Set<int> _openDevices = {};
  final Map<int, List<int>> registers = {};
  final Set<int> failWriteOffsets = {};
  final Set<int> ackAddresses = {};
  final List<({int devAddr, int regAddr, List<int> data})> writes = [];

  @override
  bool get isLoaded => _loaded;

  @override
  bool loadDriver() {
    _loaded = true;
    return true;
  }

  @override
  void unloadDriver() {
    _loaded = false;
  }

  @override
  List<Ch341DeviceInfo> enumerateDevices() => const [
    Ch341DeviceInfo(
      deviceIndex: 0,
      description: 'CH341-FAKE',
      vid: 0x1A86,
      pid: 0x5512,
    ),
  ];

  @override
  bool openDevice(int deviceIndex, {int speed = 2}) {
    _openDevices.add(deviceIndex);
    return true;
  }

  @override
  void closeDevice(int deviceIndex) {
    _openDevices.remove(deviceIndex);
  }

  @override
  bool isDeviceOpen(int deviceIndex) => _openDevices.contains(deviceIndex);

  @override
  Ch341OperationResult i2cReadRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    int length,
  ) {
    final data = registers[regAddr];
    if (data == null) {
      return Ch341OperationResult.fail(
        errorMessage: 'NACK',
        duration: Duration.zero,
        description: 'RD 0x${regAddr.toRadixString(16)}',
      );
    }
    return Ch341OperationResult.ok(
      data: data.take(length).toList(),
      duration: Duration.zero,
      description: 'RD 0x${regAddr.toRadixString(16)}',
    );
  }

  @override
  Ch341OperationResult i2cWriteRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    List<int> data,
  ) {
    writes.add((devAddr: deviceAddr, regAddr: regAddr, data: List.of(data)));
    if (failWriteOffsets.contains(regAddr)) {
      return Ch341OperationResult.fail(
        errorMessage: 'WRITE_NACK',
        duration: Duration.zero,
        description: 'WR 0x${regAddr.toRadixString(16)}',
      );
    }
    registers[regAddr] = List.of(data);
    return Ch341OperationResult.ok(
      data: List.of(data),
      duration: Duration.zero,
      description: 'WR 0x${regAddr.toRadixString(16)}',
    );
  }

  @override
  bool probeI2cAddress(int deviceIndex, int deviceAddr) =>
      ackAddresses.contains(deviceAddr);

  @override
  int? getDeviceStatus(int deviceIndex) => 0;

  @override
  void dispose() {}
}

void main() {
  test('操作日志复用只读快照，追加、裁剪和清空不修改旧快照', () {
    final vm = I2cToolViewModel(service: FakeCh341Service());
    addTearDown(vm.dispose);
    vm.addLogMessage('首条', true);
    final first = vm.operationLog;
    expect(vm.operationLog, same(first));
    expect(first.clear, throwsUnsupportedError);
    for (var i = 1; i <= 500; i++) {
      vm.addLogMessage('记录$i', i.isEven);
    }
    final recent = vm.operationLog;
    expect(first.single.description, '首条');
    expect(recent, hasLength(400));
    expect(recent.first.description, '记录500');
    expect(recent.last.description, '记录101');
    vm.clearLog();
    expect(vm.operationLog, isEmpty);
    expect(recent, hasLength(400));
  });

  Future<I2cToolViewModel> createConnectedVm(FakeCh341Service fake) async {
    final vm = I2cToolViewModel(service: fake);
    vm.loadDriver();
    await vm.connect(0);
    return vm;
  }

  test('单寄存器与批量写入统一遵循 RMW 只读位保护、大端/小端字节序与状态提交', () async {
    final fake = FakeCh341Service();
    final vm = await createConnectedVm(fake);
    addTearDown(vm.dispose);

    final regBig = I2cRegister(
      name: 'CTRL',
      offset: 0x10,
      bitWidth: 16,
      currentValue: 0xA005, // 高 4 位 [15:12] 只读 = 0xA
      bitFields: const [
        I2cRegisterBitField(
          msb: 15,
          lsb: 12,
          fieldName: 'RO_ID',
          access: 'R',
        ),
        I2cRegisterBitField(
          msb: 11,
          lsb: 0,
          fieldName: 'CFG',
          access: 'RW',
        ),
      ],
    );
    final regFail = I2cRegister(
      name: 'FAIL_REG',
      offset: 0x12,
      bitWidth: 8,
      currentValue: 0x11,
    );
    vm.setRegisterMap(
      I2cRegisterMap(
        filePath: 'chip.xlsx',
        chipConfig: const I2cChipConfig(
          deviceAddress: 0x50,
          littleEndian: false,
        ),
        registers: [regBig, regFail],
      ),
    );

    // 尝试修改只读位域 + 可写位域：批量写入应保留只读位 0xA，并按大端序写入 [0xA1, 0x23]
    regBig.setEditingValue(0xF123);
    regFail.setEditingValue(0x22);
    fake.failWriteOffsets.add(0x12);

    await vm.writeAllRegisters();

    expect(fake.writes[0].data, [0xA1, 0x23]);
    expect(regBig.currentValue, 0xA123);
    expect(regBig.isModified, isFalse);
    // 失败寄存器保留编辑态，不阻断后续统计
    expect(regFail.currentValue, 0x11);
    expect(regFail.isModified, isTrue);
    expect(vm.progressLabel, contains('1/2 成功'));
    expect(vm.progressLabel, contains('1 失败'));

    // 大端序读取回环验证
    fake.registers[0x10] = [0xAB, 0xCD];
    await vm.readRegister(0);
    expect(regBig.currentValue, 0xABCD);
  });

  test('transformWriteHex 校验 HEX 输入并通过硬件接缝写入，i2cScan 托管扫描态', () async {
    final fake = FakeCh341Service()..ackAddresses.addAll([0x18, 0x50]);
    final vm = await createConnectedVm(fake);
    addTearDown(vm.dispose);

    await vm.transformWriteHex(0x50, 0x01, 'GG');
    expect(fake.writes, isEmpty);
    expect(vm.operationLog.first.success, isFalse);

    await vm.transformWriteHex(0x50, 0x01, 'AA 55');
    expect(fake.writes.single.data, [0xAA, 0x55]);

    final found = await vm.i2cScan();
    expect(found, {0x18, 0x50});
    expect(vm.foundBusAddresses, {0x18, 0x50});
    expect(vm.isBusScanning, isFalse);
    expect(vm.busScanProgress, 128);
  });
}
