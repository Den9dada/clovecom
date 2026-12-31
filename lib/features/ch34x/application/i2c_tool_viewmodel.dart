// I2C 工具 ViewModel
//
// 管理 CH341 I2C 寄存器映射工具的全部业务状态：
// - 设备管理（驱动加载、定时设备扫描、连接/断开）
// - Excel 加载（寄存器映射解析 + 拖入支持）
// - 寄存器读写（单寄存器 + 批量操作）
// - 位域编辑联动（位域值 ↔ HEX 值双向同步）
// - 日志管理（含详细错误描述）
// - Excel 反向导出

import 'dart:async';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:flutter/foundation.dart';
import '../../../shared/l10n/l10n.dart';
import '../domain/ch341_device_info.dart';
import '../domain/ch341_operation_result.dart';
import '../domain/i2c_register_map.dart';
import 'ch341_service_base.dart';
import 'ch341_service_win32.dart';
import 'ch341_worker_gateway.dart';
import 'i2c_register_parser.dart';
import 'i2c_register_writer.dart';

class I2cToolViewModel extends ChangeNotifier {
  final Ch341AsyncGateway _gateway;
  final I2cRegisterParser _parser;
  final I2cRegisterWriter _writer;
  bool _disposed = false;
  bool _autoScanInFlight = false;
  Future<void>? _driverLoadInFlight;

  I2cToolViewModel({
    Ch341ServiceBase? service,
    Ch341AsyncGateway? gateway,
    I2cRegisterParser? parser,
    I2cRegisterWriter? writer,
  }) : _gateway =
           gateway ??
           (service != null && service.runtimeType != Ch341ServiceWin32
               ? DirectCh341AsyncGateway(service)
               : Ch341WorkerGateway()),
       _parser = parser ?? I2cRegisterParser(),
       _writer = writer ?? I2cRegisterWriter();

  static const int _maxLogEntries = 500;
  static const int _logPruneCount = 100;

  // ─── 驱动状态 ─────────────────────────────────────────

  bool _driverLoaded = false;
  String? _driverError;
  bool get driverLoaded => _driverLoaded;
  String? get driverError => _driverError;

  // ─── 设备状态 ─────────────────────────────────────────

  List<Ch341DeviceInfo> _availableDevices = [];
  int? _selectedDeviceIndex;
  bool _isConnected = false;
  bool _isConnecting = false;
  Timer? _autoScanTimer;
  bool _autoScanEnabled = false;
  bool _isBusScanning = false;
  final Set<int> _foundBusAddresses = {};
  int _busScanProgress = 0;

  List<Ch341DeviceInfo> get availableDevices => _availableDevices;
  int? get selectedDeviceIndex => _selectedDeviceIndex;
  bool get isConnected => _isConnected;
  bool get isConnecting => _isConnecting;
  bool get isBusScanning => _isBusScanning;
  Set<int> get foundBusAddresses => Set.unmodifiable(_foundBusAddresses);
  int get busScanProgress => _busScanProgress;

  // ─── I2C 速率 ─────────────────────────────────────────

  int _i2cSpeed = 2; // 0=20K, 1=100K, 2=400K, 3=750K
  int get i2cSpeed => _i2cSpeed;

  static const List<Map<String, dynamic>> i2cSpeedOptions = [
    {'label': '20 kHz', 'value': 0, 'speedHz': 20000},
    {'label': '100 kHz', 'value': 1, 'speedHz': 100000},
    {'label': '400 kHz', 'value': 2, 'speedHz': 400000},
    {'label': '750 kHz', 'value': 3, 'speedHz': 750000},
  ];

  /// 根据 Excel 中的 Speed(kHz) 匹配最佳速率挡位（无匹配则向下取）
  int _matchI2cSpeed(int speedKHz) {
    for (int i = i2cSpeedOptions.length - 1; i >= 0; i--) {
      if (speedKHz >= (i2cSpeedOptions[i]['speedHz'] as int) ~/ 1000) {
        return i2cSpeedOptions[i]['value'] as int;
      }
    }
    return 0; // 最低挡位 20kHz
  }

  // ─── 寄存器映射 ───────────────────────────────────────

  I2cRegisterMap? _registerMap;
  bool get hasMapLoaded => _registerMap != null;
  I2cRegisterMap? get registerMap => _registerMap;
  int? _selectedRegisterIndex;

  int? get selectedRegisterIndex => _selectedRegisterIndex;

  // ─── 拖入状态 ─────────────────────────────────────────

  bool _showDragHint = false;
  bool get showDragHint => _showDragHint;

  // ─── 操作状态 ─────────────────────────────────────────

  bool _isBusy = false;
  String? _statusMessage;
  double _progress = 0.0;
  String _progressLabel = '';

  bool get isBusy => _isBusy;
  String? get statusMessage => _statusMessage;
  double get progress => _progress;
  String get progressLabel => _progressLabel;

  // ─── 日志 ─────────────────────────────────────────────

  final List<Ch341OperationResult> _operationLog = [];
  List<Ch341OperationResult>? _logSnapshot;
  List<Ch341OperationResult> get operationLog =>
      _logSnapshot ??= List.unmodifiable(_operationLog);

  // ─── 合并通知 ─────────────────────────────────────────

  Timer? _batchNotifyTimer;
  bool _batchNotifyScheduled = false;
  static const Duration _batchInterval = Duration(milliseconds: 50);

  void _scheduleNotify() {
    if (_batchNotifyScheduled) return;
    _batchNotifyScheduled = true;
    _batchNotifyTimer?.cancel();
    _batchNotifyTimer = Timer(_batchInterval, () {
      _batchNotifyScheduled = false;
      notifyListeners();
    });
  }

  // ─── 驱动管理 ─────────────────────────────────────────

  Future<void> loadDriver() {
    return _driverLoadInFlight ??= _loadDriverImpl().whenComplete(() {
      _driverLoadInFlight = null;
    });
  }

  Future<void> _loadDriverImpl() async {
    _driverError = null;
    final bool ok;
    try {
      ok = await _gateway.loadDriver();
    } catch (_) {
      if (_disposed) return;
      rethrow;
    }
    if (_disposed) return;
    _driverLoaded = ok;
    if (!ok) {
      _driverError = AppL10n.isZh
          ? 'CH341DLLA64.dll 加载失败，请确认驱动已安装\n'
                '下载地址：https://www.wch.cn/downloads/CH341PAR_ZIP.html'
          : 'Failed to load CH341DLLA64.dll. Please verify the driver is installed.\n'
                'Download: https://www.wch.cn/downloads/CH341PAR_ZIP.html';
    } else {
      startAutoScan();
    }
    notifyListeners();
  }

  Future<void> unloadDriver() async {
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    _autoScanEnabled = false;
    await _gateway.unloadDriver();
    if (_disposed) return;
    _driverLoaded = false;
    _driverError = null;
    notifyListeners();
  }

  // ─── 定时设备扫描 ─────────────────────────────────────

  /// 启动定时扫描（每 2 秒）
  void startAutoScan() {
    if (_autoScanEnabled) return;
    _autoScanEnabled = true;
    _autoScanTimer?.cancel();
    _autoScanTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_autoScanTick());
    });
    // 立即执行一次
    unawaited(_autoScanTick());
  }

  void stopAutoScan() {
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    _autoScanEnabled = false;
  }

  static bool _sameDeviceList(
    List<Ch341DeviceInfo> a,
    List<Ch341DeviceInfo> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].deviceIndex != b[i].deviceIndex ||
          a[i].description != b[i].description ||
          a[i].vid != b[i].vid ||
          a[i].pid != b[i].pid ||
          a[i].devicePath != b[i].devicePath) {
        return false;
      }
    }
    return true;
  }

  Future<void> _autoScanTick() async {
    if (_disposed || _autoScanInFlight) return;
    _autoScanInFlight = true;
    try {
      if (!_driverLoaded) {
        await loadDriver();
        if (_disposed || !_driverLoaded) return;
      }
      final previous = _availableDevices;
      final wasDisconnected = previous.isEmpty;
      final scanned = await _gateway.enumerateDevices();
      if (_disposed) return;
      _availableDevices = scanned;

      var shouldNotify = !_sameDeviceList(previous, scanned);

      // 如果之前无设备现在有了，通知
      if (wasDisconnected && _availableDevices.isNotEmpty) {
        _addLog(Ch341OperationResult.ok(
          data: null,
          duration: Duration.zero,
          description: AppL10n.isZh
              ? '检测到 ${_availableDevices.length} 个 CH341 设备'
              : 'Detected ${_availableDevices.length} CH341 device(s)',
        ));
        shouldNotify = true;
      }

      // 如果连接丢失，自动断开
      if (_isConnected && _selectedDeviceIndex != null) {
        final stillPresent = _availableDevices
            .any((d) => d.deviceIndex == _selectedDeviceIndex);
        if (!stillPresent) {
          _addLog(Ch341OperationResult.fail(
            errorMessage: AppL10n.isZh
                ? 'CH341 设备 #$_selectedDeviceIndex 已断开'
                : 'CH341 device #$_selectedDeviceIndex disconnected',
            duration: Duration.zero,
            description: AppL10n.isZh ? '设备断开' : 'Device disconnected',
          ));
          _doDisconnect();
          shouldNotify = true;
        }
      }

      if (shouldNotify) {
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed) rethrow;
    } finally {
      _autoScanInFlight = false;
    }
  }

  // ─── 设备管理 ─────────────────────────────────────────

  Future<void> refreshDevices() async {
    if (!_driverLoaded) {
      await loadDriver();
      if (_disposed || !_driverLoaded) return;
    }
    _availableDevices = await _gateway.enumerateDevices();
    if (!_disposed) notifyListeners();
  }

  Future<void> connect(int deviceIndex) async {
    if (_driverLoadInFlight != null) {
      await _driverLoadInFlight;
    }
    if (_disposed || _isConnecting || _isConnected) return;
    _isConnecting = true;
    notifyListeners();

    final devName = _availableDevices
        .where((d) => d.deviceIndex == deviceIndex)
        .firstOrNull
        ?.description ?? 'CH341 #$deviceIndex';

    try {
      final ok = await _gateway.openDevice(deviceIndex, speed: _i2cSpeed);
      if (_disposed) return;
      if (ok) {
        _selectedDeviceIndex = deviceIndex;
        _isConnected = true;
        _statusMessage = AppL10n.isZh
            ? '已连接：$devName'
            : 'Connected: $devName';
        _addLog(Ch341OperationResult.ok(
          data: null,
          duration: Duration.zero,
          description: AppL10n.isZh
              ? '已连接 $devName (I2C ${i2cSpeedOptions[_i2cSpeed]['label']})'
              : 'Connected $devName (I2C ${i2cSpeedOptions[_i2cSpeed]['label']})',
        ));
      } else {
        _addLog(Ch341OperationResult.fail(
          errorMessage: AppL10n.isZh
              ? '无法打开设备 #$deviceIndex ($devName)，'
                    '可能原因：设备被其他程序占用、驱动未正确安装、设备未切换到 I2C 模式'
              : 'Failed to open device #$deviceIndex ($devName). '
                    'Check if it is in use, the driver is installed, or the mode is set to I2C.',
          duration: Duration.zero,
          description: AppL10n.isZh
              ? '连接失败：$devName'
              : 'Connect failed: $devName',
        ));
      }
    } catch (e) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh ? '连接异常：$e' : 'Connection error: $e',
        duration: Duration.zero,
        description: AppL10n.isZh
            ? '连接失败：$devName'
            : 'Connect failed: $devName',
      ));
    }
    _isConnecting = false;
    if (!_disposed) notifyListeners();
  }

  void disconnect() {
    final devName = _selectedDeviceIndex != null
        ? (_availableDevices
                .where((d) => d.deviceIndex == _selectedDeviceIndex)
                .firstOrNull
                ?.description ??
            'CH341 #$_selectedDeviceIndex')
        : '';
    _addLog(Ch341OperationResult.ok(
      data: null,
      duration: Duration.zero,
      description: AppL10n.isZh ? '已断开 $devName' : 'Disconnected $devName',
    ));
    _doDisconnect();
    notifyListeners();
  }

  void _doDisconnect() {
    final idx = _selectedDeviceIndex;
    if (idx != null) {
      unawaited(_gateway.closeDevice(idx));
    }
    _isConnected = false;
    _selectedDeviceIndex = null;
    if (_registerMap != null) {
      for (final reg in _registerMap!.registers) {
        reg.currentValue = null;
        reg.discardEditing();
      }
    }
  }

  void setI2cSpeed(int speed) {
    _i2cSpeed = speed;
    notifyListeners();
  }

  // ─── Excel 加载 ───────────────────────────────────────

  Future<void> loadExcelFile([String? filePath]) async {
    if (filePath == null) return;
    _isBusy = true;
    _statusMessage = AppL10n.isZh
        ? '正在解析寄存器映射…'
        : 'Parsing register map…';
    notifyListeners();

    try {
      _registerMap = await _parser.parse(filePath);
      _selectedRegisterIndex = null;
      final config = _registerMap!.chipConfig;

      // 根据 Excel 中的 Speed 自动匹配 I2C 速率
      final matchedSpeed = _matchI2cSpeed(config.speed);
      _i2cSpeed = matchedSpeed;
      final speedLabel =
          i2cSpeedOptions.firstWhere((o) => o['value'] == _i2cSpeed)['label'];

      _statusMessage = AppL10n.isZh
          ? '加载完成：${_registerMap!.registerCount} 个寄存器'
                ' | 地址：${config.deviceAddressHex}'
                ' | 速率：$speedLabel'
          : 'Loaded: ${_registerMap!.registerCount} registers'
                ' | Addr: ${config.deviceAddressHex}'
                ' | Speed: $speedLabel';

      _addLog(Ch341OperationResult.ok(
        data: null,
        duration: Duration.zero,
        description: AppL10n.isZh
            ? 'Excel 加载：${config.moduleName} v${config.version}'
                  ' (${_registerMap!.registerCount} 寄存器,'
                  ' 地址=${config.deviceAddressHex}, 接口=${config.interfaceType}, 速率=$speedLabel)'
            : 'Excel loaded: ${config.moduleName} v${config.version}'
                  ' (${_registerMap!.registerCount} registers,'
                  ' addr=${config.deviceAddressHex}, if=${config.interfaceType}, speed=$speedLabel)',
      ));

      if (_registerMap!.parseErrors.isNotEmpty) {
        for (final err in _registerMap!.parseErrors) {
          _addLog(Ch341OperationResult.fail(
            errorMessage: AppL10n.isZh
                ? 'Excel 解析警告：$err'
                : 'Excel parse warning: $err',
            duration: Duration.zero,
            description: AppL10n.isZh ? '解析警告' : 'Parse warning',
          ));
        }
      }
    } catch (e) {
      _statusMessage = AppL10n.isZh ? '解析失败' : 'Parse failed';
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? 'Excel 文件解析失败：$e\n'
                  '请确认文件格式正确（参考 SC7061 寄存器映射模板）'
            : 'Failed to parse Excel file: $e\n'
                  'Please verify the file format matches the register map template.',
        duration: Duration.zero,
        description: AppL10n.isZh ? 'Excel 加载失败' : 'Excel load failed',
      ));
    }
    _isBusy = false;
    notifyListeners();
  }

  // ─── 寄存器选择 ───────────────────────────────────────

  void selectRegister(int regIndex) {
    if (_registerMap == null ||
        regIndex < 0 ||
        regIndex >= _registerMap!.registers.length) {
      return;
    }
    _selectedRegisterIndex = regIndex;
    notifyListeners();
  }

  /// 双击寄存器列表项 → 自动读取
  Future<void> selectAndRead(int regIndex) async {
    selectRegister(regIndex);
    await readRegister(regIndex);
  }

  /// 直接载入已构造好的寄存器映射（供单测及内存构表使用）。
  void setRegisterMap(I2cRegisterMap map) {
    _registerMap = map;
    _selectedRegisterIndex = map.registers.isEmpty ? null : 0;
    notifyListeners();
  }

  // ─── 寄存器读取 ───────────────────────────────────────

  Future<void> readRegister(int regIndex) async {
    if (!_ensureReady()) return;
    final reg = _registerMap!.registers[regIndex];
    final config = _registerMap!.chipConfig;

    _isBusy = true;
    notifyListeners();

    final result = await _gateway.i2cReadRegister(
      _selectedDeviceIndex!,
      config.deviceAddress,
      reg.offset,
      reg.byteLength,
    );
    if (_disposed) return;

    if (result.success && result.data != null && result.data!.isNotEmpty) {
      reg.commitValue(
        reg.decodeBytes(result.data!, littleEndian: config.littleEndian),
      );
    }
    _addLog(result);
    _isBusy = false;
    notifyListeners();
  }

  // ─── 寄存器写入（读-改-写保护）───────────────────────

  Future<void> writeRegister(int regIndex) async {
    if (!_ensureReady()) return;
    final reg = _registerMap!.registers[regIndex];
    final config = _registerMap!.chipConfig;

    final finalValue = reg.resolveWriteValue();
    if (finalValue == null) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '寄存器 ${reg.name}(${reg.offsetHex}) 没有要写入的值，'
                  '请先点击“读取”获取当前值，或编辑后再写入'
            : 'Register ${reg.name}(${reg.offsetHex}) has no value to write. '
                  'Read the current value or enter a new value first.',
        duration: Duration.zero,
        description: 'WR ${reg.offsetHex} ${reg.name}',
      ));
      notifyListeners();
      return;
    }

    _isBusy = true;
    notifyListeners();

    final writeBytes = reg.encodeBytes(
      finalValue,
      littleEndian: config.littleEndian,
    );
    final result = await _gateway.i2cWriteRegister(
      _selectedDeviceIndex!,
      config.deviceAddress,
      reg.offset,
      writeBytes,
    );
    if (_disposed) return;

    if (result.success) {
      reg.commitValue(finalValue);
    }
    _addLog(result);
    _isBusy = false;
    notifyListeners();
  }

  // ─── 全部读取 ─────────────────────────────────────────

  Future<void> readAllRegisters() async {
    if (!_ensureReady() || _registerMap == null) return;
    final config = _registerMap!.chipConfig;
    final registers = _registerMap!.registers;

    _isBusy = true;
    _progress = 0;
    _progressLabel = AppL10n.isZh ? '全部读取中…' : 'Reading all…';
    notifyListeners();

    int successCount = 0;
    int failCount = 0;
    for (int i = 0; i < registers.length; i++) {
      if (_disposed || !_isConnected || _selectedDeviceIndex == null) break;
      final reg = registers[i];
      final result = await _gateway.i2cReadRegister(
        _selectedDeviceIndex!,
        config.deviceAddress,
        reg.offset,
        reg.byteLength,
      );
      if (_disposed) return;
      if (result.success && result.data != null && result.data!.isNotEmpty) {
        reg.commitValue(
          reg.decodeBytes(result.data!, littleEndian: config.littleEndian),
        );
        successCount++;
      } else {
        failCount++;
      }
      _addLog(result);
      _progress = (i + 1) / registers.length;
      if ((i + 1) % 4 == 0) notifyListeners();
    }

    _isBusy = false;
    _progressLabel = AppL10n.isZh
        ? '读取完成：$successCount/${registers.length} 成功'
              '${failCount > 0 ? '，$failCount 失败' : ''}'
        : 'Read done: $successCount/${registers.length} succeeded'
              '${failCount > 0 ? ', $failCount failed' : ''}';
    notifyListeners();
  }

  // ─── 全部写入 ─────────────────────────────────────────

  Future<void> writeAllRegisters() async {
    if (!_ensureReady() || _registerMap == null) return;
    final config = _registerMap!.chipConfig;
    final registers = _registerMap!.registers;

    _isBusy = true;
    _progress = 0;
    _progressLabel = AppL10n.isZh ? '全部写入中…' : 'Writing all…';
    notifyListeners();

    int successCount = 0;
    int failCount = 0;
    for (int i = 0; i < registers.length; i++) {
      if (_disposed || !_isConnected || _selectedDeviceIndex == null) break;
      final reg = registers[i];
      final finalValue = reg.resolveWriteValue();
      if (finalValue == null) continue;
      final writeBytes = reg.encodeBytes(
        finalValue,
        littleEndian: config.littleEndian,
      );
      final result = await _gateway.i2cWriteRegister(
        _selectedDeviceIndex!,
        config.deviceAddress,
        reg.offset,
        writeBytes,
      );
      if (_disposed) return;
      if (result.success) {
        reg.commitValue(finalValue);
        successCount++;
      } else {
        failCount++;
      }
      _addLog(result);
      _progress = (i + 1) / registers.length;
      if ((i + 1) % 4 == 0) notifyListeners();
    }

    _isBusy = false;
    final total = successCount + failCount;
    _progressLabel = AppL10n.isZh
        ? '写入完成：$successCount/$total 成功'
              '${failCount > 0 ? '，$failCount 失败' : ''}'
        : 'Write done: $successCount/$total succeeded'
              '${failCount > 0 ? ', $failCount failed' : ''}';
    notifyListeners();
  }

  // ─── 位域编辑联动 ─────────────────────────────────────

  void updateBitFieldValue(int regIndex, int fieldIndex, int value) {
    final reg = _registerMap!.registers[regIndex];
    final bf = reg.bitFields[fieldIndex];
    final clampedValue = value.clamp(0, (1 << bf.width) - 1);

    final currentFull = reg.editingValue ?? reg.currentValue ?? 0;
    final newFull = (currentFull & ~bf.mask) | bf.encode(clampedValue);
    reg.setEditingValue(newFull);
    notifyListeners();
  }

  void setRegisterHexValue(int regIndex, int value) {
    final reg = _registerMap!.registers[regIndex];
    final maxVal = (1 << reg.bitWidth) - 1;
    reg.setEditingValue(value.clamp(0, maxVal));
    notifyListeners();
  }

  void resetRegisterToReadValue(int regIndex) {
    final reg = _registerMap!.registers[regIndex];
    reg.discardEditing();
    notifyListeners();
  }

  void resetRegisterToDefault(int regIndex) {
    final reg = _registerMap!.registers[regIndex];
    int defaultValue = 0;
    for (final bf in reg.bitFields) {
      defaultValue |= bf.encode(bf.defaultValue);
    }
    reg.setEditingValue(defaultValue);
    notifyListeners();
  }

  // ─── 拖入 ─────────────────────────────────────────────

  void setDragHint(bool show) {
    if (_showDragHint == show) return;
    _showDragHint = show;
    notifyListeners();
  }

  // ─── Excel 导出 ───────────────────────────────────────

  Future<void> exportExcel(String outputPath) async {
    if (_registerMap == null) return;
    _isBusy = true;
    _statusMessage = AppL10n.isZh ? '正在导出…' : 'Exporting…';
    notifyListeners();
    try {
      await _writer.writeToFile(_registerMap!, outputPath);
      _statusMessage = AppL10n.isZh ? '导出完成' : 'Export complete';
      _addLog(Ch341OperationResult.ok(
        data: null,
        duration: Duration.zero,
        description: AppL10n.isZh
            ? 'Excel 导出：$outputPath'
            : 'Excel exported: $outputPath',
      ));
    } catch (e) {
      _statusMessage = AppL10n.isZh ? '导出失败' : 'Export failed';
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? 'Excel 导出失败：$e\n'
                  '请检查目标路径是否有写入权限'
            : 'Failed to export Excel: $e\n'
                  'Please check write permissions for the target path.',
        duration: Duration.zero,
        description: AppL10n.isZh ? '导出失败' : 'Export failed',
      ));
    }
    _isBusy = false;
    notifyListeners();
  }

  // ─── New Register: 导出新映射 ──────────────────────────

  Future<void> exportNewMap(I2cRegisterMap map, String outputPath) async {
    _isBusy = true;
    _statusMessage = AppL10n.isZh ? '正在导出…' : 'Exporting…';
    notifyListeners();
    try {
      await _writer.writeToFile(map, outputPath);
      _statusMessage = AppL10n.isZh ? '导出完成' : 'Export complete';
      _addLog(Ch341OperationResult.ok(
        data: null,
        duration: Duration.zero,
        description: AppL10n.isZh
            ? 'New Register 导出：$outputPath'
            : 'New Register exported: $outputPath',
      ));
    } catch (e) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh ? '导出失败：$e' : 'Export failed: $e',
        duration: Duration.zero,
        description: AppL10n.isZh ? '导出失败' : 'Export failed',
      ));
    }
    _isBusy = false;
    notifyListeners();
  }

  // ─── Transform: 原始 I2C 收发 ──────────────────────────

  Future<void> transformRead(int devAddr, int regAddr, int len) async {
    if (!_isConnected) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '未连接 CH341 设备'
            : 'CH341 device not connected',
        duration: Duration.zero,
        description: AppL10n.isZh ? 'I2C 读取失败' : 'I2C read failed',
      ));
      notifyListeners();
      return;
    }
    _isBusy = true; notifyListeners();
    final result = await _gateway.i2cReadRegister(
        _selectedDeviceIndex!, devAddr, regAddr, len);
    if (_disposed) return;
    _addLog(Ch341OperationResult(
      success: result.success,
      errorMessage: result.success
          ? null
          : (AppL10n.isZh
                ? 'I2C 读取失败：0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} — ${result.errorMessage ?? "无应答"}'
                : 'I2C read failed: 0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} — ${result.errorMessage ?? "No ACK"}'),
      data: result.data, duration: result.duration,
      timestamp: result.timestamp,
      description: 'RD 0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} (${len}B)',
    ));
    _isBusy = false; notifyListeners();
  }

  Future<void> transformWrite(int devAddr, int regAddr, List<int> data) async {
    if (!_isConnected) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '未连接 CH341 设备'
            : 'CH341 device not connected',
        duration: Duration.zero,
        description: AppL10n.isZh ? 'I2C 写入失败' : 'I2C write failed',
      ));
      notifyListeners();
      return;
    }
    _isBusy = true; notifyListeners();
    final result = await _gateway.i2cWriteRegister(
        _selectedDeviceIndex!, devAddr, regAddr, data);
    if (_disposed) return;
    _addLog(Ch341OperationResult(
      success: result.success,
      errorMessage: result.success
          ? null
          : (AppL10n.isZh
                ? 'I2C 写入失败：0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} — ${result.errorMessage ?? "无应答"}'
                : 'I2C write failed: 0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} — ${result.errorMessage ?? "No ACK"}'),
      data: result.data, duration: result.duration,
      timestamp: result.timestamp,
      description: 'WR 0x${devAddr.toRadixString(16)}+0x${regAddr.toRadixString(16)} ← ${result.hexData}',
    ));
    _isBusy = false; notifyListeners();
  }

  Future<void> transformWriteHex(
    int devAddr,
    int regAddr,
    String hexInput,
  ) async {
    if (!_isConnected) {
      addLogMessage(
        AppL10n.isZh
            ? '请先连接 CH341 设备'
            : 'Connect a CH341 device first',
        false,
      );
      return;
    }
    final List<int> data;
    try {
      data = HexTextParser.parseBytes(hexInput);
    } on FormatException catch (e) {
      addLogMessage(e.message, false);
      return;
    }
    if (data.isEmpty) {
      addLogMessage(
        AppL10n.isZh
            ? '请输入要写入的十六进制数据'
            : 'Enter HEX data to write',
        false,
      );
      return;
    }
    await transformWrite(devAddr, regAddr, data);
  }

  // ─── I2C 设备扫描 ──────────────────────────────────────

  Future<Set<int>> i2cScan({
    void Function(int progress, int? foundAddr)? onProgress,
  }) async {
    final found = <int>{};
    if (!_isConnected) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '未连接 CH341 设备'
            : 'CH341 device not connected',
        duration: Duration.zero,
        description: AppL10n.isZh ? 'I2C 扫描失败' : 'I2C scan failed',
      ));
      notifyListeners();
      return found;
    }
    _isBusy = true;
    _isBusScanning = true;
    _foundBusAddresses.clear();
    _busScanProgress = 0;
    notifyListeners();
    int scanned = 0;
    for (int addr = 0x03; addr <= 0x77; addr++) {
      if (_disposed || !_isConnected || _selectedDeviceIndex == null) break;
      try {
        if (await _gateway.probeI2cAddress(_selectedDeviceIndex!, addr)) {
          if (_disposed) return found;
          found.add(addr);
          _foundBusAddresses.add(addr);
          _busScanProgress = scanned;
          onProgress?.call(scanned, addr);
        }
      } catch (_) {}
      scanned++;
      if (scanned % 8 == 0) {
        _busScanProgress = scanned;
        onProgress?.call(scanned, null);
        if (!_disposed) notifyListeners();
      }
    }
    if (_disposed) return found;
    _busScanProgress = 128;
    _isBusScanning = false;
    _addLog(Ch341OperationResult.ok(
      data: found.toList(),
      duration: Duration.zero,
      description: AppL10n.isZh
          ? 'I2C 扫描完成：${found.length} 个设备'
          : 'I2C scan complete: ${found.length} device(s)',
    ));
    _isBusy = false;
    notifyListeners();
    return found;
  }

  /// 添加简洁日志
  void addLogMessage(String message, bool success) {
    _addLog(success
        ? Ch341OperationResult.ok(data: null, duration: Duration.zero, description: message)
        : Ch341OperationResult.fail(errorMessage: message, duration: Duration.zero, description: message));
    notifyListeners();
  }

  // ─── 日志 ─────────────────────────────────────────────

  void clearLog() {
    _operationLog.clear();
    _logSnapshot = null;
    notifyListeners();
  }

  void _addLog(Ch341OperationResult result) {
    _logSnapshot = null;
    _operationLog.insert(0, result);
    if (_operationLog.length > _maxLogEntries) {
      _operationLog.removeRange(
          _maxLogEntries - _logPruneCount, _operationLog.length);
    }
    _scheduleNotify();
  }

  // ─── 辅助 ─────────────────────────────────────────────

  bool _ensureReady() {
    if (!_isConnected) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '未连接 CH341 设备，请先在设备栏中选择并连接设备'
            : 'CH341 device not connected. Select and connect a device in the toolbar first.',
        duration: Duration.zero,
        description: AppL10n.isZh ? '操作失败：未连接' : 'Failed: Not connected',
      ));
      notifyListeners();
      return false;
    }
    if (_registerMap == null) {
      _addLog(Ch341OperationResult.fail(
        errorMessage: AppL10n.isZh
            ? '未加载寄存器映射文件，请先加载芯片的 .xlsx 寄存器定义文件'
            : 'No register map loaded. Load a chip .xlsx register definition file first.',
        duration: Duration.zero,
        description: AppL10n.isZh ? '操作失败：无映射' : 'Failed: No register map',
      ));
      notifyListeners();
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    stopAutoScan();
    _batchNotifyTimer?.cancel();
    _doDisconnect();
    unawaited(_gateway.dispose());
    super.dispose();
  }
}
