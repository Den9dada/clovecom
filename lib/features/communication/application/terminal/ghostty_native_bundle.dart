part of 'ghostty_terminal_engine.dart';

/// 对应 C ABI `GhosttyCellsView { const GhosttyCell* ptr; size_t len; }`，
/// 用于单次 FFI 批量获取当前行全部原始 64-bit 单元格值。
final class _GhosttyCellsView extends ffi.Struct {
  external ffi.Pointer<ffi.Uint64> ptr;

  @ffi.Size()
  external int len;
}

/// 异常安全的原生句柄与复用缓冲区托管器。
///
/// 所有句柄与 `calloc` 指针均按需顺序分配；构造期间任一步骤失败时调用 [dispose]
/// 即可精确回滚已分配资源，同时由 `Finalizer` 作为忘记释放时的安全网。
class _GhosttyNativeBundle {
  bool _disposed = false;

  // 14 个原生句柄（构造期逐一赋非空，释放时逆序销毁）
  ffi.Pointer<vt.GhosttyTerminalImpl>? terminal;
  ffi.Pointer<vt.GhosttyRenderStateImpl>? renderState;
  ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl>? rowIter;
  ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl>? rowCells;
  ffi.Pointer<vt.GhosttyKeyEncoderImpl>? keyEncoder;
  ffi.Pointer<vt.GhosttyKeyEventImpl>? keyEvent;
  ffi.Pointer<vt.GhosttyMouseEncoderImpl>? mouseEncoder;
  ffi.Pointer<vt.GhosttyMouseEventImpl>? mouseEvent;
  ffi.Pointer<vt.GhosttySearchImpl>? search;
  ffi.Pointer<vt.GhosttySelectionGestureImpl>? selectionGesture;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl>? gesturePressEvent;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl>? gestureDragEvent;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl>? gestureReleaseEvent;
  ffi.Pointer<vt.GhosttySelectionGestureEventImpl>? gestureAutoscrollEvent;

  // 4 个原生回调桥
  ffi.NativeCallable<_WritePtyNativeFn>? writePtyCallable;
  ffi.NativeCallable<_BellNativeFn>? bellCallable;
  ffi.NativeCallable<_TitleChangedNativeFn>? titleChangedCallable;
  ffi.NativeCallable<_RenderHoldNativeFn>? renderHoldCallable;

  // 32 块复用 scratchpad 缓冲区
  ffi.Pointer<ffi.Pointer<vt.GhosttyRenderStateRowIteratorImpl>>? rowIterHolder;
  ffi.Pointer<ffi.Pointer<vt.GhosttyRenderStateRowCellsImpl>>? rowCellsHolder;
  ffi.Pointer<ffi.Uint32>? u32Buf;
  ffi.Pointer<ffi.Uint16>? u16Buf;
  ffi.Pointer<ffi.Uint64>? u64Buf;
  ffi.Pointer<ffi.Size>? sizeBuf;
  ffi.Pointer<ffi.Bool>? boolBuf;
  ffi.Pointer<vt.GhosttyRenderStateCursor>? cursorBuf;
  ffi.Pointer<vt.GhosttyRenderStateColors>? colorsBuf;
  ffi.Pointer<vt.GhosttyRenderStateRowId>? rowIdBuf;
  ffi.Pointer<vt.GhosttyRenderStateRowSelection>? rowSelBuf;
  ffi.Pointer<_GhosttyCellsView>? cellsViewBuf;
  ffi.Pointer<vt.GhosttyStyle>? styleBuf;
  ffi.Pointer<vt.GhosttyTerminalScrollbar>? scrollbarBuf;
  ffi.Pointer<vt.GhosttyTerminalScrollViewport>? scrollViewportBuf;
  ffi.Pointer<vt.GhosttyTerminalModeConfig>? modeConfigBuf;
  ffi.Pointer<vt.GhosttyString>? stringBuf;
  ffi.Pointer<vt.GhosttyBuffer>? utf8StructBuf;
  ffi.Pointer<ffi.Uint8>? utf8BytesBuf;
  ffi.Pointer<ffi.Uint8>? keyUtf8Buf;
  ffi.Pointer<ffi.Uint8>? encodeOutBuf;
  int encodeOutCap = 128;
  ffi.Pointer<vt.GhosttyMouseEncoderSize>? mouseSizeBuf;
  ffi.Pointer<vt.GhosttyMousePosition>? mousePosBuf;
  ffi.Pointer<vt.GhosttyPoint>? pointBuf;
  ffi.Pointer<vt.GhosttyPointCoordinate>? coordBuf;
  ffi.Pointer<vt.GhosttyPointCoordinate>? coordBuf2;
  ffi.Pointer<vt.GhosttyGridRef>? gridRefBuf;
  ffi.Pointer<vt.GhosttySelection>? selectionBuf;
  ffi.Pointer<vt.GhosttySelection>? selectedMatchBuf;
  ffi.Pointer<vt.GhosttySelectionBuffer>? selectionListBuf;
  ffi.Pointer<vt.GhosttySurfacePosition>? surfacePosBuf;
  ffi.Pointer<vt.GhosttySelectionGestureGeometry>? gestureGeomBuf;
  ffi.Pointer<ffi.Uint8>? writeBuf;
  int writeBufCap = 4096;

  void allocateScratchpads() {
    u32Buf = calloc<ffi.Uint32>();
    u16Buf = calloc<ffi.Uint16>();
    u64Buf = calloc<ffi.Uint64>();
    sizeBuf = calloc<ffi.Size>();
    boolBuf = calloc<ffi.Bool>();
    cursorBuf = calloc<vt.GhosttyRenderStateCursor>();
    colorsBuf = calloc<vt.GhosttyRenderStateColors>();
    rowIdBuf = calloc<vt.GhosttyRenderStateRowId>();
    rowSelBuf = calloc<vt.GhosttyRenderStateRowSelection>();
    cellsViewBuf = calloc<_GhosttyCellsView>();
    styleBuf = calloc<vt.GhosttyStyle>();
    scrollbarBuf = calloc<vt.GhosttyTerminalScrollbar>();
    scrollViewportBuf = calloc<vt.GhosttyTerminalScrollViewport>();
    modeConfigBuf = calloc<vt.GhosttyTerminalModeConfig>();
    stringBuf = calloc<vt.GhosttyString>();
    utf8StructBuf = calloc<vt.GhosttyBuffer>();
    utf8BytesBuf = calloc<ffi.Uint8>(128);
    keyUtf8Buf = calloc<ffi.Uint8>(64);
    encodeOutBuf = calloc<ffi.Uint8>(encodeOutCap);
    mouseSizeBuf = calloc<vt.GhosttyMouseEncoderSize>();
    mousePosBuf = calloc<vt.GhosttyMousePosition>();
    pointBuf = calloc<vt.GhosttyPoint>();
    coordBuf = calloc<vt.GhosttyPointCoordinate>();
    coordBuf2 = calloc<vt.GhosttyPointCoordinate>();
    gridRefBuf = calloc<vt.GhosttyGridRef>();
    selectionBuf = calloc<vt.GhosttySelection>();
    selectedMatchBuf = calloc<vt.GhosttySelection>();
    selectionListBuf = calloc<vt.GhosttySelectionBuffer>();
    surfacePosBuf = calloc<vt.GhosttySurfacePosition>();
    gestureGeomBuf = calloc<vt.GhosttySelectionGestureGeometry>();
    writeBuf = calloc<ffi.Uint8>(writeBufCap);
  }

  /// 幂等释放所有已分配的原生句柄、回调与 scratchpad。
  void dispose() {
    if (_disposed) return;
    _disposed = true;

    final term = terminal;
    if (term != null) {
      // 1. 先解除全部原生回调，防止释放期间误触发
      vt.ghostty_terminal_set(
        term,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_WRITE_PTY,
        ffi.nullptr,
      );
      vt.ghostty_terminal_set(
        term,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_BELL,
        ffi.nullptr,
      );
      vt.ghostty_terminal_set(
        term,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_TITLE_CHANGED,
        ffi.nullptr,
      );
      vt.ghostty_terminal_set(
        term,
        vt.GhosttyTerminalOption.GHOSTTY_TERMINAL_OPT_RENDER_HOLD,
        ffi.nullptr,
      );
    }

    // 2. 释放依赖 terminal 的对象，再释放 terminal 本体
    if (search case final p?) vt.ghostty_search_free(p);
    if (selectionGesture case final p? when term != null) {
      vt.ghostty_selection_gesture_free(p, term);
    }
    if (gesturePressEvent case final p?) {
      vt.ghostty_selection_gesture_event_free(p);
    }
    if (gestureDragEvent case final p?) {
      vt.ghostty_selection_gesture_event_free(p);
    }
    if (gestureReleaseEvent case final p?) {
      vt.ghostty_selection_gesture_event_free(p);
    }
    if (gestureAutoscrollEvent case final p?) {
      vt.ghostty_selection_gesture_event_free(p);
    }
    if (keyEncoder case final p?) vt.ghostty_key_encoder_free(p);
    if (keyEvent case final p?) vt.ghostty_key_event_free(p);
    if (mouseEncoder case final p?) vt.ghostty_mouse_encoder_free(p);
    if (mouseEvent case final p?) vt.ghostty_mouse_event_free(p);
    if (rowCells case final p?) vt.ghostty_render_state_row_cells_free(p);
    if (rowIter case final p?) vt.ghostty_render_state_row_iterator_free(p);
    if (renderState case final p?) vt.ghostty_render_state_free(p);
    if (term != null) vt.ghostty_terminal_free(term);

    search = null;
    selectionGesture = null;
    gesturePressEvent = null;
    gestureDragEvent = null;
    gestureReleaseEvent = null;
    gestureAutoscrollEvent = null;
    keyEncoder = null;
    keyEvent = null;
    mouseEncoder = null;
    mouseEvent = null;
    rowCells = null;
    rowIter = null;
    renderState = null;
    terminal = null;

    // 3. 关闭 NativeCallable
    writePtyCallable?.close();
    bellCallable?.close();
    titleChangedCallable?.close();
    renderHoldCallable?.close();
    writePtyCallable = null;
    bellCallable = null;
    titleChangedCallable = null;
    renderHoldCallable = null;

    // 4. 释放全部复用缓冲区
    void freePtr<T extends ffi.NativeType>(ffi.Pointer<T>? p) {
      if (p != null) calloc.free(p);
    }

    freePtr(rowIterHolder);
    freePtr(rowCellsHolder);
    freePtr(u32Buf);
    freePtr(u16Buf);
    freePtr(u64Buf);
    freePtr(sizeBuf);
    freePtr(boolBuf);
    freePtr(cursorBuf);
    freePtr(colorsBuf);
    freePtr(rowIdBuf);
    freePtr(rowSelBuf);
    freePtr(styleBuf);
    freePtr(scrollbarBuf);
    freePtr(scrollViewportBuf);
    freePtr(modeConfigBuf);
    freePtr(stringBuf);
    freePtr(utf8StructBuf);
    freePtr(utf8BytesBuf);
    freePtr(keyUtf8Buf);
    freePtr(encodeOutBuf);
    freePtr(mouseSizeBuf);
    freePtr(mousePosBuf);
    freePtr(pointBuf);
    freePtr(coordBuf);
    freePtr(coordBuf2);
    freePtr(gridRefBuf);
    freePtr(selectionBuf);
    freePtr(selectedMatchBuf);
    freePtr(selectionListBuf);
    freePtr(surfacePosBuf);
    freePtr(gestureGeomBuf);
    freePtr(cellsViewBuf);
    freePtr(writeBuf);

    rowIterHolder = null;
    rowCellsHolder = null;
    u32Buf = null;
    u16Buf = null;
    u64Buf = null;
    sizeBuf = null;
    boolBuf = null;
    cursorBuf = null;
    colorsBuf = null;
    rowIdBuf = null;
    rowSelBuf = null;
    cellsViewBuf = null;
    styleBuf = null;
    scrollbarBuf = null;
    scrollViewportBuf = null;
    modeConfigBuf = null;
    stringBuf = null;
    utf8StructBuf = null;
    utf8BytesBuf = null;
    keyUtf8Buf = null;
    encodeOutBuf = null;
    mouseSizeBuf = null;
    mousePosBuf = null;
    pointBuf = null;
    coordBuf = null;
    coordBuf2 = null;
    gridRefBuf = null;
    selectionBuf = null;
    selectedMatchBuf = null;
    selectionListBuf = null;
    surfacePosBuf = null;
    gestureGeomBuf = null;
    writeBuf = null;
  }
}
