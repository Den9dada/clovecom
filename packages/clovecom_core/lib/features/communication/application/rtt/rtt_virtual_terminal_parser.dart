import 'dart:typed_data';

/// SEGGER RTT Channel 0 虚拟终端（T0–T15）内联转义解析与过滤器。
///
/// 协议规范（`SEGGER_RTT.c`）：
/// - Channel 0 字节流中出现 `0xFF` 后跟 ASCII `'0'..'9'`（终端 0..9）或 `'A'..'F'`（终端 10..15）
///   时，表示后续字节切换至对应虚拟终端；该 2 字节转义序列会被剥离，不透传给上层显示。
/// - 非法后续字节时，保留原字节不吞数据。
/// - 支持 `0xFF` 位于分片末尾、终端号字节位于下一分片开头的跨包边界衔接。
class RttVirtualTerminalParser {
  RttVirtualTerminalParser({
    this.enabled = true,
    int? filterTerminal,
    Iterable<int>? filterTerminals,
  }) {
    if (filterTerminals != null) {
      this.filterTerminals = filterTerminals;
    } else if (filterTerminal != null) {
      this.filterTerminal = filterTerminal;
    }
  }

  /// 是否启用虚拟终端解析（仅 Channel 0 启用；二进制通道 1..N 应置为 `false` 透传）。
  bool enabled;

  int _activeTerminal = 0;
  final Set<int> _filterTerminals = <int>{};
  bool _pendingEscape = false;

  /// 当前字节流所处的虚拟终端编号（0..15）。
  int get activeTerminal => _activeTerminal;

  /// 当前过滤集合：空集合表示接收全部虚拟终端（All）；非空表示仅输出集合内的虚拟终端。
  Set<int> get filterTerminals => Set<int>.unmodifiable(_filterTerminals);

  set filterTerminals(Iterable<int> values) {
    final next = <int>{};
    for (final value in values) {
      if (value < 0 || value > 15) {
        throw RangeError.range(value, 0, 15, 'filterTerminals');
      }
      next.add(value);
    }
    _filterTerminals
      ..clear()
      ..addAll(next);
  }

  /// 单选兼容接口：`null` 表示接收全部（或非单选状态），`0..15` 表示仅输出对应终端字节。
  int? get filterTerminal =>
      _filterTerminals.length == 1 ? _filterTerminals.first : null;

  set filterTerminal(int? value) {
    if (value == null) {
      _filterTerminals.clear();
      return;
    }
    if (value < 0 || value > 15) {
      throw RangeError.range(value, 0, 15, 'filterTerminal');
    }
    _filterTerminals
      ..clear()
      ..add(value);
  }

  /// 重置流解析状态（如重连或切换通道后调用）。
  void reset() {
    _activeTerminal = 0;
    _pendingEscape = false;
  }

  /// 处理一段原始上行字节并返回过滤后的输出字节；若全部被过滤则返回空 `Uint8List(0)`。
  Uint8List process(Uint8List input) {
    if (input.isEmpty) return input;
    if (!enabled) return input;

    // 零拷贝快路径：未处于挂起转义且整包不含 0xFF 转义起始符。
    if (!_pendingEscape && !input.contains(0xFF)) {
      return _matchesFilter ? input : Uint8List(0);
    }

    final out = BytesBuilder(copy: false);
    var runStart = -1;

    void flushRun(int end) {
      if (runStart >= 0 && end > runStart) {
        out.add(Uint8List.sublistView(input, runStart, end));
      }
      runStart = -1;
    }

    for (var i = 0; i < input.length; i++) {
      final b = input[i];
      if (_pendingEscape) {
        _pendingEscape = false;
        final terminalId = _decodeTerminalId(b);
        if (terminalId != null) {
          _activeTerminal = terminalId;
          continue;
        }
        // 非法转义：将之前暂存的 0xFF 与当前字节按当前终端过滤规则输出
        if (_matchesFilter) {
          out.addByte(0xFF);
          out.addByte(b);
        }
        continue;
      }

      if (b == 0xFF) {
        flushRun(i);
        _pendingEscape = true;
        continue;
      }

      if (_matchesFilter) {
        if (runStart < 0) runStart = i;
      }
    }
    flushRun(input.length);
    return out.takeBytes();
  }

  bool get _matchesFilter =>
      _filterTerminals.isEmpty || _filterTerminals.contains(_activeTerminal);

  static int? _decodeTerminalId(int byte) {
    if (byte >= 0x30 && byte <= 0x39) return byte - 0x30; // '0'..'9'
    if (byte >= 0x41 && byte <= 0x46) return byte - 0x41 + 10; // 'A'..'F'
    return null;
  }
}
