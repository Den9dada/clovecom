import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

abstract final class SessionShortcuts {
  static const focusMode = SingleActivator(
    LogicalKeyboardKey.f11,
    includeRepeats: false,
  );
  static const send = SingleActivator(
    LogicalKeyboardKey.enter,
    control: true,
    includeRepeats: false,
  );
  static const clear = SingleActivator(
    LogicalKeyboardKey.keyK,
    control: true,
    shift: true,
    includeRepeats: false,
  );
  static const connection = SingleActivator(
    LogicalKeyboardKey.keyL,
    control: true,
    shift: true,
    includeRepeats: false,
  );
  static const next = SingleActivator(
    LogicalKeyboardKey.tab,
    control: true,
    includeRepeats: false,
  );
  static const previous = SingleActivator(
    LogicalKeyboardKey.tab,
    control: true,
    shift: true,
    includeRepeats: false,
  );
  static const mode = SingleActivator(
    LogicalKeyboardKey.keyM,
    control: true,
    shift: true,
  );
  static const search = SingleActivator(
    LogicalKeyboardKey.keyF,
    control: true,
    shift: true,
  );
  static const zoomIn = [
    SingleActivator(LogicalKeyboardKey.equal, control: true),
    SingleActivator(LogicalKeyboardKey.numpadAdd, control: true),
  ];
  static const zoomOut = [
    SingleActivator(LogicalKeyboardKey.minus, control: true),
    SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true),
  ];
  static const resetZoom = SingleActivator(
    LogicalKeyboardKey.digit0,
    control: true,
  );

  // 终端的按键编码先于上层快捷键处理，预留会话命令组合键。
  static bool reservedInTerminal(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed) return false;
    final pressed = event is KeyDownEvent
        ? event
        : KeyDownEvent(
            physicalKey: event.physicalKey,
            logicalKey: event.logicalKey,
            timeStamp: event.timeStamp,
          );
    return const [
      clear,
      connection,
      next,
      previous,
      mode,
      search,
      ...zoomIn,
      ...zoomOut,
      resetZoom,
    ].any((shortcut) => shortcut.accepts(pressed, keyboard));
  }
}
