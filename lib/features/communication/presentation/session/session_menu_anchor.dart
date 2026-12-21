import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';

/// 只处理本地右键菜单。选区快照、终端鼠标上报由各视图在按下时决定。
mixin SessionMenuAnchor<T extends StatefulWidget> on State<T> {
  FluentContextMenuHandle? _menuHandle;
  List<FluentMenuEntry<void>> Function()? _itemsBuilder;
  ({int pointer, Offset position})? _press;
  int _revision = 0;
  bool _globalRouteActive = false;
  int? _globalPressPointer;
  VoidCallback? _lastBeforeOpen;

  void _ensureGlobalRoute() {
    if (_globalRouteActive) return;
    _globalRouteActive = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handleGlobalPointer);
  }

  void _releaseGlobalRouteIfIdle() {
    if (!_globalRouteActive) return;
    if (_menuHandle != null || _globalPressPointer != null) return;
    _globalRouteActive = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handleGlobalPointer,
    );
  }

  void _handleGlobalPointer(PointerEvent event) {
    if (!mounted) {
      _globalPressPointer = null;
      _releaseGlobalRouteIfIdle();
      return;
    }
    if (event is PointerDownEvent &&
        (event.buttons & kSecondaryMouseButton) != 0 &&
        _menuHandle != null) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final local = box.globalToLocal(event.position);
        if (box.size.contains(local) && _press?.pointer != event.pointer) {
          _globalPressPointer = event.pointer;
          _press = (pointer: event.pointer, position: event.position);
          _revision++;
          _menuHandle?.close();
          _menuHandle = null;
        }
      }
      return;
    }
    if ((event is PointerUpEvent || event is PointerCancelEvent) &&
        event.pointer == _globalPressPointer) {
      _globalPressPointer = null;
      finishMenuPointer(event, beforeOpen: _lastBeforeOpen);
      _releaseGlobalRouteIfIdle();
    }
  }

  @override
  void dispose() {
    _menuHandle?.close();
    _menuHandle = null;
    _globalPressPointer = null;
    _releaseGlobalRouteIfIdle();
    super.dispose();
  }

  void menuPointerDown(PointerDownEvent event) {
    _press = (event.buttons & kSecondaryMouseButton) != 0
        ? (pointer: event.pointer, position: event.position)
        : null;
    _menuHandle?.close();
    _menuHandle = null;
    // 新按下也应取消尚未到达下一帧的打开请求。
    _revision++;
    _releaseGlobalRouteIfIdle();
  }

  bool finishMenuPointer(PointerEvent event, {VoidCallback? beforeOpen}) {
    final press = _press;
    if (press == null || press.pointer != event.pointer) return false;
    _press = null;
    _lastBeforeOpen = beforeOpen;
    if (event is PointerUpEvent &&
        (event.position - press.position).distance <= 12) {
      final revision = ++_revision;
      beforeOpen?.call();
      final globalPosition = event.position;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || revision != _revision) return;
        final builder = _itemsBuilder;
        if (builder == null) return;
        beforeOpen?.call();
        late final FluentContextMenuHandle handle;
        handle = openFluentContextMenu<void>(
          context: context,
          globalPosition: globalPosition,
          requestFocus: false,
          minWidth: 168,
          maxWidth: 320,
          maxHeight: 520,
          entriesBuilder: builder,
          onClosed: () {
            if (identical(_menuHandle, handle)) {
              _menuHandle = null;
              _releaseGlobalRouteIfIdle();
            }
          },
        );
        _menuHandle = handle;
        _ensureGlobalRoute();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return true;
  }

  Widget sessionMenuAnchor(List<FluentMenuEntry<void>> Function() items) {
    _itemsBuilder = items;
    return const SizedBox.shrink();
  }
}
