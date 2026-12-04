import 'bin_edit_operation.dart';
import 'bin_editor_service.dart';

/// 十六进制编辑文档（支持 HEX / BIN），统一维护内容、基址、编辑历史和保存基线。
class BinFileEntry {
  final String name;
  final String path;
  final String extension;
  final int baseAddress;
  final List<int> originalBytes;
  List<int> _currentBytes;
  List<int> _savedBytes;
  final List<BinEditOperation> _history = [];
  int _revision = 0;
  bool _dirty = false;

  List<int> get currentBytes => _currentBytes;
  List<BinEditOperation> get history => List.unmodifiable(_history);
  int get revision => _revision;
  bool get hasUnsavedChanges => _dirty;

  BinFileEntry({
    required this.name,
    required this.path,
    required List<int> bytes,
    this.extension = 'bin',
    this.baseAddress = 0,
  }) : originalBytes = List.unmodifiable(bytes),
       _currentBytes = List.unmodifiable(bytes),
       _savedBytes = List.unmodifiable(bytes);

  void insert(int address, List<int> bytes) {
    final updated = BinEditorService.insertBytes(_currentBytes, address, bytes);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.insert,
        address: address,
        length: bytes.length,
        deltaBytes: List.unmodifiable(bytes),
      ),
    );
  }

  void replace(int address, List<int> bytes) {
    final updated = BinEditorService.replaceBytes(
      _currentBytes,
      address,
      bytes,
    );
    final previous = _currentBytes.sublist(address, address + bytes.length);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.replace,
        address: address,
        length: bytes.length,
        deltaBytes: List.unmodifiable(previous),
      ),
    );
  }

  void delete(int address, int length) {
    final updated = BinEditorService.deleteBytes(
      _currentBytes,
      address,
      length,
    );
    final previous = _currentBytes.sublist(address, address + length);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.delete,
        address: address,
        length: length,
        deltaBytes: List.unmodifiable(previous),
      ),
    );
  }

  /// 原子替换 `[address, address + deleteLength)` 为 `insertBytes`，记为单条可撤销记录。
  void splice(int address, int deleteLength, List<int> insertBytes) {
    if (address < 0 || address > _currentBytes.length) {
      throw RangeError.range(address, 0, _currentBytes.length, 'address');
    }
    if (deleteLength < 0 || address + deleteLength > _currentBytes.length) {
      throw RangeError.range(
        deleteLength,
        0,
        _currentBytes.length - address,
        'deleteLength',
      );
    }
    final previous = _currentBytes.sublist(address, address + deleteLength);
    final updated = <int>[
      ..._currentBytes.sublist(0, address),
      for (final b in insertBytes) b & 0xFF,
      ..._currentBytes.sublist(address + deleteLength),
    ];
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.splice,
        address: address,
        length: insertBytes.length,
        deltaBytes: List.unmodifiable(previous),
      ),
    );
  }

  void undo() {
    if (_history.isEmpty) return;
    final operation = _history.last;
    final updated = switch (operation.type) {
      BinEditOperationType.insert => BinEditorService.deleteBytes(
        _currentBytes,
        operation.address,
        operation.length,
      ),
      BinEditOperationType.replace => BinEditorService.replaceBytes(
        _currentBytes,
        operation.address,
        operation.deltaBytes,
      ),
      BinEditOperationType.delete => BinEditorService.insertBytes(
        _currentBytes,
        operation.address,
        operation.deltaBytes,
      ),
      BinEditOperationType.splice => <int>[
        ..._currentBytes.sublist(0, operation.address),
        ...operation.deltaBytes,
        ..._currentBytes.sublist(operation.address + operation.length),
      ],
    };
    _history.removeLast();
    _currentBytes = List.unmodifiable(updated);
    _revision++;
    _dirty = !_sameBytes(_currentBytes, _savedBytes);
  }

  /// 保存导出时的快照；异步写入期间的新编辑仍属于未保存修改。
  void markSaved(List<int> exportedBytes) {
    _savedBytes = List.unmodifiable(exportedBytes);
    _dirty = !_sameBytes(_currentBytes, _savedBytes);
  }

  void _commit(List<int> updated, BinEditOperation operation) {
    if (_sameBytes(updated, _currentBytes)) return;
    _currentBytes = List.unmodifiable(updated);
    _history.add(operation);
    _revision++;
    _dirty = !_sameBytes(_currentBytes, _savedBytes);
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
