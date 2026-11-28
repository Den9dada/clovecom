import 'dart:async';

import 'package:flutter/foundation.dart';

import 'communication_sessions.dart';
import 'session_history_search.dart';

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

/// 绑定单条 `OpenCommunicationSession` 的调试模式控制器（与 `TerminalSessionController` 对称）。
///
/// 职责：
/// - 暂停冻结状态与实时积压计数；
/// - 跨 16MB 磁盘历史的防抖搜索、世代取消与命中导航；
/// - 附着在通信会话资源生命周期上，双模式来回切换时保留调试工作现场，随会话关闭自动释放。
class DebugSessionController extends ChangeNotifier {
  DebugSessionController._(
    this.session, {
    DebugHistorySearchRunner? searchRunner,
  }) : _searchRunner = searchRunner ?? searchSessionHistory;

  /// 获取或惰性创建并挂载到会话上的调试模式控制器。
  static DebugSessionController of(
    OpenCommunicationSession session, {
    DebugHistorySearchRunner? searchRunner,
  }) {
    return session.attachResource<DebugSessionController>(
      () => DebugSessionController._(session, searchRunner: searchRunner),
      onClose: (controller) => controller.dispose(),
    );
  }

  final OpenCommunicationSession session;
  final DebugHistorySearchRunner _searchRunner;

  bool _disposed = false;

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
    _searchGeneration++;
    _searchDebounce?.cancel();
    _searchDebounce = null;
    super.dispose();
  }
}
