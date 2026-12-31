import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../../../shared/workbench/rectangular_border_painter.dart';
import '../../application/communication_sessions.dart';
import '../../application/terminal/terminal_engine.dart';
import '../session/session_context_menu.dart';
import '../session/session_pane_scope.dart';
import '../session/session_menu_anchor.dart';
import '../session/session_pane_shell.dart';
import '../session/session_search_bar.dart';
import '../session/session_shortcuts.dart';
import 'ghostty_mouse_mapper.dart';
import 'render_terminal.dart';
import 'terminal_session_controller.dart';

/// 通信会话的终端模式视图。
///
/// 共享底层 `OpenCommunicationSession` 原始字节流与连接，由 `SessionPaneShell`
/// 统一提供顶部工具栏、共享快捷键与串口文件传输能力；本视图专注：
/// - `RenderTerminal` 高性能画布 + Windows TSF IME 候选框跟随；
/// - 原生 `GhosttyKeyEncoder` / `GhosttyMouseEncoder` 键鼠协议编码；
/// - 原生全回滚增量搜索、手势选区（双击选词/三击选行/Alt 块选/自动滚屏）、Formatter 复制与导出；
/// - 视觉响铃反馈与清屏分级（清屏保留历史 vs 重置终端）。
class TerminalSessionView extends StatefulWidget {
  const TerminalSessionView({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    this.layoutMenu = const [],
    this.commands,
    this.onZoomDelta,
    this.engineFactory,
    this.onSwitchToDebug,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final List<FluentMenuEntry<void>> layoutMenu;
  final SessionPaneCommandBus? commands;
  final ValueChanged<double>? onZoomDelta;
  final TerminalEngineFactory? engineFactory;
  final VoidCallback? onSwitchToDebug;

  @override
  State<TerminalSessionView> createState() => _TerminalSessionViewState();
}

class _TerminalSessionViewState extends State<TerminalSessionView>
    with SessionMenuAnchor<TerminalSessionView> {
  TerminalSessionController? _controllerOrNull;
  TerminalSessionController get _controller => _controllerOrNull!;
  Object? _initError;
  final GlobalKey _renderKey = GlobalKey();
  final FocusNode _focusNode = FocusNode(debugLabel: 'TerminalSessionFocus');

  // 原生选区手势与自动滚屏
  bool _selecting = false;
  Offset _lastDragPosition = Offset.zero;
  Timer? _autoscrollTimer;

  // 鼠标上报活动按钮
  TerminalMouseButton? _activeMouseButton;

  // 视觉响铃闪烁
  int _lastBellCount = 0;
  bool _bellFlash = false;
  Timer? _bellTimer;

  // IME
  TextInputConnection? _imeConnection;
  String _composingText = '';
  Rect? _lastCaretLocalRect;

  // 查找条
  bool _searchVisible = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'TerminalSearchFocus');

  // 右键菜单与外壳局部状态快照
  bool _lastScrollbarVisible = false;
  TerminalMouseCursor _lastMouseShape = TerminalMouseCursor.text;
  TerminalSearchSnapshot? _lastSearchSnap;
  bool _lastMouseTracking = false;
  int _lastSearchTrigger = 0;
  int _lastFontSizeTrigger = 0;
  int _lastClearTrigger = 0;
  bool _active = true;

  SessionDisplay get display => widget.session.display;
  bool get _hasActiveTask =>
      widget.session.runtime.taskFor(widget.session.id) != null;

  bool get _isMouseReportingActive =>
      (_controllerOrNull?.isMouseTracking ?? false) &&
      !HardwareKeyboard.instance.isShiftPressed;

  @override
  void initState() {
    super.initState();
    _attachController();
    _lastSearchTrigger = widget.commands?.searchTrigger ?? 0;
    _lastFontSizeTrigger = widget.commands?.fontSizeTrigger ?? 0;
    _lastClearTrigger = widget.commands?.clearTrigger ?? 0;
    widget.commands?.addListener(_onShellCommand);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (_active != active) {
      _active = active;
      _bellTimer?.cancel();
      _bellFlash = false;
      _stopAutoscroll();
      if (_controllerOrNull case final controller?) {
        _lastBellCount = controller.bellCount;
      }
    }
    _syncCurrentColorScheme();
  }

  void _syncCurrentColorScheme() {
    final controller = _controllerOrNull;
    if (controller == null) return;
    controller.syncColorScheme(context.terminalScheme);
  }

  void _attachController() {
    _controllerOrNull?.removeListener(_onTerminalChanged);
    _controllerOrNull = null;
    _initError = null;
    try {
      final controller = TerminalSessionController.of(
        widget.session,
        engineFactory: widget.engineFactory,
      );
      _controllerOrNull = controller;
      _lastBellCount = controller.bellCount;
      final bar = controller.scrollbar;
      _lastScrollbarVisible = bar.total > bar.len;
      _lastMouseShape = controller.mouseShape;
      _lastSearchSnap = controller.searchSnapshot;
      _lastMouseTracking = controller.isMouseTracking;
      controller.addListener(_onTerminalChanged);
      controller.syncIfNeeded();
    } catch (error) {
      _initError = error;
    }
  }

  @override
  void didUpdateWidget(covariant TerminalSessionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.commands, widget.commands)) {
      oldWidget.commands?.removeListener(_onShellCommand);
      _lastSearchTrigger = widget.commands?.searchTrigger ?? 0;
      _lastFontSizeTrigger = widget.commands?.fontSizeTrigger ?? 0;
      _lastClearTrigger = widget.commands?.clearTrigger ?? 0;
      widget.commands?.addListener(_onShellCommand);
    }
    if (!identical(oldWidget.session, widget.session) ||
        !identical(oldWidget.engineFactory, widget.engineFactory)) {
      _stopAutoscroll();
      _attachController();
      _selecting = false;
      _activeMouseButton = null;
      _syncCurrentColorScheme();
      if (_controllerOrNull != null &&
          _searchVisible &&
          _searchController.text.isNotEmpty) {
        _controller.setSearchQuery(_searchController.text);
      }
    }
  }

  @override
  void dispose() {
    _stopAutoscroll();
    _bellTimer?.cancel();
    _closeIme();
    widget.commands?.removeListener(_onShellCommand);
    _controllerOrNull?.removeListener(_onTerminalChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onShellCommand() {
    final commands = widget.commands;
    if (!mounted || commands == null) return;
    if (commands.searchTrigger != _lastSearchTrigger) {
      _lastSearchTrigger = commands.searchTrigger;
      if (_searchVisible) {
        _closeSearch();
      } else {
        _openSearch();
      }
    }
    if (commands.fontSizeTrigger != _lastFontSizeTrigger) {
      _lastFontSizeTrigger = commands.fontSizeTrigger;
      setState(() {});
    }
    if (commands.clearTrigger != _lastClearTrigger) {
      _lastClearTrigger = commands.clearTrigger;
      unawaited(_clearRawHistory());
    }
  }

  void _onTerminalChanged() {
    if (!mounted || !_active) return;
    var needsShellRebuild = false;
    if (_controller.bellCount != _lastBellCount) {
      _lastBellCount = _controller.bellCount;
      _triggerBellFlash();
      needsShellRebuild = true;
    }
    // 滚动条 total/offset 高频变化由 scrollbarListenable 局部驱动，此处仅在可见态切换时调整画布右边距。
    final nextBar = _controller.scrollbar;
    final nextScrollbarVisible = nextBar.total > nextBar.len;
    if (_lastScrollbarVisible != nextScrollbarVisible) {
      _lastScrollbarVisible = nextScrollbarVisible;
      needsShellRebuild = true;
    }
    final nextSearch = _controller.searchSnapshot;
    if (!identical(_lastSearchSnap, nextSearch)) {
      _lastSearchSnap = nextSearch;
      needsShellRebuild = true;
    }
    final nextMouse = _controller.isMouseTracking;
    if (_lastMouseTracking != nextMouse) {
      _lastMouseTracking = nextMouse;
      needsShellRebuild = true;
    }
    final nextMouseShape = _controller.mouseShape;
    if (_lastMouseShape != nextMouseShape) {
      _lastMouseShape = nextMouseShape;
      needsShellRebuild = true;
    }
    // 纯画布内容刷新已通过 repaintListenable 直达 RenderTerminalBox，无需整树 setState。
    if (needsShellRebuild) {
      setState(() {});
    }
  }

  void _triggerBellFlash() {
    _bellTimer?.cancel();
    _bellFlash = true;
    _bellTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _bellFlash = false);
    });
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      _openIme();
    } else {
      _closeIme();
    }
    if (mounted) setState(() {});
  }

  void _openIme() {
    if (_imeConnection != null && _imeConnection!.attached) return;
    final view = View.maybeOf(context);
    if (view == null) return;
    _imeConnection = TextInput.attach(
      _SessionImeClient(
        onComposingChanged: _handleImeComposingChanged,
        onCommitText: _handleImeCommitText,
      ),
      TextInputConfiguration(
        viewId: view.viewId,
        inputType: TextInputType.multiline,
        inputAction: TextInputAction.newline,
        enableSuggestions: false,
        autocorrect: false,
        enableDeltaModel: true,
      ),
    );
    _imeConnection!
      ..setEditingState(TextEditingValue.empty)
      ..show();
    _syncImeGeometry();
  }

  void _closeIme() {
    _imeConnection?.close();
    _imeConnection = null;
    if (_composingText.isNotEmpty && mounted) {
      setState(() => _composingText = '');
    }
  }

  void _syncImeGeometry() {
    final conn = _imeConnection;
    final caret = _lastCaretLocalRect;
    if (conn == null || !conn.attached || caret == null) return;
    final ro = _renderKey.currentContext?.findRenderObject();
    if (ro is! RenderTerminalBox || !ro.attached) return;
    final transform = ro.getTransformTo(null);
    conn
      ..setEditableSizeAndTransform(ro.size, transform)
      ..setCaretRect(caret)
      ..setComposingRect(caret);
  }

  void _handleImeComposingChanged(String composing) {
    if (_composingText != composing && mounted) {
      setState(() => _composingText = composing);
    }
    _syncImeGeometry();
  }

  void _handleImeCommitText(String committed) {
    _composingText = '';
    _imeConnection?.setEditingState(TextEditingValue.empty);
    if (committed.isNotEmpty) {
      unawaited(_sendBytes(Uint8List.fromList(utf8.encode(committed))));
    }
    if (mounted) setState(() {});
  }

  Future<void> _sendBytes(
    Uint8List bytes, {
    bool allowLocalEcho = true,
    bool clearSelectionOnSend = true,
  }) async {
    if (bytes.isEmpty) return;
    final l10n = context.l10n;
    if (_hasActiveTask) {
      showFluentToast(
        l10n.termReadOnlyTransferToast,
        kind: FluentToastKind.warning,
      );
      return;
    }
    if (!widget.connection.connected) {
      showFluentToast(
        l10n.termDisconnectedToast,
        kind: FluentToastKind.warning,
      );
      return;
    }
    if (clearSelectionOnSend && _controller.engine.hasSelection) {
      _controller.clearSelection();
    }
    final result = await _controller.sendInput(
      bytes,
      allowLocalEcho: allowLocalEcho,
    );
    if (!result.succeeded && mounted) {
      showFluentToast(
        result.reason ?? l10n.termSendFailed,
        kind: FluentToastKind.error,
      );
    }
  }

  // ===== 键盘事件治理（原生 GhosttyKeyEncoder） =====

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.commands != null && SessionShortcuts.reservedInTerminal(event)) {
      return KeyEventResult.ignored;
    }
    if (_composingText.isNotEmpty) {
      return KeyEventResult.ignored;
    }

    final logical = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;

    // 仅保留应用级快捷键：工作区快捷键（Ctrl+Shift+M/F、Ctrl+±0）交由 SessionPaneShell 统一处理；
    // 终端剪贴板快捷键（Ctrl+Shift+C/V）在本地执行。
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (ctrl && shift && !alt && !meta) {
        if (logical == LogicalKeyboardKey.keyM ||
            logical == LogicalKeyboardKey.keyF) {
          if (widget.commands != null) return KeyEventResult.ignored;
          if (logical == LogicalKeyboardKey.keyF) {
            _openSearch();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        }
        if (logical == LogicalKeyboardKey.keyC) {
          unawaited(_copySelection());
          return KeyEventResult.handled;
        }
        if (logical == LogicalKeyboardKey.keyV) {
          unawaited(_pasteClipboard());
          return KeyEventResult.handled;
        }
      }

      if (ctrl && !shift && !alt && !meta) {
        if (logical == LogicalKeyboardKey.keyC && _controller.hasSelection) {
          unawaited(_copySelection());
          _controller.clearSelection();
          return KeyEventResult.handled;
        }
        if (logical == LogicalKeyboardKey.equal ||
            logical == LogicalKeyboardKey.numpadAdd ||
            logical == LogicalKeyboardKey.minus ||
            logical == LogicalKeyboardKey.numpadSubtract ||
            logical == LogicalKeyboardKey.digit0) {
          if (widget.commands != null) return KeyEventResult.ignored;
          if (logical == LogicalKeyboardKey.digit0) {
            _setFontSize(13.0);
          } else if (logical == LogicalKeyboardKey.equal ||
              logical == LogicalKeyboardKey.numpadAdd) {
            _setFontSize((display.fontSize + 1).clamp(8.0, 32.0));
          } else {
            _setFontSize((display.fontSize - 1).clamp(8.0, 32.0));
          }
          return KeyEventResult.handled;
        }
      }
    }

    // 当 Windows TSF IME 已挂载且为无 Ctrl/Alt/Meta 的普通可打印字符按键时，
    // 交由 IME 处理（支持中文输入法起拼及单次上屏，避免双发）。
    final imeAttached = _imeConnection != null && _imeConnection!.attached;
    final ch = event.character;
    final isPlainPrintable =
        !ctrl &&
        !alt &&
        !meta &&
        event is! KeyUpEvent &&
        ch != null &&
        ch.isNotEmpty &&
        ch.runes.first >= 0x20 &&
        ch.runes.first != 0x7F;
    if (imeAttached && isPlainPrintable) {
      return KeyEventResult.ignored;
    }

    final result = _controller.encodeFlutterKeyEvent(
      event,
      enterSequence: display.terminalEnterSequence,
    );
    if (result.bytes.isNotEmpty) {
      unawaited(_sendBytes(result.bytes));
      return KeyEventResult.handled;
    }
    return result.shouldConsume
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  // ===== 鼠标追踪与原生选区手势 =====

  void _sendMouseEncoded({
    required TerminalMouseAction action,
    required TerminalMouseButton? button,
    required Offset localPosition,
    required bool anyButtonPressed,
  }) {
    final encoded = _controller.encodeMouseEvent(
      action: action,
      button: button,
      x: localPosition.dx,
      y: localPosition.dy,
      anyButtonPressed: anyButtonPressed,
    );
    if (encoded.isNotEmpty) {
      unawaited(
        _sendBytes(
          encoded,
          allowLocalEcho: false,
          clearSelectionOnSend: false,
        ),
      );
    }
  }

  double _wheelRemainder = 0;

  void _applyVerticalScrollDelta(
    double dy, {
    required Offset localPosition,
    required int buttons,
    required bool discreteNotch,
  }) {
    if (dy == 0) return;
    if (_isMouseReportingActive) {
      final btn = GhosttyMouseMapper.wheelButton(dy);
      if (btn != null) {
        _sendMouseEncoded(
          action: TerminalMouseAction.press,
          button: btn,
          localPosition: localPosition,
          anyButtonPressed: buttons != 0,
        );
      }
      return;
    }
    const pixelsPerLine = 32.0;
    const discreteNotchMinPx = 18.0;
    if (_wheelRemainder != 0 && _wheelRemainder.sign != dy.sign) {
      _wheelRemainder = 0;
    }
    final wasEmpty = _wheelRemainder == 0;
    _wheelRemainder += dy;
    var lines = _wheelRemainder ~/ pixelsPerLine;
    if (discreteNotch &&
        lines == 0 &&
        wasEmpty &&
        dy.abs() >= discreteNotchMinPx) {
      // 兼容 Win10 1行/格滚轮或远程桌面小步长（~20px）：单格物理滚轮立即响应 1 行，
      // 同时保留高精度触控板小幅滑动（<18px）的小数累加平滑度。
      lines = dy.sign.toInt();
      _wheelRemainder = 0;
    } else if (lines != 0) {
      _wheelRemainder -= lines * pixelsPerLine;
    }
    if (lines != 0) {
      _controller.scrollDelta(lines);
    }
  }

  void _handlePointerSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent) return;
    if (HardwareKeyboard.instance.isControlPressed) {
      // Ctrl+滚轮缩放交由 SessionPaneShell 统一处理。
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(signal, (resolved) {
      if (!mounted) return;
      final scroll = resolved as PointerScrollEvent;
      _applyVerticalScrollDelta(
        scroll.scrollDelta.dy,
        localPosition: scroll.localPosition,
        buttons: scroll.buttons,
        discreteNotch: true,
      );
    });
  }

  void _handlePointerPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (!mounted) return;
    final dy = -event.panDelta.dy;
    if (dy == 0) return;
    _applyVerticalScrollDelta(
      dy,
      localPosition: event.localPosition,
      buttons: event.buttons,
      discreteNotch: false,
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    final isSecondary = (event.buttons & kSecondaryMouseButton) != 0;
    if (!isSecondary) {
      menuPointerDown(event);
      _focusNode.requestFocus();
    }
    if (_isMouseReportingActive) {
      if (isSecondary) _focusNode.requestFocus();
      final btn = GhosttyMouseMapper.buttonFromMask(event.buttons);
      _activeMouseButton = btn;
      if (btn != null) {
        _sendMouseEncoded(
          action: TerminalMouseAction.press,
          button: btn,
          localPosition: event.localPosition,
          anyButtonPressed: true,
        );
      }
      return;
    }

    if (isSecondary) {
      menuPointerDown(event);
      return;
    }

    if ((event.buttons & kPrimaryMouseButton) != 0) {
      final ro = _renderKey.currentContext?.findRenderObject();
      if (ro is RenderTerminalBox) {
        final cell = ro.hitTestCell(event.localPosition);
        _selecting = true;
        _lastDragPosition = event.localPosition;
        _controller.handleSelectionPress(
          col: cell.col,
          row: cell.row,
          x: event.localPosition.dx,
          y: event.localPosition.dy,
          timeNs: event.timeStamp.inMicroseconds * 1000,
        );
      }
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_isMouseReportingActive) {
      _sendMouseEncoded(
        action: TerminalMouseAction.motion,
        button: _activeMouseButton,
        localPosition: event.localPosition,
        anyButtonPressed: event.buttons != 0,
      );
      return;
    }
    if (!_selecting) return;
    final ro = _renderKey.currentContext?.findRenderObject();
    if (ro is! RenderTerminalBox) return;
    _lastDragPosition = event.localPosition;
    final cell = ro.hitTestCell(event.localPosition);
    _controller.handleSelectionDrag(
      col: cell.col,
      row: cell.row,
      x: event.localPosition.dx,
      y: event.localPosition.dy,
      rectangle: HardwareKeyboard.instance.isAltPressed,
      cellWidth: ro.cellWidth.round(),
      paddingLeft: ro.contentLeft.round(),
      screenHeight: ro.size.height.round(),
    );
    _syncAutoscrollTimer();
  }

  void _handlePointerHover(PointerHoverEvent event) {
    if (!_isMouseReportingActive) return;
    _sendMouseEncoded(
      action: TerminalMouseAction.motion,
      button: null,
      localPosition: event.localPosition,
      anyButtonPressed: false,
    );
  }

  void _handlePointerUp(PointerEvent event) {
    _stopAutoscroll();
    if (finishMenuPointer(event)) return;
    if (_activeMouseButton != null) {
      if (_isMouseReportingActive) {
        _sendMouseEncoded(
          action: TerminalMouseAction.release,
          button: _activeMouseButton,
          localPosition: event.localPosition,
          anyButtonPressed: false,
        );
      }
      _activeMouseButton = null;
    }
    if (_selecting) {
      _selecting = false;
      final ro = _renderKey.currentContext?.findRenderObject();
      final cell = ro is RenderTerminalBox
          ? ro.hitTestCell(event.localPosition)
          : null;
      _controller.handleSelectionRelease(col: cell?.col, row: cell?.row);
    }
  }

  void _syncAutoscrollTimer() {
    final dir = _controller.selectionAutoscroll;
    if (dir == TerminalSelectionAutoscroll.none) {
      _stopAutoscroll();
      return;
    }
    _autoscrollTimer ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_selecting) {
        _stopAutoscroll();
        return;
      }
      final ro = _renderKey.currentContext?.findRenderObject();
      if (ro is! RenderTerminalBox) {
        _stopAutoscroll();
        return;
      }
      final cell = ro.hitTestCell(_lastDragPosition);
      final updated = _controller.handleSelectionAutoscrollTick(
        col: cell.col,
        row: cell.row,
        x: _lastDragPosition.dx,
        y: _lastDragPosition.dy,
        rectangle: HardwareKeyboard.instance.isAltPressed,
        cellWidth: ro.cellWidth.round(),
        paddingLeft: ro.contentLeft.round(),
        screenHeight: ro.size.height.round(),
      );
      if (!updated) {
        _stopAutoscroll();
      }
    });
  }

  void _stopAutoscroll() {
    _autoscrollTimer?.cancel();
    _autoscrollTimer = null;
  }

  void _setFontSize(double size) {
    display.fontSize = size;
    widget.saveDisplay();
    setState(() {});
  }

  Future<void> _copySelection() async {
    final text = _controller.formatSelectionPlain();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showFluentToast(
        context.l10n.termCopiedCharsToast(text.length),
        kind: FluentToastKind.success,
      );
    }
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;

    // 非括号粘贴模式下若含换行，二次确认防误执行多行命令
    if (!_controller.effectiveBracketedPaste && !_controller.isPasteSafe(text)) {
      if (!mounted) return;
      final l10n = context.l10n;
      final confirmed = await showFluentDialog<bool>(
        context: context,
        builder: (context) => FluentDialog(
          maxWidth: 420,
          title: Text(l10n.termMultilinePasteTitle),
          content: Text(l10n.termMultilinePasteContent(text.length)),
          actions: [
            FluentButton(
              label: l10n.commonCancel,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            FluentButton(
              label: l10n.termContinuePaste,
              variant: FluentButtonVariant.accent,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final encoded = _controller.encodePaste(text);
    await _sendBytes(encoded);
  }

  Future<void> _exportTerminal(TerminalExportFormat format) async {
    final l10n = context.l10n;
    final (ext, label) = switch (format) {
      TerminalExportFormat.plain => ('txt', l10n.termExportPlainLabel),
      TerminalExportFormat.vt => ('log', l10n.termExportVtLabel),
      TerminalExportFormat.html => ('html', l10n.termExportHtmlLabel),
    };

    final content = _controller.formatTerminal(format);
    if (content.isEmpty) {
      if (mounted) {
        showFluentToast(
          l10n.termExportEmptyToast,
          kind: FluentToastKind.warning,
        );
      }
      return;
    }

    final path = await FileDialogs.savePath(
      suggestedName: 'terminal-${widget.session.id}.$ext',
      filter: FileDialogFilter(label, [ext]),
    );
    if (path == null) return;
    try {
      await File(path).writeAsString(content);
      if (mounted) {
        showFluentToast(
          l10n.termExportedToToast(path),
          kind: FluentToastKind.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showFluentToast(
          l10n.commExportFailedToast('$e'),
          kind: FluentToastKind.error,
        );
      }
    }
  }

  // ===== 全回滚查找条 =====

  void _openSearch() {
    setState(() => _searchVisible = true);
    if (_searchController.text.isNotEmpty) {
      _controller.setSearchQuery(_searchController.text);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _controller.clearSearch();
    setState(() => _searchVisible = false);
    _focusNode.requestFocus();
  }

  void _runSearch(String query) {
    _controller.setSearchQuery(query);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final scheme = context.terminalScheme;

    if (_initError != null || _controllerOrNull == null) {
      final bg = scheme.background ?? tokens.bgCanvas;
      final fg = scheme.foreground ?? tokens.textPrimary;
      return ColoredBox(
        key: ValueKey('terminal-fallback-${widget.session.id}'),
        color: bg,
        isAntiAlias: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FluentAppIcons.terminal,
                    size: 36,
                    color: tokens.statusError,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.termInitFailedTitle,
                    style: fluentText(
                      size: FluentFontSizes.headingSm,
                      weight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_initError ?? l10n.termUnknownError}',
                    textAlign: TextAlign.center,
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: fg.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FluentButton(
                    label: l10n.termSwitchToDebug,
                    icon: FluentAppIcons.bug,
                    variant: FluentButtonVariant.accent,
                    onPressed: () {
                      final cb = widget.onSwitchToDebug;
                      if (cb != null) {
                        cb();
                      } else {
                        widget.session.display.mode = SessionViewMode.debug;
                        widget.saveDisplay();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final scrollbar = _controller.scrollbar;
    final searchSnap = _controller.searchSnapshot;
    final cursor = GhosttyMouseMapper.toFlutterCursor(_controller.mouseShape);

    final searchCounter = searchSnap.totalMatches == 0
        ? (searchSnap.complete ? '0/0' : '...')
        : '${searchSnap.selectedIndex >= 0 ? searchSnap.selectedIndex + 1 : 0}/${searchSnap.totalMatches}${searchSnap.complete ? '' : '+'}';

    // RenderTerminal 已按终端动态配色覆盖整个视窗。
    return SizedBox.expand(
      child: Stack(
        children: [
          Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _handleKeyEvent,
            child: Listener(
              onPointerSignal: _handlePointerSignal,
              onPointerPanZoomUpdate: _handlePointerPanZoomUpdate,
              onPointerDown: _handlePointerDown,
              onPointerMove: _handlePointerMove,
              onPointerHover: _handlePointerHover,
              onPointerUp: _handlePointerUp,
              onPointerCancel: _handlePointerUp,
              child: MouseRegion(
                cursor: cursor,
                child: SizedBox.expand(
                  child: RepaintBoundary(
                    child: RenderTerminal(
                      key: _renderKey,
                      engine: _controller.engine,
                      scheme: scheme,
                      fontSize: display.fontSize,
                      repaintVersion: _controller.repaintVersion,
                      repaintListenable: _controller.repaintListenable,
                      hasFocus: _focusNode.hasFocus,
                      fixedCols: display.terminalFixedCols,
                      semanticHighlight: display.terminalSemanticHighlight,
                      showLineNumbers: display.lineNumbers,
                      showTimestamps: display.timestamps,
                      timestampMillis: display.timestampMillis,
                      gutterPadding: display.gutterPadding,
                      wideGutterPadding: display.wideGutterPadding,
                      searchMatches: searchSnap.viewportMatches,
                      composingText: _composingText,
                      padding: EdgeInsets.fromLTRB(
                        10,
                        8,
                        scrollbar.total > scrollbar.len ? 18 : 10,
                        8,
                      ),
                      onGridSizeChanged: (cols, rows, cw, ch) {
                        _controller.resize(
                          cols,
                          rows,
                          cellWidthPx: cw,
                          cellHeightPx: ch,
                        );
                      },
                      onCaretRectChanged: (rect) {
                        _lastCaretLocalRect = rect;
                        _syncImeGeometry();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 视觉响铃边缘闪烁
          if (_bellFlash)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: RectangularBorderPainter(
                    color: (scheme.warning ?? tokens.statusWarning)
                        .withValues(alpha: 0.7),
                    width: 2,
                  ),
                ),
              ),
            ),

          // 悬浮查找条（共享 SessionSearchBar）
          if (_searchVisible)
            Positioned(
              right: 12,
              top: 8,
              child: SessionSearchBar(
                controller: _searchController,
                focusNode: _searchFocus,
                hintText: l10n.termSearchPlaceholder,
                counterText: searchCounter,
                onChanged: _runSearch,
                onSubmitted: (_) => _controller.selectNextMatch(),
                onPrevious: _controller.selectNextMatch,
                onNext: _controller.selectPrevMatch,
                onClose: _closeSearch,
                canStep: searchSnap.totalMatches > 0,
                previousTooltip: l10n.termSearchPrevTooltip,
                nextTooltip: l10n.termSearchNextTooltip,
                inputWidth: 180,
              ),
            ),

          // 右侧原生回滚滚动条与非底部回滚提示胶囊：通过 scrollbarListenable 局部订阅，
          // 流式日志输出时不再触发主终端视图整树 setState。
          Positioned.fill(
            child: ValueListenableBuilder<TerminalScrollbarSnapshot>(
              valueListenable: _controller.scrollbarListenable,
              builder: (context, bar, _) {
                final showBar = bar.total > bar.len;
                if (!showBar && bar.isAtBottom) return const SizedBox.shrink();
                return Stack(
                  children: [
                    if (showBar)
                      Positioned(
                        top: 2,
                        right: 2,
                        bottom: 2,
                        width: 10,
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerSignal: _handlePointerSignal,
                          onPointerPanZoomUpdate: _handlePointerPanZoomUpdate,
                          child: _TerminalScrollbar(
                            scrollbar: bar,
                            trackColor:
                                scheme.scrollbarTrack ??
                                tokens.textPrimary.withValues(alpha: 0.06),
                            thumbColor:
                                scheme.scrollbarThumb ??
                                tokens.textSecondary.withValues(alpha: 0.45),
                            onScrollToRow: _controller.scrollToRow,
                          ),
                        ),
                      ),
                    if (!bar.isAtBottom)
                      Positioned(
                        right: showBar ? 22 : 16,
                        bottom: 14,
                        child: FluentButton(
                          label: l10n.termJumpToLatestBelow(bar.linesBelow),
                          icon: FluentAppIcons.arrowDown,
                          variant: FluentButtonVariant.accent,
                          onPressed: _controller.scrollToBottom,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),

          // 右键菜单锚点
          sessionMenuAnchor(_contextMenuItems),
        ],
      ),
    );
  }

  Future<void> _clearRawHistory() async {
    try {
      await widget.session.clear();
    } catch (error) {
      if (mounted) {
        showFluentToast(
          context.l10n.commClearHistoryFailed('$error'),
          kind: FluentToastKind.error,
        );
      }
    }
  }

  void _zoomDelta(double delta) {
    final handler = widget.onZoomDelta;
    if (handler != null) {
      handler(delta);
      return;
    }
    _setFontSize((display.fontSize + delta).clamp(8.0, 32.0));
  }

  List<FluentMenuEntry<void>> _contextMenuItems() {
    final l10n = context.l10n;
    return buildSessionContextMenu(
      l10n: l10n,
      session: widget.session,
      onModeChanged: (mode) {
        if (widget.commands != null) {
          widget.commands!.requestMode(mode);
        } else if (mode == SessionViewMode.debug &&
            widget.onSwitchToDebug != null) {
          widget.onSwitchToDebug!();
        } else if (display.mode != mode) {
          display.mode = mode;
          widget.saveDisplay();
        }
      },
      clipboardAndSearchItems: [
        sessionMenuCommand(
          l10n.termMenuCopySelection,
          _controller.hasSelection ? () => unawaited(_copySelection()) : null,
        ),
        sessionMenuCommand(
          l10n.termMenuPaste,
          () => unawaited(_pasteClipboard()),
        ),
        sessionMenuCommand(l10n.commonSelectAll, _controller.selectAll),
        sessionMenuCommand(
          _searchVisible
              ? l10n.commSearchCloseTooltip
              : l10n.commMenuFindShortcut,
          _searchVisible ? _closeSearch : _openSearch,
        ),
      ],
      modeSpecificItems: [
        sessionSubmenu(l10n.termMenuOptions, [
          sessionMenuCheck(
            l10n.termMenuLocalEcho,
            display.terminalLocalEcho,
            () {
              display.terminalLocalEcho = !display.terminalLocalEcho;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          sessionMenuCheck(
            l10n.termMenuImplicitCrOnLf,
            display.terminalImplicitCrOnLf,
            () {
              display.terminalImplicitCrOnLf = !display.terminalImplicitCrOnLf;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          sessionMenuCheck(
            l10n.termMenuForceBracketedPaste,
            display.terminalBracketedPaste,
            () {
              display.terminalBracketedPaste = !display.terminalBracketedPaste;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          sessionMenuCheck(
            l10n.termMenuSemanticHighlight,
            display.terminalSemanticHighlight,
            () {
              display.terminalSemanticHighlight =
                  !display.terminalSemanticHighlight;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          const FluentMenuDivider(),
          sessionSubmenu(l10n.termMenuEnterEol, [
            for (final seq in TerminalEnterSequence.values)
              sessionMenuCheck(
                seq.label,
                display.terminalEnterSequence == seq,
                () {
                  if (display.terminalEnterSequence == seq) return;
                  display.terminalEnterSequence = seq;
                  widget.saveDisplay();
                  setState(() {});
                },
              ),
          ]),
        ]),
        sessionSubmenu(l10n.termMenuColumns, [
          sessionMenuCheck(
            l10n.termMenuColsAuto,
            display.terminalFixedCols == null,
            () {
              display.terminalFixedCols = null;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          sessionMenuCheck(
            l10n.termMenuCols80,
            display.terminalFixedCols == 80,
            () {
              display.terminalFixedCols = 80;
              widget.saveDisplay();
              setState(() {});
            },
          ),
          sessionMenuCheck(
            l10n.termMenuCols120,
            display.terminalFixedCols == 120,
            () {
              display.terminalFixedCols = 120;
              widget.saveDisplay();
              setState(() {});
            },
          ),
        ]),
      ],
      includeDirectionMarks: false,
      onMutateGutter: (mutate) {
        setState(mutate);
        widget.saveDisplay();
      },
      onZoomDelta: _zoomDelta,
      terminalExportItems: [
        sessionMenuCommand(
          l10n.termMenuExportPlain,
          () => unawaited(_exportTerminal(TerminalExportFormat.plain)),
        ),
        sessionMenuCommand(
          l10n.termMenuExportVt,
          () => unawaited(_exportTerminal(TerminalExportFormat.vt)),
        ),
        sessionMenuCommand(
          l10n.termMenuExportHtml,
          () => unawaited(_exportTerminal(TerminalExportFormat.html)),
        ),
      ],
      onExportRawHistory: (fmt) => unawaited(
        exportSessionRawHistory(
          session: widget.session,
          format: fmt,
          isMounted: () => mounted,
          l10n: l10n,
        ),
      ),
      clearItems: [
        sessionMenuCommand(l10n.termMenuClearScreen, _controller.clearScreen),
        sessionMenuCommand(
          l10n.termMenuResetTerminal,
          _controller.resetTerminal,
        ),
        sessionMenuCommand(
          l10n.commMenuClearSession,
          () => unawaited(_clearRawHistory()),
          shortcut: widget.commands == null ? null : SessionShortcuts.clear,
        ),
      ],
      onRecoverHistory: () => unawaited(widget.session.history.recover()),
      layoutActions: SessionPaneScope.layoutActionsOf(context),
      layoutMenu: widget.layoutMenu,
    );
  }
}

class _SessionImeClient with TextInputClient, DeltaTextInputClient {
  _SessionImeClient({
    required this.onComposingChanged,
    required this.onCommitText,
  });

  final void Function(String composing) onComposingChanged;
  final void Function(String committed) onCommitText;

  TextEditingValue _current = TextEditingValue.empty;

  @override
  TextEditingValue? get currentTextEditingValue => _current;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  void updateEditingValueWithDeltas(List<TextEditingDelta> textEditingDeltas) {
    var next = _current;
    for (final delta in textEditingDeltas) {
      next = delta.apply(next);
    }
    _applyEditingValue(next);
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    _applyEditingValue(value);
  }

  void _applyEditingValue(TextEditingValue next) {
    _current = next;

    final composing = next.composing;
    if (composing.isValid && !composing.isCollapsed) {
      final compText = next.text.substring(composing.start, composing.end);
      onComposingChanged(compText);
      return;
    }

    final committed = next.text;
    _current = TextEditingValue.empty;
    if (committed.isNotEmpty) {
      onCommitText(committed);
    } else {
      onComposingChanged('');
    }
  }

  @override
  void performAction(TextInputAction action) {}

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() {}
}

/// 终端模式右侧轻量垂直滚动条，直接映射 `GhosttyTerminalScrollbar` 视口行偏移。
class _TerminalScrollbar extends StatefulWidget {
  const _TerminalScrollbar({
    required this.scrollbar,
    required this.trackColor,
    required this.thumbColor,
    required this.onScrollToRow,
  });

  final TerminalScrollbarSnapshot scrollbar;
  final Color trackColor;
  final Color thumbColor;
  final ValueChanged<int> onScrollToRow;

  @override
  State<_TerminalScrollbar> createState() => _TerminalScrollbarState();
}

class _TerminalScrollbarState extends State<_TerminalScrollbar> {
  bool _hovering = false;
  bool _dragging = false;
  double _dragOffset = 0;
  int? _lockedMaxOffset;
  final StableScrollbarThumbModel _thumbModel = StableScrollbarThumbModel();

  void _endDrag() {
    if (!_dragging) return;
    _thumbModel.endDrag();
    _lockedMaxOffset = null;
    setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) {
    final sb = widget.scrollbar;
    if (sb.total <= sb.len || sb.maxOffset <= 0) {
      if (!_dragging) _thumbModel.reset();
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final trackHeight = constraints.maxHeight;
        if (trackHeight <= 0) return const SizedBox.shrink();

        final thumbHeight = _thumbModel.resolveThumbLength(
          trackLength: trackHeight,
          rawRatio: sb.len / sb.total,
        );
        final travel = (trackHeight - thumbHeight).clamp(0.0, trackHeight);
        final effectiveMaxOffset = _dragging
            ? (_lockedMaxOffset ?? sb.maxOffset)
            : sb.maxOffset;
        final ratio = effectiveMaxOffset > 0
            ? (sb.offset / effectiveMaxOffset).clamp(0.0, 1.0)
            : 1.0;
        final thumbTop = travel * ratio;

        void seekToLocalY(double localY, double offset) {
          if (travel <= 0) return;
          final targetRatio = ((localY - offset) / travel).clamp(0.0, 1.0);
          widget.onScrollToRow((targetRatio * sb.maxOffset).round());
        }

        return MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: (d) => seekToLocalY(d.localPosition.dy, thumbHeight / 2),
            onVerticalDragStart: (d) {
              _thumbModel.beginDrag(fallbackThumbLength: thumbHeight);
              _lockedMaxOffset = sb.maxOffset;
              setState(() => _dragging = true);
              final y = d.localPosition.dy;
              final onThumb = y >= thumbTop && y <= thumbTop + thumbHeight;
              _dragOffset = onThumb ? y - thumbTop : thumbHeight / 2;
              if (!onThumb) {
                seekToLocalY(y, _dragOffset);
              }
            },
            onVerticalDragUpdate: (d) =>
                seekToLocalY(d.localPosition.dy, _dragOffset),
            onVerticalDragEnd: (_) => _endDrag(),
            onVerticalDragCancel: _endDrag,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: (_hovering || _dragging)
                    ? widget.trackColor
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: thumbTop,
                    height: thumbHeight,
                    child: AnimatedPadding(
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.symmetric(
                        horizontal: (_hovering || _dragging) ? 1.5 : 3.0,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: (_hovering || _dragging)
                              ? widget.thumbColor.withValues(alpha: 0.85)
                              : widget.thumbColor,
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
  }
}
