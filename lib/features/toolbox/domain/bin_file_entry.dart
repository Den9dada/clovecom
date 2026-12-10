import 'bin_edit_operation.dart';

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
    final normalized = _normalizeBytes(bytes);
    final updated = _spliceBytes(_currentBytes, address, 0, normalized);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.insert,
        address: address,
        length: normalized.length,
        deltaBytes: normalized,
      ),
    );
  }

  void replace(int address, List<int> bytes) {
    final normalized = _normalizeBytes(bytes);
    final updated = _spliceBytes(
      _currentBytes,
      address,
      normalized.length,
      normalized,
    );
    final previous = _currentBytes.sublist(address, address + normalized.length);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.replace,
        address: address,
        length: normalized.length,
        deltaBytes: List.unmodifiable(previous),
      ),
    );
  }

  void delete(int address, int length) {
    if (length <= 0) {
      throw RangeError.value(length, 'length', '删除长度必须大于 0');
    }
    final updated = _spliceBytes(_currentBytes, address, length, const []);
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
    final normalized = _normalizeBytes(insertBytes);
    final updated = _spliceBytes(
      _currentBytes,
      address,
      deleteLength,
      normalized,
    );
    final previous = _currentBytes.sublist(address, address + deleteLength);
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.splice,
        address: address,
        length: normalized.length,
        deltaBytes: List.unmodifiable(previous),
      ),
    );
  }

  void undo() {
    if (_history.isEmpty) return;
    final operation = _history.last;
    final updated = switch (operation.type) {
      BinEditOperationType.insert => _spliceBytes(
        _currentBytes,
        operation.address,
        operation.length,
        const [],
      ),
      BinEditOperationType.replace => _spliceBytes(
        _currentBytes,
        operation.address,
        operation.deltaBytes.length,
        operation.deltaBytes,
      ),
      BinEditOperationType.delete => _spliceBytes(
        _currentBytes,
        operation.address,
        0,
        operation.deltaBytes,
      ),
      BinEditOperationType.splice => _spliceBytes(
        _currentBytes,
        operation.address,
        operation.length,
        operation.deltaBytes,
      ),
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

  static List<int> _normalizeBytes(List<int> bytes) =>
      List<int>.unmodifiable(<int>[for (final b in bytes) b & 0xFF]);

  static List<int> _spliceBytes(
    List<int> source,
    int address,
    int deleteLength,
    List<int> insertBytes,
  ) {
    if (address < 0 || address > source.length) {
      throw RangeError.range(address, 0, source.length, 'address');
    }
    if (deleteLength < 0 || address + deleteLength > source.length) {
      throw RangeError.range(
        deleteLength,
        0,
        source.length - address,
        'deleteLength',
      );
    }
    return <int>[
      ...source.sublist(0, address),
      ...insertBytes,
      ...source.sublist(address + deleteLength),
    ];
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
