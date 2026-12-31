import 'dart:collection';
import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:crypto/crypto.dart' as crypto;

import 'bin_edit_operation.dart';

/// 十六进制编辑文档（支持 HEX / BIN），统一维护内容、基址、编辑历史和保存基线。
///
/// 深化策略：
/// - 稀疏 HEX 使用不可变片段共享当前内容、历史及保存基线，按逻辑字节比较；
/// - 连续文件仅保留单一紧凑 [Uint8List] 作为当前字节内容；
/// - `保存基线` 采用「长度 + SHA-256 摘要」表征，32 MiB 固件加载内存从 96–128 MiB 降至 32 MiB；
/// - 等长 `replace` 在无并发导出快照共享时原地更新（CoW 写时复制），消除单字节编辑全量克隆；
/// - 编辑撤销栈受 `maxHistoryBytes`（默认 16 MiB）字节预算约束，超出时淘汰最旧记录。
class BinFileEntry {
  static const int defaultMaxHistoryBytes = 16 * 1024 * 1024;

  final String name;
  final String path;
  final String extension;
  final int baseAddress;
  final int maxHistoryBytes;

  late Uint8List _currentRaw;
  late List<int> _currentView;
  SparseBytes? _savedSparse;
  bool _sharedWithSnapshot = false;

  int _savedLength;
  late crypto.Digest _savedDigest;

  final ListQueue<BinEditOperation> _history = ListQueue<BinEditOperation>();
  int _historyBytes = 0;
  int _revision = 0;
  bool _dirty = false;

  List<int> get currentBytes {
    _sharedWithSnapshot = true;
    return _currentView;
  }

  List<BinEditOperation> get history => List.unmodifiable(_history);
  int get historyBytes => _historyBytes;
  int get revision => _revision;
  bool get hasUnsavedChanges => _dirty;
  bool get hasAddressHoles {
    final bytes = _currentView;
    return bytes is SparseBytes && bytes.hasHoles;
  }

  BinFileEntry({
    required this.name,
    required this.path,
    required List<int> bytes,
    this.extension = 'bin',
    this.baseAddress = 0,
    this.maxHistoryBytes = defaultMaxHistoryBytes,
  }) : _savedLength = bytes.length {
    if (bytes is SparseBytes) {
      _currentView = bytes;
      _savedSparse = bytes;
      return;
    }
    _initDense(_toCompactBytes(bytes));
  }

  /// 仅接收调用方独占的可写缓冲，移交后调用方不得再修改。
  BinFileEntry.takeOwned({
    required this.name,
    required this.path,
    required Uint8List bytes,
    this.extension = 'bin',
    this.baseAddress = 0,
    this.maxHistoryBytes = defaultMaxHistoryBytes,
  }) : _savedLength = bytes.length {
    _initDense(bytes);
  }

  void _initDense(Uint8List bytes) {
    _currentRaw = bytes;
    _currentView = _currentRaw.asUnmodifiableView();
    _savedDigest = _digestBytes(_currentRaw);
  }

  /// 获取用于异步导出/后台任务的只读快照，同时标记 CoW 保护，
  /// 防止后续原地 `replace` 污染正在写盘的缓冲区。
  List<int> takeExportSnapshot() => currentBytes;

  void insert(int address, List<int> bytes) {
    if (bytes.isEmpty) return;
    if (_currentView case final SparseBytes sparse) {
      _editSparse(sparse, BinEditOperationType.insert, address, 0, bytes);
      return;
    }
    final normalized = _normalizeBytes(bytes);
    final updated = _spliceBytes(_currentRaw, address, 0, normalized);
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
    if (_currentView case final SparseBytes sparse) {
      _editSparse(
        sparse,
        BinEditOperationType.replace,
        address,
        bytes.length,
        bytes,
      );
      return;
    }
    final normalized = _normalizeBytes(bytes);
    if (address < 0 || address + normalized.length > _currentRaw.length) {
      throw RangeError.range(
        address,
        0,
        _currentRaw.length - normalized.length,
        'address',
      );
    }
    if (normalized.isEmpty) return;
    var changed = false;
    for (var i = 0; i < normalized.length; i++) {
      if (_currentRaw[address + i] != normalized[i]) {
        changed = true;
        break;
      }
    }
    if (!changed) return;

    final previous = Uint8List.fromList(
      Uint8List.sublistView(_currentRaw, address, address + normalized.length),
    ).asUnmodifiableView();

    Uint8List target;
    if (_sharedWithSnapshot) {
      target = Uint8List.fromList(_currentRaw);
      _sharedWithSnapshot = false;
    } else {
      target = _currentRaw;
    }
    target.setRange(address, address + normalized.length, normalized);
    _commitInPlaceOrReplace(
      target,
      BinEditOperation(
        type: BinEditOperationType.replace,
        address: address,
        length: normalized.length,
        deltaBytes: previous,
      ),
    );
  }

  void delete(int address, int length) {
    if (length <= 0) {
      throw RangeError.value(length, 'length', '删除长度必须大于 0');
    }
    if (_currentView case final SparseBytes sparse) {
      _editSparse(
        sparse,
        BinEditOperationType.delete,
        address,
        length,
        const [],
      );
      return;
    }
    final updated = _spliceBytes(_currentRaw, address, length, const []);
    final previous = Uint8List.fromList(
      Uint8List.sublistView(_currentRaw, address, address + length),
    ).asUnmodifiableView();
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.delete,
        address: address,
        length: length,
        deltaBytes: previous,
      ),
    );
  }

  /// 原子替换 `[address, address + deleteLength)` 为 `insertBytes`，记为单条可撤销记录。
  void splice(int address, int deleteLength, List<int> insertBytes) {
    if (_currentView case final SparseBytes sparse) {
      _editSparse(
        sparse,
        BinEditOperationType.splice,
        address,
        deleteLength,
        insertBytes,
      );
      return;
    }
    final normalized = _normalizeBytes(insertBytes);
    final updated = _spliceBytes(
      _currentRaw,
      address,
      deleteLength,
      normalized,
    );
    final previous = Uint8List.fromList(
      Uint8List.sublistView(_currentRaw, address, address + deleteLength),
    ).asUnmodifiableView();
    _commit(
      updated,
      BinEditOperation(
        type: BinEditOperationType.splice,
        address: address,
        length: normalized.length,
        deltaBytes: previous,
      ),
    );
  }

  static SparseBytes _freezeSparse(List<int> bytes) =>
      bytes is SparseBytes ? bytes : SparseBytes.repeated(bytes.length, bytes);

  void _editSparse(
    SparseBytes current,
    BinEditOperationType type,
    int address,
    int removed,
    List<int> bytes,
  ) {
    final previous = current.slice(address, address + removed);
    final inserted = _freezeSparse(bytes);
    if (previous.sameContent(inserted)) return;
    final updated = current.splice(address, removed, inserted);
    _pushHistory(
      BinEditOperation(
        type: type,
        address: address,
        length: type == BinEditOperationType.delete ? removed : inserted.length,
        deltaBytes: type == BinEditOperationType.insert ? inserted : previous,
      ),
    );
    _setSparse(updated);
  }

  void _setSparse(SparseBytes bytes) {
    _currentView = bytes;
    _revision++;
    _dirty = !bytes.sameContent(_savedSparse!);
  }

  void undo() {
    if (_history.isEmpty) return;
    final operation = _history.removeLast();
    _historyBytes -= operation.deltaBytes.length;

    if (_currentView case final SparseBytes sparse) {
      final removed = operation.type == BinEditOperationType.delete
          ? 0
          : operation.length;
      final inserted = operation.type == BinEditOperationType.insert
          ? SparseBytes.repeated(0, const [])
          : operation.deltaBytes as SparseBytes;
      _setSparse(sparse.splice(operation.address, removed, inserted));
      return;
    }

    if (operation.type == BinEditOperationType.replace &&
        !_sharedWithSnapshot) {
      _currentRaw.setRange(
        operation.address,
        operation.address + operation.deltaBytes.length,
        operation.deltaBytes,
      );
      _revision++;
      _dirty = !_matchesSavedBaseline(_currentRaw);
      return;
    }

    final updated = switch (operation.type) {
      BinEditOperationType.insert => _spliceBytes(
        _currentRaw,
        operation.address,
        operation.length,
        const [],
      ),
      BinEditOperationType.replace => _spliceBytes(
        _currentRaw,
        operation.address,
        operation.deltaBytes.length,
        operation.deltaBytes,
      ),
      BinEditOperationType.delete => _spliceBytes(
        _currentRaw,
        operation.address,
        0,
        operation.deltaBytes,
      ),
      BinEditOperationType.splice => _spliceBytes(
        _currentRaw,
        operation.address,
        operation.length,
        operation.deltaBytes,
      ),
    };
    _currentRaw = updated;
    _currentView = _currentRaw.asUnmodifiableView();
    _sharedWithSnapshot = false;
    _revision++;
    _dirty = !_matchesSavedBaseline(_currentRaw);
  }

  /// 保存导出时的快照；异步写入期间的新编辑仍属于未保存修改。
  void markSaved(List<int> exportedBytes) {
    if (_currentView case final SparseBytes sparse) {
      _savedSparse = _freezeSparse(exportedBytes);
      _dirty = !sparse.sameContent(_savedSparse!);
      return;
    }
    if (identical(exportedBytes, _currentView)) {
      _savedLength = _currentRaw.length;
      _savedDigest = _digestBytes(_currentRaw);
      _dirty = false;
      return;
    }
    _savedLength = exportedBytes.length;
    _savedDigest = _digestBytes(exportedBytes);
    _dirty = !_matchesSavedBaseline(_currentRaw);
  }

  void _commit(Uint8List updated, BinEditOperation operation) {
    if (_sameBytes(updated, _currentRaw)) return;
    _currentRaw = updated;
    _currentView = _currentRaw.asUnmodifiableView();
    _sharedWithSnapshot = false;
    _pushHistory(operation);
    _revision++;
    _dirty = !_matchesSavedBaseline(_currentRaw);
  }

  void _commitInPlaceOrReplace(Uint8List target, BinEditOperation operation) {
    _currentRaw = target;
    // O(1) 零拷贝新视图包装，保持 Selector「真实编辑必换 bytes 引用身份」的不变量。
    _currentView = _currentRaw.asUnmodifiableView();
    _pushHistory(operation);
    _revision++;
    _dirty = !_matchesSavedBaseline(_currentRaw);
  }

  void _pushHistory(BinEditOperation operation) {
    final opBytes = operation.deltaBytes.length;
    if (opBytes > maxHistoryBytes) {
      // 单次操作超过总撤销预算：允许编辑执行，但清空旧栈避免撤销序列断裂。
      _history.clear();
      _historyBytes = 0;
      return;
    }
    _history.addLast(operation);
    _historyBytes += opBytes;
    while (_historyBytes > maxHistoryBytes && _history.isNotEmpty) {
      final evicted = _history.removeFirst();
      _historyBytes -= evicted.deltaBytes.length;
    }
  }

  bool _matchesSavedBaseline(Uint8List bytes) {
    if (bytes.length != _savedLength) return false;
    return _digestBytes(bytes) == _savedDigest;
  }

  static crypto.Digest _digestBytes(List<int> bytes) =>
      crypto.sha256.convert(bytes);

  static Uint8List _toCompactBytes(List<int> bytes) {
    final copy = Uint8List(bytes.length);
    if (bytes is Uint8List) {
      copy.setAll(0, bytes);
    } else {
      for (var i = 0; i < bytes.length; i++) {
        copy[i] = bytes[i] & 0xFF;
      }
    }
    return copy;
  }

  static List<int> _normalizeBytes(List<int> bytes) =>
      _toCompactBytes(bytes).asUnmodifiableView();

  static Uint8List _spliceBytes(
    Uint8List source,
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
    final newLen = source.length - deleteLength + insertBytes.length;
    final out = Uint8List(newLen);
    if (address > 0) {
      out.setRange(0, address, source, 0);
    }
    if (insertBytes.isNotEmpty) {
      out.setRange(address, address + insertBytes.length, insertBytes);
    }
    final tailStart = address + deleteLength;
    if (tailStart < source.length) {
      out.setRange(address + insertBytes.length, newLen, source, tailStart);
    }
    return out;
  }

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
