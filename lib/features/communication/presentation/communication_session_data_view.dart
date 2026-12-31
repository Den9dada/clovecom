import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestEntry,
        BoxHitTestResult,
        BoxParentData,
        ClearSelectionEvent,
        PaintingContext,
        PipelineOwner,
        PointerSignalEventListener,
        RenderObjectVisitor,
        RenderParagraph,
        RenderProxyBox,
        RenderPointerListener,
        RenderShiftedBox,
        SelectAllSelectionEvent,
        SelectParagraphSelectionEvent,
        SelectWordSelectionEvent,
        Selectable,
        SelectionEdgeUpdateEvent,
        SelectionEvent,
        SelectionEventType,
        SelectionHandler,
        SelectionRegistrar,
        SelectionResult,
        SelectedContent,
        ViewportOffset;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart'
    show
        AttributedString,
        SemanticsAction,
        SemanticsConfiguration,
        SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/workspace_surface.dart';
import '../../protocol_editor/protocol_editor.dart';
import '../application/communication_sessions.dart';
import '../application/debug_session_controller.dart';
import '../application/session_history.dart';
import '../application/session_history_search.dart';
import 'terminal/terminal_text_highlighter.dart';
import '../application/communication_session_rows.dart';
import 'session/debug_session_menu.dart';
import 'session/debug_session_selection.dart';
import 'session/session_hex_ascii_row.dart';
import 'session/session_gutter_kernel.dart';
import 'session/session_menu_anchor.dart';
import 'session/session_pane_scope.dart';
import 'session/session_pane_shell.dart';
import 'session/session_search_bar.dart';

part 'communication_session_gutter.dart';
part 'communication_session_horizontal_text.dart';
part 'communication_session_row_renderer.dart';

class CommunicationSessionDataView extends StatefulWidget {
  const CommunicationSessionDataView({
    super.key,
    required this.session,
    required this.saveDisplay,
    this.layoutMenu = const [],
    this.commands,
    this.onZoomDelta,
  });
  final OpenCommunicationSession session;
  final VoidCallback saveDisplay;
  final List<FluentMenuEntry<void>> layoutMenu;
  final SessionPaneCommandBus? commands;
  final ValueChanged<double>? onZoomDelta;

  @override
  State<CommunicationSessionDataView> createState() => _DataViewState();
}

typedef _SessionRowStyle = ({
  _GutterStyle gutterText,
  double gutter,
  double columns,
  double padding,
  double? timestampWidth,
  double? numberWidth,
  double? directionWidth,
  bool timestampMillis,
  bool arrows,
  bool hex,
  bool hexAscii,
  int hexAsciiStride,
  SessionTextEncoding encoding,
  bool wrap,
  double? noWrapWidth,
  double? horizontalMinWidth,
  double fontSize,
  TerminalColorScheme scheme,
  Color timestampColor,
  Color lineNumberColor,
  Color noticeColor,
  Color txColor,
  Color rxColor,
  Color rxTextColor,
});

class _DataViewState extends State<CommunicationSessionDataView>
    with SessionMenuAnchor<CommunicationSessionDataView> {
  static const _scrollbarWidth = 12.0;
  static const _denseLiveBatch = 16;
  static const _unmeasuredViewportRows = 64;
  static const _centerKey = ValueKey('session-history-center');
  static final _liveFramePacer = DebugLiveFramePacer(
    scheduleFrame: (cb) =>
        SchedulerBinding.instance.scheduleFrameCallback((_) => cb()),
    schedulePostFrame: (cb) =>
        SchedulerBinding.instance.addPostFrameCallback((_) => cb()),
  );

  late final _scroll = _HistoryScrollController(
    () => !_following && !_correcting && _scrollbarPreview.value == null,
    onCtrlWheelZoom: (delta) => _zoom(delta > 0 ? -1 : 1),
  );
  late final _rowSelection = _SessionSelectionDelegate(
    _visibleTextLayouts,
    _selection.marks,
    _selectionFocus,
    (anchor, focus) => _selection.marks.selectBetween(
      anchor,
      focus,
      _projection,
      _selectionText,
    ),
  );
  ScrollBehavior? _viewportBehavior;
  bool _selectionLayoutPending = false;
  final _viewportKey = GlobalKey();
  final _scrollbarPreview = ValueNotifier<double?>(null);
  final _scrollbarAnchor = ValueNotifier<int?>(null);
  int? _pendingAnchorGeneration;
  final _scrollbarDimensions =
      ValueNotifier<
        ({
          double viewport,
          double? first,
          double? last,
          double? pixels,
          bool atBeginning,
          bool atTail,
        })?
      >(null);
  bool _seekScheduled = false;
  double _dragOffset = 0, _wheelRemainder = 0;
  final _viewportChanges = ValueNotifier(0);
  final _chromeChanges = ValueNotifier(0);
  (String?, bool, int, int)? _chromeIssue;
  Timer? _chromeTimer;
  late DebugSessionController _debug;
  int _lastSearchTrigger = 0;
  int _lastFontSizeTrigger = 0;
  int _lastClearTrigger = 0;
  int _lastSeekSequenceTrigger = 0;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'DebugSessionSearch');
  final _mountedRows = HashMap<(int, int), BuildContext>();
  SessionDisplayRows get _projection => _debug.projection;
  // 行索引淘汰记录后，弱键不会为该记录额外保留组件。
  Expando<Widget> _rowWidgets = Expando<Widget>();
  _SessionRowStyle? _rowStyle;
  Widget? _hexPrototype;
  late final _rowRenderer = _SessionRowRenderer(
    textSelection: _rowSelection,
    textLayouts: _visibleTextLayouts,
    hexSelection: _selection.hex,
    hexFocus: _hexSelectionFocus,
    onVerticalWheel: _forwardVerticalWheel,
    onCtrlWheelZoom: (delta) => _zoom(delta > 0 ? -1 : 1),
  );
  final _gutterText = _GutterTextCache();
  double _monoCharWidth = 0;
  double _monoCharFontSize = -1;
  TextScaler? _monoCharScaler;
  int _hexAsciiStride = 16;
  final _selection = DebugSessionSelection();
  final FocusNode _hexSelectionFocus = FocusNode(
    debugLabel: 'HexAsciiSelectionFocus',
  );
  late final FocusNode _selectionFocus = FocusNode(
    debugLabel: 'DataViewSelectionFocus',
    onKeyEvent: _handleTextSelectionKey,
  );
  final GlobalKey<SelectableRegionState> _selectableRegionKey =
      GlobalKey<SelectableRegionState>();
  final _visibleTextLayouts = _VisibleTextLayouts();
  final _timestampLabel = SessionTimestampLabel();
  int get _generation => _debug.windowRevision;
  List<SessionRecord> get _window => _debug.windowRecords;
  List<SessionRecord>? _fixedHeightWindow;
  bool _historySeekLayout = false;
  (int, int)? _center;
  bool _loading = false, _correcting = false;
  int _correctingToken = 0;
  bool get _following => _debug.following;
  bool _active = true, _refreshPending = false;
  bool _tailSyncScheduled = false;
  bool get _tailLayout => _debug.tailLayout;
  set _tailLayout(bool value) => _debug.setTailLayout(value);
  bool? _towardsOlder;
  OpenCommunicationSession get session => widget.session;
  SessionDisplay get display => session.display;
  bool get _followingSplitRows =>
      _following && !display.wrap && _projection.hasSplitRecords;

  void _onSystemFontsChanged() {
    _visibleTextLayouts.invalidate();
    _monoCharWidth = 0;
    _monoCharFontSize = -1;
    _monoCharScaler = null;
    _rowStyle = null;
    if (mounted) _viewportChanges.value++;
  }

  @override
  void initState() {
    super.initState();
    _liveFramePacer.register(
      this,
      isActiveSplitFollower: () => _active && _followingSplitRows,
      onFlush: _refreshLiveWindow,
    );
    PaintingBinding.instance.systemFonts.addListener(_onSystemFontsChanged);
    _scroll
      ..addListener(_scheduleSelectionLayout)
      ..addListener(_trackScrollbarPosition);
    _debug = DebugSessionController.of(session);
    _debug.addListener(_onDebugControllerChanged);
    _searchController.text = _debug.searchQuery;
    session.addListener(_refresh);
    _lastSearchTrigger = widget.commands?.searchTrigger ?? 0;
    _lastFontSizeTrigger = widget.commands?.fontSizeTrigger ?? 0;
    _lastClearTrigger = widget.commands?.clearTrigger ?? 0;
    _lastSeekSequenceTrigger = widget.commands?.seekSequenceTrigger ?? 0;
    widget.commands?.addListener(_onShellCommand);
    _openView();
  }

  void _onDebugControllerChanged() {
    if (!mounted) return;
    _viewportChanges.value++;
    _chromeChanges.value++;
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant CommunicationSessionDataView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.commands, widget.commands)) {
      oldWidget.commands?.removeListener(_onShellCommand);
      _lastSearchTrigger = widget.commands?.searchTrigger ?? 0;
      _lastFontSizeTrigger = widget.commands?.fontSizeTrigger ?? 0;
      _lastClearTrigger = widget.commands?.clearTrigger ?? 0;
      _lastSeekSequenceTrigger = widget.commands?.seekSequenceTrigger ?? 0;
      widget.commands?.addListener(_onShellCommand);
    }
    if (oldWidget.session == session) return;
    _cancelDrag();
    oldWidget.session.removeListener(_refresh);
    _debug.removeListener(_onDebugControllerChanged);
    _debug = DebugSessionController.of(session);
    _debug.addListener(_onDebugControllerChanged);
    _searchController.text = _debug.searchQuery;
    session.addListener(_refresh);
    _debug.bindProtocolLibrary(
      session.protocolLibrary ?? context.read<ProtocolLibrary?>(),
    );
    _openView();
  }

  void _onShellCommand() {
    final commands = widget.commands;
    if (!mounted || commands == null) return;
    if (commands.searchTrigger != _lastSearchTrigger) {
      _lastSearchTrigger = commands.searchTrigger;
      _toggleSearch();
    }
    if (commands.fontSizeTrigger != _lastFontSizeTrigger) {
      _lastFontSizeTrigger = commands.fontSizeTrigger;
      _changeRows(() {});
    }
    if (commands.clearTrigger != _lastClearTrigger) {
      _lastClearTrigger = commands.clearTrigger;
      unawaited(_clear());
    }
    if (commands.seekSequenceTrigger != _lastSeekSequenceTrigger) {
      _lastSeekSequenceTrigger = commands.seekSequenceTrigger;
      if (commands.seekSequenceTarget case final target?) {
        _seekToSequence(target);
      }
    }
  }

  void _prepareScrollForSeek() {
    _scroll.cancelPendingWheel();
    _scroll.nextLayoutOffset = null;
    _wheelRemainder = 0;
    _towardsOlder = null;
    _correcting = false;
    _loading = false;
    _requestHistorySeek();
  }

  void _seekToSequence(int target) {
    if (!mounted) return;
    _cancelDrag();
    _scrollbarPreview.value = null;
    if (_debug.beginSeekToSequence(target)) {
      _prepareScrollForSeek();
    }
  }

  ScrollBehavior _createViewportBehavior() {
    // 鼠标拖动只用于选择。保留滚轮、滚动条、触控及平台自身的滚动物理规则。
    final behavior = ScrollConfiguration.of(context);
    return behavior.copyWith(
      scrollbars: false,
      dragDevices: behavior.dragDevices.difference({PointerDeviceKind.mouse}),
      physics: _SessionSelectionPhysics(
        _rowSelection,
        parent: behavior.getScrollPhysics(context),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewportBehavior = null;
    final active = TickerMode.valuesOf(context).enabled;
    if (_active != active) {
      _active = active;
      if (!active) {
        if (_liveFramePacer.cancelPending(this)) _refreshPending = true;
        if (_chromeTimer != null) _refreshPending = true;
        _chromeTimer?.cancel();
        _chromeTimer = null;
      } else if (_refreshPending) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _active && _refreshPending) _refresh();
        });
      }
    }
    _debug.bindProtocolLibrary(
      session.protocolLibrary ?? context.read<ProtocolLibrary?>(),
    );
  }

  Future<void> _selectFrameProtocol() async {
    final library =
        _debug.protocolLibrary ??
        session.protocolLibrary ??
        context.read<ProtocolLibrary?>();
    final protocols = library?.savedProtocols ?? const <ProtocolDefinition>[];
    if (protocols.isEmpty) {
      if (mounted) {
        showFluentToast(
          context.l10n.commNoSavedParserProtocols,
          kind: FluentToastKind.warning,
        );
      }
      return;
    }
    final picked = await showFluentDialog<ProtocolDefinition>(
      context: context,
      builder: (context) => FluentDialog(
        maxWidth: 380,
        title: Text(context.l10n.commSelectParserProtocolTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final proto in protocols)
                  FluentListItem(
                    onTap: () => Navigator.pop(context, proto),
                    child: Text(proto.name),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          FluentButton(
            label: context.l10n.commonCancel,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    _changeRows(() => _debug.selectFrameProtocol(picked));
    widget.saveDisplay();
    _viewportChanges.value++;
    _chromeChanges.value++;
  }

  ({int sequence, int byteOffset, double offset})? _dragAnchor;

  void _cancelDrag({bool restore = false}) {
    _pendingLocalSeekFraction = null;
    if (!_draggingScrollbar) return;
    final anchor = _dragAnchor;
    _dragAnchor = null;
    _debug.cancelHistoryDrag();
    _historyThumbModel.endDrag();
    _scrollbarPreview.value = null;
    if (!restore || !mounted || _debug.historyChanged) return;
    _prepareScrollForSeek();
    session.historyAnchor = anchor;
    if (anchor != null) _recenter(anchor);
    _viewportChanges.value++;
    _chromeChanges.value++;
  }

  @override
  void dispose() {
    _cancelDrag();
    _debug.clearPendingSeek();
    widget.commands?.removeListener(_onShellCommand);
    _debug.removeListener(_onDebugControllerChanged);
    session.removeListener(_refresh);
    _liveFramePacer.unregister(this);
    _viewportChanges.dispose();
    _chromeTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _selection.dispose();
    _hexSelectionFocus.dispose();
    _selectionFocus.dispose();
    _chromeChanges.dispose();
    _scrollbarPreview.dispose();
    _scrollbarAnchor.dispose();
    _scrollbarDimensions.dispose();
    _gutterText.dispose();
    PaintingBinding.instance.systemFonts.removeListener(_onSystemFontsChanged);
    _visibleTextLayouts.invalidate();
    _scroll.dispose();
    _rowSelection.dispose();
    super.dispose();
  }

  void _scheduleSelectionLayout() {
    if (_selectionLayoutPending || !_rowSelection.value.hasSelection) return;
    _selectionLayoutPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _selectionLayoutPending = false;
      if (mounted) _rowSelection.layoutDidChange();
    });
  }

  void _openView() {
    _chromeTimer?.cancel();
    _chromeTimer = null;
    _chromeIssue = null;
    final plan = _debug.prepareOpenView();
    _resetViewportShell();
    if (plan.shouldRestore && plan.anchor != null) {
      _tailLayout = false;
      _scroll.nextLayoutOffset = null;
      _historySeekLayout = false;
      unawaited(_restore(plan.anchor!));
    } else if (_following) {
      _scrollToTail();
    }
  }

  void _resetViewportShell({bool preserveSelection = false}) {
    _liveFramePacer.cancelPending(this);
    _scroll.nextLayoutOffset = null;
    _scrollbarPreview.value = null;
    _scroll.stopActivity();
    _wheelRemainder = 0;
    if (!preserveSelection) {
      _selection.clear();
      _historyThumbModel.reset();
      _observedAvgRecordHeight = null;
      _lastStableFraction = 1.0;
    }
    if (_following) {
      session.historyAnchor = null;
      _lastStableFraction = 1.0;
    }
    _historySeekLayout = false;
    _center = null;
    _tailSyncScheduled = false;
    _tailLayout = false;
    if (_following && _window.isNotEmpty) {
      _debug.syncProjection(
        hexAsciiStride: _hexAsciiStride,
        liveTail: true,
        sourceRecords: _window,
      );
      _tailLayout = _estimatedOverflow();
    } else {
      _projection.replace(const [], hideReceive: false);
    }
    if (_tailLayout || _window.isEmpty) _scroll.nextLayoutOffset = 0;
    _rowRenderer.resetLiveText();
    _towardsOlder = null;
    _loading = false;
    _correcting = false;
  }

  void _refreshChrome() {
    final issue = (
      session.history.error,
      session.history.truncated,
      session.missedInputPackets,
      session.serialReceiveOverruns,
    );
    final issueChanged = issue != _chromeIssue;
    _chromeIssue = issue;
    if (issueChanged) {
      _chromeTimer?.cancel();
      _chromeTimer = null;
      _chromeChanges.value++;
      return;
    }
    _chromeTimer ??= Timer(const Duration(milliseconds: 100), () {
      _chromeTimer = null;
      if (mounted) _chromeChanges.value++;
    });
  }

  void _refresh() {
    if (!_active) {
      _refreshPending = true;
      return;
    }
    _refreshPending = false;
    _refreshChrome();
    switch (_debug.onSessionEvent(isLoading: _loading)) {
      case DebugSessionEventAction.none:
        return;
      case DebugSessionEventAction.resetWindow:
        setState(_resetViewportShell);
        if (_following) _scrollToTail();
      case DebugSessionEventAction.seededLatest:
        _historySeekLayout = false;
        _viewportChanges.value++;
        if (_following) _scrollToTail();
      case DebugSessionEventAction.refreshLive:
        final latest = session.latestSequence ?? 0;
        final shown = _window.lastOrNull?.sequence ?? 0;
        final pending = latest - shown;
        // 多个视图同时跟随拆行长包时，错开各自的布局工作。
        final dense =
            pending >= _denseLiveBatch ||
            (_followingSplitRows &&
                _liveFramePacer.hasOtherActiveSplitFollower(this));
        _liveFramePacer.requestRefresh(this, dense: dense);
      case DebugSessionEventAction.checkEdges:
        _checkEdges();
    }
  }

  void _refreshLiveWindow() {
    if (!_active) return;
    final needsViewportRebuild = _debug.refreshLiveWindow(
      hexAsciiStride: _hexAsciiStride,
    );
    if (!needsViewportRebuild &&
        (!_following ||
            _debug.paused ||
            _debug.historyChanged ||
            _window.lastOrNull?.sequence == session.latestSequence)) {
      return;
    }
    _historySeekLayout = false;
    _center = null;
    if (needsViewportRebuild) {
      _viewportChanges.value++;
    }
    _scrollToTail();
  }

  void _togglePause() {
    final nowPaused = _debug.togglePause();
    if (!nowPaused && (display.follow || _following)) {
      _returnToLatest();
    }
  }

  void _toggleSearch() {
    final visible = _debug.toggleSearch();
    if (visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _returnToLatest({bool preserveSelection = true, bool follow = true}) {
    if (!preserveSelection) _selectableRegionKey.currentState?.clearSelection();
    _cancelDrag();
    _debug.returnToLatest(follow: follow);
    setState(() => _resetViewportShell(preserveSelection: preserveSelection));
    _scrollToTail(force: true);
  }

  bool _estimatedOverflow() {
    final viewport = _scroll.hasClients && _scroll.position.hasViewportDimension
        ? _scroll.position.viewportDimension
        : null;
    return _debug.estimateViewportOverflow(
      fontSize: display.fontSize,
      hex: display.hex,
      viewportHeight: viewport,
      unmeasuredViewportRows: _unmeasuredViewportRows,
    );
  }

  bool _hasTopGapInTail() {
    final first = _rows.firstOrNull;
    if (first == null) return true;
    final viewport = _viewportKey.currentContext?.findRenderObject();
    final row = _mountedRows[first.id]?.findRenderObject();
    if (viewport is! RenderBox ||
        !viewport.hasSize ||
        row is! RenderBox ||
        !row.attached ||
        !row.hasSize) {
      return false;
    }
    return row.localToGlobal(Offset.zero, ancestor: viewport).dy > 0.5;
  }

  void _syncTailLayout(ScrollMetrics metrics) {
    if (_tailSyncScheduled) return;
    // 历史定位后，窗口放大或行高缩小时，中心行以下可能不再铺满视口。
    final checkGap =
        !_following && _center != null && metrics.extentAfter < 0.5;
    final action = _debug.evaluateTailTransition(
      minScrollExtent: metrics.minScrollExtent,
      maxScrollExtent: metrics.maxScrollExtent,
    );
    if (!checkGap && action == TailLayoutAction.none) return;
    _tailSyncScheduled = true;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tailSyncScheduled = false;
      if (checkGap) {
        if (mounted &&
            generation == _generation &&
            !_following &&
            !_correcting &&
            !_draggingScrollbar &&
            _scrollbarPreview.value == null &&
            _fillBottomGapIfNeeded()) {
          _scheduleAnchorUpdate();
        }
        return;
      }
      if (!mounted ||
          generation != _generation ||
          !_following ||
          !_scroll.hasClients) {
        return;
      }
      final position = _scroll.position;
      if (!position.hasContentDimensions) return;
      if (!_tailLayout) {
        if (position.maxScrollExtent <= 0.5) return;
        if (_projection.length < _unmeasuredViewportRows &&
            position.extentAfter >= 1) {
          _jump(position.maxScrollExtent);
        }
        _anchorLiveTail();
      } else if (position.minScrollExtent == 0 &&
          position.maxScrollExtent == 0 &&
          _hasTopGapInTail()) {
        setState(() {
          _tailLayout = false;
          _center = null;
          _scroll.nextLayoutOffset = 0;
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _anchorLiveTail() {
    setState(() {
      _tailLayout = true;
      _center = null;
      _scroll.nextLayoutOffset = 0;
    });
  }

  void _scrollToTail({bool force = false}) {
    if (_tailLayout && !force) return;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          generation == _generation &&
          _scroll.hasClients &&
          _following) {
        final position = _scroll.position;
        if (position.hasContentDimensions) {
          if (!_tailLayout &&
              _following &&
              _projection.length >= _unmeasuredViewportRows &&
              position.maxScrollExtent > 0.5) {
            // 先改变视口锚点，避免按估算长度跳转时布局大量中间行。
            _anchorLiveTail();
          } else {
            _jump(position.maxScrollExtent);
            _syncTailLayout(position);
          }
        }
      }
    });
  }

  void _jump(double offset) {
    final position = _scroll.position;
    _correcting = true;
    try {
      position.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    } finally {
      _correcting = false;
    }
  }

  ({int sequence, int byteOffset, double offset})? _visibleAnchor({
    double scrollDelta = 0,
  }) {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return null;
    // 行按记录序号与字节偏移排列，第一个可见行就是锚点。
    ({int sequence, int byteOffset, double offset})? best;
    for (final entry in _mountedRows.entries) {
      final key = entry.key;
      if (best != null &&
          (key.$1 > best.sequence ||
              (key.$1 == best.sequence && key.$2 >= best.byteOffset))) {
        continue;
      }
      final row = entry.value.findRenderObject();
      if (row is! RenderBox || !row.attached || !row.hasSize) continue;
      final top =
          row.localToGlobal(Offset.zero, ancestor: viewport).dy - scrollDelta;
      if (top >= viewport.size.height - 1e-6 || top + row.size.height <= 1e-6) {
        continue;
      }
      final anchor = (sequence: key.$1, byteOffset: key.$2, offset: top);
      // 已布局行覆盖视口顶边时可直接确定锚点。跨出缓存的位移等新行布局。
      if (top <= 1e-6) return anchor;
      if (scrollDelta == 0) best = anchor;
    }
    return best;
  }

  void _rememberAnchor() {
    if (_following) return;
    if (_visibleAnchor() case final anchor?) {
      session.historyAnchor = anchor;
      // 窗口包含全部记录时滑块按像素定位，序号变化无需额外请求一帧。
      if (_scrollbarDimensions.value?.pixels == null) {
        _scrollbarAnchor.value = anchor.sequence;
      }
    }
  }

  void _scheduleAnchorUpdate() {
    final generation = _generation;
    if (_following || _pendingAnchorGeneration == generation) return;
    _pendingAnchorGeneration = generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pendingAnchorGeneration != generation) return;
      _pendingAnchorGeneration = null;
      if (mounted && generation == _generation && !_correcting) {
        _rememberAnchor();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// 当非跟底重定中心落在窗口末尾附近且下方不足一屏、而上方仍有历史行时，
  /// 向上回拉视口以消除底部大片空白。
  bool _fillBottomGapIfNeeded() {
    if (_tailLayout || !_scroll.hasClients) return false;
    final position = _scroll.position;
    if (!position.hasContentDimensions ||
        !position.hasViewportDimension ||
        position.minScrollExtent >= -0.5 ||
        position.extentAfter >= 0.5 ||
        position.pixels <= position.minScrollExtent + 0.5) {
      return false;
    }
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return false;
    double? maxBottom;
    for (final ctx in _mountedRows.values) {
      final row = ctx.findRenderObject();
      if (row is! RenderBox || !row.attached || !row.hasSize) continue;
      final bottom =
          row.localToGlobal(Offset.zero, ancestor: viewport).dy +
          row.size.height;
      if (maxBottom == null || bottom > maxBottom) {
        maxBottom = bottom;
      }
    }
    if (maxBottom == null) return false;
    final gap = viewport.size.height - maxBottom;
    if (gap <= 1) return false;
    if (position.extentBefore >= gap) {
      // 只改变当前页的布局锚点，保留浏览状态，避免滚轮再次滚入空白。
      _anchorLiveTail();
    } else {
      _jump(position.minScrollExtent);
    }
    return true;
  }

  void _recenter(
    ({int sequence, int byteOffset, double offset}) anchor, {
    bool preserveScroll = false,
  }) {
    if (preserveScroll) {
      _scroll.rebasePage(-anchor.offset);
    } else {
      _scroll.cancelPendingWheel();
      _scroll.nextLayoutOffset = -anchor.offset;
    }
    _fixedHeightWindow = null;
    _tailLayout = false;
    _center = (anchor.sequence, anchor.byteOffset);
    final generation = _generation;
    final token = ++_correctingToken;
    _correcting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (token == _correctingToken) {
        _correcting = false;
      }
      if (generation != _generation) return;
      if (_scroll.hasClients) {
        final position = _scroll.position;
        if (_scroll.nextLayoutOffset != null || position.outOfRange) {
          _scroll.nextLayoutOffset = null;
          _jump(-anchor.offset);
          // 回退到像素跳转后在下一帧复检底部空缺与空白兜底，避免窗口缩放/收缩后空白。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || generation != _generation || !_scroll.hasClients) {
              return;
            }
            if (_fillBottomGapIfNeeded()) {
              _scheduleAnchorUpdate();
            } else if (_visibleAnchor() == null && _rows.length > 0) {
              _jump(0);
              _scheduleAnchorUpdate();
            } else {
              _rememberAnchor();
            }
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        } else if (_fillBottomGapIfNeeded()) {
          _scheduleAnchorUpdate();
        } else if (_visibleAnchor() == null && _rows.length > 0) {
          // 视口内无任何可见行时自动兜底回拉，避免空白。
          _jump(0);
          _scheduleAnchorUpdate();
        } else {
          // 本帧已应用中心与偏移，直接记录已布局后的可见锚点。
          _rememberAnchor();
        }
      }
      _checkEdges();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _restore(
    ({int sequence, int byteOffset, double offset}) anchor,
  ) async {
    final generation = _generation;
    _loading = true;
    try {
      final outcome = await _debug.restoreHistoryAnchor(anchor.sequence);
      if (!mounted || !_debug.isCurrentWindow(generation) || outcome == null) {
        return;
      }
      setState(() {
        _historySeekLayout = false;
        if (outcome.anchorFound) {
          _recenter(anchor);
        } else if (outcome.fallbackSequence case final fallbackSeq?) {
          if (outcome.expired && mounted) {
      showFluentToast(context.l10n.commHistoryRotatedToast);
    }
          _recenter((sequence: fallbackSeq, byteOffset: 0, offset: 0));
        }
      });
    } catch (error) {
      if (mounted && _debug.isCurrentWindow(generation)) {
        _reportReadError(error);
      }
    } finally {
      if (mounted && generation == _generation) _loading = false;
    }
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0 || _correcting || _debug.historyChanged) {
      return false;
    }
    final delta = switch (event) {
      ScrollUpdateNotification(:final scrollDelta) => scrollDelta,
      OverscrollNotification(:final overscroll) => overscroll,
      _ => null,
    };
    if (delta != null && delta != 0) _scrollDirection(delta);
    if (event is ScrollEndNotification) {
      _tryScheduleReturnToLatest(extentAfter: event.metrics.extentAfter);
    }
    return false;
  }

  bool _tryScheduleReturnToLatest({
    required double extentAfter,
    bool dragEnded = false,
  }) {
    if (_draggingScrollbar || _scrollbarPreview.value != null) return false;
    switch (_debug.tailAction(
      extentAfter: extentAfter,
      towardsLatest: _towardsOlder == false,
      dragEnded: dragEnded,
    )) {
      case DebugTailAction.none:
        return false;
      case DebugTailAction.checkEdges:
        _checkEdges();
        return true;
      case DebugTailAction.follow:
        if (dragEnded) _towardsOlder = false;
        final controller = _debug;
        final generation = _generation;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              controller != _debug ||
              _draggingScrollbar ||
              _scrollbarPreview.value != null ||
              _towardsOlder != false ||
              !_scroll.hasClients ||
              !_scroll.position.hasContentDimensions ||
              _scroll.position.extentAfter >= 1) {
            return;
          }
          switch (_debug.recheckTail(generation)) {
            case DebugTailAction.none:
              return;
            case DebugTailAction.follow:
              _returnToLatest();
            case DebugTailAction.checkEdges:
              // 帧间收到新数据时先补齐记录。
              _checkEdges();
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
        return true;
    }
  }

  bool get _canScrollOlder {
    final hasScrollableContent =
        _scroll.hasClients &&
        _scroll.position.hasContentDimensions &&
        _scroll.position.maxScrollExtent >
            _scroll.position.minScrollExtent + 0.5;
    final first = _historyRange?.first;
    final hasOlderHistory =
        first != null && _window.isNotEmpty && first < _window.first.sequence;
    return hasScrollableContent || hasOlderHistory;
  }

  void _scrollDirection(double delta) {
    if (_correcting || _debug.historyChanged) return;
    _discardOppositeWheel(delta);
    if (delta < 0 && !_canScrollOlder) return;
    _towardsOlder = delta < 0;
    if (delta < 0 && _following) {
      _debug.enterBrowseMode();
      // 离开跟底瞬间同步捕获当前视口真实锚点，消除等待 postFrameCallback 期间
      // historyAnchor 为空或残留旧序号导致滚动条滑块向上闪跳一帧再弹回的异常。
      if (_visibleAnchor() case final anchor?) {
        session.historyAnchor = anchor;
        _scrollbarAnchor.value = anchor.sequence;
      } else if (_window.lastOrNull case final tail?) {
        session.historyAnchor = (
          sequence: tail.sequence,
          byteOffset: 0,
          offset: 0,
        );
        _scrollbarAnchor.value = tail.sequence;
      }
      // 滚动通知在布局后发出，工具栏在下一帧更新。
      final generation = _generation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _generation) setState(() {});
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    // 一帧内合并滚动事件，并在新行完成布局后再读取锚点。
    _scheduleAnchorUpdate();
    _checkEdges();
  }

  void _scrollAtEdge(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isShiftPressed ||
        _draggingScrollbar ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    if (_scrollbarPreview.value != null) {
      _debug.discardSeek();
      _scrollbarPreview.value = null;
      _prepareScrollForSeek();
    }
    _discardOppositeWheel(delta);
    if (delta < 0 && !_canScrollOlder) return;
    final position = _scroll.position as _HistoryScrollPosition;
    final target = position.projectedWheelOffset + delta;
    final excess =
        target -
        target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (excess != 0) {
      // 原生滚动只消费本窗口内的距离，补页后继续执行剩余的滚轮位移。
      _wheelRemainder += excess;
      _scrollDirection(delta);
      // 已经贴底时滚轮没有位移，Flutter 不会发出滚动结束通知。
      if (delta > 0 && !_correcting && position.extentAfter == 0) {
        _tryScheduleReturnToLatest(extentAfter: position.extentAfter);
      }
    }
  }

  void _discardOppositeWheel(double delta) {
    if (_wheelRemainder * delta < 0) _wheelRemainder = 0;
  }

  void _continueWheelScroll() {
    if (_wheelRemainder == 0 || !_scroll.hasClients) return;
    final position = _scroll.position;
    final previous = position.pixels;
    _jump(previous + _wheelRemainder);
    _wheelRemainder -= position.pixels - previous;
    if (_wheelRemainder.abs() < 1) _wheelRemainder = 0;
  }

  ({int first, int last})? get _historyRange => _debug.windowRange;

  void _seekFraction(double value) {
    final current = _historyRange;
    if (current == null) return;
    final fraction = value.clamp(0.0, 1.0);
    final position = _scroll.hasClients ? _scroll.position : null;
    final action = _debug.beginSeekToFraction(
      fraction,
      first: current.first,
      last: current.last,
      local: position != null && position.hasContentDimensions && _debug.coversHistory(current),
    );
    // 拖动期间滑块只读预览值，避免变高行的估算高度反向拉动滑块。
    if (_draggingScrollbar) _scrollbarPreview.value = fraction;
    switch (action) {
      case DebugSeekAction.none:
      case DebugSeekAction.preview:
        return;
      case DebugSeekAction.follow:
        _returnToLatest();
      case DebugSeekAction.move:
        if (_draggingScrollbar) {
          _scheduleLocalSeek(fraction);
        } else {
          _scrollbarPreview.value = null;
          _prepareScrollForSeek();
          _applyLocalSeek(fraction);
          _chromeChanges.value++;
        }
      case DebugSeekAction.seek:
        _scrollbarPreview.value = fraction;
        _prepareScrollForSeek();
    }
  }

  void _requestHistorySeek() {
    if (!mounted || _debug.isSeeking || _debug.seekTarget == null) return;
    if (!_draggingScrollbar) {
      unawaited(_seekHistory());
      return;
    }
    if (_seekScheduled) return;
    _seekScheduled = true;
    // 帧开始时只处理最后一个拖动目标，已在内存中的记录可在本帧布局。
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _seekScheduled = false;
      if (mounted && !_debug.isSeeking && _debug.seekTarget != null) {
        unawaited(_seekHistory());
      }
    });
  }

  bool _jumpToMountedHistoryRow(int sequence) {
    if (!_scroll.hasClients ||
        (_debug.skippedReceive && !display.hideReceive)) {
      return false;
    }
    final position = _scroll.position;
    if (!position.hasContentDimensions) return false;
    final id = (sequence, 0);
    var rowId = id;
    var rowDistance = 0;
    if (!_mountedRows.containsKey(id) &&
        display.hex &&
        !display.wrap &&
        identical(_fixedHeightWindow, _window)) {
      final rows = _rows;
      final index = rows.indexOf(id);
      // 等高列表可以直接跳过尚未挂载的行。
      final reference = _mountedRows.keys.firstOrNull;
      final referenceIndex = reference == null ? null : rows.indexOf(reference);
      if (index != null && reference != null && referenceIndex != null) {
        rowId = reference;
        rowDistance = index - referenceIndex;
      }
    }
    final row = _mountedRows[rowId]?.findRenderObject();
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (row is! RenderBox ||
        !row.attached ||
        !row.hasSize ||
        viewport is! RenderBox) {
      return false;
    }
    final leadingEdge = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final target =
        position.pixels + leadingEdge + rowDistance * row.size.height;
    // 超出已知滚动范围时，让常规分页提供目标之后的记录。
    if (!target.isFinite ||
        target < position.minScrollExtent ||
        target > position.maxScrollExtent) {
      return false;
    }
    _jump(target);
    _chromeChanges.value++;
    _scheduleAnchorUpdate();
    return true;
  }

  bool _jumpToResidentHistoryRow(int sequence) {
    if ((_debug.skippedReceive && !display.hideReceive) ||
        sequence < (_historyRange?.first ?? sequence) ||
        !_scroll.hasClients ||
        !_scroll.position.hasViewportDimension) {
      return false;
    }
    final rows = _rows;
    // 拆行报文按常规读页预算组织首屏。
    if (rows.hasSplitRecords) return false;
    final index = rows.indexOf((sequence, 0));
    if (index == null || index == 0) return false;
    // 目标后不足一屏时仍按普通路径定位和补页。
    final visible = _estimatedVisibleRows(_scroll.position.viewportDimension);
    if (rows.length - index < visible &&
        _window.last.sequence != session.latestSequence) {
      return false;
    }
    _towardsOlder = false;
    _recenter((sequence: sequence, byteOffset: 0, offset: 0));
    _viewportChanges.value++;
    _chromeChanges.value++;
    return true;
  }

  Future<void> _seekHistory() async {
    await _debug.runSeekLoop(
      tryJumpInMemory: (target, generation) =>
          mounted &&
          (_jumpToMountedHistoryRow(target) ||
              _jumpToResidentHistoryRow(target)),
      onSeekPageLoaded: (landing) {
        if (!mounted) return;
        _historySeekLayout = true;
        // 首屏落位后按可见距离补齐后续记录。
        if (landing.fromDisk) _towardsOlder = false;
        _recenter((sequence: landing.sequence, byteOffset: 0, offset: 0));
        _viewportChanges.value++;
        _chromeChanges.value++;
      },
      onSeekStepFinished: (generation, landed) {
        if (!mounted || generation != _generation) return;
        if (landed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && generation == _generation && !_draggingScrollbar) {
              _scrollbarPreview.value = null;
              _checkEdges();
            }
          });
        } else if (!_draggingScrollbar) {
          _scrollbarPreview.value = null;
        }
      },
      onSeekError: (error, generation) {
        if (!mounted) return;
        _scrollbarPreview.value = null;
        _reportReadError(error);
      },
      shouldStop: () => !mounted || _draggingScrollbar,
    );
    _requestHistorySeek();
  }

  bool get _draggingScrollbar => _debug.draggingHistory;
  bool _hoveringScrollbar = false;
  final StableScrollbarThumbModel _historyThumbModel =
      StableScrollbarThumbModel();
  double? _observedAvgRecordHeight;
  double _lastStableFraction = 1.0;
  double? _pendingLocalSeekFraction;
  bool _localSeekScheduled = false;

  void _applyLocalSeek(double value) {
    final currentPosition = _scroll.hasClients ? _scroll.position : null;
    if (currentPosition == null || !currentPosition.hasContentDimensions) {
      return;
    }
    _wheelRemainder = 0;
    final min = currentPosition.minScrollExtent;
    final extent = currentPosition.maxScrollExtent - min;
    if (extent > 0) {
      currentPosition.jumpTo((min + extent * value).clamp(min, min + extent));
    }
  }

  void _scheduleLocalSeek(double value) {
    _pendingLocalSeekFraction = value;
    if (_localSeekScheduled) return;
    _localSeekScheduled = true;
    // 高刷鼠标拖拽时按帧合并 jumpTo，每帧至多一次 SliverList 重排，彻底消除卡顿。
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _localSeekScheduled = false;
      final pending = _pendingLocalSeekFraction;
      _pendingLocalSeekFraction = null;
      if (mounted && pending != null) {
        _applyLocalSeek(pending);
      }
    });
  }

  void _endHistoryDrag() {
    if (!_draggingScrollbar) return;
    _dragAnchor = null;
    final endedAtTail = _scrollbarPreview.value == 1;
    final pendingLocal = _pendingLocalSeekFraction;
    _pendingLocalSeekFraction = null;
    if (pendingLocal != null) {
      _applyLocalSeek(pendingLocal);
    }
    final action = _debug.endHistoryDrag(atTail: endedAtTail);
    _historyThumbModel.endDrag();
    _chromeChanges.value++;
    if (action == DebugTailAction.follow) {
      _scrollbarPreview.value = null;
      _returnToLatest();
      return;
    }
    _requestHistorySeek();
    if (_scrollbarPreview.value == 1 || !_debug.isSeeking) {
      _scrollbarPreview.value = null;
      if (!_correcting &&
          _scroll.nextLayoutOffset == null &&
          _scroll.hasClients &&
          _scroll.position.hasContentDimensions &&
          _tryScheduleReturnToLatest(
            extentAfter: _scroll.position.extentAfter,
            dragEnded: true,
          )) {
        return;
      }
      _checkEdges();
    }
  }

  Future<void> _preloadOldestHistory() async {
    if (!mounted || !_following) return;
    await _debug.preloadOldest();
  }

  void _trackScrollbarPosition() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.hasViewportDimension && position.hasContentDimensions) {
      _updateScrollbarDimensions(position);
      if (!_following &&
          !_correcting &&
          _scrollbarPreview.value == null &&
          _scrollbarDimensions.value?.pixels == null &&
          position is _HistoryScrollPosition &&
          position.layoutDelta != 0) {
        // 在正文绘制前同步滑块。真正的历史锚点仍在布局后读取和保存。
        final anchor = _visibleAnchor(scrollDelta: position.layoutDelta);
        _scrollbarAnchor.value =
            anchor?.sequence ?? session.historyAnchor?.sequence;
      }
    }
  }

  void _updateScrollbarDimensions(ScrollMetrics metrics) {
    final range = _historyRange;
    final local = range != null && _debug.coversHistory(range);
    // 全历史模式只关心可见记录和首尾边界，完整窗口才使用像素偏移。
    _scrollbarDimensions.value = (
      viewport: metrics.viewportDimension,
      first: local ? metrics.minScrollExtent : null,
      last: local ? metrics.maxScrollExtent : null,
      pixels: local ? metrics.pixels : null,
      atBeginning:
          !local &&
          range != null &&
          metrics.extentBefore < 1 &&
          (_window.firstOrNull?.sequence ?? range.last) <= range.first,
      atTail:
          !local &&
          range != null &&
          metrics.extentAfter < 1 &&
          (_window.lastOrNull?.sequence ?? 0) >= range.last,
    );
  }

  double _estimatedVisibleRows(double viewport) {
    final fallbackHeight = display.fontSize * 1.4 + 2;
    final rowHeight = _observedAvgRecordHeight ?? fallbackHeight;
    return math.max(1.0, viewport / math.max(fallbackHeight * 0.5, rowHeight));
  }

  Widget _historyScrollbar(
    FluentDesignTokens tokens,
    TerminalColorScheme scheme,
  ) => ListenableBuilder(
    listenable: Listenable.merge([
      _chromeChanges,
      _scrollbarPreview,
      _scrollbarAnchor,
      _scrollbarDimensions,
    ]),
    builder: (context, _) {
      final range = _historyRange;
      if (range == null) {
        return const SizedBox.shrink();
      }
      final position = _scroll.hasClients ? _scroll.position : null;
      final viewport = position?.hasViewportDimension == true
          ? position!.viewportDimension
          : 0.0;
      final total = range.last - range.first + 1;
      final local =
          position?.hasContentDimensions == true && _debug.coversHistory(range);
      final extent = local
          ? position!.maxScrollExtent - position.minScrollExtent
          : 0.0;
      if (local && extent <= 0) return const SizedBox.shrink();
      final visible = _estimatedVisibleRows(viewport);
      final atTail =
          position?.hasContentDimensions == true &&
          position!.extentAfter < 1 &&
          (_window.lastOrNull?.sequence ?? 0) >= range.last;
      final atBeginning =
          position?.hasContentDimensions == true &&
          position!.extentBefore < 1 &&
          (_window.firstOrNull?.sequence ?? range.last) <= range.first;
      final moving =
          position is _HistoryScrollPosition && position.layoutDelta != 0;
      final sequence = atBeginning
          ? range.first
          : (moving ? _scrollbarAnchor.value : null) ??
                session.historyAnchor?.sequence ??
                _window.lastOrNull?.sequence ??
                range.last;
      final scrollableRecords = math.max(1.0, total - visible);
      final double fraction;
      if (_scrollbarPreview.value case final preview?) {
        fraction = preview;
      } else if (_following) {
        // 跟底模式下无论 local 为 true 还是 false，恒锁定在 1.0，
        // 避免持续收包新行插入尚未追底的瞬态帧把滑块向上闪拉一格。
        fraction = 1.0;
      } else if (_correcting) {
        // _recenter 切换 anchor: 1 -> 0 过渡帧期间冻结坐标，不读瞬态像素。
        fraction = _lastStableFraction;
      } else if (local) {
        fraction = ((position!.pixels - position.minScrollExtent) / extent)
            .clamp(0.0, 1.0);
      } else if (atTail || total <= 1) {
        fraction = 1.0;
      } else if (atBeginning) {
        fraction = 0.0;
      } else {
        // sequence 为视口顶部序号，最底部时约等于 range.last - visible + 1，
        // 分母使用 total - visible 消除滚离底部 1 像素就跳空一整屏的断层。
        fraction = ((sequence - range.first) / scrollableRecords).clamp(
          0.0,
          1.0,
        );
      }
      _lastStableFraction = fraction;
      return LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          if (local && _window.isNotEmpty && viewport > 0) {
            final sampleAvg = (viewport + extent) / _window.length;
            if (sampleAvg.isFinite && sampleAvg > 0) {
              _observedAvgRecordHeight = _observedAvgRecordHeight == null
                  ? sampleAvg
                  : (_observedAvgRecordHeight! * 0.8 + sampleAvg * 0.2);
            }
          }
          final ratio = local
              ? viewport / (viewport + extent)
              : visible / total;
          final thumb = _historyThumbModel.resolveThumbLength(
            trackLength: height,
            rawRatio: ratio,
          );
          final travel = (height - thumb).clamp(0.0, height);
          final top = travel * fraction;
          void seek(double y) {
            if (travel > 0) {
              _seekFraction((y - _dragOffset) / travel);
            }
          }

          return Semantics(
            container: true,
            label: context.l10n.commHistoryScrollbarSemantics,
            value: '${(fraction * 100).round()}%',
            increasedValue: travel > 0
                ? '${math.min(100, (fraction * 100).round() + 10)}%'
                : null,
            decreasedValue: travel > 0
                ? '${math.max(0, (fraction * 100).round() - 10)}%'
                : null,
            onIncrease: travel > 0
                ? () => _seekFraction(fraction + 0.1)
                : null,
            onDecrease: travel > 0
                ? () => _seekFraction(fraction - 0.1)
                : null,
            child: MouseRegion(
              cursor: travel > 0 ? SystemMouseCursors.click : MouseCursor.defer,
              onEnter: (_) {
                if (!_hoveringScrollbar) {
                  _hoveringScrollbar = true;
                  _chromeChanges.value++;
                }
                if (travel > 0 && !local) {
                  unawaited(_preloadOldestHistory());
                }
              },
              onExit: (_) {
                if (_hoveringScrollbar) {
                  _hoveringScrollbar = false;
                  _chromeChanges.value++;
                }
              },
              child: GestureDetector(
                key: ValueKey('session-history-scrollbar-${session.id}'),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: (event) {
                  _dragOffset = thumb / 2;
                  seek(event.localPosition.dy);
                },
                onVerticalDragStart: (event) {
                  _dragAnchor = _visibleAnchor() ?? session.historyAnchor;
                  _debug.beginHistoryDrag();
                  _prepareScrollForSeek();
                  _historyThumbModel.beginDrag(fallbackThumbLength: thumb);
                  _scrollbarPreview.value = fraction;
                  _chromeChanges.value++;
                  final y = event.localPosition.dy;
                  final onThumb = y >= top && y <= top + thumb;
                  _dragOffset = onThumb ? y - top : thumb / 2;
                  if (!onThumb) {
                    seek(y);
                  }
                },
                onVerticalDragUpdate: (event) => seek(event.localPosition.dy),
                onVerticalDragEnd: (_) => _endHistoryDrag(),
                onVerticalDragCancel: () => _cancelDrag(restore: true),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        color: (_hoveringScrollbar || _draggingScrollbar)
                            ? (scheme.scrollbarTrack ?? tokens.bgControl)
                            : (scheme.scrollbarTrack ?? tokens.bgControl)
                                  .withValues(alpha: 0.45),
                      ),
                    ),
                    // 位置与高度使用普通 Positioned 保持拖拽和滚轮 1:1 零延迟跟手；
                    // 长度平滑由 _historyThumbModel 在数学层完成，样式过渡仅作用于粗细与配色。
                    Positioned(
                      top: top,
                      height: thumb,
                      left: 0,
                      right: 0,
                      child: AnimatedPadding(
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.symmetric(
                          horizontal: (_hoveringScrollbar || _draggingScrollbar)
                              ? 2.0
                              : 3.5,
                        ),
                        child: AnimatedContainer(
                          key: ValueKey('session-history-thumb-${session.id}'),
                          duration: const Duration(milliseconds: 140),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: (_hoveringScrollbar || _draggingScrollbar)
                                ? (scheme.scrollbarThumb ??
                                          tokens.textSecondary)
                                      .withValues(alpha: 0.78)
                                : (scheme.scrollbarThumb ??
                                      tokens.textSecondary.withValues(
                                        alpha: 0.45,
                                      )),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  void _checkEdges() {
    if (_following ||
        _scrollbarPreview.value != null ||
        _loading ||
        _correcting ||
        _towardsOlder == null ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final position = _scroll.position;
    final older = _towardsOlder!;
    final distance = older ? position.extentBefore : position.extentAfter;
    if (distance < math.max(480, position.viewportDimension * 3)) {
      unawaited(_loadPage(older: older));
    }
  }

  Future<void> _loadPage({required bool older}) async {
    final generation = _generation;
    bool stillBrowsing() =>
        mounted &&
        _debug.isCurrentWindow(generation) &&
        _scrollbarPreview.value == null &&
        !_draggingScrollbar &&
        !_following &&
        _towardsOlder == older;
    _loading = true;
    var advanced = false;
    try {
      ({int sequence, int byteOffset, double offset})? anchor;
      final outcome = await _debug.loadAdjacentPage(
        older: older,
        visibleAnchorSequence: () {
          anchor = _visibleAnchor();
          if (_rows.firstOrNull case final row?
              when !_tailLayout && _center == null) {
            _center = (row.record.sequence, row.start);
          }
          return anchor?.sequence;
        },
        stillBrowsing: stillBrowsing,
      );
      if (!stillBrowsing()) return;
      if (outcome == null) {
        _wheelRemainder = 0;
        return;
      }
      if (outcome.atOldest) {
        if (_rows.firstOrNull case final row? when _wheelRemainder < 0) {
          // 到达已确认的历史起点，以首行为中心兑现剩余滚轮位移。
          _wheelRemainder = 0;
          _recenter((sequence: row.id.$1, byteOffset: row.id.$2, offset: 0));
          _viewportChanges.value++;
        }
        return;
      }
      if (outcome.expired && mounted) {
      showFluentToast(context.l10n.commHistoryRotatedToast);
    }
      final center = _center;
      final tailMoved =
          _tailLayout && _window.last.sequence != outcome.previousLast;
      if (tailMoved ||
          (center != null && !_debug.containsSequence(center.$1))) {
        final capturedAnchor = anchor;
        if (capturedAnchor != null &&
            _debug.containsSequence(capturedAnchor.sequence)) {
          _recenter(capturedAnchor, preserveScroll: true);
        } else {
          final wasTail = _tailLayout;
          _tailLayout = false;
          _center = null;
          if (wasTail ||
              older ||
              (_scroll.hasClients && _scroll.position.pixels < 0)) {
            _scroll.nextLayoutOffset = 0;
          }
        }
      }
      advanced = outcome.advanced;
      // 补页只更新数据区、历史范围和状态栏。
      _viewportChanges.value++;
      _chromeChanges.value++;
    } catch (error) {
      if (mounted && _debug.isCurrentWindow(generation)) {
        _reportReadError(error);
      }
    } finally {
      if (mounted && generation == _generation) {
        _loading = false;
        // 反向滚动后保留已读取的缓存，把窗口更新交给当前方向。
        if (_towardsOlder != older) _checkEdges();
      }
    }
    if (advanced) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (stillBrowsing()) {
          _continueWheelScroll();
          _scheduleAnchorUpdate();
          _checkEdges();
          if (!older &&
              _scroll.hasClients &&
              _scroll.position.hasContentDimensions) {
            _tryScheduleReturnToLatest(
              extentAfter: _scroll.position.extentAfter,
            );
          }
        }
      });
    } else if (!older &&
        mounted &&
        generation == _generation &&
        _scroll.hasClients &&
        _scroll.position.hasContentDimensions) {
      _tryScheduleReturnToLatest(extentAfter: _scroll.position.extentAfter);
    }
  }

  void _reportReadError(Object error) {
    showFluentToast(
      context.l10n.commReadHistoryFailed(error.toString()),
      kind: FluentToastKind.error,
    );
  }

  void _changeRows(VoidCallback change) {
    final anchor = _following ? null : _visibleAnchor();
    // 字号、换行和视窗尺寸只影响布局。改变字符含义时旧偏移不再适用。
    final format = (
      display.hex,
      display.hexAscii,
      display.encoding,
      display.framing,
    );
    setState(() {
      change();
      if (format !=
          (display.hex, display.hexAscii, display.encoding, display.framing)) {
        _selectableRegionKey.currentState?.clearSelection();
        _selection.clear();
      }
      if (anchor != null) {
        final rows = _rows;
        final index = rows.lowerBound((anchor.sequence, anchor.byteOffset));
        final row = index == rows.length ? rows.lastOrNull : rows[index];
        if (row != null) {
          _recenter((
            sequence: row.record.sequence,
            byteOffset: row.start,
            offset: anchor.offset,
          ));
        }
      }
    });
    if (_following) _scrollToTail();
  }

  void _toggleReceiveVisibility() {
    final reveal = display.hideReceive;
    final refill = reveal && _debug.skippedReceive && !_following;
    final anchor = refill
        ? _visibleAnchor() ??
              session.historyAnchor ??
              (sequence: _window.first.sequence, byteOffset: 0, offset: 0.0)
        : null;
    _debug.invalidateHistoryReads();
    _scroll.nextLayoutOffset = null;
    _scroll.cancelPendingWheel();
    _debug.clearPendingSeek();
    _scrollbarPreview.value = null;
    _loading = false;
    _correcting = false;
    _wheelRemainder = 0;
    if (anchor == null) {
      _changeRows(() => display.hideReceive = !reveal);
    } else {
      setState(() => display.hideReceive = false);
      unawaited(_restore(anchor));
    }
  }

  void _zoom(double change) {
    final handler = widget.onZoomDelta;
    if (handler != null) {
      handler(change);
      return;
    }
    _changeRows(
      () => display.fontSize = (display.fontSize + change).clamp(8, 32),
    );
    widget.saveDisplay();
  }

  void _zoomWithWheel(PointerSignalEvent event) {
    if (event is PointerScrollEvent &&
        HardwareKeyboard.instance.isControlPressed) {
      // 在最内层抢先注册信号解析器，避免 Scrollable 抢占触发滚动或外层重复缩放。
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoom(event.scrollDelta.dy > 0 ? -1 : 1),
      );
    }
  }

  void _forwardVerticalWheel(double dy) {
    if (!mounted ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    (_scroll.position as _HistoryScrollPosition).pointerScroll(dy);
  }

  void _handleScrollbarPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final mods = HardwareKeyboard.instance;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    if (mods.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoom(dy > 0 ? -1 : 1),
      );
      return;
    }
    if (mods.isShiftPressed) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _forwardVerticalWheel(dy),
    );
  }

  Future<void> _clear() async {
    try {
      final owner = session;
      await owner.clear();
      if (mounted && session == owner) {
        _returnToLatest(preserveSelection: false, follow: display.follow);
      }
    } catch (error) {
      if (mounted) {
        showFluentToast(
        context.l10n.commClearHistoryFailed(error.toString()),
        kind: FluentToastKind.error,
      );
      }
    }
  }

  void _toggleDisplay(DebugDisplayToggle option) {
    switch (option) {
      case DebugDisplayToggle.wrap:
        _changeRows(() => display.wrap = !display.wrap);
      case DebugDisplayToggle.hideReceive:
        _toggleReceiveVisibility();
      case DebugDisplayToggle.follow:
        display.follow = !display.follow;
        if (display.follow) {
          _returnToLatest();
        } else {
          _debug.enterBrowseMode();
          _rememberAnchor();
        }
    }
    setState(() {});
    widget.saveDisplay();
  }

  void _handleViewportPointerDown(PointerDownEvent event) {
    if (event.buttons == kPrimaryMouseButton) _rowSelection.beginDrag(event);
    if ((event.buttons & kSecondaryMouseButton) != 0) {
      // 菜单取得焦点或 SelectableRegion 响应右键前，先快照当前选区文本。
      _selection.captureMenu(hexAscii: display.hexAscii);
    }
    menuPointerDown(event);
  }

  KeyEventResult _handleTextSelectionKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _selection.marks.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _selectableRegionKey.currentState?.clearSelection();
      _selection.marks.clear();
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyC) {
      unawaited(Clipboard.setData(ClipboardData(text: _selection.marks.text)));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _finishViewportPointer(PointerEvent event) {
    _rowSelection.endDrag();
    // Windows 上需要在菜单获得焦点前清除系统选区工具栏。
    finishMenuPointer(event, beforeOpen: ContextMenuController.removeAny);
  }

  void _applyTimeoutFraming(int gapMs) {
    final clamped = gapMs.clamp(
      SessionDisplay.minFrameGapMs,
      SessionDisplay.maxFrameGapMs,
    );
    if (display.framing == SessionFramingMode.timeout &&
        display.frameGapMs == clamped) {
      return;
    }
    _changeRows(() {
      display.framing = SessionFramingMode.timeout;
      display.frameGapMs = clamped;
    });
    widget.saveDisplay();
    _viewportChanges.value++;
    _chromeChanges.value++;
  }

  String? _updateFrameGapInline(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null ||
        parsed < SessionDisplay.minFrameGapMs ||
        parsed > SessionDisplay.maxFrameGapMs) {
      return context.l10n.commFrameGapRangeError(
        SessionDisplay.minFrameGapMs,
        SessionDisplay.maxFrameGapMs,
      );
    }
    _applyTimeoutFraming(parsed);
    return null;
  }

  List<FluentMenuEntry<void>> _dataActions() {
    final hex = _selection.menuHex;
    final text = _selection.menuText;
    return buildDebugSessionMenu(
      l10n: context.l10n,
      session: session,
      debug: _debug,
      copy: hex != null
          ? () => unawaited(_copyHexByteSelection(hex))
          : text.isEmpty
          ? null
          : () => unawaited(Clipboard.setData(ClipboardData(text: text))),
      frameProtocolName: _debug.activeFrameProtocol?.name,
      showClearShortcut: widget.commands != null,
      toggleSearch: _toggleSearch,
      togglePause: _togglePause,
      toggleDisplay: _toggleDisplay,
      updateDisplay: (change) {
        _changeRows(change);
        widget.saveDisplay();
        _viewportChanges.value++;
        _chromeChanges.value++;
      },
      updateGutter: _changeGutter,
      zoom: _zoom,
      chooseProtocol: _selectFrameProtocol,
      updateFrameGap: _updateFrameGapInline,
      clearHistory: _clear,
      isMounted: () => mounted,
      layoutActions: SessionPaneScope.layoutActionsOf(context),
      layoutMenu: widget.layoutMenu,
      onModeChanged: (mode) {
        if (widget.commands != null) {
          widget.commands!.requestMode(mode);
        } else if (display.mode != mode) {
          setState(() => display.mode = mode);
          widget.saveDisplay();
        }
      },
    );
  }

  void _changeGutter(VoidCallback change) {
    setState(change);
    widget.saveDisplay();
  }

  SessionGutterMetrics get _gutterMetrics => SessionGutterMetrics.forDebug(
    config: SessionGutterConfig.fromDisplay(
      display,
      includeDirectionMarks: true,
    ),
    fontSize: display.fontSize,
    maxSequence: _window.isEmpty ? 1 : _window.last.sequence,
    textScaler: mounted
        ? MediaQuery.textScalerOf(context)
        : TextScaler.noScaling,
  );

  double get _gutterWidth => _gutterMetrics.totalWidth;

  List<_GutterCell> _gutterCells(
    SessionDisplayRow row,
    _SessionRowStyle style,
  ) {
    if (row.start != 0 || style.columns == 0) return const [];
    final packet = row.record.packet;
    return [
      if (style.timestampWidth case final width?)
        (
          width: width,
          label: packet == null
              ? null
              : _timestampLabel.format(
                  packet.receivedAt,
                  milliseconds: style.timestampMillis,
                ),
          color: style.timestampColor,
        ),
      if (style.numberWidth case final width?)
        (
          width: width,
          label: '${row.record.sequence}',
          color: style.lineNumberColor,
        ),
      if (style.directionWidth case final width?)
        (
          width: width,
          label: packet == null
              ? null
              : style.arrows
              ? (row.record.sent ? '↑' : '↓')
              : (row.record.sent ? 'TX' : 'RX'),
          color: row.record.sent ? style.txColor : style.rxColor,
        ),
    ];
  }

  double _gutterHeight(_SessionRowStyle style) => style.columns == 0
      ? 2
      : (style.fontSize * 1.4 + 2) *
            math.min(1.0, style.gutter / style.columns);

  Widget _gutter(List<_GutterCell> cells, _SessionRowStyle style) {
    final width = style.gutter;
    final total = style.columns;
    if (total == 0) return SizedBox(width: width, height: 2);
    final height = style.fontSize * 1.4;
    final scale = math.min(1.0, width / total);
    if (cells.isEmpty) {
      return SizedBox(width: width, height: (height + 2) * scale);
    }
    return CustomPaint(
      size: Size(width, (height + 2) * scale),
      painter: _GutterPainter(
        cells,
        style.gutterText,
        _gutterText,
        height: height,
        padding: style.padding,
        contentWidth: total,
        scale: scale,
      ),
    );
  }

  SessionDisplayRows get _rows {
    _debug.syncProjection(
      hexAsciiStride: _hexAsciiStride,
      liveTail: _following,
      sourceRecords: _window,
    );
    return _projection;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final scheme = context.terminalScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = math.min(_gutterWidth, constraints.maxWidth * 0.55);
        final terminalBody = Focus(
          focusNode: _hexSelectionFocus,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                display.hexAscii &&
                _selection.hex.value != null) {
              if (event.logicalKey == LogicalKeyboardKey.escape) {
                _selection.hex.value = null;
                return KeyEventResult.handled;
              }
              if (HardwareKeyboard.instance.isControlPressed &&
                  event.logicalKey == LogicalKeyboardKey.keyC) {
                unawaited(_copyHexByteSelection());
                return KeyEventResult.handled;
              }
            }
            return KeyEventResult.ignored;
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: _scrollAtEdge,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: gutter,
                  child: SizedBox(
                    key: ValueKey('session-gutter-${session.id}'),
                  ),
                ),
                Positioned.fill(
                  right: _scrollbarWidth,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _handleViewportPointerDown,
                    onPointerUp: _finishViewportPointer,
                    onPointerCancel: _finishViewportPointer,
                    child: RepaintBoundary(
                      child: ListenableBuilder(
                        listenable: _viewportChanges,
                        builder: (context, _) => _dataViewport(
                          context,
                          tokens,
                          scheme,
                          gutter,
                          constraints.maxWidth -
                              _scrollbarWidth -
                              gutter -
                              2 * _lineHorizontalPadding,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: _scrollbarWidth,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerSignal: _handleScrollbarPointerSignal,
                    onPointerCancel: (_) => _cancelDrag(restore: true),
                    child: RepaintBoundary(
                      child: _historyScrollbar(tokens, scheme),
                    ),
                  ),
                ),
                if (_debug.searchVisible)
                  Positioned(
                    right: _scrollbarWidth + 8,
                    top: 8,
                    child: _buildSearchOverlay(tokens),
                  ),
                Positioned(
                  right: _scrollbarWidth + 12,
                  bottom: 14,
                  child: ListenableBuilder(
                    listenable: _chromeChanges,
                    builder: (_, _) => _floatingFollowCapsule(tokens, scheme),
                  ),
                ),
                sessionMenuAnchor(_dataActions),
              ],
            ),
          ),
        );
        return scheme.background != null
            ? ColoredBox(
                key: ValueKey('session-terminal-bg-${session.id}'),
                color: WorkspaceSurface.fill(context, scheme.background!),
                isAntiAlias: false,
                child: terminalBody,
              )
            : terminalBody;
      },
    );
  }

  Widget _dataViewport(
    BuildContext context,
    FluentDesignTokens tokens,
    TerminalColorScheme scheme,
    double gutter,
    double contentWidth,
  ) {
    final defaultText = DefaultTextStyle.of(context);
    final gutterStyle = (
      text: defaultText.style.merge(
        fluentMono(
          size: display.fontSize,
          color: scheme.gutterTimestamp ?? tokens.textSecondary,
        ),
      ),
      direction: Directionality.of(context),
      scaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    // 按当前字号、系统文本缩放与真实已加载的 MapleMonoCN 精确测算单字符宽
    if (_monoCharWidth <= 0 ||
        _monoCharFontSize != display.fontSize ||
        _monoCharScaler != gutterStyle.scaler) {
      final probe = TextPainter(
        text: TextSpan(
          text: '0123456789ABCDEF',
          style: fluentMono(size: display.fontSize),
        ),
        textDirection: gutterStyle.direction,
        textScaler: gutterStyle.scaler,
      )..layout();
      _monoCharWidth = probe.width / 16.0;
      _monoCharFontSize = display.fontSize;
      _monoCharScaler = gutterStyle.scaler;
      probe.dispose();
    }
    // 严格按像素预算从大到小选出可 100% 完整容纳的最大每行字节数（16 / 12 / 8 / 4 / 2 / 1）
    int pickHexAsciiStride(double availPx) {
      if (!availPx.isFinite || _monoCharWidth <= 0) return 16;
      const candidates = [16, 12, 8, 4, 2, 1];
      for (final s in candidates) {
        final offsetPx = (_monoCharWidth * 5.5).ceilToDouble();
        final hexCols = s * 3 - 1 + (s >= 8 ? 1 : 0) + 2;
        final hexPx = (_monoCharWidth * hexCols).ceilToDouble();
        final asciiPx = (_monoCharWidth * (s + 2) + 4).ceilToDouble();
        if (offsetPx + hexPx + asciiPx <= availPx) return s;
      }
      return 1;
    }

    final nextHexAsciiStride = pickHexAsciiStride(contentWidth);
    _hexAsciiStride = nextHexAsciiStride;
    final rows = _rows;
    final gutterMetrics = _gutterMetrics;
    final style = (
      gutterText: gutterStyle,
      gutter: gutter,
      columns: gutterMetrics.columnsWidth,
      padding: gutterMetrics.pad,
      timestampWidth: display.timestamps ? gutterMetrics.timestampWidth : null,
      numberWidth: display.lineNumbers ? gutterMetrics.lineNumberWidth : null,
      directionWidth: display.directionMarks
          ? gutterMetrics.directionWidth
          : null,
      timestampMillis: display.timestampMillis,
      arrows: display.directionArrows,
      hex: display.hex,
      hexAscii: display.hexAscii,
      hexAsciiStride: nextHexAsciiStride,
      encoding: display.encoding,
      wrap: display.wrap,
      noWrapWidth:
          !display.wrap &&
              contentWidth.isFinite &&
              contentWidth > 0 &&
              defaultText.maxLines == null &&
              !MediaQuery.boldTextOf(context) &&
              MediaQuery.maybeLetterSpacingOverrideOf(context) == null &&
              MediaQuery.maybeWordSpacingOverrideOf(context) == null
          ? contentWidth
          : null,
      horizontalMinWidth:
          !display.wrap && contentWidth.isFinite && contentWidth > 0
          ? contentWidth
          : null,
      fontSize: display.fontSize,
      scheme: scheme,
      timestampColor: scheme.gutterTimestamp ?? tokens.textSecondary,
      lineNumberColor: scheme.gutterLineNumber ?? tokens.textSecondary,
      noticeColor: scheme.notice ?? tokens.statusError,
      txColor: scheme.tx,
      rxColor: scheme.rx,
      rxTextColor: scheme.foreground ?? scheme.rx,
    );
    if (style != _rowStyle) {
      _rowStyle = style;
      _rowWidgets = Expando<Widget>();
      _hexPrototype = null;
      _rowRenderer.configure(style);
    }
    final widgets = _rowWidgets;
    Widget buildRow(int index) {
      final row = rows[index];
      return widgets[row] ??= _dataRow(row, style);
    }

    final center = _center;
    final olderCount = _tailLayout
        ? rows.length
        : center == null || rows.length == 0
        ? 0
        : rows.lowerBound(center).clamp(0, rows.length - 1);
    int? indexOf(Key key, {required bool older}) {
      final index = rows.indexOf((key as ValueKey<(int, int)>).value);
      if (index == null || (index < olderCount) != older) return null;
      return older ? olderCount - index - 1 : index - olderCount;
    }

    // 只在滚动条定位已切换窗口后启用，普通滚轮离开实时区时继续复用已挂载行。
    final fixedHexRows =
        _historySeekLayout &&
        defaultText.maxLines == null &&
        style.hex &&
        !style.wrap &&
        rows.hasSplitRecords &&
        style.gutterText.direction == TextDirection.ltr &&
        _window.every((record) {
          final packet = record.packet;
          return record.notice == null &&
              packet != null &&
              packet.peer == null && !packet.sourceUnconfirmed &&
              packet.bytes.isNotEmpty;
        });
    _fixedHeightWindow = fixedHexRows ? _window : null;
    final prototype = fixedHexRows
        ? (_hexPrototype ??= SelectionContainer.disabled(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _gutter(const [], style),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _lineHorizontalPadding,
                      vertical: 1,
                    ),
                    child: Text(
                      '0123456789 ABCDEF',
                      softWrap: false,
                      style: _rowRenderer.sentStyle,
                    ),
                  ),
                ),
              ],
            ),
          ))
        : null;
    Widget rowSliver({required bool older, Key? key}) {
      final count = older ? olderCount : rows.length - olderCount;
      final delegate = SliverChildBuilderDelegate(
        (_, index) =>
            buildRow(older ? olderCount - index - 1 : olderCount + index),
        childCount: count,
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: false,
        addSemanticIndexes: false,
        findChildIndexCallback: (key) => indexOf(key, older: older),
      );
      return prototype == null
          ? SliverList(key: key, delegate: delegate)
          : SliverPrototypeExtentList(
              key: key,
              delegate: delegate,
              prototypeItem: prototype,
            );
    }

    final selectionArea = SelectableRegion(
      key: _selectableRegionKey,
      focusNode: _selectionFocus,
      selectionControls: emptyTextSelectionControls,
      contextMenuBuilder: (context, state) => const SizedBox.shrink(),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (event) {
          if (event.depth == 0) {
            _updateScrollbarDimensions(event.metrics);
            _checkEdges();
            _syncTailLayout(event.metrics);
          }
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SizedBox.expand(
            key: _viewportKey,
            child: _SessionScrollView(
              selection: _rowSelection,
              key: PageStorageKey('data-${session.id}'),
              controller: _scroll,
              // 不换行的长报文同时创建文本和横向视口，缩短两侧的预建距离。
              scrollCacheExtent: _following
                  ? const ScrollCacheExtent.pixels(0)
                  : !style.wrap && rows.hasSplitRecords
                  ? const ScrollCacheExtent.pixels(96)
                  : null,
              center: _centerKey,
              anchor: _tailLayout ? 1 : 0,
              slivers: [
                rowSliver(older: true),
                rowSliver(older: false, key: _centerKey),
              ],
            ),
          ),
        ),
      ),
    );
    return DefaultSelectionStyle.merge(
      // 原生选择仅解析手势，实际高亮由数据标记绘制。
      selectionColor: const Color(0x00000000),
      child: ScrollConfiguration(
        behavior: _viewportBehavior ??= _createViewportBehavior(),
        child: selectionArea,
      ),
    );
  }

  Widget _floatingFollowCapsule(
    FluentDesignTokens tokens,
    TerminalColorScheme scheme,
  ) {
    if (_debug.paused) {
      final pausedBacklog = _debug.pausedBacklog;
      return FluentButton(
        key: ValueKey('session-pause-${session.id}'),
        label: pausedBacklog > 0
            ? context.l10n.commPausedBadgeWithCount(pausedBacklog)
            : context.l10n.commPausedBadge,
        icon: FluentAppIcons.play,
        variant: FluentButtonVariant.accent,
        onPressed: _togglePause,
      );
    }
    if (!_following && _window.isNotEmpty) {
      return FluentButton(
        label: context.l10n.commJumpToLatest,
        icon: FluentAppIcons.arrowDown,
        variant: FluentButtonVariant.accent,
        onPressed: _returnToLatest,
      );
    }
    return const SizedBox.shrink();
  }

  String _selectionText(SessionDisplayRow row) {
    final data = _projection.textFor(
      row,
      hex: display.hex,
      encoding: display.encoding,
    );
    if (display.hex || row.record.notice != null || !data.contains('\x1B[')) {
      return data;
    }
    return terminalPlainText(data);
  }

  Widget _dataRow(SessionDisplayRow row, _SessionRowStyle style) {
    final cells = _gutterCells(row, style);
    final data = _projection.textFor(
      row,
      hex: style.hex,
      hexAscii: display.hexAscii,
      encoding: display.encoding,
    );
    final isSearchHit = _debug.isSearchHitSequence(row.record.sequence);
    final isActiveHit = _debug.isActiveHitSequence(row.record.sequence);
    final horizontal = _rowRenderer.isHorizontal(data);
    final line = _rowRenderer.buildLine(
      row,
      data,
      horizontal: horizontal,
      monoCharWidth: _monoCharWidth,
    );
    final summary = horizontal || (cells.isEmpty && data.isEmpty)
        ? null
        : (cells: cells, data: data, direction: style.gutterText.direction);
    final content = cells.isEmpty
        ? _SessionContinuationLine(
            gutter: (
              width: style.gutter,
              height: _gutterHeight(style),
              direction: style.gutterText.direction,
            ),
            summary: summary,
            onPointerSignal: _zoomWithWheel,
            child: line,
          )
        : _SessionRowListener(
            summary: summary,
            onPointerSignal: _zoomWithWheel,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _gutter(cells, style),
                Expanded(child: line),
              ],
            ),
          );
    // 进入历史回看时仍复用已挂载的行，保留行内的文本选择状态。
    // 新建的历史行可单独缓存绘制，实时行由整个数据区隔离重绘。
    final fallbackTokens = style.scheme.isDark
        ? FluentDesignTokens.fallbackDark
        : FluentDesignTokens.fallbackLight;
    final highlightedContent = isSearchHit
        ? ColoredBox(
            color: (style.scheme.warning ?? fallbackTokens.statusWarning)
                .withValues(alpha: isActiveHit ? 0.34 : 0.16),
            isAntiAlias: false,
            child: content,
          )
        : content;
    return _MountedSessionRow(
      key: ValueKey(row.id),
      id: row.id,
      mountedRows: _mountedRows,
      selection: _rowSelection,
      child: highlightedContent,
    );
  }

  Widget _buildSearchOverlay(FluentDesignTokens tokens) {
    return SessionSearchBar(
      controller: _searchController,
      focusNode: _searchFocus,
      hintText: _debug.searchKind == SessionSearchKind.hex
          ? context.l10n.commSearchHexPlaceholder
          : context.l10n.commSearchHistoryPlaceholder,
      counterText: _debug.searchCounterText,
      inputWidth: 170,
      onChanged: _debug.scheduleSearch,
      onSubmitted: (_) => _debug.stepSearchHit(1),
      onPrevious: () => _debug.stepSearchHit(-1),
      onNext: () => _debug.stepSearchHit(1),
      onClose: _toggleSearch,
      filters: [
        FluentMenuButton<SessionSearchKind>(
          tooltip: context.l10n.commSearchMatchModeTooltip,
          minWidth: 112,
          onSelected: _debug.setSearchKind,
          entries: [
            for (final k in SessionSearchKind.values)
              FluentMenuItem<SessionSearchKind>(
                value: k,
                label: switch (k) {
                  SessionSearchKind.text => context.l10n.commFormatText,
                  SessionSearchKind.hex => 'HEX',
                  SessionSearchKind.regex => context.l10n.commSearchKindRegex,
                },
                selected: _debug.searchKind == k,
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: Text(
              switch (_debug.searchKind) {
                SessionSearchKind.text => context.l10n.commFormatText,
                SessionSearchKind.hex => 'HEX',
                SessionSearchKind.regex => context.l10n.commSearchKindRegex,
              },
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        ),
        FluentMenuButton<SessionSearchDirection>(
          tooltip: context.l10n.commSearchDirectionTooltip,
          minWidth: 112,
          onSelected: _debug.setSearchDirection,
          entries: [
            for (final d in SessionSearchDirection.values)
              FluentMenuItem<SessionSearchDirection>(
                value: d,
                label: switch (d) {
                  SessionSearchDirection.all => context.l10n.rttAllLabel,
                  SessionSearchDirection.rxOnly =>
                    context.l10n.commSearchDirRxOnly,
                  SessionSearchDirection.txOnly =>
                    context.l10n.commSearchDirTxOnly,
                },
                selected: _debug.searchDirection == d,
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: Text(
              switch (_debug.searchDirection) {
                SessionSearchDirection.all => context.l10n.rttAllLabel,
                SessionSearchDirection.rxOnly =>
                  context.l10n.commSearchDirRxOnly,
                SessionSearchDirection.txOnly =>
                  context.l10n.commSearchDirTxOnly,
              },
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _copyHexByteSelection([HexSelectionCopy? snapshot]) async {
    final copied = snapshot ?? _selection.copyHex();
    if (copied == null) {
      _selection.hex.value = null;
      showFluentToast(context.l10n.commCopyNoBytes);
      return;
    }
    await Clipboard.setData(ClipboardData(text: copied.text));
    if (mounted) {
      showFluentToast(
        context.l10n.commCopiedBytesToast(
          copied.byteCount,
          copied.fromAscii ? 'ASCII' : 'HEX',
        ),
        kind: FluentToastKind.success,
      );
    }
  }
}

// 中心切换与像素偏移一起应用，避免按旧偏移布局新窗口。
class _HistoryScrollController extends ScrollController {
  _HistoryScrollController(this.canBatchWheel, {this.onCtrlWheelZoom})
    : super(keepScrollOffset: false);

  final bool Function() canBatchWheel;
  final ValueChanged<double>? onCtrlWheelZoom;
  ({double offset, bool preserveScroll})? _layoutTarget;

  double? get nextLayoutOffset => _layoutTarget?.offset;

  set nextLayoutOffset(double? offset) {
    _layoutTarget = offset == null
        ? null
        : (offset: offset, preserveScroll: false);
  }

  void rebasePage(double offset) {
    _layoutTarget = (offset: offset, preserveScroll: true);
  }

  void cancelPendingWheel() {
    if (hasClients) (position as _HistoryScrollPosition).cancelPendingWheel();
  }

  /// 立即终止待处理的滚轮批处理与在途惯性/动画滚动，避免跳转回底后继续被惯性拉回。
  void stopActivity() {
    if (hasClients) (position as _HistoryScrollPosition).stopActivity();
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _HistoryScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

/// 纯位移已通过 ScrollPosition 的监听器更新滚动语义。把布局后的同一次
/// 度量通知从 Scrollable 外层发给工作台，避免内部再为相同语义绘制整窗。
/// 首次布局、视口变化、范围变化及其他滚动通知仍走原路径。
class _OffsetMetricsContext implements ScrollContext {
  _OffsetMetricsContext(this.delegate);

  final ScrollContext delegate;

  @override
  BuildContext? get notificationContext =>
      delegate.notificationContext == null ? null : delegate.storageContext;

  @override
  BuildContext get storageContext => delegate.storageContext;
  @override
  TickerProvider get vsync => delegate.vsync;
  @override
  AxisDirection get axisDirection => delegate.axisDirection;
  @override
  double get devicePixelRatio => delegate.devicePixelRatio;
  @override
  void setIgnorePointer(bool value) => delegate.setIgnorePointer(value);
  @override
  void setCanDrag(bool value) => delegate.setCanDrag(value);
  @override
  void setSemanticsActions(Set<SemanticsAction> actions) =>
      delegate.setSemanticsActions(actions);
  @override
  void saveOffset(double offset) => delegate.saveOffset(offset);
}

class _HistoryScrollPosition extends ScrollPositionWithSingleContext {
  _HistoryScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.oldPosition,
  }) : super(keepScrollOffset: false);

  final _HistoryScrollController controller;
  late final _offsetMetricsContext = _OffsetMetricsContext(super.context);
  bool _publishingOffset = false;
  (double, double, double, AxisDirection)? _lastRange;
  double? _notifiedPixels;
  double _pendingWheel = 0;
  int? _wheelFrame;
  double? _laidOutPixels;

  double get projectedWheelOffset => pixels + _pendingWheel;
  double get layoutDelta => pixels - (_laidOutPixels ?? pixels);

  // 仅在分发重复度量的同步调用中改变通知起点。滚动状态迁移仍使用
  // 原始 ScrollContext，保证切换面板、布局和滚动物理规则时身份不变。
  @override
  ScrollContext get context =>
      _publishingOffset ? _offsetMetricsContext : super.context;

  @override
  void didUpdateScrollPositionBy(double delta) {
    _notifiedPixels = pixels;
    super.didUpdateScrollPositionBy(delta);
  }

  @override
  void didUpdateScrollMetrics() {
    final range = (
      minScrollExtent,
      maxScrollExtent,
      viewportDimension,
      axisDirection,
    );
    _publishingOffset =
        defaultTargetPlatform == TargetPlatform.windows &&
        super.context is ScrollableState &&
        _notifiedPixels == pixels &&
        _lastRange == range;
    _lastRange = range;
    _notifiedPixels = null;
    try {
      super.didUpdateScrollMetrics();
    } finally {
      _publishingOffset = false;
    }
  }

  @override
  void pointerScroll(double delta) {
    if (HardwareKeyboard.instance.isControlPressed) {
      cancelPendingWheel();
      if (delta != 0) controller.onCtrlWheelZoom?.call(delta);
      return;
    }
    if (delta == 0) {
      _flushPendingWheel();
      super.pointerScroll(0);
      return;
    }
    // 边界距离依赖精确偏移，触边或反向时立即提交上一段位移。
    final target = projectedWheelOffset + delta;
    if ((_pendingWheel != 0 && _pendingWheel.sign != delta.sign) ||
        !(pixels > minScrollExtent &&
            pixels < maxScrollExtent &&
            target > minScrollExtent &&
            target < maxScrollExtent) ||
        !controller.canBatchWheel()) {
      _flushPendingWheel();
      super.pointerScroll(delta);
      return;
    }
    if (_wheelFrame != null) {
      _pendingWheel += delta;
      return;
    }
    // 第一条消息仍立即响应，只合并同帧后续位移。
    super.pointerScroll(delta);
    _wheelFrame = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _wheelFrame = null;
      _flushPendingWheel();
    });
  }

  void _flushPendingWheel() {
    final delta = _pendingWheel;
    cancelPendingWheel();
    if (delta != 0) super.pointerScroll(delta);
  }

  void cancelPendingWheel() {
    if (_wheelFrame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
      _wheelFrame = null;
    }
    _pendingWheel = 0;
  }

  void stopActivity() {
    cancelPendingWheel();
    goIdle();
  }

  @override
  void beginActivity(ScrollActivity? newActivity) {
    cancelPendingWheel();
    super.beginActivity(newActivity);
  }

  @override
  void dispose() {
    cancelPendingWheel();
    super.dispose();
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final accepted = super.applyContentDimensions(
      minScrollExtent,
      maxScrollExtent,
    );
    if (accepted) _laidOutPixels = pixels;
    return accepted;
  }

  @override
  bool applyViewportDimension(double viewportDimension) {
    final target = controller._layoutTarget;
    if (target != null) {
      // 补页锚点取自上次布局。读取期间可能既有已改变 pixels 的滚动，
      // 又有同帧合并、尚未提交的滚轮消息。切换中心时只补上两者的净位移。
      final movement = target.preserveScroll
          ? projectedWheelOffset - (_laidOutPixels ?? pixels)
          : 0.0;
      controller.nextLayoutOffset = null;
      cancelPendingWheel();
      correctBy(target.offset + movement - pixels);
    }
    return super.applyViewportDimension(viewportDimension);
  }
}

/// 空白起拖仍走正常的选区计算，只关闭该次手势的边缘自动滚动。
class _SessionSelectionPhysics extends ScrollPhysics {
  const _SessionSelectionPhysics(this.selection, {super.parent});

  final _SessionSelectionDelegate selection;

  @override
  _SessionSelectionPhysics applyTo(ScrollPhysics? ancestor) =>
      _SessionSelectionPhysics(selection, parent: buildParent(ancestor));

  @override
  bool get allowSelectionEdgeScrolling =>
      selection.allowEdgeScroll && super.allowSelectionEdgeScrolling;
}

/// 只登记已挂载的行，滚动锚点无需遍历窗口中曾经出现的行。
class _SessionScrollView extends CustomScrollView {
  const _SessionScrollView({
    required this.selection,
    super.key,
    super.controller,
    super.scrollCacheExtent,
    super.center,
    required super.anchor,
    required super.slivers,
  });

  final _SessionSelectionDelegate selection;

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset offset,
    AxisDirection axisDirection,
    List<Widget> slivers,
  ) => SelectionContainer(
    delegate: selection,
    child: super.buildViewport(context, offset, axisDirection, slivers),
  );
}

// 记录及其分行的顺序固定。
// 保留跨行拖选所需的 start/end 边沿补发机制，但在列表滚动或新行挂载（didChangeSelectables）时
// 绝不按旧屏幕绝对坐标重算选区，避免选区随滚动漂移到新数据。
class _SessionSelectionDelegate
    extends MultiSelectableSelectionContainerDelegate {
  _SessionSelectionDelegate(
    this.layouts,
    this.marks,
    this.focus,
    this.selectBetween,
  );

  final DebugTextMarks marks;
  final FocusNode focus;
  final void Function(TextEndpoint, TextEndpoint) selectBetween;
  TextEndpoint? _anchor;
  bool _dragging = false;

  Offset? _blankStart;
  bool get allowEdgeScroll => _blankStart == null;

  void beginDrag(PointerDownEvent event) {
    _dragging = true;
    _blankStart = event.kind == PointerDeviceKind.mouse && !_hitsText(event)
        ? event.position
        : null;
    if (!HardwareKeyboard.instance.isShiftPressed) _anchor = null;
  }

  bool _hitsText(PointerDownEvent event) {
    final hit = HitTestResult();
    GestureBinding.instance.hitTestInView(hit, event.position, event.viewId);
    // 段落可能占满整行，实际字形或延迟排版的长行才算文字起点。
    return hit.path.any(
      (entry) =>
          entry.target is TextSpan ||
          entry.target is _RenderHorizontalTextPaint,
    );
  }

  void endDrag() {
    _dragging = false;
    _blankStart = null;
  }

  final _VisibleTextLayouts layouts;
  final _rows = Map<Selectable, (int, int)>.identity();
  final _hasReceivedStartEvent = <Selectable>{};
  final _hasReceivedEndEvent = <Selectable>{};
  Offset? _lastStartEdgeGlobalPosition;
  Offset? _lastEndEdgeGlobalPosition;
  bool _dispatchingSelectionEvent = false;

  void _clearChildState(Selectable selectable) {
    _hasReceivedStartEvent.remove(selectable);
    _hasReceivedEndEvent.remove(selectable);
  }

  void _clearAllState() {
    _anchor = null;
    _hasReceivedStartEvent.clear();
    _hasReceivedEndEvent.clear();
    _lastStartEdgeGlobalPosition = null;
    _lastEndEdgeGlobalPosition = null;
  }

  void _recordBoundaryEvents() {
    if (currentSelectionStartIndex == -1 || currentSelectionEndIndex == -1) {
      return;
    }
    final start = math.min(
      currentSelectionStartIndex,
      currentSelectionEndIndex,
    );
    final end = math.max(currentSelectionStartIndex, currentSelectionEndIndex);
    for (var i = start; i <= end; i++) {
      _hasReceivedStartEvent.add(selectables[i]);
      _hasReceivedEndEvent.add(selectables[i]);
    }
  }

  @override
  void ensureChildUpdated(Selectable selectable) {
    if (!_dispatchingSelectionEvent) {
      // 重新挂载只读取数据标记，不向新行重放选择事件。
      return;
    }
    if (_lastEndEdgeGlobalPosition != null &&
        _hasReceivedEndEvent.add(selectable)) {
      final event = SelectionEdgeUpdateEvent.forEnd(
        globalPosition: _lastEndEdgeGlobalPosition!,
      );
      if (currentSelectionEndIndex == -1) {
        handleSelectionEdgeUpdate(event);
      }
      selectable.dispatchSelectionEvent(event);
    }
    if (_lastStartEdgeGlobalPosition != null &&
        _hasReceivedStartEvent.add(selectable)) {
      final event = SelectionEdgeUpdateEvent.forStart(
        globalPosition: _lastStartEdgeGlobalPosition!,
      );
      if (currentSelectionStartIndex == -1) {
        handleSelectionEdgeUpdate(event);
      }
      selectable.dispatchSelectionEvent(event);
    }
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    if (event is ClearSelectionEvent) {
      layouts.clearSelectionMode();
    } else {
      layouts.ensureAllLaidOut();
    }
    final prev = _dispatchingSelectionEvent;
    _dispatchingSelectionEvent = true;
    try {
      final result = super.dispatchSelectionEvent(event);
      if (event is ClearSelectionEvent) {
        // 菜单或滚动条取走焦点时，Flutter 也会发送 clear。
        if (focus.hasFocus || !_selectedWithFocus) marks.clear();
      } else {
        _captureMarks(event);
      }
      return result;
    } finally {
      _dispatchingSelectionEvent = prev;
    }
  }

  bool _selectedWithFocus = false;

  TextEndpoint? _endpoint(int index, {required bool start}) {
    if (index < 0 || index >= selectables.length) return null;
    final item = selectables[index];
    final id = _rows[item];
    final range = item.getSelection();
    if (id == null || range == null) return null;
    return (id: id, offset: start ? range.startOffset : range.endOffset);
  }

  void _captureMarks(SelectionEvent event) {
    // Scrollable 在布局变化时会用旧坐标补发两条边沿。只在拖动期间
    // 取第一次有效的起点，后续仅允许终点改变，松手后冻结数据标记。
    if (event is SelectionEdgeUpdateEvent && !_dragging) return;
    _selectedWithFocus = focus.hasFocus;
    if (event is SelectionEdgeUpdateEvent) {
      final anchor = _anchor ??= _endpoint(
        currentSelectionStartIndex,
        start: true,
      );
      final end = _endpoint(currentSelectionEndIndex, start: false);
      if (anchor != null && end != null) {
        selectBetween(anchor, end);
      }
      return;
    }
    _anchor = null;
    final ranges = <SessionRowId, TextMark>{};
    for (final selectable in selectables) {
      final id = _rows[selectable];
      final range = selectable.getSelection();
      if (id == null || range == null || range.startOffset == range.endOffset) {
        continue;
      }
      final text = selectable.getSelectedContent()?.plainText;
      if (text == null || text.isEmpty) continue;
      ranges[id] = (
        start: math.min(range.startOffset, range.endOffset),
        end: math.max(range.startOffset, range.endOffset),
        text: text,
      );
    }
    marks.replace(ranges);
  }

  @override
  SelectedContent? getSelectedContent() =>
      marks.isEmpty ? null : SelectedContent(plainText: marks.text);

  @override
  SelectionResult handleSelectionEdgeUpdate(SelectionEdgeUpdateEvent event) {
    if (event.type == SelectionEventType.endEdgeUpdate) {
      // 按在末行下方时，Flutter 可能只在拖入文字后才送达终点。
      // 补齐缺失的起点，由段落将它约束到最近的字符边界。
      final start = _blankStart;
      if (start != null &&
          currentSelectionStartIndex == -1 &&
          _lastStartEdgeGlobalPosition == null) {
        handleSelectionEdgeUpdate(
          SelectionEdgeUpdateEvent.forStart(globalPosition: start),
        );
      }
      _lastEndEdgeGlobalPosition = event.globalPosition;
    } else {
      _lastStartEdgeGlobalPosition = event.globalPosition;
    }
    return super.handleSelectionEdgeUpdate(event);
  }

  @override
  SelectionResult handleSelectAll(SelectAllSelectionEvent event) {
    final result = super.handleSelectAll(event);
    _recordBoundaryEvents();
    return result;
  }

  @override
  SelectionResult handleSelectWord(SelectWordSelectionEvent event) {
    final result = super.handleSelectWord(event);
    _recordBoundaryEvents();
    return result;
  }

  @override
  SelectionResult handleSelectParagraph(SelectParagraphSelectionEvent event) {
    final result = super.handleSelectParagraph(event);
    _recordBoundaryEvents();
    return result;
  }

  @override
  SelectionResult handleClearSelection(ClearSelectionEvent event) {
    final result = super.handleClearSelection(event);
    _clearAllState();
    return result;
  }

  @override
  SelectionResult dispatchSelectionEventToChild(
    Selectable selectable,
    SelectionEvent event,
  ) {
    switch (event.type) {
      case SelectionEventType.startEdgeUpdate:
        _hasReceivedStartEvent.add(selectable);
        ensureChildUpdated(selectable);
      case SelectionEventType.endEdgeUpdate:
        _hasReceivedEndEvent.add(selectable);
        ensureChildUpdated(selectable);
      case SelectionEventType.clear:
        _clearChildState(selectable);
      case SelectionEventType.selectAll:
      case SelectionEventType.selectWord:
      case SelectionEventType.selectParagraph:
        break;
      case SelectionEventType.granularlyExtendSelection:
      case SelectionEventType.directionallyExtendSelection:
        _hasReceivedStartEvent.add(selectable);
        _hasReceivedEndEvent.add(selectable);
        ensureChildUpdated(selectable);
    }
    return super.dispatchSelectionEventToChild(selectable, event);
  }

  @override
  void didChangeSelectables() {
    // 仅清理已卸载行的追踪记录，绝不按旧屏幕坐标重发选区事件，防止选区随滚动漂移。
    final activeSet = selectables.toSet();
    _hasReceivedStartEvent.removeWhere((s) => !activeSet.contains(s));
    _hasReceivedEndEvent.removeWhere((s) => !activeSet.contains(s));
    super.didChangeSelectables();
  }

  void addRow(Selectable selectable, (int, int) row) {
    _rows[selectable] = row;
    add(selectable);
  }

  @override
  void remove(Selectable selectable) {
    _clearChildState(selectable);
    super.remove(selectable);
    _rows.remove(selectable);
  }

  @override
  void dispose() {
    _clearAllState();
    super.dispose();
  }

  @override
  Comparator<Selectable> get compareOrder => _compareRows;

  int _compareRows(Selectable first, Selectable second) {
    final a = _rows[first], b = _rows[second];
    if (a == null || b == null || a == b) {
      return super.compareOrder(first, second);
    }
    final sequence = a.$1.compareTo(b.$1);
    return sequence == 0 ? a.$2.compareTo(b.$2) : sequence;
  }
}

class _MountedSessionRow extends StatefulWidget {
  const _MountedSessionRow({
    required super.key,
    required this.id,
    required this.mountedRows,
    required this.selection,
    required this.child,
  });

  final (int, int) id;
  final Map<(int, int), BuildContext> mountedRows;
  final _SessionSelectionDelegate selection;
  final Widget child;

  @override
  State<_MountedSessionRow> createState() => _MountedSessionRowState();
}

class _MountedSessionRowState extends State<_MountedSessionRow>
    implements SelectionRegistrar {
  @override
  void add(Selectable selectable) =>
      widget.selection.addRow(selectable, widget.id);

  @override
  void remove(Selectable selectable) => widget.selection.remove(selectable);
  @override
  void initState() {
    super.initState();
    widget.mountedRows[widget.id] = context;
  }

  @override
  void deactivate() {
    if (identical(widget.mountedRows[widget.id], context)) {
      widget.mountedRows.remove(widget.id);
    }
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    widget.mountedRows[widget.id] = context;
  }

  @override
  Widget build(BuildContext context) =>
      SelectionRegistrarScope(registrar: this, child: widget.child);
}
