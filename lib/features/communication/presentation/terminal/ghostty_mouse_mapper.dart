import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../application/terminal/terminal_engine.dart';

/// Flutter 鼠标事件与终端引擎领域枚举的双向映射（不直接依赖 C ABI）。
class GhosttyMouseMapper {
  GhosttyMouseMapper._();

  /// 从 Flutter `buttons` 位掩码解析当前主按钮。
  static TerminalMouseButton? buttonFromMask(int buttons) {
    if ((buttons & kPrimaryMouseButton) != 0) {
      return TerminalMouseButton.left;
    }
    if ((buttons & kSecondaryMouseButton) != 0) {
      return TerminalMouseButton.right;
    }
    if ((buttons & kMiddleMouseButton) != 0) {
      return TerminalMouseButton.middle;
    }
    if ((buttons & kBackMouseButton) != 0) {
      return TerminalMouseButton.back;
    }
    if ((buttons & kForwardMouseButton) != 0) {
      return TerminalMouseButton.forward;
    }
    return null;
  }

  /// 将滚轮增量映射为滚轮按钮。
  static TerminalMouseButton? wheelButton(double deltaY) {
    if (deltaY < 0) return TerminalMouseButton.wheelUp;
    if (deltaY > 0) return TerminalMouseButton.wheelDown;
    return null;
  }

  /// 将 `TerminalMouseCursor` 映射为 Flutter `MouseCursor`。
  static MouseCursor toFlutterCursor(TerminalMouseCursor shape) {
    return switch (shape) {
      TerminalMouseCursor.defaultCursor => SystemMouseCursors.basic,
      TerminalMouseCursor.contextMenu => SystemMouseCursors.contextMenu,
      TerminalMouseCursor.help => SystemMouseCursors.help,
      TerminalMouseCursor.pointer => SystemMouseCursors.click,
      TerminalMouseCursor.progress => SystemMouseCursors.progress,
      TerminalMouseCursor.wait => SystemMouseCursors.wait,
      TerminalMouseCursor.cell => SystemMouseCursors.cell,
      TerminalMouseCursor.crosshair => SystemMouseCursors.precise,
      TerminalMouseCursor.text => SystemMouseCursors.text,
      TerminalMouseCursor.verticalText => SystemMouseCursors.verticalText,
      TerminalMouseCursor.alias => SystemMouseCursors.alias,
      TerminalMouseCursor.copy => SystemMouseCursors.copy,
      TerminalMouseCursor.move => SystemMouseCursors.move,
      TerminalMouseCursor.noDrop => SystemMouseCursors.noDrop,
      TerminalMouseCursor.notAllowed => SystemMouseCursors.forbidden,
      TerminalMouseCursor.grab => SystemMouseCursors.grab,
      TerminalMouseCursor.grabbing => SystemMouseCursors.grabbing,
      TerminalMouseCursor.allScroll => SystemMouseCursors.allScroll,
      TerminalMouseCursor.colResize => SystemMouseCursors.resizeColumn,
      TerminalMouseCursor.rowResize => SystemMouseCursors.resizeRow,
      TerminalMouseCursor.nResize => SystemMouseCursors.resizeUp,
      TerminalMouseCursor.eResize => SystemMouseCursors.resizeRight,
      TerminalMouseCursor.sResize => SystemMouseCursors.resizeDown,
      TerminalMouseCursor.wResize => SystemMouseCursors.resizeLeft,
      TerminalMouseCursor.neResize => SystemMouseCursors.resizeUpRight,
      TerminalMouseCursor.nwResize => SystemMouseCursors.resizeUpLeft,
      TerminalMouseCursor.seResize => SystemMouseCursors.resizeDownRight,
      TerminalMouseCursor.swResize => SystemMouseCursors.resizeDownLeft,
      TerminalMouseCursor.ewResize => SystemMouseCursors.resizeLeftRight,
      TerminalMouseCursor.nsResize => SystemMouseCursors.resizeUpDown,
      TerminalMouseCursor.neswResize => SystemMouseCursors.resizeUpRightDownLeft,
      TerminalMouseCursor.nwseResize => SystemMouseCursors.resizeUpLeftDownRight,
      TerminalMouseCursor.zoomIn => SystemMouseCursors.zoomIn,
      TerminalMouseCursor.zoomOut => SystemMouseCursors.zoomOut,
    };
  }
}
