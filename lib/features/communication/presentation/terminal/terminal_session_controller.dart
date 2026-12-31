import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:clovecom_core/features/communication/application/serial/serial_write_result.dart';
import '../../../../shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import '../../application/communication_sessions.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import '../../application/terminal/ghostty_key_mapper.dart';
import '../../application/terminal/ghostty_terminal_engine.dart';

/// 绑定单条 `OpenCommunicationSession` 的终端模式控制器。
///
/// 生命周期：
/// - 首次切入终端模式时惰性创建，并回放会话热区最近 64 KB 的 RX 字节；
/// - 一旦激活，即使临时切回调试模式仍在后台低开销吸收新到 RX 字节（无监听者时不触发 UI 同步）；
/// - 随 `OpenCommunicationSession` 关闭统一释放底层终端引擎句柄。
class TerminalSessionController extends ChangeNotifier {
  TerminalSessionController._(
    this.session, {
    int cols = 100,
    int rows = 30,
    TerminalEngineFactory? engineFactory,
  }) : _initialCols = cols,
       _initialRows = rows,
       _engineFactory = engineFactory ?? GhosttyTerminalEngine.new {
    _engine = _createEngine();
    _replayRecentRx();
    // 历史回放期间产生的旧查询回包不得发送给当前设备
    _engine!.clearPendingPtyWrites();
    _subscription = session.packets.listen(_onPacket);
    _noticeSubscription = session.sessionNotices.listen(_onSessionNotice);
    // 立即同步首屏（含回放内容）
    _syncNow();
  }

  /// 默认回放热区最近 64 KB 的 RX 字节。
  static const int replayMaxBytes = 64 * 1024;

  /// 非可见终端后台延迟吸收缓冲上限（2 MiB，超限丢弃最旧未渲染终端字节，原始记录仍由调试历史持久化）。
  static const int maxPendingBytes = 2 * 1024 * 1024;

  /// 已断开且切到后台的终端会话释放原生 16 MiB scrollback 前的宽限期。
  static const Duration idleHibernateGrace = Duration(seconds: 30);

  /// Mode 2026（RENDER_HOLD）最大挂起保护时长，防止对端异常中断导致界面永久冻结。
  static const Duration renderHoldMaxDuration = Duration(milliseconds: 1000);

  /// 获取或惰性创建并挂载到会话上的终端控制器。
  static TerminalSessionController of(
    OpenCommunicationSession session, {
    TerminalEngineFactory? engineFactory,
  }) {
    return session.attachTerminalController(
      () => TerminalSessionController._(session, engineFactory: engineFactory),
    );
  }

  final OpenCommunicationSession session;
  final int _initialCols;
  final int _initialRows;
  final TerminalEngineFactory _engineFactory;
  TerminalEngine? _engine;
  bool _hibernated = false;
  Timer? _hibernateTimer;
  StreamSubscription<RawPacket>? _subscription;
  StreamSubscription<String>? _noticeSubscription;

  TerminalEngine get engine => _wakeIfHibernated();
  bool get isHibernated => _hibernated;

  TerminalEngine _createEngine() => _engineFactory(
    cols: _initialCols,
    rows: _initialRows,
    onRenderHoldChanged: _onRenderHoldChanged,
    onBell: _onBell,
    onTitleChanged: _onTitleChanged,
  );

  TerminalEngine _wakeIfHibernated() {
    _hibernateTimer?.cancel();
    _hibernateTimer = null;
    final existing = _engine;
    if (existing != null && !existing.disposed) {
      _hibernated = false;
      return existing;
    }
    final recreated = _createEngine();
    _engine = recreated;
    _hibernated = false;
    _lastSyncedSchemeId = null;
    _replayRecentRx();
    recreated.clearPendingPtyWrites();
    _dirty = true;
    return recreated;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (!_disposed && _hibernated) {
      _wakeIfHibernated();
    } else {
      _hibernateTimer?.cancel();
      _hibernateTimer = null;
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!_disposed && !hasListeners) {
      evaluateIdleHibernate();
    }
  }

  /// 评估离线后台终端休眠：仅当无 UI 监听者且通信连接已断开时，在宽限期后释放 16 MiB 原生回滚堆。
  void evaluateIdleHibernate({Duration? gracePeriod}) {
    if (_disposed || _hibernated || hasListeners) return;
    if (session.connection?.connected == true) {
      _hibernateTimer?.cancel();
      _hibernateTimer = null;
      return;
    }
    if (_hibernateTimer != null) return;
    _hibernateTimer = Timer(gracePeriod ?? idleHibernateGrace, () {
      _hibernateTimer = null;
      if (_disposed || _hibernated || hasListeners) return;
      if (session.connection?.connected == true) return;
      _hibernateNow();
    });
  }

  void _hibernateNow() {
    if (_disposed || _hibernated) return;
    _hibernated = true;
    _pendingBytes.clear();
    _pendingByteCount = 0;
    _renderHoldWatchdog?.cancel();
    _renderHoldWatchdog = null;
    _engine?.dispose();
    _engine = null;
  }

  bool _disposed = false;
  bool _dirty = false;
  bool _frameScheduled = false;
  int _repaintVersion = 0;
  TerminalSyncMetrics? _lastSync;

  // RENDER_HOLD 看门狗
  Timer? _renderHoldWatchdog;
  bool _renderHoldTimedOut = false;

  // 增量全回滚搜索状态
  TerminalSearchSnapshot _searchSnapshot = TerminalSearchSnapshot.empty;
  bool _searchPumpScheduled = false;
  String? _lastSyncedSchemeId;

  // 隐藏/非活跃终端延迟吸收队列（有界 2 MiB）
  final Queue<List<int>> _pendingBytes = Queue<List<int>>();
  int _pendingByteCount = 0;

  // 缓存原生查询结果，避免在 Widget build / 监听回调中频繁跨 FFI 查询
  bool _cachedMouseTracking = false;
  TerminalMouseCursor _cachedMouseShape = TerminalMouseCursor.text;

  int get repaintVersion => _repaintVersion;
  final ValueNotifier<int> _repaintListenable = ValueNotifier<int>(0);
  ValueListenable<int> get repaintListenable => _repaintListenable;
  final ValueNotifier<TerminalScrollbarSnapshot> _scrollbarListenable =
      ValueNotifier<TerminalScrollbarSnapshot>(TerminalScrollbarSnapshot.empty);
  ValueListenable<TerminalScrollbarSnapshot> get scrollbarListenable =>
      _scrollbarListenable;
  TerminalSyncMetrics? get lastSync => _lastSync;
  TerminalSearchSnapshot get searchSnapshot => _searchSnapshot;
  int get bellCount => engine.bellCount;
  String get terminalTitle => engine.title;
  bool get isMouseTracking => _cachedMouseTracking;
  bool get hasSelection => engine.hasSelection;
  TerminalColorsSnapshot? get colors => engine.colors;
  TerminalScrollbarSnapshot get scrollbar => _scrollbarListenable.value;
  TerminalMouseCursor get mouseShape => _cachedMouseShape;
  TerminalSelectionAutoscroll get selectionAutoscroll =>
      engine.selectionAutoscroll;

  /// 按 `scheme.revisionKey` 去重同步终端默认配色，支持同名自定义主题重载即时生效。
  void syncColorScheme(TerminalColorScheme scheme) {
    if (_disposed ||
        engine.disposed ||
        _lastSyncedSchemeId == scheme.revisionKey) {
      return;
    }
    _lastSyncedSchemeId = scheme.revisionKey;
    final fallbackTokens = scheme.isDark
        ? FluentDesignTokens.fallbackDark
        : FluentDesignTokens.fallbackLight;
    final fg = scheme.foreground ?? fallbackTokens.textPrimary;
    final bg = scheme.background ?? fallbackTokens.bgPanel;
    engine.syncDefaultColors(
      foregroundRgb: fg.toARGB32() & 0xFFFFFF,
      backgroundRgb: bg.toARGB32() & 0xFFFFFF,
      ansi16Rgb: [for (final c in scheme.ansi) c.toARGB32() & 0xFFFFFF],
    );
    _markDirty();
  }

  /// 将 Flutter 键盘事件编码为终端字节序列，并应用 `enterSequence` 与控制键消费判定。
  ({Uint8List bytes, bool shouldConsume}) encodeFlutterKeyEvent(
    KeyEvent event, {
    required TerminalEnterSequence enterSequence,
  }) {
    if (_disposed || engine.disposed) {
      return (bytes: Uint8List(0), shouldConsume: false);
    }
    final mapped = GhosttyKeyMapper.fromFlutterKeyEvent(event);
    var encoded = engine.encodeKeyEvent(mapped);
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final logical = event.logicalKey;
    if (encoded.length == 1 &&
        encoded[0] == 0x0D &&
        !ctrl &&
        !alt &&
        !meta &&
        !shift &&
        (logical == LogicalKeyboardKey.enter ||
            logical == LogicalKeyboardKey.numpadEnter) &&
        enterSequence != TerminalEnterSequence.cr) {
      encoded = Uint8List.fromList(enterSequence.sequence.codeUnits);
    }
    final consume =
        encoded.isNotEmpty ||
        ctrl ||
        alt ||
        GhosttyKeyMapper.isNavigationOrControlKey(mapped.key);
    return (bytes: encoded, shouldConsume: consume);
  }

  /// 编码终端鼠标协议事件。
  Uint8List encodeMouseEvent({
    required TerminalMouseAction action,
    TerminalMouseButton? button,
    required double x,
    required double y,
    required bool anyButtonPressed,
  }) {
    if (_disposed || engine.disposed) return Uint8List(0);
    return engine.encodeMouseEvent(
      action: action,
      button: button,
      mods: GhosttyKeyMapper.currentMods(),
      x: x,
      y: y,
      anyButtonPressed: anyButtonPressed,
    );
  }

  /// 处理选区按下手势。
  void handleSelectionPress({
    required int col,
    required int row,
    required double x,
    required double y,
    required int timeNs,
  }) {
    if (_disposed || engine.disposed) return;
    engine.handleSelectionPress(
      col: col,
      row: row,
      x: x,
      y: y,
      timeNs: timeNs,
    );
    _markDirty();
  }

  /// 处理选区拖拽手势。
  void handleSelectionDrag({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  }) {
    if (_disposed || engine.disposed) return;
    engine.handleSelectionDrag(
      col: col,
      row: row,
      x: x,
      y: y,
      rectangle: rectangle,
      cellWidth: cellWidth,
      paddingLeft: paddingLeft,
      screenHeight: screenHeight,
    );
    _markDirty();
  }

  /// 处理选区释放手势。
  void handleSelectionRelease({int? col, int? row}) {
    if (_disposed || engine.disposed) return;
    engine.handleSelectionRelease(col: col, row: row);
  }

  /// 处理拖拽超出视口边界时的自动滚动节拍。
  bool handleSelectionAutoscrollTick({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  }) {
    if (_disposed || engine.disposed) return false;
    final updated = engine.handleSelectionAutoscrollTick(
      col: col,
      row: row,
      x: x,
      y: y,
      rectangle: rectangle,
      cellWidth: cellWidth,
      paddingLeft: paddingLeft,
      screenHeight: screenHeight,
    );
    if (updated) _markDirty();
    return updated;
  }

  /// 有效括号粘贴状态：自动跟随对端 DEC Mode 2004，同时兼容用户手动强制开启。
  bool get effectiveBracketedPaste =>
      engine.isBracketedPasteMode || session.display.terminalBracketedPaste;

  void _replayRecentRx() {
    final latest = session.latest;
    if (latest.isEmpty) return;
    final chunks = <List<int>>[];
    var total = 0;
    for (var i = latest.length - 1; i >= 0; i--) {
      final rec = latest[i];
      if (rec.sent || rec.packet == null) continue;
      final bytes = rec.packet!.bytes;
      if (bytes.isEmpty) continue;
      chunks.add(bytes);
      total += bytes.length;
      if (total >= replayMaxBytes) break;
    }
    for (var i = chunks.length - 1; i >= 0; i--) {
      engine.writeBytes(
        chunks[i],
        implicitCrOnLf: session.display.terminalImplicitCrOnLf,
      );
    }
  }

  void _onPacket(RawPacket packet) {
    if (_disposed || packet.bytes.isEmpty) return;
    // 无 UI 监听者（例如切回调试模式或被同组其他标签遮挡）时，延迟吸收到有界环形字节缓冲，
    // 避免隐藏终端在主线程每包同步调用 FFI 与搜索 pump。
    if (!hasListeners) {
      _enqueuePendingBytes(packet.bytes);
      _dirty = true;
      return;
    }
    if (_pendingBytes.isNotEmpty) {
      _flushPendingBytes();
    }
    engine.writeBytes(
      packet.bytes,
      implicitCrOnLf: session.display.terminalImplicitCrOnLf,
    );
    _drainPtyReplies();
    if (engine.searchQuery.isNotEmpty) {
      _scheduleSearchPump();
    }
    _markDirty();
  }

  void _enqueuePendingBytes(List<int> chunk) {
    if (chunk.length >= maxPendingBytes) {
      _pendingBytes.clear();
      final tail = chunk is Uint8List
          ? Uint8List.sublistView(chunk, chunk.length - maxPendingBytes)
          : chunk.sublist(chunk.length - maxPendingBytes);
      _pendingBytes.addLast(tail);
      _pendingByteCount = maxPendingBytes;
      return;
    }
    _pendingBytes.addLast(chunk);
    _pendingByteCount += chunk.length;
    while (_pendingByteCount > maxPendingBytes && _pendingBytes.isNotEmpty) {
      _pendingByteCount -= _pendingBytes.removeFirst().length;
    }
  }

  void _flushPendingBytes() {
    if (_pendingBytes.isEmpty) return;
    final implicitCrOnLf = session.display.terminalImplicitCrOnLf;
    final activeEngine = engine;
    // 逐块喂入（engine 内部按 64 KiB 固定分块写入原生缓冲），不再合并分配数 MiB 临时大数组。
    while (_pendingBytes.isNotEmpty) {
      activeEngine.writeBytes(
        _pendingBytes.removeFirst(),
        implicitCrOnLf: implicitCrOnLf,
      );
    }
    _pendingByteCount = 0;
    _drainPtyReplies();
    if (activeEngine.searchQuery.isNotEmpty) {
      _scheduleSearchPump();
    }
  }

  void _drainPtyReplies() {
    final replies = engine.takePendingPtyWrites();
    if (replies.isEmpty || _disposed) return;
    // 存在协议传输任务独占发送通道时静默丢弃自动应答，避免污染协议帧
    if (session.runtime.taskFor(session.id) != null) return;
    for (final reply in replies) {
      if (reply.isEmpty) continue;
      unawaited(session.write(reply));
    }
  }

  void _onRenderHoldChanged(bool held) {
    if (_disposed) return;
    if (held) {
      _renderHoldTimedOut = false;
      _renderHoldWatchdog?.cancel();
      _renderHoldWatchdog = Timer(renderHoldMaxDuration, () {
        if (_disposed || !engine.renderHeld) return;
        _renderHoldTimedOut = true;
        if (_dirty) _markDirty();
      });
    } else {
      _renderHoldWatchdog?.cancel();
      _renderHoldWatchdog = null;
      _renderHoldTimedOut = false;
      if (_dirty) _markDirty();
    }
  }

  void _onBell() {
    if (_disposed || !hasListeners) return;
    notifyListeners();
  }

  void _onTitleChanged(String _) {
    if (_disposed || !hasListeners) return;
    notifyListeners();
  }

  /// 向通信连接发送终端按键/粘贴/鼠标字节；若开启本地回显则同步回显至终端屏幕。
  Future<SerialWriteResult> sendInput(
    Uint8List bytes, {
    bool allowLocalEcho = true,
  }) async {
    if (_disposed || bytes.isEmpty) {
      return SerialWriteResult.success(0);
    }
    if (!engine.scrollbar.isAtBottom) {
      engine.scrollToBottom();
      _markDirty();
    }
    final result = await session.write(bytes);
    if (allowLocalEcho &&
        result.succeeded &&
        session.display.terminalLocalEcho &&
        !_disposed) {
      _echoLocally(bytes);
    }
    return result;
  }

  void _echoLocally(Uint8List bytes) {
    if (bytes.length == 1 && bytes[0] == 0x0D) {
      engine.writeString('\r\n');
    } else if (bytes.length == 1 && bytes[0] == 0x7F) {
      engine.writeString('\b \b');
    } else if (bytes.length == 1 && bytes[0] == 0x03) {
      engine.writeString('^C\r\n');
    } else {
      engine.writeBytes(
        bytes,
        implicitCrOnLf: session.display.terminalImplicitCrOnLf,
      );
    }
    engine.clearPendingPtyWrites();
    _markDirty();
  }

  void _onSessionNotice(String message) {
    if (_disposed || message.isEmpty) return;
    final ansiColor = message.contains('失败') || message.contains('错误') || message.contains('中止')
        ? '\x1B[31m'
        : message.contains('完成') || message.contains('成功')
        ? '\x1B[32m'
        : '\x1B[36m';
    final formatted = '\r\n$ansiColor$message\x1B[0m\r\n';
    if (_hibernated) {
      _wakeIfHibernated();
    }
    engine.writeString(formatted);
    engine.clearPendingPtyWrites();
    _markDirty();
  }

  void resize(
    int cols,
    int rows, {
    int cellWidthPx = 8,
    int cellHeightPx = 16,
  }) {
    if (_disposed) return;
    if (cols == engine.cols && rows == engine.rows) return;
    engine.resize(
      cols,
      rows,
      cellWidthPx: cellWidthPx,
      cellHeightPx: cellHeightPx,
    );
    if (engine.searchQuery.isNotEmpty) {
      _scheduleSearchPump();
    }
    _markDirty();
  }

  void scrollDelta(int deltaRows) {
    if (_disposed || deltaRows == 0) return;
    engine.scrollDelta(deltaRows);
    if (engine.searchQuery.isNotEmpty) {
      _refreshSearchViewportOnly();
    }
    _markDirty();
  }

  void scrollToRow(int row) {
    if (_disposed) return;
    engine.scrollToRow(row);
    if (engine.searchQuery.isNotEmpty) {
      _refreshSearchViewportOnly();
    }
    _markDirty();
  }

  void scrollToBottom() {
    if (_disposed) return;
    engine.scrollToBottom();
    if (engine.searchQuery.isNotEmpty) {
      _refreshSearchViewportOnly();
    }
    _markDirty();
  }

  void clearScreen() {
    if (_disposed) return;
    engine.clearScreen();
    engine.clearPendingPtyWrites();
    session.resetStatistics();
    if (engine.searchQuery.isNotEmpty) {
      _scheduleSearchPump();
    }
    _markDirty();
  }

  void resetTerminal() {
    if (_disposed) return;
    engine.reset();
    engine.clearPendingPtyWrites();
    session.resetStatistics();
    if (engine.searchQuery.isNotEmpty) {
      _scheduleSearchPump();
    }
    _markDirty();
  }

  // ===== 原生选区与导出 =====

  void notifySelectionUpdated() {
    if (_disposed) return;
    _markDirty();
  }

  void selectAll() {
    if (_disposed) return;
    if (engine.selectAll()) {
      _markDirty();
    }
  }

  void clearSelection() {
    if (_disposed) return;
    engine.clearSelection();
    _markDirty();
  }

  String formatSelectionPlain() => engine.formatSelectionPlain();

  String formatTerminal(
    TerminalExportFormat format, {
    bool unwrap = true,
    bool trim = true,
  }) => engine.formatTerminal(format, unwrap: unwrap, trim: trim);

  // ===== 增量全回滚搜索 =====

  void setSearchQuery(String query) {
    if (_disposed) return;
    engine.setSearchQuery(query);
    if (query.isEmpty) {
      _searchSnapshot = TerminalSearchSnapshot.empty;
      notifyListeners();
      return;
    }
    _pumpSearchStep();
  }

  void clearSearch() {
    setSearchQuery('');
  }

  void selectNextMatch() {
    if (_disposed || engine.searchQuery.isEmpty) return;
    if (engine.selectNextMatch()) {
      _syncNow();
      _refreshSearchViewportOnly();
      notifyListeners();
    }
  }

  void selectPrevMatch() {
    if (_disposed || engine.searchQuery.isEmpty) return;
    if (engine.selectPrevMatch()) {
      _syncNow();
      _refreshSearchViewportOnly();
      notifyListeners();
    }
  }

  void _refreshSearchViewportOnly() {
    if (_disposed || engine.searchQuery.isEmpty) return;
    engine.stepSearch(maxTicks: 4);
    _searchSnapshot = engine.readSearchSnapshot();
  }

  void _scheduleSearchPump() {
    if (_disposed || _searchPumpScheduled || engine.searchQuery.isEmpty) return;
    _searchPumpScheduled = true;
    scheduleMicrotask(() {
      _searchPumpScheduled = false;
      if (_disposed || engine.searchQuery.isEmpty) return;
      _pumpSearchStep();
    });
  }

  void _pumpSearchStep() {
    if (_disposed || engine.searchQuery.isEmpty) return;
    final status = engine.stepSearch(maxTicks: 24);
    _searchSnapshot = engine.readSearchSnapshot();
    if (hasListeners) notifyListeners();
    if (status != TerminalSearchStatus.complete) {
      _scheduleSearchPump();
    }
  }

  /// 重新切回终端视图时，将后台期间累积的待吸收字节与原生状态立即同步一次。
  void syncIfNeeded() {
    if (_disposed) return;
    if (_hibernated) {
      _wakeIfHibernated();
    }
    if (!_dirty && _pendingBytes.isEmpty) return;
    _syncNow();
  }

  void _markDirty() {
    _dirty = true;
    if (engine.renderHeld && !_renderHoldTimedOut) return;
    // 无 UI 监听者（例如当前处于调试模式）时仅保持脏标记，不调度帧同步
    if (!hasListeners || _frameScheduled) return;
    _frameScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frameScheduled = false;
      if (_disposed || !hasListeners) return;
      if (engine.renderHeld && !_renderHoldTimedOut) return;
      _syncNow();
    });
  }

  void _syncNow() {
    if (_disposed) return;
    if (_pendingBytes.isNotEmpty) {
      _flushPendingBytes();
    }
    _dirty = false;
    _lastSync = engine.syncRenderState();
    _cachedMouseTracking = engine.isMouseTracking;
    _cachedMouseShape = engine.mouseShape;
    final nextBar = engine.scrollbar;
    final prevBar = _scrollbarListenable.value;
    if (prevBar.total != nextBar.total ||
        prevBar.len != nextBar.len ||
        prevBar.offset != nextBar.offset) {
      _scrollbarListenable.value = nextBar;
    }
    _repaintVersion++;
    _repaintListenable.value = _repaintVersion;
    notifyListeners();
  }

  Uint8List encodePaste(String text) {
    return engine.encodePaste(text, bracketed: effectiveBracketedPaste);
  }

  bool isPasteSafe(String text) => engine.isPasteSafe(text);

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _hibernateTimer?.cancel();
    _hibernateTimer = null;
    _pendingBytes.clear();
    _pendingByteCount = 0;
    _renderHoldWatchdog?.cancel();
    _renderHoldWatchdog = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_noticeSubscription?.cancel());
    _noticeSubscription = null;
    _scrollbarListenable.dispose();
    _repaintListenable.dispose();
    _engine?.dispose();
    _engine = null;
    super.dispose();
  }
}
