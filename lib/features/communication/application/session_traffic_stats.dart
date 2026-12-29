import 'dart:math' as math;
import 'dart:typed_data';

/// 单秒流量采样桶（只读值对象，仅在按需查询或导出时构建）。
class TrafficBucket {
  const TrafficBucket({
    required this.epochSec,
    required this.rxBytes,
    required this.txBytes,
    required this.rxPackets,
    required this.txPackets,
  });

  final int epochSec;
  final int rxBytes;
  final int txBytes;
  final int rxPackets;
  final int txPackets;
}

/// 流量统计摘要（O(1) 计算）。
class TrafficSummary {
  const TrafficSummary({
    required this.hasData,
    required this.firstEpochSec,
    required this.lastEpochSec,
    required this.durationSec,
    required this.totalRxBytes,
    required this.totalTxBytes,
    required this.totalRxPackets,
    required this.totalTxPackets,
    required this.peakRxBps,
    required this.peakTxBps,
    required this.avgRxBps,
    required this.avgTxBps,
  });

  static const empty = TrafficSummary(
    hasData: false,
    firstEpochSec: 0,
    lastEpochSec: 0,
    durationSec: 0,
    totalRxBytes: 0,
    totalTxBytes: 0,
    totalRxPackets: 0,
    totalTxPackets: 0,
    peakRxBps: 0,
    peakTxBps: 0,
    avgRxBps: 0,
    avgTxBps: 0,
  );

  final bool hasData;
  final int firstEpochSec;
  final int lastEpochSec;
  final int durationSec;
  final int totalRxBytes;
  final int totalTxBytes;
  final int totalRxPackets;
  final int totalTxPackets;
  final int peakRxBps;
  final int peakTxBps;
  final double avgRxBps;
  final double avgTxBps;
}

/// 视口抽稀后的绘制采样点（用于 Canvas 零压力渲染）。
class TrafficPlotSample {
  const TrafficPlotSample({
    required this.startSec,
    required this.endSec,
    required this.rxBps,
    required this.txBps,
    required this.rxBytes,
    required this.txBytes,
    required this.rxPackets,
    required this.txPackets,
  });

  final int startSec;
  final int endSec;
  final double rxBps;
  final double txBps;
  final int rxBytes;
  final int txBytes;
  final int rxPackets;
  final int txPackets;
}

/// 不可变列式流量快照，可安全跨 Isolate 传递用于后台导出。
class TrafficStatsSnapshot {
  const TrafficStatsSnapshot({
    required this.epochSecs,
    required this.rxBytes,
    required this.txBytes,
    required this.rxPackets,
    required this.txPackets,
    required this.summary,
  });

  final Int64List epochSecs;
  final Int64List rxBytes;
  final Int64List txBytes;
  final Uint32List rxPackets;
  final Uint32List txPackets;
  final TrafficSummary summary;

  int get length => epochSecs.length;
  bool get isEmpty => epochSecs.isEmpty;
}

/// 图表与导出只能读取会话统计，记录和归零由通信会话负责。
abstract interface class SessionTrafficView {
  int get version;
  bool get hasData;
  int get firstEpochSec;
  int get lastEpochSec;
  int get bucketCount;
  int get totalRxBytes;
  int get totalTxBytes;
  int get totalRxPackets;
  int get totalTxPackets;
  int get peakRxBps;
  int get peakTxBps;
  TrafficSummary summary({DateTime? now});
  TrafficBucket bucketAt(int epochSec);
  List<TrafficPlotSample> sampleViewport({
    required int startSec,
    required int endSec,
    required int maxPoints,
  });
  TrafficStatsSnapshot takeSnapshot({DateTime? now});
}

/// 通信会话高性能流量统计存储。
///
/// 性能设计：
/// - **热路径零分配**：当前活跃秒使用 5 个标量字段累加，同秒内数万次收发仅做整数自增；
/// - **列式 TypedData 稀疏存储**：仅在有收发的秒写入紧凑平行数组（`Int64List` / `Uint32List`），
///   长时间静默不占用内存且无需后台定时器；
/// - **O(1) 峰值与汇总**：峰值与累计字节/包数在写入时增量维护；
/// - **O(log N) 视口定位 + 峰值保留抽稀**：无论录制多久，单帧渲染点数严格有界。
class SessionTrafficStats implements SessionTrafficView {
  static const int _initialCapacity = 256;

  Int64List _epochSecs = Int64List(0);
  Int64List _rxBytes = Int64List(0);
  Int64List _txBytes = Int64List(0);
  Uint32List _rxPackets = Uint32List(0);
  Uint32List _txPackets = Uint32List(0);
  int _length = 0;

  // 当前活跃秒热缓存（避免高频收发反复访问数组）
  int _activeSec = -1;
  int _activeRxBytes = 0;
  int _activeTxBytes = 0;
  int _activeRxPackets = 0;
  int _activeTxPackets = 0;

  int _firstSec = -1;
  int _lastSec = -1;
  int _totalRxBytes = 0;
  int _totalTxBytes = 0;
  int _totalRxPackets = 0;
  int _totalTxPackets = 0;
  int _peakRxBps = 0;
  int _peakTxBps = 0;
  int _version = 0;

  /// 数据变更版本号（供 UI / Painter 快速判断是否有新流量）。
  @override
  int get version => _version;

  /// 是否已记录至少一笔收发数据。
  @override
  bool get hasData => _firstSec >= 0;

  /// 首个有数据秒的 Unix 秒时间戳；无数据时为 `-1`。
  @override
  int get firstEpochSec => _firstSec;

  /// 最后一个有数据秒的 Unix 秒时间戳；无数据时为 `-1`。
  @override
  int get lastEpochSec => _lastSec;

  /// 已存储的稀疏活跃秒数量（含当前活跃秒）。
  @override
  int get bucketCount => _length + (_activeSec >= 0 ? 1 : 0);

  @override
  int get totalRxBytes => _totalRxBytes;
  @override
  int get totalTxBytes => _totalTxBytes;
  @override
  int get totalRxPackets => _totalRxPackets;
  @override
  int get totalTxPackets => _totalTxPackets;
  @override
  int get peakRxBps => _peakRxBps;
  @override
  int get peakTxBps => _peakTxBps;

  /// 记录一次接收事件（热路径 O(1) 零堆分配）。
  void recordRx(int byteCount, DateTime timestamp) {
    if (byteCount < 0) return;
    final sec = timestamp.millisecondsSinceEpoch ~/ 1000;
    _record(
      sec: sec,
      rxBytes: byteCount,
      txBytes: 0,
      rxPackets: 1,
      txPackets: 0,
    );
  }

  /// 记录一次发送事件（热路径 O(1) 零堆分配）。
  void recordTx(int byteCount, DateTime timestamp) {
    if (byteCount < 0) return;
    final sec = timestamp.millisecondsSinceEpoch ~/ 1000;
    _record(
      sec: sec,
      rxBytes: 0,
      txBytes: byteCount,
      rxPackets: 0,
      txPackets: 1,
    );
  }

  void _record({
    required int sec,
    required int rxBytes,
    required int txBytes,
    required int rxPackets,
    required int txPackets,
  }) {
    _totalRxBytes += rxBytes;
    _totalTxBytes += txBytes;
    _totalRxPackets += rxPackets;
    _totalTxPackets += txPackets;
    _version++;

    // 最常见热路径：命中当前活跃秒
    if (sec == _activeSec) {
      _activeRxBytes += rxBytes;
      _activeTxBytes += txBytes;
      _activeRxPackets += rxPackets;
      _activeTxPackets += txPackets;
      if (_activeRxBytes > _peakRxBps) _peakRxBps = _activeRxBytes;
      if (_activeTxBytes > _peakTxBps) _peakTxBps = _activeTxBytes;
      return;
    }

    // 首笔数据
    if (_activeSec < 0) {
      _firstSec = sec;
      _lastSec = sec;
      _activeSec = sec;
      _activeRxBytes = rxBytes;
      _activeTxBytes = txBytes;
      _activeRxPackets = rxPackets;
      _activeTxPackets = txPackets;
      if (rxBytes > _peakRxBps) _peakRxBps = rxBytes;
      if (txBytes > _peakTxBps) _peakTxBps = txBytes;
      return;
    }

    // 正常时间推进：将上一活跃秒落桶并开启新活跃秒
    if (sec > _activeSec) {
      _appendBucket(
        _activeSec,
        _activeRxBytes,
        _activeTxBytes,
        _activeRxPackets,
        _activeTxPackets,
      );
      _activeSec = sec;
      _activeRxBytes = rxBytes;
      _activeTxBytes = txBytes;
      _activeRxPackets = rxPackets;
      _activeTxPackets = txPackets;
      _lastSec = sec;
      if (rxBytes > _peakRxBps) _peakRxBps = rxBytes;
      if (txBytes > _peakTxBps) _peakTxBps = txBytes;
      return;
    }

    // 极罕见乱序时间戳（如系统校时或异步写入回执晚于当前秒）：保持数组严格有序
    if (sec < _firstSec) _firstSec = sec;
    _insertOutOfOrder(
      sec: sec,
      rxBytes: rxBytes,
      txBytes: txBytes,
      rxPackets: rxPackets,
      txPackets: txPackets,
    );
  }

  void _ensureCapacity(int requiredLength) {
    if (_epochSecs.length >= requiredLength) return;
    var nextCap = _epochSecs.isEmpty ? _initialCapacity : _epochSecs.length * 2;
    while (nextCap < requiredLength) {
      nextCap *= 2;
    }
    final nextSecs = Int64List(nextCap);
    final nextRxB = Int64List(nextCap);
    final nextTxB = Int64List(nextCap);
    final nextRxP = Uint32List(nextCap);
    final nextTxP = Uint32List(nextCap);
    if (_length > 0) {
      nextSecs.setRange(0, _length, _epochSecs);
      nextRxB.setRange(0, _length, _rxBytes);
      nextTxB.setRange(0, _length, _txBytes);
      nextRxP.setRange(0, _length, _rxPackets);
      nextTxP.setRange(0, _length, _txPackets);
    }
    _epochSecs = nextSecs;
    _rxBytes = nextRxB;
    _txBytes = nextTxB;
    _rxPackets = nextRxP;
    _txPackets = nextTxP;
  }

  void _appendBucket(int sec, int rxB, int txB, int rxP, int txP) {
    _ensureCapacity(_length + 1);
    final idx = _length++;
    _epochSecs[idx] = sec;
    _rxBytes[idx] = rxB;
    _txBytes[idx] = txB;
    _rxPackets[idx] = rxP;
    _txPackets[idx] = txP;
  }

  void _insertOutOfOrder({
    required int sec,
    required int rxBytes,
    required int txBytes,
    required int rxPackets,
    required int txPackets,
  }) {
    final pos = _lowerBound(sec);
    if (pos < _length && _epochSecs[pos] == sec) {
      final nextRx = _rxBytes[pos] + rxBytes;
      final nextTx = _txBytes[pos] + txBytes;
      _rxBytes[pos] = nextRx;
      _txBytes[pos] = nextTx;
      _rxPackets[pos] += rxPackets;
      _txPackets[pos] += txPackets;
      if (nextRx > _peakRxBps) _peakRxBps = nextRx;
      if (nextTx > _peakTxBps) _peakTxBps = nextTx;
      return;
    }
    _ensureCapacity(_length + 1);
    if (pos < _length) {
      _epochSecs.setRange(pos + 1, _length + 1, _epochSecs, pos);
      _rxBytes.setRange(pos + 1, _length + 1, _rxBytes, pos);
      _txBytes.setRange(pos + 1, _length + 1, _txBytes, pos);
      _rxPackets.setRange(pos + 1, _length + 1, _rxPackets, pos);
      _txPackets.setRange(pos + 1, _length + 1, _txPackets, pos);
    }
    _epochSecs[pos] = sec;
    _rxBytes[pos] = rxBytes;
    _txBytes[pos] = txBytes;
    _rxPackets[pos] = rxPackets;
    _txPackets[pos] = txPackets;
    _length++;
    if (rxBytes > _peakRxBps) _peakRxBps = rxBytes;
    if (txBytes > _peakTxBps) _peakTxBps = txBytes;
  }

  int _lowerBound(int targetSec) {
    var lo = 0;
    var hi = _length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_epochSecs[mid] < targetSec) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// 清空所有流量统计与采样桶并释放大数组内存。
  void clear() {
    _epochSecs = Int64List(0);
    _rxBytes = Int64List(0);
    _txBytes = Int64List(0);
    _rxPackets = Uint32List(0);
    _txPackets = Uint32List(0);
    _length = 0;
    _activeSec = -1;
    _activeRxBytes = 0;
    _activeTxBytes = 0;
    _activeRxPackets = 0;
    _activeTxPackets = 0;
    _firstSec = -1;
    _lastSec = -1;
    _totalRxBytes = 0;
    _totalTxBytes = 0;
    _totalRxPackets = 0;
    _totalTxPackets = 0;
    _peakRxBps = 0;
    _peakTxBps = 0;
    _version++;
  }

  /// 计算当前统计周期的摘要（O(1)）。
  ///
  /// 平均速率按周期总时长 `max(nowSec, lastEpochSec) - firstEpochSec + 1`（至少 1 秒）计算。
  @override
  TrafficSummary summary({DateTime? now}) {
    if (!hasData) return TrafficSummary.empty;
    final nowSec = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    final endSec = math.max(_lastSec, nowSec);
    final duration = math.max(1, endSec - _firstSec + 1);
    return TrafficSummary(
      hasData: true,
      firstEpochSec: _firstSec,
      lastEpochSec: _lastSec,
      durationSec: duration,
      totalRxBytes: _totalRxBytes,
      totalTxBytes: _totalTxBytes,
      totalRxPackets: _totalRxPackets,
      totalTxPackets: _totalTxPackets,
      peakRxBps: _peakRxBps,
      peakTxBps: _peakTxBps,
      avgRxBps: _totalRxBytes / duration,
      avgTxBps: _totalTxBytes / duration,
    );
  }

  /// O(log N) 查询指定秒的采样桶（无流量则返回零值桶）。
  @override
  TrafficBucket bucketAt(int epochSec) {
    if (!hasData) {
      return TrafficBucket(
        epochSec: epochSec,
        rxBytes: 0,
        txBytes: 0,
        rxPackets: 0,
        txPackets: 0,
      );
    }
    if (epochSec == _activeSec) {
      return TrafficBucket(
        epochSec: epochSec,
        rxBytes: _activeRxBytes,
        txBytes: _activeTxBytes,
        rxPackets: _activeRxPackets,
        txPackets: _activeTxPackets,
      );
    }
    final pos = _lowerBound(epochSec);
    if (pos < _length && _epochSecs[pos] == epochSec) {
      return TrafficBucket(
        epochSec: epochSec,
        rxBytes: _rxBytes[pos],
        txBytes: _txBytes[pos],
        rxPackets: _rxPackets[pos],
        txPackets: _txPackets[pos],
      );
    }
    return TrafficBucket(
      epochSec: epochSec,
      rxBytes: 0,
      txBytes: 0,
      rxPackets: 0,
      txPackets: 0,
    );
  }

  /// 对视口时间范围 `[startSec, endSec]` 执行 O(log N) 定位与峰值保留抽稀。
  ///
  /// 输出数组长度不超过 `maxPoints`，保证单帧 Canvas 绘制顶点恒定有界。
  @override
  List<TrafficPlotSample> sampleViewport({
    required int startSec,
    required int endSec,
    required int maxPoints,
  }) {
    if (!hasData || endSec < startSec || maxPoints <= 0) return const [];
    final totalSpan = endSec - startSec + 1;
    final pointCount = math.min(totalSpan, maxPoints);
    final result = List<TrafficPlotSample>.filled(
      pointCount,
      const TrafficPlotSample(
        startSec: 0,
        endSec: 0,
        rxBps: 0,
        txBps: 0,
        rxBytes: 0,
        txBytes: 0,
        rxPackets: 0,
        txPackets: 0,
      ),
    );

    // O(log N) 定位起始索引
    var cursor = _lowerBound(startSec);
    final activeValid = _activeSec >= startSec && _activeSec <= endSec;

    for (var i = 0; i < pointCount; i++) {
      final bStart = startSec + (i * totalSpan) ~/ pointCount;
      final nextStart = startSec + ((i + 1) * totalSpan) ~/ pointCount;
      final bEnd = math.max(bStart, nextStart - 1);

      var peakRx = 0;
      var peakTx = 0;
      var sumRxB = 0;
      var sumTxB = 0;
      var sumRxP = 0;
      var sumTxP = 0;

      while (cursor < _length && _epochSecs[cursor] <= bEnd) {
        final rx = _rxBytes[cursor];
        final tx = _txBytes[cursor];
        if (rx > peakRx) peakRx = rx;
        if (tx > peakTx) peakTx = tx;
        sumRxB += rx;
        sumTxB += tx;
        sumRxP += _rxPackets[cursor];
        sumTxP += _txPackets[cursor];
        cursor++;
      }

      if (activeValid && _activeSec >= bStart && _activeSec <= bEnd) {
        if (_activeRxBytes > peakRx) peakRx = _activeRxBytes;
        if (_activeTxBytes > peakTx) peakTx = _activeTxBytes;
        sumRxB += _activeRxBytes;
        sumTxB += _activeTxBytes;
        sumRxP += _activeRxPackets;
        sumTxP += _activeTxPackets;
      }

      result[i] = TrafficPlotSample(
        startSec: bStart,
        endSec: bEnd,
        rxBps: peakRx.toDouble(),
        txBps: peakTx.toDouble(),
        rxBytes: sumRxB,
        txBytes: sumTxB,
        rxPackets: sumRxP,
        txPackets: sumTxP,
      );
    }
    return result;
  }

  /// 创建不可变列式快照，供后台 Isolate 导出 CSV / HTML 使用。
  @override
  TrafficStatsSnapshot takeSnapshot({DateTime? now}) {
    final total = bucketCount;
    if (total == 0) {
      return TrafficStatsSnapshot(
        epochSecs: Int64List(0),
        rxBytes: Int64List(0),
        txBytes: Int64List(0),
        rxPackets: Uint32List(0),
        txPackets: Uint32List(0),
        summary: TrafficSummary.empty,
      );
    }
    final secs = Int64List(total);
    final rxB = Int64List(total);
    final txB = Int64List(total);
    final rxP = Uint32List(total);
    final txP = Uint32List(total);
    if (_length > 0) {
      secs.setRange(0, _length, _epochSecs);
      rxB.setRange(0, _length, _rxBytes);
      txB.setRange(0, _length, _txBytes);
      rxP.setRange(0, _length, _rxPackets);
      txP.setRange(0, _length, _txPackets);
    }
    if (_activeSec >= 0) {
      secs[_length] = _activeSec;
      rxB[_length] = _activeRxBytes;
      txB[_length] = _activeTxBytes;
      rxP[_length] = _activeRxPackets;
      txP[_length] = _activeTxPackets;
    }
    return TrafficStatsSnapshot(
      epochSecs: secs,
      rxBytes: rxB,
      txBytes: txB,
      rxPackets: rxP,
      txPackets: txP,
      summary: summary(now: now),
    );
  }
}

/// 统一格式化速率字符串（达到下一量级自动换算：`B/s` → `KB/s` → `MB/s` → `GB/s`）。
String formatTrafficRate(double bps) {
  if (bps <= 0) return '0 B/s';
  if (bps >= 1024 * 1024 * 1024) {
    return '${(bps / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
  }
  if (bps >= 1024 * 1024) {
    return '${(bps / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }
  if (bps >= 1024) {
    return '${(bps / 1024).toStringAsFixed(1)} KB/s';
  }
  return '${bps.round()} B/s';
}

/// 统一格式化字节数字符串（达到下一量级自动换算：`B` → `KB` → `MB` → `GB` → `TB`）。
String formatTrafficBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024 * 1024)).toStringAsFixed(2)} TB';
  }
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}
