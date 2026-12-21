import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// 只处理本地菜单。选区快照、终端鼠标上报由各视图在按下时决定。
mixin SessionMenuAnchor<T extends StatefulWidget> on State<T> {
  final _menu = MenuController();
  ({int pointer, Offset position})? _press;
  int _revision = 0;
  bool _showItems = false;

  void menuPointerDown(PointerDownEvent event) {
    _press = (event.buttons & kSecondaryMouseButton) != 0
        ? (pointer: event.pointer, position: event.localPosition)
        : null;
    if (_menu.isOpen) _menu.close();
    // 新按下也应取消尚未到达下一帧的打开请求。
    _revision++;
    if (_showItems) setState(() => _showItems = false);
  }

  bool finishMenuPointer(PointerEvent event, {VoidCallback? beforeOpen}) {
    final press = _press;
    if (press == null || press.pointer != event.pointer) return false;
    _press = null;
    if (event is PointerUpEvent &&
        (event.localPosition - press.position).distance <= 12) {
      final revision = ++_revision;
      beforeOpen?.call();
      setState(() => _showItems = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || revision != _revision) return;
        beforeOpen?.call();
        _menu.open(position: event.localPosition);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return true;
  }

  Widget sessionMenuAnchor(List<Widget> Function() items) {
    final revision = _revision;
    return Positioned(
      left: 0,
      top: 0,
      width: 0,
      height: 0,
      child: MenuAnchor(
        controller: _menu,
        style: const MenuStyle(alignment: Alignment.topLeft),
        onClose: () {
          if (mounted && _showItems && revision == _revision) {
            setState(() => _showItems = false);
          }
        },
        menuChildren: _showItems ? items() : const <Widget>[],
        child: const SizedBox.shrink(),
      ),
    );
  }
}
