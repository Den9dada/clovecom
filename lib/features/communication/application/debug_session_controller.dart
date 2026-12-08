import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../protocol_editor/protocol_editor.dart';
import 'communication_session_rows.dart';
import 'communication_sessions.dart';
import 'session_history.dart';
import 'session_history_search.dart';
import 'session_history_window_controller.dart';

/// 调试模式历史搜索执行器签名（默认使用 `searchSessionHistory`，测试可注入假实现）。
typedef DebugHistorySearchRunner =
    Future<List<SessionSearchHit>> Function(
      OpenCommunicationSession session, {
      required String query,
      required SessionSearchKind kind,
      required SessionSearchDirection direction,
      required SessionTextEncoding encoding,
      bool Function()? isCancelled,
    });

/// 绑定单条 `OpenCommunicationSession` 的调试模式深模块（与 `TerminalSessionController` 对称）。
///
/// 职责：
/// - 暂停冻结状态与实时积压计数；
/// - 历史窗口、跟随/浏览模式切换、跨页定位与分包行投影；
/// - 跨 16MB 磁盘历史的防抖搜索、世代取消与命中导航；
/// - 附着在通信会话资源生命周期上，双模式来回切换时保留调试工作现场，随会话关闭自动释放。
class DebugSessionController extends ChangeNotifier {
  DebugSessionController._(
    this.session, {
    DebugHistorySearchRunner? searchRunner,
  }) : _searchRunner = searchRunner ?? searchSessionHistory {
    _following = session.display.follow;
    _historyWindow.reset(
      session.history,
      latest: () => session.latest,
      liveRange: () =>
          (first: session.firstLatestSequence, last: session.latestSequence),
    );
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

  final OpenCommunicationSession session;
  final DebugHistorySearchRunner _searchRunner;
  final SessionHistoryWindowController _historyWindow =
      SessionHistoryWindowController();
  final SessionDisplayRows projection = SessionDisplayRows();

  bool _disposed = false;

  // ===== 跟随 / 浏览 / 窗口投影 / 异步跳转状态机 =====
  bool _following = false;
  int? _seekTarget;
  (int, int)? _activeSeekTarget;
  bool _seeking = false;

  bool get following => _following;
  int? get seekTarget => _seekTarget;
  bool get isSeeking => _seeking;
  int get windowRevision => _historyWindow.revision;
  List<SessionRecord> get windowRecords => _historyWindow.records;
  ({int first, int last})? get windowRange => _historyWindow.range;
  bool get historyChanged => _historyWindow.historyChanged;
  bool get skippedReceive => _historyWindow.skippedReceive;

  bool isCurrentWindow(int generation) => _historyWindow.isCurrent(generation);
  bool consumePublicationAdvance() =>
      _historyWindow.consumePublicationAdvance();
  void replaceWindow(List<SessionRecord> records) =>
      _historyWindow.replace(records);
  void extendWindow(
    HistoryWindowPage page, {
    required bool older,
    required int? anchorSequence,
  }) => _historyWindow.extend(
    page,
    older: older,
    anchorSequence: anchorSequence,
  );
  bool containsSequence(int sequence) =>
      _historyWindow.containsSequence(sequence);
  int? pageCursor({required bool older}) =>
      _historyWindow.pageCursor(older: older);
  Future<void> preloadOldest() =>
      _historyWindow.preloadOldest(hideReceive: session.display.hideReceive);

  bool isActiveSeekTarget(int target) =>
      _seekTarget == target || _activeSeekTarget == (target, windowRevision);

  /// 登记历史跳转目标并进入浏览态；更晚的目标直接覆盖尚未执行的旧目标。
  void requestSeek(int target) {
    if (_disposed) return;
    _seekTarget = target;
    _following = false;
    _historyWindow.invalidateReads();
  }

  void clearPendingSeek() {
    _seekTarget = null;
  }

  /// 串行消费待处理的跳转目标（先尝试内存锚点，未命中再异步读取磁盘页）。
  Future<void> runSeekLoop({
    required bool Function(int target, int generation) tryJumpInMemory,
    required void Function(HistorySeekPage page) onSeekPageLoaded,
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
              isCurrentWindow(generation) && tryJumpInMemory(target, generation);
          if (!landed && isCurrentWindow(generation)) {
            final page = await _historyWindow.seek(
              target,
              hideReceive: session.display.hideReceive,
            );
            if (isCurrentWindow(generation) && page != null) {
              _historyWindow.replace(page.records);
              onSeekPageLoaded(page);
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

  /// 将历史窗口与跟随状态重置到会话最新数据。
  void resetWindow({bool? follow}) {
    if (_disposed) return;
    _seekTarget = null;
    _following = follow ?? session.display.follow;
    _historyWindow.reset(
      session.history,
      latest: () => session.latest,
      liveRange: () =>
          (first: session.firstLatestSequence, last: session.latestSequence),
    );
  }

  /// 退出暂停并恢复实时跟随最新数据。
  void enterLiveFollow() {
    if (_disposed) return;
    _paused = false;
    _following = true;
    _historyWindow.invalidateReads();
    _historyWindow.replace(session.latest);
    notifyListeners();
  }

  /// 退出实时跟随进入历史浏览态。
  void enterBrowseMode() {
    if (_disposed || !_following) return;
    _following = false;
  }

  /// 按当前显示配置将窗口记录投影为可渲染行索引。
  void syncProjection({
    ProtocolDefinition? frameProtocol,
    required int hexAsciiStride,
    bool? liveTail,
    List<SessionRecord>? sourceRecords,
  }) {
    final display = session.display;
    projection.replace(
      sourceRecords ?? _historyWindow.records,
      hideReceive: display.hideReceive,
      liveTail: liveTail ?? _following,
      framing: display.framing,
      frameProtocol: frameProtocol,
      frameGapMs: display.frameGapMs,
      hexAscii: display.hexAscii,
      hexAsciiStride: hexAsciiStride,
    );
  }

  Future<HistoryAnchorPage?> restoreAnchor(int sequence) =>
      _historyWindow.restore(sequence);

  Future<HistorySeekPage?> seekToSequence(int target) =>
      _historyWindow.seek(target, hideReceive: session.display.hideReceive);

  Future<HistoryWindowPage?> loadAdjacent({
    required bool older,
    required int cursor,
    required bool Function() stillBrowsing,
  }) => _historyWindow.readAdjacent(
    cursor: cursor,
    older: older,
    hideReceive: session.display.hideReceive,
    stillBrowsing: stillBrowsing,
  );

  void invalidateHistoryReads() => _historyWindow.invalidateReads();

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
    _seekTarget = null;
    _historyWindow.invalidateReads();
    _searchGeneration++;
    _searchDebounce?.cancel();
    _searchDebounce = null;
    super.dispose();
  }
}
