import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../protocol_editor/protocol_editor.dart';
import 'communication_session_rows.dart';
import 'communication_sessions.dart';
import 'session_history.dart';
import 'session_history_search.dart';

/// 调试模式历史搜索执行器签名（默认使用 `searchSessionHistory`，测试可注入假实现）。
typedef DebugHistorySearchRunner = Future<List<SessionSearchHit>> Function(
  OpenCommunicationSession session, {
  required String query,
  required SessionSearchKind kind,
  required SessionSearchDirection direction,
  required SessionTextEncoding encoding,
  bool Function()? isCancelled,
});

/// 磁盘检索落点信息。
typedef HistorySeekLanding = ({int sequence, bool fromDisk});

/// 历史锚点恢复结果。
typedef HistoryRestoreOutcome = ({
  bool anchorFound,
  bool expired,
  int? fallbackSequence,
});

/// 调试视口尾锁升降级动作。
enum TailLayoutAction { none, promote, demote }

/// 调试模式视口导航状态。
enum DebugViewportMode { liveTail, browsing, dragging, seeking, restoring }

/// 会话数据变更后控制器返回给展示层的粗粒度视口动作。
enum DebugSessionEventAction {
  none,
  resetWindow,
  seededLatest,
  refreshLive,
  checkEdges,
}

/// 跨多会话视图的实时刷新帧节流调度器（可注入帧回调，便于脱离 Widget 树单测）。
class DebugLiveFramePacer {
  DebugLiveFramePacer({
    required this._scheduleFrame,
    required this._schedulePostFrame,
  });

  final void Function(VoidCallback) _scheduleFrame;
  final void Function(VoidCallback) _schedulePostFrame;

  final Map<
    Object,
    ({bool Function() isActiveSplitFollower, VoidCallback onFlush})
  >
  _views = {};
  final Set<Object> _pending = {};
  bool _frameScheduled = false;

  void register(
    Object token, {
    required bool Function() isActiveSplitFollower,
    required VoidCallback onFlush,
  }) {
    _views[token] = (
      isActiveSplitFollower: isActiveSplitFollower,
      onFlush: onFlush,
    );
  }

  void unregister(Object token) {
    _views.remove(token);
    _pending.remove(token);
  }

  bool cancelPending(Object token) => _pending.remove(token);

  bool hasOtherActiveSplitFollower(Object token) => _views.entries.any(
    (entry) => entry.key != token && entry.value.isActiveSplitFollower(),
  );

  void requestRefresh(Object token, {required bool dense}) {
    final view = _views[token];
    if (view == null) return;
    if (!dense && !_pending.contains(token)) {
      view.onFlush();
      return;
    }
    _pending.add(token);
    _scheduleNextFrame();
  }

  void _scheduleNextFrame() {
    if (_frameScheduled || _pending.isEmpty) return;
    _frameScheduled = true;
    _scheduleFrame(() {
      _frameScheduled = false;
      if (_pending.isEmpty) return;
      final token = _pending.first;
      _pending.remove(token);
      _views[token]?.onFlush();
      // 当前帧提交后再请求下一屏，避免构建尚未结束时提前请求下一帧。
      if (_pending.isNotEmpty) {
        _schedulePostFrame(_scheduleNextFrame);
      }
    });
  }
}

/// 邻页补页结果。
typedef HistoryAdjacentOutcome = ({
  bool atOldest,
  bool expired,
  bool advanced,
  int previousLast,
});

/// 保留按序号排列、受条数和字节限制的内部会话查看窗口。
class _HistoryWindow {
  static const _recordLimit = 800;
  static const _byteLimit = 4 * 1024 * 1024;

  List<SessionRecord> _records = const [];
  int? _bytes;

  List<SessionRecord> get records => _records;

  void replace(List<SessionRecord> records) {
    _records = records;
    _bytes = null;
  }

  void extend(
    List<SessionRecord> page, {
    required bool older,
    required int? anchorSequence,
  }) {
    final leading = older ? page : _records;
    final trailing = older ? _records : page;
    final pivot = leading.length;
    final length = pivot + trailing.length;
    SessionRecord at(int index) =>
        index < pivot ? leading[index] : trailing[index - pivot];

    var bytes = (_bytes ?? _cost(_records)) + _cost(page);
    var first = 0, end = length;
    // 优先淘汰滚动方向相反的一端。临界记录是可见锚点时，改从另一端裁剪。
    while (end - first > 1 &&
        (end - first > _recordLimit || bytes > _byteLimit)) {
      final trimFront = older
          ? at(end - 1).sequence == anchorSequence
          : at(first).sequence != anchorSequence;
      bytes -= trimFront ? at(first++).cost : at(--end).cost;
    }

    if (first == 0 && end == pivot) {
      _records = leading;
    } else if (first == pivot && end == length) {
      _records = trailing;
    } else {
      final kept = List<SessionRecord>.filled(end - first, at(first));
      if (first < pivot) {
        kept.setRange(0, math.min(end, pivot) - first, leading, first);
      }
      if (end > pivot) {
        final start = math.max(first, pivot);
        kept.setRange(start - first, end - first, trailing, start - pivot);
      }
      _records = kept;
    }
    _bytes = bytes;
  }

  bool containsSequence(int sequence) {
    var first = 0, end = _records.length;
    while (first < end) {
      final middle = (first + end) ~/ 2;
      final candidate = _records[middle].sequence;
      if (candidate == sequence) return true;
      if (candidate < sequence) {
        first = middle + 1;
      } else {
        end = middle;
      }
    }
    return false;
  }

  int _cost(List<SessionRecord> records) {
    var bytes = 0;
    for (final record in records) {
      bytes += record.cost;
    }
    return bytes;
  }
}

/// 绑定单条 `OpenCommunicationSession` 的调试模式深模块（与 `TerminalSessionController` 对称）。
///
/// 职责：
/// - 暂停冻结状态与实时积压计数；
/// - 历史窗口维护（800 条 / 4 MiB 裁剪预算）、代际守卫、邻页补页、锚点恢复与跨页磁盘检索；
/// - 解析协议目录订阅与分包行投影；
/// - 跨 16MB 磁盘历史的防抖搜索、世代取消与命中导航；
/// - 附着在通信会话资源生命周期上，双模式来回切换时保留调试工作现场，随会话关闭自动释放。
class DebugSessionController extends ChangeNotifier {
  DebugSessionController._(
    this.session, {
    DebugHistorySearchRunner? searchRunner,
  }) : _searchRunner = searchRunner ?? searchSessionHistory {
    _following = session.display.follow;
    bindProtocolLibrary(session.protocolLibrary);
    _resetHistoryState();
  }

  /// 获取或惰性创建并挂载到会话上的调试模式控制器。
  static DebugSessionController of(
    OpenCommunicationSession session, {
    DebugHistorySearchRunner? searchRunner,
  }) {
    return session.attachDebugController(
      () => DebugSessionController._(session, searchRunner: searchRunner),
    );
  }

  static const _pageSize = 160;
  static const _seekPageBytes = 64 * 1024;
  static const _adjacentPageBytes = 512 * 1024;

  final OpenCommunicationSession session;
  final DebugHistorySearchRunner _searchRunner;
  final _HistoryWindow _window = _HistoryWindow();
  final SessionDisplayRows projection = SessionDisplayRows();

  bool _disposed = false;

  // ===== 解析协议目录订阅 =====
  ProtocolLibrary? _protocolLibrary;
  ProtocolDefinition? _lastObservedFrameProtocol;

  ProtocolLibrary? get protocolLibrary => _protocolLibrary;

  ProtocolDefinition? get activeFrameProtocol {
    final display = session.display;
    if (display.framing != SessionFramingMode.protocol) return null;
    final id = display.frameProtocolId;
    if (id == null || id.isEmpty) return null;
    return (_protocolLibrary ?? session.protocolLibrary)?.savedProtocol(id);
  }

  /// 绑定或切换协议库以监听已保存解析协议目录变动。
  void bindProtocolLibrary(ProtocolLibrary? nextLibrary) {
    if (_disposed || identical(nextLibrary, _protocolLibrary)) return;
    _protocolLibrary?.catalogChanges.removeListener(_onProtocolCatalogChanged);
    _protocolLibrary = nextLibrary;
    _protocolLibrary?.catalogChanges.addListener(_onProtocolCatalogChanged);
    _lastObservedFrameProtocol = activeFrameProtocol;
  }

  void _onProtocolCatalogChanged() {
    if (_disposed) return;
    final next = activeFrameProtocol;
    if (identical(next, _lastObservedFrameProtocol)) return;
    _lastObservedFrameProtocol = next;
    notifyListeners();
  }

  /// 为当前会话绑定指定解析协议并切换至协议断帧模式。
  void selectFrameProtocol(ProtocolDefinition picked) {
    if (_disposed) return;
    session.display.frameProtocolId = picked.id;
    session.display.framing = SessionFramingMode.protocol;
    _lastObservedFrameProtocol = picked;
    notifyListeners();
  }

  // ===== 历史窗口、代际守卫、跟随与浏览状态机 =====
  int _historyGeneration = 0;
  int _revision = 0;
  int? _oldestRead;
  int? _waitingCursor;
  bool _skippedReceive = false;
  bool _preloading = false;

  bool _following = false;
  bool _tailLayout = false;
  // 窗口替换只换列表，不修改记录。取消手势时可直接恢复有限的原窗口。
  ({List<SessionRecord> records, bool skipped})? _dragOrigin;
  bool get _dragging => _dragOrigin != null;
  bool get draggingHistory => _dragging;
  int? _seekTarget;
  (int, int)? _activeSeekTarget;
  bool _seeking = false;
  bool _restoring = false;

  bool get following => _following;
  bool get tailLayout => _tailLayout;
  int? get seekTarget => _seekTarget;
  bool get isSeeking => _seeking;
  DebugViewportMode get viewportMode {
    if (_dragging) return DebugViewportMode.dragging;
    if (_seeking || _seekTarget != null) return DebugViewportMode.seeking;
    if (_restoring) return DebugViewportMode.restoring;
    return _following ? DebugViewportMode.liveTail : DebugViewportMode.browsing;
  }

  int get windowRevision => _revision;
  List<SessionRecord> get windowRecords => _window.records;
  bool get skippedReceive => _skippedReceive;
  bool get historyChanged => _historyGeneration != session.history.generation;

  bool isCurrentWindow(int revision) =>
      _revision == revision && !historyChanged;

  ({int first, int last})? get windowRange {
    final diskFirst = session.history.oldestPublishedSequence;
    final liveFirst = session.firstLatestSequence;
    final liveLast = session.latestSequence;
    final first = diskFirst == null
        ? liveFirst
        : math.min(diskFirst, liveFirst ?? diskFirst);
    if (first == null) return null;
    return (
      first: first,
      last: math.max(session.history.publishedSequence, liveLast ?? first),
    );
  }

  bool coversHistory(({int first, int last}) range) =>
      (windowRecords.firstOrNull?.sequence ?? range.last) <= range.first &&
      (windowRecords.lastOrNull?.sequence ?? range.first) >= range.last;

  /// 只有松手恢复需要覆盖全部历史。普通滚动抵达页末时可以继续补页。
  DebugTailAction tailAction({
    required double extentAfter,
    required bool towardsLatest,
    bool dragEnded = false,
  }) {
    if (!canResumeFollow || extentAfter >= 1) {
      return DebugTailAction.none;
    }
    if (dragEnded) {
      final range = windowRange;
      if (range == null || !coversHistory(range)) return DebugTailAction.none;
    } else if (!towardsLatest) {
      return DebugTailAction.none;
    }
    return _atLatest ? DebugTailAction.follow : DebugTailAction.checkEdges;
  }

  bool get _atLatest =>
      windowRecords.lastOrNull?.sequence == session.latestSequence;

  /// 滚动条明确到达末端时无需检查历史覆盖，但仍须尊重自动跟随开关。
  bool get _autoFollowEnabled => !_disposed && !_paused && session.display.follow;

  bool get canResumeFollow => _autoFollowEnabled && !_following && !_dragging;

  /// 新手势取代旧的跳转、补页与帧后恢复。拖动时冻结实时窗口。
  void setTailLayout(bool value) {
    _tailLayout = value;
  }

  /// 估算当前行索引是否已超出一屏（兼容 RTT 单包多行文本，防止误降级尾锁）。
  bool estimateViewportOverflow({
    required double fontSize,
    required bool hex,
    required double? viewportHeight,
    int unmeasuredViewportRows = 32,
    double rowPadding = 2.0,
    int bytesPerRow = 1024,
  }) {
    final count = projection.length;
    if (count == 0) return false;
    final lineHeight = fontSize * 1.4;
    if (viewportHeight == null) {
      if (count >= unmeasuredViewportRows) return true;
    } else if (count * (lineHeight + rowPadding) > viewportHeight + 1) {
      return true;
    }

    final targetHeight = viewportHeight != null
        ? viewportHeight + 1
        : unmeasuredViewportRows * (lineHeight + rowPadding);
    var estimatedHeight = 0.0;
    final sampleCount = math.min(count, 64);
    for (var i = count - 1; i >= count - sampleCount; i--) {
      final row = projection[i];
      var lines = 1;
      final packet = row.record.packet;
      if (packet != null && !hex) {
        final bytes = packet.bytes;
        final start = row.start.clamp(0, bytes.length);
        final end = math.min(bytes.length, start + bytesPerRow);
        for (var j = start; j < end; j++) {
          if (bytes[j] == 0x0A) lines++;
        }
      }
      estimatedHeight += lines * lineHeight + rowPadding;
      if (estimatedHeight > targetHeight) return true;
    }
    return false;
  }

  /// 根据当前尾锁、跟底状态与滚动度量裁决是否升降级 `anchor`。
  TailLayoutAction evaluateTailTransition({
    required double minScrollExtent,
    required double maxScrollExtent,
  }) {
    if (!_following) return TailLayoutAction.none;
    if (!_tailLayout && maxScrollExtent > 0.5) {
      return TailLayoutAction.promote;
    }
    if (_tailLayout && minScrollExtent == 0 && maxScrollExtent == 0) {
      return TailLayoutAction.demote;
    }
    return TailLayoutAction.none;
  }

  void beginHistoryDrag() {
    if (_disposed) return;
    _dragOrigin ??= (records: windowRecords, skipped: _skippedReceive);
    _following = false;
    _tailLayout = false;
    _restoring = false;
    _seekTarget = null;
    invalidateHistoryReads();
  }

  /// 明确拖至末端与滚到分页末尾不同，前者无需先补齐历史。
  DebugTailAction endHistoryDrag({required bool atTail}) {
    if (!_dragging) return DebugTailAction.none;
    _dragOrigin = null;
    return atTail && canResumeFollow
        ? DebugTailAction.follow
        : DebugTailAction.none;
  }

  /// 取消不提交预览。晚到的磁盘页及其帧回调也必须失效。
  void cancelHistoryDrag() {
    final origin = _dragOrigin;
    if (origin == null) return;
    _dragOrigin = null;
    discardSeek();
    if (historyChanged) return;
    _window.replace(origin.records);
    _skippedReceive = origin.skipped;
  }

  void discardSeek() {
    _seekTarget = null;
    _restoring = false;
    invalidateHistoryReads();
  }

  /// 帧后重新核对易变状态，防止旧窗口的回调覆盖新的跳转。
  DebugTailAction recheckTail(int revision) {
    if (!isCurrentWindow(revision) || !canResumeFollow) {
      return DebugTailAction.none;
    }
    return _atLatest ? DebugTailAction.follow : DebugTailAction.checkEdges;
  }

  bool containsSequence(int sequence) => _window.containsSequence(sequence);

  bool consumePublicationAdvance() {
    final waiting = _waitingCursor;
    if (waiting == null ||
        (session.history.publishedSequence == waiting &&
            session.history.hasPending)) {
      return false;
    }
    _waitingCursor = null;
    return true;
  }

  void _resetHistoryState() {
    _historyGeneration = session.history.generation;
    invalidateHistoryReads();
    _replaceWindowInternal(session.latest);
  }

  void _replaceWindowInternal(List<SessionRecord> records) {
    _window.replace(records);
    _skippedReceive = false;
  }

  void clearWindow() {
    _replaceWindowInternal(const []);
  }

  /// 当前窗口为空而会话已有最新记录时载入最新记录。
  bool seedLatestIfEmpty() {
    if (_disposed ||
        _window.records.isNotEmpty ||
        session.latestSequence == null) {
      return false;
    }
    _replaceWindowInternal(session.latest);
    return true;
  }

  void invalidateHistoryReads() {
    _revision++;
    _oldestRead = null;
    _waitingCursor = null;
  }

  bool isActiveSeekTarget(int target) =>
      _seekTarget == target || _activeSeekTarget == (target, windowRevision);

  /// 登记历史跳转目标并进入浏览态；更晚的目标直接覆盖尚未执行的旧目标。
  void requestSeek(int target) {
    if (_disposed) return;
    _seekTarget = target;
    _following = false;
    _tailLayout = false;
    invalidateHistoryReads();
  }

  void clearPendingSeek() {
    _seekTarget = null;
  }

  /// 串行消费待处理的跳转目标（先尝试内存锚点，未命中再异步读取磁盘页并更新窗口）。
  Future<void> runSeekLoop({
    required bool Function(int target, int generation) tryJumpInMemory,
    required void Function(HistorySeekLanding landing) onSeekPageLoaded,
    required void Function(int generation, bool landed) onSeekStepFinished,
    required void Function(Object error, int generation) onSeekError,
    bool Function()? shouldStop,
  }) async {
    _seeking = true;
    try {
      while (_seekTarget != null) {
        final target = _seekTarget!;
        _seekTarget = null;
        final generation = windowRevision;
        _activeSeekTarget = (target, generation);
        try {
          var landed =
              isCurrentWindow(generation) &&
              tryJumpInMemory(target, generation);
          if (!landed && isCurrentWindow(generation)) {
            final page = await _seekOnDisk(
              target,
              hideReceive: session.display.hideReceive,
            );
            if (isCurrentWindow(generation) && page != null) {
              _replaceWindowInternal(page.records);
              onSeekPageLoaded((
                sequence: page.sequence,
                fromDisk: page.fromDisk,
              ));
              landed = true;
            }
          }
          onSeekStepFinished(generation, landed);
        } catch (error) {
          if (isCurrentWindow(generation)) {
            onSeekError(error, generation);
          }
        }
        if (shouldStop?.call() ?? false) break;
      }
    } finally {
      _activeSeekTarget = null;
      _seeking = false;
    }
  }

  /// 退出暂停并登记按序号跳转目标；返回是否需要触发视口检索循环。
  bool beginSeekToSequence(int target) {
    if (_disposed) return false;
    if (_paused) {
      resume();
    }
    requestSeek(target);
    return true;
  }

  /// 滚动条、点击和无障碍使用同一裁决。只有拖动存在尚未确认的末端预览。
  DebugSeekAction beginSeekToFraction(
    double fraction, {
    required int first,
    required int last,
    bool local = false,
  }) {
    if (_disposed) return DebugSeekAction.none;
    if (fraction >= 1 && _autoFollowEnabled) {
      if (!_dragging) return DebugSeekAction.follow;
      if (!local) {
        discardSeek();
        return DebugSeekAction.preview;
      }
    }
    if (local) {
      if (!_dragging) discardSeek();
      enterBrowseMode();
      return DebugSeekAction.move;
    }
    final target = first + ((last - first) * fraction.clamp(0.0, 1.0)).round();
    if (isActiveSeekTarget(target)) return DebugSeekAction.none;
    requestSeek(target);
    return DebugSeekAction.seek;
  }

  /// 打开或切换会话视口时统一初始化状态机，返回是否需要恢复历史锚点。
  ({
    bool shouldRestore,
    ({int sequence, int byteOffset, double offset})? anchor,
  })
  prepareOpenView() {
    resetWindow();
    if (session.historyAnchor case final anchor?) {
      enterBrowseMode();
      clearWindow();
      _restoring = true;
      return (shouldRestore: true, anchor: anchor);
    }
    return (shouldRestore: false, anchor: null);
  }

  /// 清除历史锚点。主动回到最新时恢复跟底，清空历史时保留自动跟随设置。
  void returnToLatest({bool follow = true}) {
    session.historyAnchor = null;
    resetWindow(follow: follow);
  }

  /// 统一裁决会话数据/发布事件对应的视口动作，收敛状态迁移不变量。
  DebugSessionEventAction onSessionEvent({required bool isLoading}) {
    if (_disposed) return DebugSessionEventAction.none;
    if (historyChanged) {
      resume();
      resetWindow();
      return DebugSessionEventAction.resetWindow;
    }
    if (_paused) return DebugSessionEventAction.none;
    final latest = session.latestSequence;
    final shown = _window.records.lastOrNull?.sequence;
    if (!isLoading && shown == null && latest != null) {
      return seedLatestIfEmpty()
          ? DebugSessionEventAction.seededLatest
          : DebugSessionEventAction.none;
    }
    if (_following && shown != latest) {
      return DebugSessionEventAction.refreshLive;
    }
    if (consumePublicationAdvance()) {
      return DebugSessionEventAction.checkEdges;
    }
    return DebugSessionEventAction.none;
  }

  /// 将历史窗口与跟随状态重置到会话最新数据。
  void resetWindow({bool? follow}) {
    if (_disposed) return;
    _seekTarget = null;
    _dragOrigin = null;
    _restoring = false;
    _following = follow ?? session.display.follow;
    _resetHistoryState();
  }

  /// 退出暂停并恢复实时跟随最新数据。
  void enterLiveFollow() {
    if (_disposed) return;
    _paused = false;
    _dragOrigin = null;
    _seekTarget = null;
    _following = true;
    invalidateHistoryReads();
    _replaceWindowInternal(session.latest);
    notifyListeners();
  }

  /// 退出实时跟随进入历史浏览态。
  void enterBrowseMode() {
    if (_disposed || !_following) return;
    _following = false;
  }

  /// 实时跟随态刷新窗口；返回 `true` 表示视口需要重建。
  bool refreshLiveWindow({required int hexAsciiStride}) {
    if (_disposed ||
        _paused ||
        !_following ||
        historyChanged ||
        _window.records.lastOrNull?.sequence == session.latestSequence) {
      return false;
    }
    _replaceWindowInternal(session.latest);
    if (!session.display.hideReceive) {
      return true;
    }
    return projection.replace(
      _window.records,
      hideReceive: true,
      liveTail: true,
      framing: session.display.framing,
      frameProtocol: activeFrameProtocol,
      frameGapMs: session.display.frameGapMs,
      hexAscii: session.display.hexAscii,
      hexAsciiStride: hexAsciiStride,
    );
  }

  /// 按当前显示配置将窗口记录投影为可渲染行索引。
  void syncProjection({
    ProtocolDefinition? frameProtocol,
    required int hexAsciiStride,
    bool? liveTail,
    List<SessionRecord>? sourceRecords,
  }) {
    final display = session.display;
    final protocol = frameProtocol ?? activeFrameProtocol;
    _lastObservedFrameProtocol = protocol;
    projection.replace(
      sourceRecords ?? _window.records,
      hideReceive: display.hideReceive,
      liveTail: liveTail ?? _following,
      framing: display.framing,
      frameProtocol: protocol,
      frameGapMs: display.frameGapMs,
      hexAscii: display.hexAscii,
      hexAsciiStride: hexAsciiStride,
    );
  }

  /// 从磁盘或内存恢复指定序号的历史锚点页并更新内部窗口。
  Future<HistoryRestoreOutcome?> restoreHistoryAnchor(int sequence) async {
    final revision = _revision;
    _restoring = true;
    try {
      final live = session.latest;
      final retained = live.any((record) => record.sequence == sequence);
      final page = await session.history.readPage(after: sequence - 1);
      if (_disposed || !isCurrentWindow(revision)) return null;
      final onDisk = page.records.any((record) => record.sequence == sequence);
      final records = page.records.isEmpty || (retained && !onDisk)
          ? live
          : page.records;
      _replaceWindowInternal(records);
      final anchorFound = retained || onDisk;
      return (
        anchorFound: anchorFound,
        expired: page.oldest != null && sequence < page.oldest!,
        fallbackSequence: anchorFound ? null : records.firstOrNull?.sequence,
      );
    } finally {
      if (isCurrentWindow(revision)) {
        _restoring = false;
      }
    }
  }

  Future<SessionHistoryCursorPage> _readAdjacentPage(
    int cursor, {
    required bool older,
    required bool hideReceive,
  }) {
    final history = session.history;
    final first = session.firstLatestSequence;
    // 向下滚动追上实时数据时，即使记录已经落盘，也不必再读文件和解码。
    // 缺口、历史轮转和隐藏接收需要磁盘索引，保持原有的分页语义。
    if (!older &&
        !hideReceive &&
        !history.truncated &&
        first != null &&
        first <= cursor + 1) {
      final live = session.latest;
      final start = cursor + 1 - first;
      if (start < live.length && live.last.sequence - first + 1 == live.length) {
        var end = start;
        var budget = _adjacentPageBytes;
        while (end < live.length && end - start < _pageSize) {
          budget -= live[end].cost;
          if (budget < 0 && end > start) break;
          end++;
        }
        // 保持异步边界，反向滚动或切换会话后仍由调用方放弃过期结果。
        return Future.value(
          SessionHistoryCursorPage(
            live.sublist(start, end),
            history.oldestPublishedSequence,
          ),
        );
      }
    }
    return history.readPage(
      before: older ? cursor : null,
      after: older ? null : cursor,
      limit: _pageSize,
      byteLimit: _adjacentPageBytes,
      skipReceiveEdge: hideReceive,
    );
  }

  /// 按方向加载邻接历史页并按预算裁剪扩展内部窗口。
  Future<HistoryAdjacentOutcome?> loadAdjacentPage({
    required bool older,
    required int? Function() visibleAnchorSequence,
    required bool Function() stillBrowsing,
  }) async {
    final cursor = older
        ? _window.records.firstOrNull?.sequence
        : _window.records.lastOrNull?.sequence;
    if (cursor == null ||
        cursor == (older ? _oldestRead : session.latestSequence)) {
      return null;
    }
    final revision = _revision;
    final history = session.history;
    final hideReceive = session.display.hideReceive;
    final page = await _readAdjacentPage(
      cursor,
      older: older,
      hideReceive: hideReceive,
    );
    if (_disposed || !isCurrentWindow(revision) || !stillBrowsing()) {
      return null;
    }

    var source = page.records;
    if (source.isEmpty) {
      final live = older ? const <SessionRecord>[] : session.latest;
      final connectsToLive =
          live.isNotEmpty && live.first.sequence <= cursor + 1;
      final published = history.publishedSequence;
      if (history.hasPending &&
          !connectsToLive &&
          (!older || cursor - 1 > published)) {
        _waitingCursor = published;
        return null;
      }
      if (older) {
        _oldestRead = cursor;
        return (
          atOldest: true,
          expired: false,
          advanced: false,
          previousLast: _window.records.last.sequence,
        );
      }
      final recent = live.where((record) => record.sequence > cursor);
      source =
          (hideReceive
                  ? recent.skipWhile((record) => !_isSentOrNotice(record))
                  : recent)
              .take(_pageSize)
              .toList();
      if (source.isEmpty) return null;
    }

    final expired = !older && page.oldest != null && cursor + 1 < page.oldest!;
    final skippedReceive =
        hideReceive &&
        (older
            ? source.last.sequence + 1 < cursor
            : source.first.sequence > cursor + 1);
    final previousLast = _window.records.last.sequence;
    _skippedReceive |= skippedReceive;
    _window.extend(
      source,
      older: older,
      anchorSequence: visibleAnchorSequence(),
    );
    final advanced = older
        ? _window.records.first.sequence != cursor
        : _window.records.last.sequence != cursor;
    return (
      atOldest: false,
      expired: expired,
      advanced: advanced,
      previousLast: previousLast,
    );
  }

  Future<void> preloadOldest() async {
    final oldest = session.history.oldestPublishedSequence;
    final windowStart = _window.records.firstOrNull?.sequence;
    if (_preloading ||
        oldest == null ||
        windowStart == null ||
        oldest >= windowStart) {
      return;
    }
    _preloading = true;
    try {
      await session.history.readPage(
        after: oldest - 1,
        limit: _pageSize,
        byteLimit: _seekPageBytes,
        skipReceiveEdge: session.display.hideReceive,
      );
    } catch (_) {
      // 实际定位会重读，并负责向用户提示错误。
    } finally {
      _preloading = false;
    }
  }

  Future<({List<SessionRecord> records, int sequence, bool fromDisk})?>
  _seekOnDisk(int target, {required bool hideReceive}) async {
    final revision = _revision;
    final history = session.history;
    var cursor = target - 1;
    while (isCurrentWindow(revision)) {
      final live = session.latest;
      var searchDisk = false;
      if (hideReceive) {
        final written = history.firstSentOrNoticeAtOrAfter(cursor + 1);
        final recent = live
            .where(
              (record) => record.sequence > cursor && _isSentOrNotice(record),
            )
            .firstOrNull
            ?.sequence;
        final candidate = written == null
            ? recent
            : math.min(written, recent ?? written);
        if (candidate == null) return null;
        cursor = candidate - 1;
        searchDisk = candidate == written && candidate != recent;
      }
      var fromDisk = false;
      var source = live;
      if (searchDisk || live.isEmpty || cursor < live.first.sequence - 1) {
        final page = await history.readPage(
          after: cursor,
          limit: _pageSize,
          byteLimit: _seekPageBytes,
        );
        if (!isCurrentWindow(revision)) return null;
        fromDisk = page.records.isNotEmpty;
        if (fromDisk) source = page.records;
      }
      for (final record in source) {
        if (record.sequence > cursor &&
            (!hideReceive || _isSentOrNotice(record))) {
          return (
            records: source,
            sequence: record.sequence,
            fromDisk: fromDisk,
          );
        }
      }
      final end = source.lastOrNull?.sequence;
      if (end == null || end <= cursor) return null;
      cursor = end;
    }
    return null;
  }

  static bool _isSentOrNotice(SessionRecord record) =>
      record.sent || record.packet == null;

  // ===== 暂停冻结状态机 =====
  bool _paused = false;
  int _pausedAnchorSeq = 0;

  bool get paused => _paused;
  int get pausedAnchorSeq => _pausedAnchorSeq;

  /// 暂停期间到达的新记录条数。
  int get pausedBacklog => _paused
      ? ((session.latestSequence ?? _pausedAnchorSeq) - _pausedAnchorSeq).clamp(
          0,
          1 << 30,
        )
      : 0;

  void pause() {
    if (_disposed || _paused) return;
    _paused = true;
    _pausedAnchorSeq = session.latestSequence ?? 0;
    notifyListeners();
  }

  void resume() {
    if (_disposed || !_paused) return;
    _paused = false;
    notifyListeners();
  }

  /// 切换暂停状态，返回切换后是否处于暂停态。
  bool togglePause() {
    if (_paused) {
      resume();
    } else {
      pause();
    }
    return _paused;
  }

  // ===== 跨磁盘异步搜索调度器 =====
  bool _searchVisible = false;
  String _searchQuery = '';
  SessionSearchKind _searchKind = SessionSearchKind.text;
  SessionSearchDirection _searchDirection = SessionSearchDirection.all;
  List<SessionSearchHit> _searchHits = const [];
  Set<int> _searchHitSeqs = const {};
  int _activeHitIndex = -1;
  bool _searching = false;
  int _searchGeneration = 0;
  Timer? _searchDebounce;

  bool get searchVisible => _searchVisible;
  String get searchQuery => _searchQuery;
  SessionSearchKind get searchKind => _searchKind;
  SessionSearchDirection get searchDirection => _searchDirection;
  List<SessionSearchHit> get searchHits => _searchHits;
  Set<int> get searchHitSeqs => _searchHitSeqs;
  int get activeHitIndex => _activeHitIndex;
  bool get searching => _searching;

  String get searchCounterText => _searching
      ? '搜索中...'
      : _searchHits.isEmpty
      ? '0/0'
      : '${_activeHitIndex + 1}/${_searchHits.length}';

  bool isSearchHitSequence(int sequence) => _searchHitSeqs.contains(sequence);

  bool isActiveHitSequence(int sequence) =>
      _activeHitIndex >= 0 &&
      _activeHitIndex < _searchHits.length &&
      _searchHits[_activeHitIndex].sequence == sequence;

  /// 切换查找条显隐；关闭时取消在途搜索并清空命中高亮。
  bool toggleSearch() {
    if (_disposed) return false;
    _searchVisible = !_searchVisible;
    if (!_searchVisible) {
      _cancelAndClearSearchState();
    }
    notifyListeners();
    return _searchVisible;
  }

  void setSearchKind(SessionSearchKind kind) {
    if (_disposed || _searchKind == kind) return;
    _searchKind = kind;
    notifyListeners();
    if (_searchQuery.isNotEmpty) {
      scheduleSearch(_searchQuery);
    }
  }

  void setSearchDirection(SessionSearchDirection direction) {
    if (_disposed || _searchDirection == direction) return;
    _searchDirection = direction;
    notifyListeners();
    if (_searchQuery.isNotEmpty) {
      scheduleSearch(_searchQuery);
    }
  }

  void scheduleSearch(
    String query, {
    Duration debounce = const Duration(milliseconds: 200),
  }) {
    if (_disposed) return;
    _searchQuery = query;
    _searchDebounce?.cancel();
    if (query.isEmpty) {
      _cancelAndClearSearchState();
      notifyListeners();
      return;
    }
    _searchDebounce = Timer(debounce, () => unawaited(executeSearchNow(query)));
  }

  Future<void> executeSearchNow(String query) async {
    if (_disposed) return;
    _searchQuery = query;
    if (query.isEmpty) {
      _cancelAndClearSearchState();
      notifyListeners();
      return;
    }
    final gen = ++_searchGeneration;
    _searching = true;
    notifyListeners();
    final hits = await _searchRunner(
      session,
      query: query,
      kind: _searchKind,
      direction: _searchDirection,
      encoding: session.display.encoding,
      isCancelled: () => _disposed || gen != _searchGeneration,
    );
    if (_disposed || gen != _searchGeneration) return;
    _searching = false;
    _searchHits = hits;
    _searchHitSeqs = {for (final h in hits) h.sequence};
    _activeHitIndex = hits.isEmpty ? -1 : 0;
    notifyListeners();
  }

  void stepSearchHit(int delta) {
    if (_disposed || _searchHits.isEmpty) return;
    _activeHitIndex = (_activeHitIndex + delta) % _searchHits.length;
    if (_activeHitIndex < 0) _activeHitIndex += _searchHits.length;
    notifyListeners();
  }

  void _cancelAndClearSearchState() {
    _searchGeneration++;
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _searchHits = const [];
    _searchHitSeqs = const {};
    _activeHitIndex = -1;
    _searching = false;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _protocolLibrary?.catalogChanges.removeListener(_onProtocolCatalogChanged);
    _protocolLibrary = null;
    _lastObservedFrameProtocol = null;
    _seekTarget = null;
    invalidateHistoryReads();
    _searchGeneration++;
    _searchDebounce?.cancel();
    _searchDebounce = null;
    super.dispose();
  }
}

enum DebugTailAction { none, checkEdges, follow }

enum DebugSeekAction { none, preview, move, seek, follow }
