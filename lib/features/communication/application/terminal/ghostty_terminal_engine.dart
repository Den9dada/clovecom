import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../../src/third_party/ghostty_vt.g.dart' as vt;
import 'ghostty_key_mapper.dart';
import 'terminal_engine.dart';

export 'terminal_engine.dart';

part 'ghostty_native_bundle.dart';

/// `libghostty-vt` 运行时版本与特性信息。
class GhosttyRuntimeInfo {
  const GhosttyRuntimeInfo({
    required this.version,
    required this.major,
    required this.minor,
    required this.patch,
    required this.simd,
  });

  final String version;
  final int major;
  final int minor;
  final int patch;
  final bool simd;
}

typedef _WritePtyNativeFn =
    ffi.Void Function(
      ffi.Pointer<vt.GhosttyTerminalImpl>,
      ffi.Pointer<ffi.Void>,
      ffi.Pointer<ffi.Uint8>,
      ffi.Size,
    );
typedef _BellNativeFn =
    ffi.Void Function(
      ffi.Pointer<vt.GhosttyTerminalImpl>,
      ffi.Pointer<ffi.Void>,
    );
typedef _TitleChangedNativeFn =
    ffi.Void Function(
      ffi.Pointer<vt.GhosttyTerminalImpl>,
      ffi.Pointer<ffi.Void>,
    );
typedef _RenderHoldNativeFn =
    ffi.Void Function(
      ffi.Pointer<vt.GhosttyTerminalImpl>,
      ffi.Pointer<ffi.Void>,
      ffi.Bool,
    );

/// `libghostty-vt` 1.0.1 原生终端引擎封装（`TerminalEngine` 的生产 FFI adapter）。
///
/// 先校验动态库再分配原生资源，构造任一步骤失败均精确回滚释放，
/// 并由 `Finalizer` 兜底；复用全部 native 临时查询缓冲区避免高频 malloc/free。
class GhosttyTerminalEngine implements TerminalEngine {
  GhosttyTerminalEngine({
    int cols = 80,
    int rows = 24,
    int scrollbackMaxBytes = defaultScrollbackMaxBytes,
    this.onRenderHoldChanged,
    this.onBell,
    this.onTitleChanged,
  }) : _cols = cols,
       _rows = rows {
    try {
      verifyRuntimeLibrary();
    } catch (error) {
      if (error is TerminalUnavailableException) rethrow;
      throw TerminalUnavailableException('libghostty-vt 动态库校验失败', error);
    }

    try {
      _native.allocateScratchpads();
      _initNativeHandles(cols: cols, rows: rows);
      setScrollbackMaxBytes(scrollbackMaxBytes);
      _configureNativeDefaults();
      _attachNativeCallbacks();
      _rowsData = List<TerminalRowSnapshot?>.filled(rows, null, growable: true);
      _finalizer.attach(this, _native, detach: this);
    } catch (error) {
      _native.dispose();
      if (error is TerminalUnavailableException) rethrow;
      throw TerminalUnavailableException('libghostty-vt 终端引擎初始化失败', error);
    }
  }

  static final Finalizer<_GhosttyNativeBundle> _finalizer = Finalizer(
    (bundle) => bundle.dispose(),
  );

  void _initNativeHandles({required int cols, required int rows}) {
    final termOut = calloc<ffi.Pointer<vt.GhosttyTerminalImpl>>();
    final stateOut = calloc<ffi.Pointer<vt.GhosttyRenderStateImpl>>();
    final rowIterOut =
        calloc<ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl>>();
    final cellsOut = calloc<ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl>>();
    final keyEncOut = calloc<ffi.Pointer<vt.GhosttyKeyEncoderImpl>>();
    final keyEvtOut = calloc<ffi.Pointer<vt.GhosttyKeyEventImpl>>();
    final mouseEncOut = calloc<ffi.Pointer<vt.GhosttyMouseEncoderImpl>>();
    final mouseEvtOut = calloc<ffi.Pointer<vt.GhosttyMouseEventImpl>>();
    final searchOut = calloc<ffi.Pointer<vt.GhosttySearchImpl>>();
    final gestureOut = calloc<ffi.Pointer<vt.GhosttySelectionGestureImpl>>();
    final pressEvtOut =
        calloc<ffi.Pointer<vt.GhosttySelectionGestureEventImpl>>();
    final dragEvtOut =
        calloc<ffi.Pointer<vt.GhosttySelectionGestureEventImpl>>();
    final releaseEvtOut =
        calloc<ffi.Pointer<vt.GhosttySelectionGestureEventImpl>>();
    final autoscrollEvtOut =
        calloc<ffi.Pointer<vt.GhosttySelectionGestureEventImpl>>();
    try {
      _check(
        vt.ghostty_terminal_new(ffi.nullptr, termOut, cols, rows),
        'ghostty_terminal_new',
      );
      _native.terminal = termOut.value;

      _check(
        vt.ghostty_render_state_new(ffi.nullptr, stateOut),
        'ghostty_render_state_new',
      );
      _native.renderState = stateOut.value;

      _check(
        vt.ghostty_render_state_row_iterator_new(ffi.nullptr, rowIterOut),
        'ghostty_render_state_row_iterator_new',
      );
      _native.rowIter = rowIterOut.value;
      _native.rowIterHolder =
          calloc<ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl>>()
            ..value = _rowIter;

      _check(
        vt.ghostty_render_state_row_cells_new(ffi.nullptr, cellsOut),
        'ghostty_render_state_row_cells_new',
      );
      _native.rowCells = cellsOut.value;
      _native.rowCellsHolder =
          calloc<ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl>>()
            ..value = _rowCells;

      _check(
        vt.ghostty_key_encoder_new(ffi.nullptr, keyEncOut),
        'ghostty_key_encoder_new',
      );
      _native.keyEncoder = keyEncOut.value;

      _check(
        vt.ghostty_key_event_new(ffi.nullptr, keyEvtOut),
        'ghostty_key_event_new',
      );
      _native.keyEvent = keyEvtOut.value;

      _check(
        vt.ghostty_mouse_encoder_new(ffi.nullptr, mouseEncOut),
        'ghostty_mouse_encoder_new',
      );
      _native.mouseEncoder = mouseEncOut.value;

      _check(
        vt.ghostty_mouse_event_new(ffi.nullptr, mouseEvtOut),
        'ghostty_mouse_event_new',
      );
      _native.mouseEvent = mouseEvtOut.value;

      _check(
        vt.ghostty_search_new(ffi.nullptr, searchOut, _terminal),
        'ghostty_search_new',
      );
      _native.search = searchOut.value;

      _check(
        vt.ghostty_selection_gesture_new(ffi.nullptr, gestureOut),
        'ghostty_selection_gesture_new',
      );
      _native.selectionGesture = gestureOut.value;

      _check(
        vt.ghostty_selection_gesture_event_new(
          ffi.nullptr,
          pressEvtOut,
          vt.GhosttySelectionGestureEventType
              .GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS,
        ),
        'ghostty_selection_gesture_event_new(PRESS)',
      );
      _native.gesturePressEvent = pressEvtOut.value;

      _check(
        vt.ghostty_selection_gesture_event_new(
          ffi.nullptr,
          dragEvtOut,
          vt.GhosttySelectionGestureEventType
              .GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG,
        ),
        'ghostty_selection_gesture_event_new(DRAG)',
      );
      _native.gestureDragEvent = dragEvtOut.value;

      _check(
        vt.ghostty_selection_gesture_event_new(
          ffi.nullptr,
          releaseEvtOut,
          vt.GhosttySelectionGestureEventType
              .GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE,
        ),
        'ghostty_selection_gesture_event_new(RELEASE)',
      );
      _native.gestureReleaseEvent = releaseEvtOut.value;

      _check(
        vt.ghostty_selection_gesture_event_new(
          ffi.nullptr,
          autoscrollEvtOut,
          vt.GhosttySelectionGestureEventType
              .GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_AUTOSCROLL_TICK,
        ),
        'ghostty_selection_gesture_event_new(AUTOSCROLL_TICK)',
      );
      _native.gestureAutoscrollEvent = autoscrollEvtOut.value;
    } finally {
      calloc.free(termOut);
      calloc.free(stateOut);
      calloc.free(rowIterOut);
      calloc.free(cellsOut);
      calloc.free(keyEncOut);
      calloc.free(keyEvtOut);
      calloc.free(mouseEncOut);
      calloc.free(mouseEvtOut);
      calloc.free(searchOut);
      calloc.free(gestureOut);
      calloc.free(pressEvtOut);
      calloc.free(dragEvtOut);
      calloc.free(releaseEvtOut);
      calloc.free(autoscrollEvtOut);
    }
  }

  void _configureNativeDefaults() {
    // 默认开启鼠标移动去重
    _boolBuf.value = true;
    vt.ghostty_mouse_encoder_set(
      _mouseEncoder,
      vt.GhosttyMouseEncoderOption.GHOSTTY_MOUSE_ENCODER_OPT_TRACK_LAST_CELL,
      _boolBuf.cast(),
    );

    // 默认搜索命中时自动滚屏定位
    _u32Buf.value =
        vt.GhosttySearchScroll.GHOSTTY_SEARCH_SCROLL_IF_NEEDED.value;
    vt.ghostty_search_set(
      _search,
      vt.GhosttySearchOption.GHOSTTY_SEARCH_OPT_SELECT_SCROLL,
      _u32Buf.cast(),
    );

    // 配置原生选区手势的双击/三击时间间隔（500ms）与像素容差（6px）
    _u64Buf.value = 500 * 1000 * 1000;
    vt.ghostty_selection_gesture_event_set(
      _gesturePressEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_INTERVAL_NS,
      _u64Buf.cast(),
    );
    final distBuf = calloc<ffi.Double>()..value = 6.0;
    try {
      vt.ghostty_selection_gesture_event_set(
        _gesturePressEvent,
        vt.GhosttySelectionGestureEventOption
            .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_DISTANCE,
        distBuf.cast(),
      );
    } finally {
      calloc.free(distBuf);
    }
  }

  void _attachNativeCallbacks() {
    // 注册原生 Effects 回调（同 isolate 同步触发）
    _native.writePtyCallable =
        ffi.NativeCallable<_WritePtyNativeFn>.isolateLocal(_onNativeWritePty);
    _native.bellCallable = ffi.NativeCallable<_BellNativeFn>.isolateLocal(
      _onNativeBell,
    );
    _native.titleChangedCallable =
        ffi.NativeCallable<_TitleChangedNativeFn>.isolateLocal(
          _onNativeTitleChanged,
        );
    _native.renderHoldCallable =
        ffi.NativeCallable<_RenderHoldNativeFn>.isolateLocal(
          _onNativeRenderHold,
        );

    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_WRITE_PTY,
      _native.writePtyCallable!.nativeFunction.cast(),
    );
    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_BELL,
      _native.bellCallable!.nativeFunction.cast(),
    );
    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_TITLE_CHANGED,
      _native.titleChangedCallable!.nativeFunction.cast(),
    );
    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_RENDER_HOLD,
      _native.renderHoldCallable!.nativeFunction.cast(),
    );
  }

  /// 默认单会话原生回滚内存上限（16 MB）。
  static const int defaultScrollbackMaxBytes = 16 * 1024 * 1024;

  /// 单次 FFI 写入原生 `writeBuf` 的固定分块上限（64 KiB），
  /// 防止大批量回放/刷新导致原生 scratchpad 永久膨胀至数 MiB。
  static const int maxWriteChunkBytes = 64 * 1024;

  /// DEC Private Mode 2004（Bracketed Paste），按 modes.h 编码规则 `value & 0x7FFF`。
  static const int _modeBracketedPaste = 2004;

  static GhosttyRuntimeInfo? _verifiedRuntime;

  /// 校验已加载的 `ghostty-vt.dll` 版本与核心编译特性（进程生命周期内仅执行一次）。
  static GhosttyRuntimeInfo verifyRuntimeLibrary() {
    final cached = _verifiedRuntime;
    if (cached != null) return cached;

    final verPtr = vt.ghostty_version();
    final version = verPtr == ffi.nullptr
        ? ''
        : verPtr.cast<Utf8>().toDartString();

    final sizeBuf = calloc<ffi.Size>();
    final boolBuf = calloc<ffi.Bool>();
    try {
      _check(
        vt.ghostty_build_info(
          vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_VERSION_MAJOR,
          sizeBuf.cast(),
        ),
        'ghostty_build_info(VERSION_MAJOR)',
      );
      final major = sizeBuf.value;
      _check(
        vt.ghostty_build_info(
          vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_VERSION_MINOR,
          sizeBuf.cast(),
        ),
        'ghostty_build_info(VERSION_MINOR)',
      );
      final minor = sizeBuf.value;
      _check(
        vt.ghostty_build_info(
          vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_VERSION_PATCH,
          sizeBuf.cast(),
        ),
        'ghostty_build_info(VERSION_PATCH)',
      );
      final patch = sizeBuf.value;

      if (major != vt.GHOSTTY_VT_VERSION_MAJOR) {
        throw StateError(
          'libghostty-vt ABI 主版本不匹配：期望 ${vt.GHOSTTY_VT_VERSION_MAJOR}，实际 $major ($version)',
        );
      }

      const requiredFeatures = [
        (
          vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_FEATURE_RENDER_STATE,
          'render_state',
        ),
        (vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_FEATURE_SEARCH, 'search'),
        (vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_FEATURE_SELECTION, 'selection'),
        (vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_FEATURE_FORMATTER, 'formatter'),
        (
          vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_FEATURE_INPUT_ENCODE,
          'input_encode',
        ),
      ];
      for (final (feature, name) in requiredFeatures) {
        _check(
          vt.ghostty_build_info(feature, boolBuf.cast()),
          'ghostty_build_info($name)',
        );
        if (!boolBuf.value) {
          throw StateError('libghostty-vt 缺少必需编译特性：$name');
        }
      }

      var simd = false;
      if (vt.ghostty_build_info(
            vt.GhosttyBuildInfo.GHOSTTY_BUILD_INFO_SIMD,
            boolBuf.cast(),
          ) ==
          vt.GhosttyResult.GHOSTTY_SUCCESS) {
        simd = boolBuf.value;
      }

      final info = GhosttyRuntimeInfo(
        version: version,
        major: major,
        minor: minor,
        patch: patch,
        simd: simd,
      );
      _verifiedRuntime = info;
      return info;
    } finally {
      calloc.free(sizeBuf);
      calloc.free(boolBuf);
    }
  }

  final void Function(bool held)? onRenderHoldChanged;
  final void Function()? onBell;
  final void Function(String title)? onTitleChanged;

  final _GhosttyNativeBundle _native = _GhosttyNativeBundle();

  ffi.Pointer<vt.GhosttyTerminalImpl> get _terminal => _native.terminal!;
  ffi.Pointer<vt.GhosttyRenderStateImpl> get _renderState =>
      _native.renderState!;
  ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl> get _rowIter =>
      _native.rowIter!;
  ffi.Pointer<ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl>>
  get _rowIterHolder => _native.rowIterHolder!;
  ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl> get _rowCells =>
      _native.rowCells!;
  ffi.Pointer<ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl>>
  get _rowCellsHolder => _native.rowCellsHolder!;
  ffi.Pointer<vt.GhosttyKeyEncoderImpl> get _keyEncoder => _native.keyEncoder!;
  ffi.Pointer<vt.GhosttyKeyEventImpl> get _keyEvent => _native.keyEvent!;
  ffi.Pointer<vt.GhosttyMouseEncoderImpl> get _mouseEncoder =>
      _native.mouseEncoder!;
  ffi.Pointer<vt.GhosttyMouseEventImpl> get _mouseEvent => _native.mouseEvent!;
  ffi.Pointer<vt.GhosttySearchImpl> get _search => _native.search!;
  ffi.Pointer<vt.GhosttySelectionGestureImpl> get _selectionGesture =>
      _native.selectionGesture!;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl> get _gesturePressEvent =>
      _native.gesturePressEvent!;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl> get _gestureDragEvent =>
      _native.gestureDragEvent!;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl> get _gestureReleaseEvent =>
      _native.gestureReleaseEvent!;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl>
  get _gestureAutoscrollEvent => _native.gestureAutoscrollEvent!;

  ffi.Pointer<ffi.Uint32> get _u32Buf => _native.u32Buf!;
  ffi.Pointer<ffi.Uint16> get _u16Buf => _native.u16Buf!;
  ffi.Pointer<ffi.Uint64> get _u64Buf => _native.u64Buf!;
  ffi.Pointer<ffi.Size> get _sizeBuf => _native.sizeBuf!;
  ffi.Pointer<ffi.Bool> get _boolBuf => _native.boolBuf!;
  ffi.Pointer<vt.GhosttyRenderStateCursor> get _cursorBuf => _native.cursorBuf!;
  ffi.Pointer<vt.GhosttyRenderStateColors> get _colorsBuf => _native.colorsBuf!;
  ffi.Pointer<vt.GhosttyRenderStateRowId> get _rowIdBuf => _native.rowIdBuf!;
  ffi.Pointer<vt.GhosttyRenderStateRowSelection> get _rowSelBuf =>
      _native.rowSelBuf!;
  ffi.Pointer<_GhosttyCellsView> get _cellsViewBuf => _native.cellsViewBuf!;
  ffi.Pointer<vt.GhosttyStyle> get _styleBuf => _native.styleBuf!;
  ffi.Pointer<vt.GhosttyTerminalScrollbar> get _scrollbarBuf =>
      _native.scrollbarBuf!;
  ffi.Pointer<vt.GhosttyTerminalScrollViewport> get _scrollViewportBuf =>
      _native.scrollViewportBuf!;
  ffi.Pointer<vt.GhosttyTerminalModeConfig> get _modeConfigBuf =>
      _native.modeConfigBuf!;
  ffi.Pointer<vt.GhosttyString> get _stringBuf => _native.stringBuf!;
  ffi.Pointer<vt.GhosttyBuffer> get _utf8StructBuf => _native.utf8StructBuf!;
  ffi.Pointer<ffi.Uint8> get _utf8BytesBuf => _native.utf8BytesBuf!;
  ffi.Pointer<ffi.Uint8> get _keyUtf8Buf => _native.keyUtf8Buf!;
  ffi.Pointer<ffi.Uint8> get _encodeOutBuf => _native.encodeOutBuf!;
  int get _encodeOutCap => _native.encodeOutCap;
  ffi.Pointer<vt.GhosttyMouseEncoderSize> get _mouseSizeBuf =>
      _native.mouseSizeBuf!;
  ffi.Pointer<vt.GhosttyMousePosition> get _mousePosBuf => _native.mousePosBuf!;
  ffi.Pointer<vt.GhosttyPoint> get _pointBuf => _native.pointBuf!;
  ffi.Pointer<vt.GhosttyPointCoordinate> get _coordBuf => _native.coordBuf!;
  ffi.Pointer<vt.GhosttyPointCoordinate> get _coordBuf2 => _native.coordBuf2!;
  ffi.Pointer<vt.GhosttyGridRef> get _gridRefBuf => _native.gridRefBuf!;
  ffi.Pointer<vt.GhosttySelection> get _selectionBuf => _native.selectionBuf!;
  ffi.Pointer<vt.GhosttySelection> get _selectedMatchBuf =>
      _native.selectedMatchBuf!;
  ffi.Pointer<vt.GhosttySelectionBuffer> get _selectionListBuf =>
      _native.selectionListBuf!;
  ffi.Pointer<vt.GhosttySurfacePosition> get _surfacePosBuf =>
      _native.surfacePosBuf!;
  ffi.Pointer<vt.GhosttySelectionGestureGeometry> get _gestureGeomBuf =>
      _native.gestureGeomBuf!;
  ffi.Pointer<ffi.Uint8> get _writeBuf => _native.writeBuf!;
  int get _writeBufCap => _native.writeBufCap;

  bool _disposed = false;
  int _cols;
  int _rows;
  int _rowVersionCounter = 0;
  int _colorsVersion = 0;
  bool _renderHeld = false;
  int _bellCount = 0;
  String _title = '';
  String _searchQuery = '';
  bool _mouseEncoderDirty = true;
  bool _hadRowSelections = false;

  final List<Uint8List> _pendingPtyWrites = <Uint8List>[];
  static const int _maxRowTimestamps = 8192;
  final LinkedHashMap<(int, int), DateTime> _rowTimestamps = LinkedHashMap();
  static const int _maxCachedRowSnapshots = 512;
  final LinkedHashMap<(int, int), ({Uint64List rawCells, TerminalRowSnapshot snapshot})>
  _rowSnapshotCache = LinkedHashMap();

  late List<TerminalRowSnapshot?> _rowsData;
  TerminalCursorSnapshot _cursor = TerminalCursorSnapshot.hidden;
  TerminalScrollbarSnapshot _scrollbar = TerminalScrollbarSnapshot.empty;
  TerminalColorsSnapshot? _colors;

  @override
  bool get disposed => _disposed;
  @override
  int get cols => _cols;
  @override
  int get rows => _rows;
  @override
  List<TerminalRowSnapshot?> get rowsData => _rowsData;
  @override
  TerminalCursorSnapshot get cursor => _cursor;
  @override
  TerminalScrollbarSnapshot get scrollbar => _scrollbar;
  @override
  TerminalColorsSnapshot? get colors => _colors;
  @override
  bool get renderHeld => _renderHeld;
  @override
  int get bellCount => _bellCount;
  @override
  String get title => _title;
  @override
  String get searchQuery => _searchQuery;

  // ===== Native Effects 回调 =====

  void _onNativeWritePty(
    ffi.Pointer<vt.GhosttyTerminalImpl> terminal,
    ffi.Pointer<ffi.Void> userdata,
    ffi.Pointer<ffi.Uint8> data,
    int len,
  ) {
    if (_disposed || len <= 0 || data == ffi.nullptr) return;
    _pendingPtyWrites.add(Uint8List.fromList(data.asTypedList(len)));
  }

  void _onNativeBell(
    ffi.Pointer<vt.GhosttyTerminalImpl> terminal,
    ffi.Pointer<ffi.Void> userdata,
  ) {
    if (_disposed) return;
    _bellCount++;
    onBell?.call();
  }

  void _onNativeTitleChanged(
    ffi.Pointer<vt.GhosttyTerminalImpl> terminal,
    ffi.Pointer<ffi.Void> userdata,
  ) {
    if (_disposed) return;
    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_TITLE,
          _stringBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      final len = _stringBuf.ref.len;
      final ptr = _stringBuf.ref.ptr;
      _title = (len > 0 && ptr != ffi.nullptr)
          ? utf8.decode(ptr.asTypedList(len), allowMalformed: true)
          : '';
      onTitleChanged?.call(_title);
    }
  }

  void _onNativeRenderHold(
    ffi.Pointer<vt.GhosttyTerminalImpl> terminal,
    ffi.Pointer<ffi.Void> userdata,
    bool held,
  ) {
    if (_disposed) return;
    _renderHeld = held;
    onRenderHoldChanged?.call(held);
  }

  /// 取出并清空最近一次 `writeBytes` 触发的终端自动应答字节列表（如 DSR/DA 回包）。
  @override
  List<Uint8List> takePendingPtyWrites() {
    if (_pendingPtyWrites.isEmpty) return const [];
    final out = List<Uint8List>.from(_pendingPtyWrites);
    _pendingPtyWrites.clear();
    return out;
  }

  /// 清空待发送的自动应答队列（用于历史回放阶段，避免重放旧查询回包）。
  @override
  void clearPendingPtyWrites() {
    _pendingPtyWrites.clear();
  }

  /// 设置原生回滚内存字节上限。
  @override
  void setScrollbackMaxBytes(int maxBytes) {
    if (_disposed) return;
    _sizeBuf.value = maxBytes < 0 ? 0 : maxBytes;
    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_BYTES,
      _sizeBuf.cast(),
    );
  }

  /// 同步宿主主题默认色到终端（作为 OSC 4/10/11/12 动态改色的基础）。
  @override
  void syncDefaultColors({
    required int foregroundRgb,
    required int backgroundRgb,
    int? cursorRgb,
    required List<int> ansi16Rgb,
  }) {
    if (_disposed) return;
    final rgbPtr = calloc<vt.GhosttyColorRgb>();
    final palettePtr = calloc<vt.GhosttyColorRgb>(256);
    try {
      _writeRgb(rgbPtr.ref, foregroundRgb);
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND,
        rgbPtr.cast(),
      );

      _writeRgb(rgbPtr.ref, backgroundRgb);
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND,
        rgbPtr.cast(),
      );

      if (cursorRgb != null) {
        _writeRgb(rgbPtr.ref, cursorRgb);
        vt.ghostty_terminal_set(
          _terminal,
          vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_COLOR_CURSOR,
          rgbPtr.cast(),
        );
      } else {
        vt.ghostty_terminal_set(
          _terminal,
          vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_COLOR_CURSOR,
          ffi.nullptr,
        );
      }

      for (var i = 0; i < 256; i++) {
        if (i < 16 && i < ansi16Rgb.length) {
          _writeRgb(palettePtr[i], ansi16Rgb[i]);
        } else if (i >= 16 && i <= 231) {
          final n = i - 16;
          final r = n ~/ 36;
          final g = (n % 36) ~/ 6;
          final b = n % 6;
          int level(int v) => v == 0 ? 0 : 55 + v * 40;
          palettePtr[i]
            ..r = level(r)
            ..g = level(g)
            ..b = level(b);
        } else if (i >= 232) {
          final gray = 8 + (i - 232) * 10;
          palettePtr[i]
            ..r = gray
            ..g = gray
            ..b = gray;
        }
      }
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_COLOR_PALETTE,
        palettePtr.cast(),
      );
      // 立即刷新渲染态有效配色快照，确保主题切换当帧即刻生效
      syncRenderState();
    } finally {
      calloc.free(rgbPtr);
      calloc.free(palettePtr);
    }
  }

  static void _writeRgb(vt.GhosttyColorRgb target, int rgb) {
    target
      ..r = (rgb >> 16) & 0xFF
      ..g = (rgb >> 8) & 0xFF
      ..b = rgb & 0xFF;
  }

  static int _packRgb(vt.GhosttyColorRgb c) =>
      ((c.r & 0xFF) << 16) | ((c.g & 0xFF) << 8) | (c.b & 0xFF);

  /// 向终端写入原始字节；可选将孤立 `\n` 转为 `\r\n`（适配仅输出 LF 的嵌入式固件）。
  @override
  void writeBytes(List<int> bytes, {bool implicitCrOnLf = false}) {
    if (_disposed || bytes.isEmpty) return;
    List<int> payload = bytes;
    if (implicitCrOnLf) {
      var lfCount = 0;
      for (var i = 0; i < bytes.length; i++) {
        if (bytes[i] == 0x0A && (i == 0 || bytes[i - 1] != 0x0D)) {
          lfCount++;
        }
      }
      if (lfCount > 0) {
        final expanded = Uint8List(bytes.length + lfCount);
        var out = 0;
        for (var i = 0; i < bytes.length; i++) {
          final b = bytes[i];
          if (b == 0x0A && (i == 0 || bytes[i - 1] != 0x0D)) {
            expanded[out++] = 0x0D;
          }
          expanded[out++] = b;
        }
        payload = expanded;
      }
    }
    final total = payload.length;
    final chunkCap = total < maxWriteChunkBytes ? total : maxWriteChunkBytes;
    _ensureWriteCapacity(chunkCap);
    final nativeView = _writeBuf.asTypedList(_writeBufCap);
    var offset = 0;
    while (offset < total) {
      final end = (offset + maxWriteChunkBytes) < total
          ? (offset + maxWriteChunkBytes)
          : total;
      final len = end - offset;
      nativeView.setRange(0, len, payload, offset);
      vt.ghostty_terminal_vt_write(_terminal, _writeBuf, len);
      offset = end;
    }
    _mouseEncoderDirty = true;
  }

  @override
  void writeString(String text, {bool implicitCrOnLf = false}) {
    if (text.isEmpty) return;
    writeBytes(
      Uint8List.fromList(utf8.encode(text)),
      implicitCrOnLf: implicitCrOnLf,
    );
  }

  @override
  void resize(
    int cols,
    int rows, {
    int cellWidthPx = 8,
    int cellHeightPx = 16,
  }) {
    if (_disposed) return;
    final clampedCols = cols.clamp(4, 512);
    final clampedRows = rows.clamp(2, 256);
    if (clampedCols == _cols && clampedRows == _rows) return;
    _cols = clampedCols;
    _rows = clampedRows;
    _rowSnapshotCache.clear();
    vt.ghostty_terminal_resize(
      _terminal,
      clampedCols,
      clampedRows,
      cellWidthPx.clamp(1, 256),
      cellHeightPx.clamp(1, 256),
    );
    _rowsData = List<TerminalRowSnapshot?>.filled(
      clampedRows,
      null,
      growable: true,
    );
    _mouseEncoderDirty = true;
  }

  /// 清屏（CSI 2J + CSI H，保留回滚历史）。
  @override
  void clearScreen() {
    writeString('\x1b[2J\x1b[H');
  }

  /// 完整硬复位（RIS，清空屏幕与回滚历史）。
  @override
  void reset() {
    if (_disposed) return;
    vt.ghostty_terminal_reset(_terminal);
    _rowTimestamps.clear();
    _rowSnapshotCache.clear();
    _mouseEncoderDirty = true;
  }

  @override
  void scrollDelta(int deltaRows) {
    if (_disposed || deltaRows == 0) return;
    _scrollViewportBuf.ref.tag =
        vt.GhosttyTerminalScrollViewportTag.GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA;
    _scrollViewportBuf.ref.value.delta = deltaRows;
    vt.ghostty_terminal_scroll_viewport(_terminal, _scrollViewportBuf.ref);
  }

  @override
  void scrollToRow(int row) {
    if (_disposed) return;
    _scrollViewportBuf.ref.tag =
        vt.GhosttyTerminalScrollViewportTag.GHOSTTY_TERMINAL_SCROLL_VIEWPORT_ROW;
    _scrollViewportBuf.ref.value.row = row < 0 ? 0 : row;
    vt.ghostty_terminal_scroll_viewport(_terminal, _scrollViewportBuf.ref);
  }

  @override
  void scrollToBottom() {
    if (_disposed) return;
    _scrollViewportBuf.ref.tag =
        vt.GhosttyTerminalScrollViewportTag.GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM;
    vt.ghostty_terminal_scroll_viewport(_terminal, _scrollViewportBuf.ref);
  }

  @override
  void scrollToTop() {
    if (_disposed) return;
    _scrollViewportBuf.ref.tag =
        vt.GhosttyTerminalScrollViewportTag.GHOSTTY_TERMINAL_SCROLL_VIEWPORT_TOP;
    vt.ghostty_terminal_scroll_viewport(_terminal, _scrollViewportBuf.ref);
  }

  /// 查询对端是否通过 `CSI ? 2004 h` 开启了括号粘贴模式。
  @override
  bool get isBracketedPasteMode {
    if (_disposed) return false;
    _modeConfigBuf.ref
      ..mode = _modeBracketedPaste
      ..value = false;
    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_MODE,
          _modeConfigBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return _modeConfigBuf.ref.value;
    }
    return false;
  }

  /// 查询对端是否开启了任意鼠标追踪模式（X10 / Normal / Button / Any）。
  @override
  bool get isMouseTracking {
    if (_disposed) return false;
    _boolBuf.value = false;
    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING,
          _boolBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return _boolBuf.value;
    }
    return false;
  }

  /// 查询对端通过 OSC 22 请求的鼠标指针形状。
  @override
  TerminalMouseCursor get mouseShape {
    if (_disposed) return TerminalMouseCursor.text;
    _u32Buf.value = vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_TEXT.value;
    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_MOUSE_SHAPE,
          _u32Buf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      try {
        return _mapMouseShape(vt.GhosttyMouseShape.fromValue(_u32Buf.value));
      } catch (_) {
        return TerminalMouseCursor.text;
      }
    }
    return TerminalMouseCursor.text;
  }

  static TerminalMouseCursor _mapMouseShape(vt.GhosttyMouseShape shape) =>
      switch (shape) {
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_DEFAULT =>
          TerminalMouseCursor.defaultCursor,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_CONTEXT_MENU =>
          TerminalMouseCursor.contextMenu,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_HELP =>
          TerminalMouseCursor.help,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_POINTER =>
          TerminalMouseCursor.pointer,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_PROGRESS =>
          TerminalMouseCursor.progress,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_WAIT =>
          TerminalMouseCursor.wait,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_CELL =>
          TerminalMouseCursor.cell,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_CROSSHAIR =>
          TerminalMouseCursor.crosshair,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_TEXT =>
          TerminalMouseCursor.text,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_VERTICAL_TEXT =>
          TerminalMouseCursor.verticalText,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_ALIAS =>
          TerminalMouseCursor.alias,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_COPY =>
          TerminalMouseCursor.copy,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_MOVE =>
          TerminalMouseCursor.move,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NO_DROP =>
          TerminalMouseCursor.noDrop,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NOT_ALLOWED =>
          TerminalMouseCursor.notAllowed,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_GRAB =>
          TerminalMouseCursor.grab,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_GRABBING =>
          TerminalMouseCursor.grabbing,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_ALL_SCROLL =>
          TerminalMouseCursor.allScroll,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_COL_RESIZE =>
          TerminalMouseCursor.colResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_ROW_RESIZE =>
          TerminalMouseCursor.rowResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_N_RESIZE =>
          TerminalMouseCursor.nResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_E_RESIZE =>
          TerminalMouseCursor.eResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_S_RESIZE =>
          TerminalMouseCursor.sResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_W_RESIZE =>
          TerminalMouseCursor.wResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NE_RESIZE =>
          TerminalMouseCursor.neResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NW_RESIZE =>
          TerminalMouseCursor.nwResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_SE_RESIZE =>
          TerminalMouseCursor.seResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_SW_RESIZE =>
          TerminalMouseCursor.swResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_EW_RESIZE =>
          TerminalMouseCursor.ewResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NS_RESIZE =>
          TerminalMouseCursor.nsResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NESW_RESIZE =>
          TerminalMouseCursor.neswResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_NWSE_RESIZE =>
          TerminalMouseCursor.nwseResize,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_ZOOM_IN =>
          TerminalMouseCursor.zoomIn,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_ZOOM_OUT =>
          TerminalMouseCursor.zoomOut,
        vt.GhosttyMouseShape.GHOSTTY_MOUSE_SHAPE_MAX_VALUE =>
          TerminalMouseCursor.text,
      };

  /// 使用原生 `GhosttyKeyEncoder` 结合当前终端实时模式将键盘事件编码为 VT 序列。
  @override
  Uint8List encodeKeyEvent(MappedGhosttyKeyEvent mapped) {
    if (_disposed) return Uint8List(0);
    vt.ghostty_key_encoder_set_from_terminal(_keyEncoder, _terminal);
    vt.ghostty_key_event_set_action(_keyEvent, mapped.action);
    vt.ghostty_key_event_set_key(_keyEvent, mapped.key);
    vt.ghostty_key_event_set_mods(_keyEvent, mapped.mods);
    vt.ghostty_key_event_set_consumed_mods(_keyEvent, mapped.consumedMods);
    vt.ghostty_key_event_set_composing(_keyEvent, mapped.composing);
    vt.ghostty_key_event_set_unshifted_codepoint(
      _keyEvent,
      mapped.unshiftedCodepoint,
    );

    ffi.Pointer<ffi.Uint8>? tempUtf8;
    try {
      if (mapped.utf8Text.isEmpty) {
        _stringBuf.ref
          ..ptr = ffi.nullptr
          ..len = 0;
      } else {
        final bytes = utf8.encode(mapped.utf8Text);
        if (bytes.length <= 64) {
          _keyUtf8Buf.asTypedList(bytes.length).setAll(0, bytes);
          _stringBuf.ref
            ..ptr = _keyUtf8Buf
            ..len = bytes.length;
        } else {
          tempUtf8 = calloc<ffi.Uint8>(bytes.length);
          tempUtf8.asTypedList(bytes.length).setAll(0, bytes);
          _stringBuf.ref
            ..ptr = tempUtf8
            ..len = bytes.length;
        }
      }
      vt.ghostty_key_event_set_utf8(_keyEvent, _stringBuf.ref);

      _sizeBuf.value = 0;
      var res = vt.ghostty_key_encoder_encode(
        _keyEncoder,
        _keyEvent,
        _encodeOutBuf,
        _encodeOutCap,
        _sizeBuf,
      );
      if (res == vt.GhosttyResult.GHOSTTY_OUT_OF_SPACE) {
        _ensureEncodeCapacity(_sizeBuf.value);
        res = vt.ghostty_key_encoder_encode(
          _keyEncoder,
          _keyEvent,
          _encodeOutBuf,
          _encodeOutCap,
          _sizeBuf,
        );
      }
      if (res != vt.GhosttyResult.GHOSTTY_SUCCESS || _sizeBuf.value == 0) {
        return Uint8List(0);
      }
      return Uint8List.fromList(_encodeOutBuf.asTypedList(_sizeBuf.value));
    } finally {
      if (tempUtf8 != null) calloc.free(tempUtf8);
    }
  }

  /// 更新原生鼠标编码器的渲染几何尺寸。
  @override
  void updateMouseGeometry({
    required int screenWidth,
    required int screenHeight,
    required int cellWidth,
    required int cellHeight,
    int paddingTop = 0,
    int paddingBottom = 0,
    int paddingLeft = 0,
    int paddingRight = 0,
  }) {
    if (_disposed) return;
    _mouseSizeBuf.ref
      ..size = ffi.sizeOf<vt.GhosttyMouseEncoderSize>()
      ..screen_width = screenWidth.clamp(1, 32768)
      ..screen_height = screenHeight.clamp(1, 32768)
      ..cell_width = cellWidth.clamp(1, 512)
      ..cell_height = cellHeight.clamp(1, 512)
      ..padding_top = paddingTop.clamp(0, 4096)
      ..padding_bottom = paddingBottom.clamp(0, 4096)
      ..padding_left = paddingLeft.clamp(0, 4096)
      ..padding_right = paddingRight.clamp(0, 4096);
    vt.ghostty_mouse_encoder_set(
      _mouseEncoder,
      vt.GhosttyMouseEncoderOption.GHOSTTY_MOUSE_ENCODER_OPT_SIZE,
      _mouseSizeBuf.cast(),
    );
  }

  static vt.GhosttyMouseAction _toNativeMouseAction(
    TerminalMouseAction action,
  ) => switch (action) {
    TerminalMouseAction.press => vt.GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS,
    TerminalMouseAction.release =>
      vt.GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE,
    TerminalMouseAction.motion =>
      vt.GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_MOTION,
  };

  static vt.GhosttyMouseButton _toNativeMouseButton(
    TerminalMouseButton button,
  ) => switch (button) {
    TerminalMouseButton.left => vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_LEFT,
    TerminalMouseButton.right =>
      vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_RIGHT,
    TerminalMouseButton.middle =>
      vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_MIDDLE,
    TerminalMouseButton.wheelUp =>
      vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FOUR,
    TerminalMouseButton.wheelDown =>
      vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FIVE,
    TerminalMouseButton.back => vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_SIX,
    TerminalMouseButton.forward =>
      vt.GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_SEVEN,
  };

  /// 使用原生 `GhosttyMouseEncoder` 编码鼠标按下/释放/移动/滚轮事件。
  @override
  Uint8List encodeMouseEvent({
    required TerminalMouseAction action,
    TerminalMouseButton? button,
    required int mods,
    required double x,
    required double y,
    required bool anyButtonPressed,
  }) {
    if (_disposed) return Uint8List(0);
    if (_mouseEncoderDirty) {
      vt.ghostty_mouse_encoder_set_from_terminal(_mouseEncoder, _terminal);
      _mouseEncoderDirty = false;
    }
    _boolBuf.value = anyButtonPressed;
    vt.ghostty_mouse_encoder_set(
      _mouseEncoder,
      vt.GhosttyMouseEncoderOption.GHOSTTY_MOUSE_ENCODER_OPT_ANY_BUTTON_PRESSED,
      _boolBuf.cast(),
    );

    vt.ghostty_mouse_event_set_action(
      _mouseEvent,
      _toNativeMouseAction(action),
    );
    if (button != null) {
      vt.ghostty_mouse_event_set_button(
        _mouseEvent,
        _toNativeMouseButton(button),
      );
    } else {
      vt.ghostty_mouse_event_clear_button(_mouseEvent);
    }
    vt.ghostty_mouse_event_set_mods(_mouseEvent, mods);
    _mousePosBuf.ref
      ..x = x
      ..y = y;
    vt.ghostty_mouse_event_set_position(_mouseEvent, _mousePosBuf.ref);

    _sizeBuf.value = 0;
    var res = vt.ghostty_mouse_encoder_encode(
      _mouseEncoder,
      _mouseEvent,
      _encodeOutBuf,
      _encodeOutCap,
      _sizeBuf,
    );
    if (res == vt.GhosttyResult.GHOSTTY_OUT_OF_SPACE) {
      _ensureEncodeCapacity(_sizeBuf.value);
      res = vt.ghostty_mouse_encoder_encode(
        _mouseEncoder,
        _mouseEvent,
        _encodeOutBuf,
        _encodeOutCap,
        _sizeBuf,
      );
    }
    if (res != vt.GhosttyResult.GHOSTTY_SUCCESS || _sizeBuf.value == 0) {
      return Uint8List(0);
    }
    return Uint8List.fromList(_encodeOutBuf.asTypedList(_sizeBuf.value));
  }

  // ===== 全回滚搜索（GhosttySearch） =====

  @override
  void setSearchQuery(String query) {
    if (_disposed) return;
    _searchQuery = query;
    if (query.isEmpty) {
      vt.ghostty_search_set(
        _search,
        vt.GhosttySearchOption.GHOSTTY_SEARCH_OPT_NEEDLE,
        ffi.nullptr,
      );
      return;
    }
    final bytes = utf8.encode(query);
    final ptr = calloc<ffi.Uint8>(bytes.length);
    try {
      ptr.asTypedList(bytes.length).setAll(0, bytes);
      _stringBuf.ref
        ..ptr = ptr
        ..len = bytes.length;
      vt.ghostty_search_set(
        _search,
        vt.GhosttySearchOption.GHOSTTY_SEARCH_OPT_NEEDLE,
        _stringBuf.cast(),
      );
    } finally {
      calloc.free(ptr);
    }
  }

  /// 执行一步增量搜索（一次 `feed` + 有界次数 `tick`），返回当前状态。
  @override
  TerminalSearchStatus stepSearch({int maxTicks = 16}) {
    if (_disposed || _searchQuery.isEmpty) {
      return TerminalSearchStatus.complete;
    }
    vt.ghostty_search_feed(_search);
    var status = vt.GhosttySearchStatus.GHOSTTY_SEARCH_STATUS_COMPLETE;
    for (var i = 0; i < maxTicks; i++) {
      final res = vt.ghostty_search_tick(_search, _u32Buf.cast());
      if (res != vt.GhosttyResult.GHOSTTY_SUCCESS) break;
      status = vt.GhosttySearchStatus.fromValue(_u32Buf.value);
      if (status != vt.GhosttySearchStatus.GHOSTTY_SEARCH_STATUS_RUNNING) {
        break;
      }
    }
    return status == vt.GhosttySearchStatus.GHOSTTY_SEARCH_STATUS_RUNNING
        ? TerminalSearchStatus.running
        : TerminalSearchStatus.complete;
  }

  /// 同步运行搜索直到追平当前终端状态（适用于单元测试或小回滚）。
  @override
  void runSearchToCompletion() {
    if (_disposed || _searchQuery.isEmpty) return;
    vt.ghostty_search_run(_search);
  }

  /// 选中下一处匹配（向更早的历史方向），并按策略自动滚屏。
  @override
  bool selectNextMatch() {
    if (_disposed || _searchQuery.isEmpty) return false;
    return vt.ghostty_search_select_next(_search) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS;
  }

  /// 选中上一处匹配（向更新的输出方向），并按策略自动滚屏。
  @override
  bool selectPrevMatch() {
    if (_disposed || _searchQuery.isEmpty) return false;
    return vt.ghostty_search_select_prev(_search) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS;
  }

  /// 读取当前搜索快照（总匹配数、选中序号及视口内高亮矩形列表）。
  @override
  TerminalSearchSnapshot readSearchSnapshot() {
    if (_disposed || _searchQuery.isEmpty) return TerminalSearchSnapshot.empty;

    var status = vt.GhosttySearchStatus.GHOSTTY_SEARCH_STATUS_COMPLETE;
    if (vt.ghostty_search_get(
          _search,
          vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_STATUS,
          _u32Buf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      status = vt.GhosttySearchStatus.fromValue(_u32Buf.value);
    }

    var totalMatches = 0;
    if (vt.ghostty_search_get(
          _search,
          vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_TOTAL_MATCHES,
          _sizeBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      totalMatches = _sizeBuf.value;
    }

    var selectedIndex = -1;
    if (vt.ghostty_search_get(
          _search,
          vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_SELECTED_INDEX,
          _sizeBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      selectedIndex = _sizeBuf.value;
    }

    final hasSelectedMatch =
        vt.ghostty_search_get(
          _search,
          vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_SELECTED_MATCH,
          _selectedMatchBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS;

    final viewportMatches = <TerminalSearchMatch>[];
    _selectionListBuf.ref
      ..ptr = ffi.nullptr
      ..cap = 0
      ..len = 0;
    final probe = vt.ghostty_search_get(
      _search,
      vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES,
      _selectionListBuf.cast(),
    );
    final needed = _selectionListBuf.ref.len;
    if ((probe == vt.GhosttyResult.GHOSTTY_OUT_OF_SPACE ||
            probe == vt.GhosttyResult.GHOSTTY_SUCCESS) &&
        needed > 0) {
      final arr = calloc<vt.GhosttySelection>(needed);
      try {
        _selectionListBuf.ref
          ..ptr = arr
          ..cap = needed
          ..len = 0;
        if (vt.ghostty_search_get(
              _search,
              vt.GhosttySearchData.GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES,
              _selectionListBuf.cast(),
            ) ==
            vt.GhosttyResult.GHOSTTY_SUCCESS) {
          final count = _selectionListBuf.ref.len;
          for (var i = 0; i < count; i++) {
            final itemPtr = arr + i;
            var isActive = false;
            if (hasSelectedMatch) {
              _boolBuf.value = false;
              if (vt.ghostty_terminal_selection_equal(
                    _terminal,
                    itemPtr,
                    _selectedMatchBuf,
                    _boolBuf,
                  ) ==
                  vt.GhosttyResult.GHOSTTY_SUCCESS) {
                isActive = _boolBuf.value;
              }
            }
            _appendSelectionViewportRects(
              itemPtr,
              isActive: isActive,
              out: viewportMatches,
            );
          }
        }
      } finally {
        calloc.free(arr);
      }
    }

    return TerminalSearchSnapshot(
      query: _searchQuery,
      totalMatches: totalMatches,
      selectedIndex: selectedIndex,
      viewportMatches: viewportMatches,
      complete: status == vt.GhosttySearchStatus.GHOSTTY_SEARCH_STATUS_COMPLETE,
    );
  }

  void _appendSelectionViewportRects(
    ffi.Pointer<vt.GhosttySelection> selPtr, {
    required bool isActive,
    required List<TerminalSearchMatch> out,
  }) {
    final startRef = calloc<vt.GhosttyGridRef>();
    final endRef = calloc<vt.GhosttyGridRef>();
    try {
      startRef.ref = selPtr.ref.start;
      endRef.ref = selPtr.ref.end;
      final r1 = vt.ghostty_terminal_point_from_grid_ref(
        _terminal,
        startRef,
        vt.GhosttyPointTag.GHOSTTY_POINT_TAG_VIEWPORT,
        _coordBuf,
      );
      final r2 = vt.ghostty_terminal_point_from_grid_ref(
        _terminal,
        endRef,
        vt.GhosttyPointTag.GHOSTTY_POINT_TAG_VIEWPORT,
        _coordBuf2,
      );
      if (r1 != vt.GhosttyResult.GHOSTTY_SUCCESS &&
          r2 != vt.GhosttyResult.GHOSTTY_SUCCESS) {
        return;
      }

      var sRow = r1 == vt.GhosttyResult.GHOSTTY_SUCCESS ? _coordBuf.ref.y : 0;
      var sCol = r1 == vt.GhosttyResult.GHOSTTY_SUCCESS ? _coordBuf.ref.x : 0;
      var eRow = r2 == vt.GhosttyResult.GHOSTTY_SUCCESS
          ? _coordBuf2.ref.y
          : _rows - 1;
      var eCol = r2 == vt.GhosttyResult.GHOSTTY_SUCCESS
          ? _coordBuf2.ref.x
          : _cols - 1;

      if (sRow > eRow || (sRow == eRow && sCol > eCol)) {
        final tr = sRow;
        final tc = sCol;
        sRow = eRow;
        sCol = eCol;
        eRow = tr;
        eCol = tc;
      }

      final clampedStart = sRow.clamp(0, _rows - 1);
      final clampedEnd = eRow.clamp(0, _rows - 1);
      for (var r = clampedStart; r <= clampedEnd; r++) {
        final c0 = (r == sRow ? sCol : 0).clamp(0, _cols - 1);
        final c1 = (r == eRow ? eCol : _cols - 1).clamp(0, _cols - 1);
        if (c1 >= c0) {
          out.add(
            TerminalSearchMatch(
              row: r,
              startCol: c0,
              endCol: c1,
              isActive: isActive,
            ),
          );
        }
      }
    } finally {
      calloc.free(startRef);
      calloc.free(endRef);
    }
  }

  // ===== 原生选区与手势（GhosttySelectionGesture） =====

  bool _resolveViewportGridRef(int col, int row) {
    _pointBuf.ref.tag = vt.GhosttyPointTag.GHOSTTY_POINT_TAG_VIEWPORT;
    _pointBuf.ref.value.coordinate
      ..x = col.clamp(0, _cols - 1)
      ..y = row.clamp(0, _rows - 1);
    return vt.ghostty_terminal_grid_ref(_terminal, _pointBuf.ref, _gridRefBuf) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS;
  }

  /// 处理选区按下手势（原生识别单击/双击选词/三击选行）。
  @override
  bool handleSelectionPress({
    required int col,
    required int row,
    required double x,
    required double y,
    required int timeNs,
  }) {
    if (_disposed) return false;
    if (!_resolveViewportGridRef(col, row)) return false;

    vt.ghostty_selection_gesture_event_set(
      _gesturePressEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF,
      _gridRefBuf.cast(),
    );
    _surfacePosBuf.ref
      ..x = x
      ..y = y;
    vt.ghostty_selection_gesture_event_set(
      _gesturePressEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION,
      _surfacePosBuf.cast(),
    );
    _u64Buf.value = timeNs;
    vt.ghostty_selection_gesture_event_set(
      _gesturePressEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_TIME_NS,
      _u64Buf.cast(),
    );

    final res = vt.ghostty_selection_gesture_event(
      _selectionGesture,
      _terminal,
      _gesturePressEvent,
      _selectionBuf,
    );
    if (res == vt.GhosttyResult.GHOSTTY_SUCCESS) {
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SELECTION,
        _selectionBuf.cast(),
      );
      return true;
    }
    // 单击未产生选区时清除旧选区
    clearSelection();
    return false;
  }

  /// 处理选区拖拽手势（支持线性与矩形块选区）。
  @override
  bool handleSelectionDrag({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  }) {
    if (_disposed) return false;
    if (!_resolveViewportGridRef(col, row)) return false;

    vt.ghostty_selection_gesture_event_set(
      _gestureDragEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF,
      _gridRefBuf.cast(),
    );
    _surfacePosBuf.ref
      ..x = x
      ..y = y;
    vt.ghostty_selection_gesture_event_set(
      _gestureDragEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION,
      _surfacePosBuf.cast(),
    );
    _boolBuf.value = rectangle;
    vt.ghostty_selection_gesture_event_set(
      _gestureDragEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_RECTANGLE,
      _boolBuf.cast(),
    );
    _gestureGeomBuf.ref
      ..columns = _cols.clamp(1, 512)
      ..cell_width = cellWidth.clamp(1, 512)
      ..padding_left = paddingLeft.clamp(0, 4096)
      ..screen_height = screenHeight.clamp(1, 32768);
    vt.ghostty_selection_gesture_event_set(
      _gestureDragEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_GEOMETRY,
      _gestureGeomBuf.cast(),
    );

    final res = vt.ghostty_selection_gesture_event(
      _selectionGesture,
      _terminal,
      _gestureDragEvent,
      _selectionBuf,
    );
    if (res == vt.GhosttyResult.GHOSTTY_SUCCESS) {
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SELECTION,
        _selectionBuf.cast(),
      );
      return true;
    }
    return false;
  }

  /// 处理选区释放手势。
  @override
  void handleSelectionRelease({int? col, int? row}) {
    if (_disposed) return;
    if (col != null && row != null && _resolveViewportGridRef(col, row)) {
      vt.ghostty_selection_gesture_event_set(
        _gestureReleaseEvent,
        vt.GhosttySelectionGestureEventOption
            .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF,
        _gridRefBuf.cast(),
      );
    } else {
      vt.ghostty_selection_gesture_event_set(
        _gestureReleaseEvent,
        vt.GhosttySelectionGestureEventOption
            .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF,
        ffi.nullptr,
      );
    }
    vt.ghostty_selection_gesture_event(
      _selectionGesture,
      _terminal,
      _gestureReleaseEvent,
      ffi.nullptr,
    );
  }

  /// 处理拖拽超出视口边界时的自动滚动节拍。
  @override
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
    if (_disposed) return false;
    _coordBuf.ref
      ..x = col.clamp(0, _cols - 1)
      ..y = row.clamp(0, _rows - 1);
    vt.ghostty_selection_gesture_event_set(
      _gestureAutoscrollEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_VIEWPORT,
      _coordBuf.cast(),
    );
    _surfacePosBuf.ref
      ..x = x
      ..y = y;
    vt.ghostty_selection_gesture_event_set(
      _gestureAutoscrollEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION,
      _surfacePosBuf.cast(),
    );
    _boolBuf.value = rectangle;
    vt.ghostty_selection_gesture_event_set(
      _gestureAutoscrollEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_RECTANGLE,
      _boolBuf.cast(),
    );
    _gestureGeomBuf.ref
      ..columns = _cols.clamp(1, 512)
      ..cell_width = cellWidth.clamp(1, 512)
      ..padding_left = paddingLeft.clamp(0, 4096)
      ..screen_height = screenHeight.clamp(1, 32768);
    vt.ghostty_selection_gesture_event_set(
      _gestureAutoscrollEvent,
      vt.GhosttySelectionGestureEventOption
          .GHOSTTY_SELECTION_GESTURE_EVENT_OPT_GEOMETRY,
      _gestureGeomBuf.cast(),
    );

    final res = vt.ghostty_selection_gesture_event(
      _selectionGesture,
      _terminal,
      _gestureAutoscrollEvent,
      _selectionBuf,
    );
    if (res == vt.GhosttyResult.GHOSTTY_SUCCESS) {
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SELECTION,
        _selectionBuf.cast(),
      );
      return true;
    }
    return false;
  }

  @override
  TerminalSelectionAutoscroll get selectionAutoscroll {
    if (_disposed) return TerminalSelectionAutoscroll.none;
    if (vt.ghostty_selection_gesture_get(
          _selectionGesture,
          _terminal,
          vt.GhosttySelectionGestureData
              .GHOSTTY_SELECTION_GESTURE_DATA_AUTOSCROLL,
          _u32Buf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return switch (vt.GhosttySelectionGestureAutoscroll.fromValue(
        _u32Buf.value,
      )) {
        vt.GhosttySelectionGestureAutoscroll
            .GHOSTTY_SELECTION_GESTURE_AUTOSCROLL_UP =>
          TerminalSelectionAutoscroll.up,
        vt.GhosttySelectionGestureAutoscroll
            .GHOSTTY_SELECTION_GESTURE_AUTOSCROLL_DOWN =>
          TerminalSelectionAutoscroll.down,
        _ => TerminalSelectionAutoscroll.none,
      };
    }
    return TerminalSelectionAutoscroll.none;
  }

  /// 全选终端全部可选内容。
  @override
  bool selectAll() {
    if (_disposed) return false;
    if (vt.ghostty_terminal_select_all(_terminal, _selectionBuf) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      vt.ghostty_terminal_set(
        _terminal,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SELECTION,
        _selectionBuf.cast(),
      );
      return true;
    }
    return false;
  }

  /// 清除当前终端活动选区。
  @override
  void clearSelection() {
    if (_disposed) return;
    vt.ghostty_terminal_set(
      _terminal,
      vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_SELECTION,
      ffi.nullptr,
    );
  }

  /// 当前终端是否存在有效活动选区。
  @override
  bool get hasSelection {
    if (_disposed) return false;
    return vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_SELECTION,
          _selectionBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS;
  }

  // ===== 原生格式化复制与导出（GhosttyFormatter） =====

  /// 提取当前活动选区纯文本（自动 unwrap 软换行、去除行尾空白，支持跨回滚与矩形块选区）。
  @override
  String formatSelectionPlain() {
    if (_disposed) return '';
    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_SELECTION,
          _selectionBuf.cast(),
        ) !=
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return '';
    }
    return _formatInternal(
      format: vt.GhosttyFormatterFormat.GHOSTTY_FORMATTER_FORMAT_PLAIN,
      unwrap: true,
      trim: true,
      selectionPtr: _selectionBuf,
    );
  }

  static vt.GhosttyFormatterFormat _toNativeFormat(
    TerminalExportFormat format,
  ) => switch (format) {
    TerminalExportFormat.plain =>
      vt.GhosttyFormatterFormat.GHOSTTY_FORMATTER_FORMAT_PLAIN,
    TerminalExportFormat.vt =>
      vt.GhosttyFormatterFormat.GHOSTTY_FORMATTER_FORMAT_VT,
    TerminalExportFormat.html =>
      vt.GhosttyFormatterFormat.GHOSTTY_FORMATTER_FORMAT_HTML,
  };

  /// 导出整个终端（含回滚历史）为纯文本 / ANSI VT 序列 / HTML。
  @override
  String formatTerminal(
    TerminalExportFormat format, {
    bool unwrap = true,
    bool trim = true,
  }) {
    if (_disposed) return '';
    return _formatInternal(
      format: _toNativeFormat(format),
      unwrap: unwrap,
      trim: trim,
      selectionPtr: null,
    );
  }

  String _formatInternal({
    required vt.GhosttyFormatterFormat format,
    required bool unwrap,
    required bool trim,
    required ffi.Pointer<vt.GhosttySelection>? selectionPtr,
  }) {
    final fmtOut = calloc<ffi.Pointer<vt.GhosttyFormatterImpl>>();
    try {
      if (vt.ghostty_formatter_terminal_new(ffi.nullptr, fmtOut, _terminal) !=
          vt.GhosttyResult.GHOSTTY_SUCCESS) {
        return '';
      }
      final fmt = fmtOut.value;
      try {
        _u32Buf.value = format.value;
        vt.ghostty_formatter_set(
          fmt,
          vt.GhosttyFormatterOption.GHOSTTY_FORMATTER_OPT_EMIT,
          _u32Buf.cast(),
        );
        _boolBuf.value = unwrap;
        vt.ghostty_formatter_set(
          fmt,
          vt.GhosttyFormatterOption.GHOSTTY_FORMATTER_OPT_UNWRAP,
          _boolBuf.cast(),
        );
        _boolBuf.value = trim;
        vt.ghostty_formatter_set(
          fmt,
          vt.GhosttyFormatterOption.GHOSTTY_FORMATTER_OPT_TRIM,
          _boolBuf.cast(),
        );
        if (selectionPtr != null) {
          vt.ghostty_formatter_set(
            fmt,
            vt.GhosttyFormatterOption.GHOSTTY_FORMATTER_OPT_SELECTION,
            selectionPtr.cast(),
          );
        }

        _sizeBuf.value = 0;
        final probe = vt.ghostty_formatter_format_buf(
          fmt,
          ffi.nullptr,
          0,
          _sizeBuf,
        );
        final needed = _sizeBuf.value;
        if (needed == 0 ||
            (probe != vt.GhosttyResult.GHOSTTY_OUT_OF_SPACE &&
                probe != vt.GhosttyResult.GHOSTTY_SUCCESS)) {
          return '';
        }
        final buf = calloc<ffi.Uint8>(needed);
        try {
          _sizeBuf.value = 0;
          final res = vt.ghostty_formatter_format_buf(
            fmt,
            buf,
            needed,
            _sizeBuf,
          );
          if (res != vt.GhosttyResult.GHOSTTY_SUCCESS || _sizeBuf.value == 0) {
            return '';
          }
          return utf8.decode(
            buf.asTypedList(_sizeBuf.value),
            allowMalformed: true,
          );
        } finally {
          calloc.free(buf);
        }
      } finally {
        vt.ghostty_formatter_free(fmt);
      }
    } finally {
      calloc.free(fmtOut);
    }
  }

  static TerminalDirtyKind _mapDirtyKind(vt.GhosttyRenderStateDirty dirty) =>
      switch (dirty) {
        vt.GhosttyRenderStateDirty.GHOSTTY_RENDER_STATE_DIRTY_FALSE ||
        vt.GhosttyRenderStateDirty.GHOSTTY_RENDER_STATE_DIRTY_MAX_VALUE =>
          TerminalDirtyKind.none,
        vt.GhosttyRenderStateDirty.GHOSTTY_RENDER_STATE_DIRTY_PARTIAL =>
          TerminalDirtyKind.partial,
        vt.GhosttyRenderStateDirty.GHOSTTY_RENDER_STATE_DIRTY_FULL =>
          TerminalDirtyKind.full,
      };

  static TerminalCursorStyle _mapCursorStyle(vt.GhosttyCursorStyle style) =>
      switch (style) {
        vt.GhosttyCursorStyle.GHOSTTY_CURSOR_STYLE_BAR =>
          TerminalCursorStyle.bar,
        vt.GhosttyCursorStyle.GHOSTTY_CURSOR_STYLE_BLOCK ||
        vt.GhosttyCursorStyle.GHOSTTY_CURSOR_STYLE_MAX_VALUE =>
          TerminalCursorStyle.block,
        vt.GhosttyCursorStyle.GHOSTTY_CURSOR_STYLE_UNDERLINE =>
          TerminalCursorStyle.underline,
        vt.GhosttyCursorStyle.GHOSTTY_CURSOR_STYLE_BLOCK_HOLLOW =>
          TerminalCursorStyle.blockHollow,
      };

  /// 同步原生渲染状态，仅拉取脏行，返回同步指标。
  @override
  TerminalSyncMetrics syncRenderState() {
    if (_disposed) {
      return const TerminalSyncMetrics(
        dirtyKind: TerminalDirtyKind.none,
        dirtyRows: 0,
        syncMicroseconds: 0,
      );
    }
    final sw = Stopwatch()..start();

    _check(
      vt.ghostty_render_state_update(_renderState, _terminal),
      'ghostty_render_state_update',
    );

    if (vt.ghostty_terminal_get(
          _terminal,
          vt.GhosttyTerminalData.GHOSTTY_TERMINAL_DATA_SCROLLBAR,
          _scrollbarBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      _scrollbar = TerminalScrollbarSnapshot(
        total: _scrollbarBuf.ref.total,
        offset: _scrollbarBuf.ref.offset,
        len: _scrollbarBuf.ref.len,
      );
    }

    vt.ghostty_render_state_get(
      _renderState,
      vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_DIRTY,
      _u32Buf.cast(),
    );
    final dirtyKind = _mapDirtyKind(
      vt.GhosttyRenderStateDirty.fromValue(_u32Buf.value),
    );

    // 同步动态有效配色（OSC 4/10/11/12 覆盖后结果）
    _syncRenderColors();

    _cursorBuf.ref.size = ffi.sizeOf<vt.GhosttyRenderStateCursor>();
    if (vt.ghostty_render_state_get(
          _renderState,
          vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_CURSOR,
          _cursorBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      final c = _cursorBuf.ref;
      _cursor = TerminalCursorSnapshot(
        visible: c.visible,
        inViewport: c.viewport_has_value,
        x: c.viewport_has_value ? c.viewport_x : 0,
        y: c.viewport_has_value ? c.viewport_y : 0,
        style: _mapCursorStyle(c.visual_style),
        blinking: c.blinking,
      );
    }

    vt.ghostty_render_state_get(
      _renderState,
      vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_COLS,
      _u16Buf.cast(),
    );
    final curCols = _u16Buf.value;
    vt.ghostty_render_state_get(
      _renderState,
      vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_ROWS,
      _u16Buf.cast(),
    );
    final curRows = _u16Buf.value;
    if (_rowsData.length != curRows) {
      _rowsData = List<TerminalRowSnapshot?>.filled(
        curRows,
        null,
        growable: true,
      );
    }

    var dirtyRows = 0;
    if (dirtyKind != TerminalDirtyKind.none) {
      _rowIterHolder.value = _rowIter;
      vt.ghostty_render_state_get(
        _renderState,
        vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
        _rowIterHolder.cast(),
      );

      while (vt.ghostty_render_state_row_iterator_next_dirty(
        _rowIter,
        _u16Buf,
      )) {
        final y = _u16Buf.value;
        if (y >= curRows) continue;
        dirtyRows++;
        _rowsData[y] = _readCurrentRow(curCols);
      }

      vt.ghostty_render_state_clean(_renderState);
    }

    // 仅在存在选区或上一帧有选区需要清除时同步行选区，避免常规流式输出每帧空扫整屏
    final activeSelection = hasSelection;
    if (activeSelection || _hadRowSelections) {
      _syncRowSelections(curRows);
      _hadRowSelections = activeSelection;
    }

    sw.stop();
    return TerminalSyncMetrics(
      dirtyKind: dirtyKind,
      dirtyRows: dirtyRows,
      syncMicroseconds: sw.elapsedMicroseconds,
    );
  }

  void _syncRowSelections(int curRows) {
    _rowIterHolder.value = _rowIter;
    if (vt.ghostty_render_state_get(
          _renderState,
          vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
          _rowIterHolder.cast(),
        ) !=
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return;
    }
    var y = 0;
    while (vt.ghostty_render_state_row_iterator_next(_rowIter) && y < curRows) {
      final row = _rowsData[y];
      if (row != null) {
        _rowSelBuf.ref.size = ffi.sizeOf<vt.GhosttyRenderStateRowSelection>();
        if (vt.ghostty_render_state_row_get(
              _rowIter,
              vt.GhosttyRenderStateRowData
                  .GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION,
              _rowSelBuf.cast(),
            ) ==
            vt.GhosttyResult.GHOSTTY_SUCCESS) {
          row.selectionStartCol = _rowSelBuf.ref.start_x;
          row.selectionEndCol = _rowSelBuf.ref.end_x;
        } else {
          row.selectionStartCol = null;
          row.selectionEndCol = null;
        }
      }
      y++;
    }
  }

  void _syncRenderColors() {
    _colorsBuf.ref.size = ffi.sizeOf<vt.GhosttyRenderStateColors>();
    if (vt.ghostty_render_state_get(
          _renderState,
          vt.GhosttyRenderStateData.GHOSTTY_RENDER_STATE_DATA_COLORS,
          _colorsBuf.cast(),
        ) !=
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      return;
    }
    final c = _colorsBuf.ref;
    final bgRgb = _packRgb(c.background);
    final fgRgb = _packRgb(c.foreground);
    final cursorRgb = c.cursor_has_value ? _packRgb(c.cursor) : null;

    final prev = _colors;
    var changed =
        prev == null ||
        prev.backgroundRgb != bgRgb ||
        prev.foregroundRgb != fgRgb ||
        prev.cursorRgb != cursorRgb;
    final palette = prev != null && !changed ? prev.paletteRgb : Int32List(256);
    if (prev == null || changed) {
      for (var i = 0; i < 256; i++) {
        palette[i] = _packRgb(c.palette[i]);
      }
    } else {
      for (var i = 0; i < 256; i++) {
        final v = _packRgb(c.palette[i]);
        if (palette[i] != v) {
          changed = true;
          final nextPalette = Int32List.fromList(palette);
          nextPalette[i] = v;
          for (var j = i + 1; j < 256; j++) {
            nextPalette[j] = _packRgb(c.palette[j]);
          }
          _colors = TerminalColorsSnapshot(
            backgroundRgb: bgRgb,
            foregroundRgb: fgRgb,
            cursorRgb: cursorRgb,
            paletteRgb: nextPalette,
            version: ++_colorsVersion,
          );
          return;
        }
      }
    }

    if (changed) {
      _colors = TerminalColorsSnapshot(
        backgroundRgb: bgRgb,
        foregroundRgb: fgRgb,
        cursorRgb: cursorRgb,
        paletteRgb: palette,
        version: ++_colorsVersion,
      );
    }
  }

  TerminalRowSnapshot _readCurrentRow(int cols) {
    vt.ghostty_render_state_row_get(
      _rowIter,
      vt.GhosttyRenderStateRowData.GHOSTTY_RENDER_STATE_ROW_DATA_ID,
      _rowIdBuf.cast(),
    );
    final id0 = _rowIdBuf.ref.bits[0];
    final id1 = _rowIdBuf.ref.bits[1];

    int? selStart;
    int? selEnd;
    _rowSelBuf.ref.size = ffi.sizeOf<vt.GhosttyRenderStateRowSelection>();
    if (vt.ghostty_render_state_row_get(
          _rowIter,
          vt.GhosttyRenderStateRowData.GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION,
          _rowSelBuf.cast(),
        ) ==
        vt.GhosttyResult.GHOSTTY_SUCCESS) {
      selStart = _rowSelBuf.ref.start_x;
      selEnd = _rowSelBuf.ref.end_x;
    }

    final rowKey = (id0, id1);

    // 批量获取当前行 raw 单元格数组，若与缓存的同 ID 行字节完全一致则直接复用快照与 version，
    // 彻底跳过逐格 FFI 读取并保持 RenderTerminalBox._rowCache 滚屏高命中率。
    Uint64List? rawCellsCopy;
    if (cols > 0 &&
        vt.ghostty_render_state_row_get(
              _rowIter,
              vt.GhosttyRenderStateRowData
                  .GHOSTTY_RENDER_STATE_ROW_DATA_CELLS_RAW,
              _cellsViewBuf.cast(),
            ) ==
            vt.GhosttyResult.GHOSTTY_SUCCESS) {
      final view = _cellsViewBuf.ref;
      if (view.len == cols && view.ptr != ffi.nullptr) {
        final rawView = view.ptr.asTypedList(cols);
        final cached = _rowSnapshotCache.remove(rowKey);
        if (cached != null && _sameRawCells(cached.rawCells, rawView)) {
          _rowSnapshotCache[rowKey] = cached;
          cached.snapshot
            ..selectionStartCol = selStart
            ..selectionEndCol = selEnd;
          return cached.snapshot;
        }
        rawCellsCopy = Uint64List.fromList(rawView);
      }
    }

    _rowCellsHolder.value = _rowCells;
    vt.ghostty_render_state_row_get(
      _rowIter,
      vt.GhosttyRenderStateRowData.GHOSTTY_RENDER_STATE_ROW_DATA_CELLS,
      _rowCellsHolder.cast(),
    );

    final cells = List<TerminalCell>.filled(
      cols,
      TerminalCell.empty,
      growable: false,
    );
    var hasWideOrComplex = false;
    var x = 0;
    while (vt.ghostty_render_state_row_cells_next(_rowCells) && x < cols) {
      vt.ghostty_render_state_row_cells_get(
        _rowCells,
        vt.GhosttyRenderStateRowCellsData.GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW,
        _u64Buf.cast(),
      );
      final rawCell = _u64Buf.value;
      // 空白默认单元格（无码点、无样式、无背景色）已预填充为 TerminalCell.empty，直接跳过后续 FFI 查询。
      if (rawCell == 0) {
        x++;
        continue;
      }

      vt.ghostty_cell_get(
        rawCell,
        vt.GhosttyCellData.GHOSTTY_CELL_DATA_WIDE,
        _u32Buf.cast(),
      );
      final wide = _u32Buf.value;
      if (wide != 0) hasWideOrComplex = true;

      vt.ghostty_cell_get(
        rawCell,
        vt.GhosttyCellData.GHOSTTY_CELL_DATA_CONTENT_TAG,
        _u32Buf.cast(),
      );
      final contentTag = _u32Buf.value;

      String text = ' ';
      if (wide == vt.GhosttyCellWide.GHOSTTY_CELL_WIDE_SPACER_TAIL.value ||
          wide == vt.GhosttyCellWide.GHOSTTY_CELL_WIDE_SPACER_HEAD.value) {
        text = '';
      } else {
        if (contentTag ==
            vt.GhosttyCellContentTag.GHOSTTY_CELL_CONTENT_CODEPOINT.value) {
          vt.ghostty_cell_get(
            rawCell,
            vt.GhosttyCellData.GHOSTTY_CELL_DATA_CODEPOINT,
            _u32Buf.cast(),
          );
          final cp = _u32Buf.value;
          if (cp > 0) {
            if (cp > 0x7F) hasWideOrComplex = true;
            text = String.fromCharCode(cp);
          }
        } else if (contentTag ==
            vt.GhosttyCellContentTag.GHOSTTY_CELL_CONTENT_CODEPOINT_GRAPHEME
                .value) {
          hasWideOrComplex = true;
          _utf8StructBuf.ref.ptr = _utf8BytesBuf;
          _utf8StructBuf.ref.cap = 128;
          _utf8StructBuf.ref.len = 0;
          final res = vt.ghostty_render_state_row_cells_get(
            _rowCells,
            vt.GhosttyRenderStateRowCellsData
                .GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_UTF8,
            _utf8StructBuf.cast(),
          );
          if (res == vt.GhosttyResult.GHOSTTY_SUCCESS &&
              _utf8StructBuf.ref.len > 0) {
            text = utf8.decode(
              _utf8BytesBuf.asTypedList(_utf8StructBuf.ref.len),
              allowMalformed: true,
            );
          }
        }
      }

      var fg = const TerminalColor.none();
      var bg = const TerminalColor.none();
      var underlineColor = const TerminalColor.none();
      var flags = 0;

      vt.ghostty_render_state_row_cells_get(
        _rowCells,
        vt.GhosttyRenderStateRowCellsData
            .GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_HAS_STYLING,
        _boolBuf.cast(),
      );
      final hasStyling = _boolBuf.value;

      if (hasStyling) {
        vt.ghostty_render_state_row_cells_get(
          _rowCells,
          vt.GhosttyRenderStateRowCellsData
              .GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE,
          _styleBuf.cast(),
        );
        final st = _styleBuf.ref;
        fg = _readStyleColor(st.fg_color);
        bg = _readStyleColor(st.bg_color);
        underlineColor = _readStyleColor(st.underline_color);
        flags = st.flags;
      }

      if (contentTag ==
          vt.GhosttyCellContentTag.GHOSTTY_CELL_CONTENT_BG_COLOR_PALETTE.value) {
        vt.ghostty_cell_get(
          rawCell,
          vt.GhosttyCellData.GHOSTTY_CELL_DATA_COLOR_PALETTE,
          _u32Buf.cast(),
        );
        bg = TerminalColor.palette(_u32Buf.value & 0xFF);
      } else if (contentTag ==
          vt.GhosttyCellContentTag.GHOSTTY_CELL_CONTENT_BG_COLOR_RGB.value) {
        final rgbPtr = _u32Buf.cast<vt.GhosttyColorRgb>();
        vt.ghostty_cell_get(
          rawCell,
          vt.GhosttyCellData.GHOSTTY_CELL_DATA_COLOR_RGB,
          rgbPtr.cast(),
        );
        bg = TerminalColor.rgb(rgbPtr.ref.r, rgbPtr.ref.g, rgbPtr.ref.b);
      }

      cells[x] = TerminalCell(
        text: text,
        wide: wide,
        fg: fg,
        bg: bg,
        underlineColor: underlineColor,
        flags: flags,
      );
      x++;
    }

    final rowTimestamp = _rowTimestamps[rowKey] ??= DateTime.now();
    if (_rowTimestamps.length > _maxRowTimestamps) {
      _rowTimestamps.remove(_rowTimestamps.keys.first);
    }

    final snapshot = TerminalRowSnapshot(
      id0: id0,
      id1: id1,
      cells: cells,
      hasWideOrComplex: hasWideOrComplex,
      version: ++_rowVersionCounter,
      timestamp: rowTimestamp,
      selectionStartCol: selStart,
      selectionEndCol: selEnd,
    );

    if (rawCellsCopy != null) {
      _rowSnapshotCache.remove(rowKey);
      _rowSnapshotCache[rowKey] = (rawCells: rawCellsCopy, snapshot: snapshot);
      if (_rowSnapshotCache.length > _maxCachedRowSnapshots) {
        _rowSnapshotCache.remove(_rowSnapshotCache.keys.first);
      }
    }

    return snapshot;
  }

  static bool _sameRawCells(Uint64List a, Uint64List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static TerminalColor _readStyleColor(vt.GhosttyStyleColor color) {
    if (color.tag == vt.GhosttyStyleColorTag.GHOSTTY_STYLE_COLOR_PALETTE.value) {
      return TerminalColor.palette(color.value.palette);
    }
    if (color.tag == vt.GhosttyStyleColorTag.GHOSTTY_STYLE_COLOR_RGB.value) {
      final rgb = color.value.rgb;
      return TerminalColor.rgb(rgb.r, rgb.g, rgb.b);
    }
    return const TerminalColor.none();
  }

  /// 检查粘贴内容是否安全（不含换行或括号粘贴结束序列）。
  @override
  bool isPasteSafe(String text) {
    final bytes = utf8.encode(text);
    if (bytes.isEmpty) return true;
    final ptr = calloc<ffi.Char>(bytes.length);
    try {
      ptr.cast<ffi.Uint8>().asTypedList(bytes.length).setAll(0, bytes);
      return vt.ghostty_paste_is_safe(ptr, bytes.length);
    } finally {
      calloc.free(ptr);
    }
  }

  /// 使用 libghostty-vt 的 `ghostty_paste_encode` 对粘贴文本做安全过滤与可选括号粘贴封装。
  @override
  Uint8List encodePaste(String text, {required bool bracketed}) {
    final inputBytes = utf8.encode(text);
    if (inputBytes.isEmpty) return Uint8List(0);
    final inPtr = calloc<ffi.Char>(inputBytes.length);
    final outWritten = calloc<ffi.Size>();
    try {
      inPtr.cast<ffi.Uint8>().asTypedList(inputBytes.length).setAll(0, inputBytes);
      var res = vt.ghostty_paste_encode(
        inPtr,
        inputBytes.length,
        bracketed,
        ffi.nullptr,
        0,
        outWritten,
      );
      final needed = outWritten.value;
      if (needed == 0) return Uint8List(0);
      if (res != vt.GhosttyResult.GHOSTTY_OUT_OF_SPACE &&
          res != vt.GhosttyResult.GHOSTTY_SUCCESS) {
        return Uint8List.fromList(inputBytes);
      }
      final outPtr = calloc<ffi.Uint8>(needed);
      try {
        res = vt.ghostty_paste_encode(
          inPtr,
          inputBytes.length,
          bracketed,
          outPtr,
          needed,
          outWritten,
        );
        if (res != vt.GhosttyResult.GHOSTTY_SUCCESS) {
          return Uint8List.fromList(inputBytes);
        }
        return Uint8List.fromList(outPtr.asTypedList(outWritten.value));
      } finally {
        calloc.free(outPtr);
      }
    } finally {
      calloc.free(inPtr);
      calloc.free(outWritten);
    }
  }

  /// 在当前视口可见行中查找关键字（兼容便捷方法，底层走原生 `GhosttySearch`）。
  @override
  List<TerminalSearchMatch> searchViewport(String query) {
    if (_disposed || query.isEmpty) return const [];
    final prevQuery = _searchQuery;
    setSearchQuery(query);
    runSearchToCompletion();
    final snap = readSearchSnapshot();
    if (prevQuery != query) {
      setSearchQuery(prevQuery);
    }
    return snap.viewportMatches;
  }

  void _ensureWriteCapacity(int length) {
    if (length <= _writeBufCap) return;
    calloc.free(_writeBuf);
    var next = _writeBufCap;
    while (next < length) {
      next *= 2;
    }
    _native.writeBuf = calloc<ffi.Uint8>(next);
    _native.writeBufCap = next;
  }

  void _ensureEncodeCapacity(int length) {
    if (length <= _encodeOutCap) return;
    calloc.free(_encodeOutBuf);
    var next = _encodeOutCap;
    while (next < length) {
      next *= 2;
    }
    _native.encodeOutBuf = calloc<ffi.Uint8>(next);
    _native.encodeOutCap = next;
  }

  static void _check(vt.GhosttyResult res, String op) {
    if (res != vt.GhosttyResult.GHOSTTY_SUCCESS) {
      throw StateError('$op failed with $res');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _finalizer.detach(this);
    _native.dispose();
  }
}
