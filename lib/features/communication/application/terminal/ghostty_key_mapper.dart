import 'package:flutter/services.dart';

import '../../../../src/third_party/ghostty_vt.g.dart' as vt;

/// 标准化后的终端键盘事件输入（供 `GhosttyTerminalEngine.encodeKeyEvent` 使用）。
class MappedGhosttyKeyEvent {
  const MappedGhosttyKeyEvent({
    required this.action,
    required this.key,
    required this.mods,
    required this.consumedMods,
    required this.utf8Text,
    required this.unshiftedCodepoint,
    this.composing = false,
  });

  final vt.GhosttyKeyAction action;
  final vt.GhosttyKey key;
  final int mods;
  final int consumedMods;
  final String utf8Text;
  final int unshiftedCodepoint;
  final bool composing;
}

/// 将 Flutter `KeyEvent` 与 `HardwareKeyboard` 状态映射为 `libghostty-vt` 键盘事件参数。
class GhosttyKeyMapper {
  GhosttyKeyMapper._();

  static MappedGhosttyKeyEvent fromFlutterKeyEvent(
    KeyEvent event, {
    bool composing = false,
  }) {
    final action = switch (event) {
      KeyDownEvent() => vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
      KeyRepeatEvent() => vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_REPEAT,
      KeyUpEvent() => vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_RELEASE,
      _ => vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
    };

    final key = mapPhysicalKey(event.physicalKey);
    final mods = currentMods();

    // 遵循 key/event.h 约定：不得向 utf8 传入 C0 控制符（0x00-0x1F）或 DEL（0x7F），
    // 且 Ctrl/Super 按下时由编码器根据物理键/未加修饰码点推导控制序列。
    final rawChar = event.character;
    final hasCtrlOrMeta =
        (mods & (vt.GHOSTTY_MODS_CTRL | vt.GHOSTTY_MODS_SUPER)) != 0;
    var utf8Text = '';
    if (!hasCtrlOrMeta && rawChar != null && rawChar.isNotEmpty) {
      final first = rawChar.runes.first;
      if (first >= 0x20 && first != 0x7F) {
        utf8Text = rawChar;
      }
    }

    final unshifted = _unshiftedCodepoint(key, event.logicalKey);

    var consumedMods = 0;
    if (utf8Text.isNotEmpty && (mods & vt.GHOSTTY_MODS_SHIFT) != 0) {
      consumedMods |= vt.GHOSTTY_MODS_SHIFT;
    }

    return MappedGhosttyKeyEvent(
      action: action,
      key: key,
      mods: mods,
      consumedMods: consumedMods,
      utf8Text: utf8Text,
      unshiftedCodepoint: unshifted,
      composing: composing,
    );
  }

  /// 读取当前 `HardwareKeyboard` 修饰键位掩码（含左右侧与锁定键）。
  static int currentMods() {
    final kb = HardwareKeyboard.instance;
    final keys = kb.physicalKeysPressed;
    var mods = 0;

    final shiftLeft = keys.contains(PhysicalKeyboardKey.shiftLeft);
    final shiftRight = keys.contains(PhysicalKeyboardKey.shiftRight);
    if (kb.isShiftPressed || shiftLeft || shiftRight) {
      mods |= vt.GHOSTTY_MODS_SHIFT;
      if (shiftRight && !shiftLeft) mods |= vt.GHOSTTY_MODS_SHIFT_SIDE;
    }

    final ctrlLeft = keys.contains(PhysicalKeyboardKey.controlLeft);
    final ctrlRight = keys.contains(PhysicalKeyboardKey.controlRight);
    if (kb.isControlPressed || ctrlLeft || ctrlRight) {
      mods |= vt.GHOSTTY_MODS_CTRL;
      if (ctrlRight && !ctrlLeft) mods |= vt.GHOSTTY_MODS_CTRL_SIDE;
    }

    final altLeft = keys.contains(PhysicalKeyboardKey.altLeft);
    final altRight = keys.contains(PhysicalKeyboardKey.altRight);
    if (kb.isAltPressed || altLeft || altRight) {
      mods |= vt.GHOSTTY_MODS_ALT;
      if (altRight && !altLeft) mods |= vt.GHOSTTY_MODS_ALT_SIDE;
    }

    final metaLeft = keys.contains(PhysicalKeyboardKey.metaLeft);
    final metaRight = keys.contains(PhysicalKeyboardKey.metaRight);
    if (kb.isMetaPressed || metaLeft || metaRight) {
      mods |= vt.GHOSTTY_MODS_SUPER;
      if (metaRight && !metaLeft) mods |= vt.GHOSTTY_MODS_SUPER_SIDE;
    }

    if (kb.lockModesEnabled.contains(KeyboardLockMode.capsLock)) {
      mods |= vt.GHOSTTY_MODS_CAPS_LOCK;
    }
    if (kb.lockModesEnabled.contains(KeyboardLockMode.numLock)) {
      mods |= vt.GHOSTTY_MODS_NUM_LOCK;
    }
    return mods;
  }

  /// 将 Flutter `PhysicalKeyboardKey` 映射为 `GhosttyKey`（W3C code 标准）。
  static vt.GhosttyKey mapPhysicalKey(PhysicalKeyboardKey physicalKey) {
    return _physicalKeyMap[physicalKey] ??
        vt.GhosttyKey.GHOSTTY_KEY_UNIDENTIFIED;
  }

  static int _unshiftedCodepoint(
    vt.GhosttyKey key,
    LogicalKeyboardKey logicalKey,
  ) {
    final mapped = _usUnshiftedCodepoints[key];
    if (mapped != null) return mapped;
    final id = logicalKey.keyId;
    if (id >= 0x20 && id <= 0x10FFFF && (id & 0xFF00000000) == 0) {
      // 将大写 ASCII 归一化为小写未加 Shift 码点
      if (id >= 0x41 && id <= 0x5A) return id + 32;
      return id;
    }
    return 0;
  }

  static final Map<PhysicalKeyboardKey, vt.GhosttyKey> _physicalKeyMap = {
    // Writing System Keys
    PhysicalKeyboardKey.backquote: vt.GhosttyKey.GHOSTTY_KEY_BACKQUOTE,
    PhysicalKeyboardKey.backslash: vt.GhosttyKey.GHOSTTY_KEY_BACKSLASH,
    PhysicalKeyboardKey.bracketLeft: vt.GhosttyKey.GHOSTTY_KEY_BRACKET_LEFT,
    PhysicalKeyboardKey.bracketRight: vt.GhosttyKey.GHOSTTY_KEY_BRACKET_RIGHT,
    PhysicalKeyboardKey.comma: vt.GhosttyKey.GHOSTTY_KEY_COMMA,
    PhysicalKeyboardKey.digit0: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_0,
    PhysicalKeyboardKey.digit1: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_1,
    PhysicalKeyboardKey.digit2: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_2,
    PhysicalKeyboardKey.digit3: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_3,
    PhysicalKeyboardKey.digit4: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_4,
    PhysicalKeyboardKey.digit5: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_5,
    PhysicalKeyboardKey.digit6: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_6,
    PhysicalKeyboardKey.digit7: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_7,
    PhysicalKeyboardKey.digit8: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_8,
    PhysicalKeyboardKey.digit9: vt.GhosttyKey.GHOSTTY_KEY_DIGIT_9,
    PhysicalKeyboardKey.equal: vt.GhosttyKey.GHOSTTY_KEY_EQUAL,
    PhysicalKeyboardKey.intlBackslash: vt.GhosttyKey.GHOSTTY_KEY_INTL_BACKSLASH,
    PhysicalKeyboardKey.intlRo: vt.GhosttyKey.GHOSTTY_KEY_INTL_RO,
    PhysicalKeyboardKey.intlYen: vt.GhosttyKey.GHOSTTY_KEY_INTL_YEN,
    PhysicalKeyboardKey.keyA: vt.GhosttyKey.GHOSTTY_KEY_A,
    PhysicalKeyboardKey.keyB: vt.GhosttyKey.GHOSTTY_KEY_B,
    PhysicalKeyboardKey.keyC: vt.GhosttyKey.GHOSTTY_KEY_C,
    PhysicalKeyboardKey.keyD: vt.GhosttyKey.GHOSTTY_KEY_D,
    PhysicalKeyboardKey.keyE: vt.GhosttyKey.GHOSTTY_KEY_E,
    PhysicalKeyboardKey.keyF: vt.GhosttyKey.GHOSTTY_KEY_F,
    PhysicalKeyboardKey.keyG: vt.GhosttyKey.GHOSTTY_KEY_G,
    PhysicalKeyboardKey.keyH: vt.GhosttyKey.GHOSTTY_KEY_H,
    PhysicalKeyboardKey.keyI: vt.GhosttyKey.GHOSTTY_KEY_I,
    PhysicalKeyboardKey.keyJ: vt.GhosttyKey.GHOSTTY_KEY_J,
    PhysicalKeyboardKey.keyK: vt.GhosttyKey.GHOSTTY_KEY_K,
    PhysicalKeyboardKey.keyL: vt.GhosttyKey.GHOSTTY_KEY_L,
    PhysicalKeyboardKey.keyM: vt.GhosttyKey.GHOSTTY_KEY_M,
    PhysicalKeyboardKey.keyN: vt.GhosttyKey.GHOSTTY_KEY_N,
    PhysicalKeyboardKey.keyO: vt.GhosttyKey.GHOSTTY_KEY_O,
    PhysicalKeyboardKey.keyP: vt.GhosttyKey.GHOSTTY_KEY_P,
    PhysicalKeyboardKey.keyQ: vt.GhosttyKey.GHOSTTY_KEY_Q,
    PhysicalKeyboardKey.keyR: vt.GhosttyKey.GHOSTTY_KEY_R,
    PhysicalKeyboardKey.keyS: vt.GhosttyKey.GHOSTTY_KEY_S,
    PhysicalKeyboardKey.keyT: vt.GhosttyKey.GHOSTTY_KEY_T,
    PhysicalKeyboardKey.keyU: vt.GhosttyKey.GHOSTTY_KEY_U,
    PhysicalKeyboardKey.keyV: vt.GhosttyKey.GHOSTTY_KEY_V,
    PhysicalKeyboardKey.keyW: vt.GhosttyKey.GHOSTTY_KEY_W,
    PhysicalKeyboardKey.keyX: vt.GhosttyKey.GHOSTTY_KEY_X,
    PhysicalKeyboardKey.keyY: vt.GhosttyKey.GHOSTTY_KEY_Y,
    PhysicalKeyboardKey.keyZ: vt.GhosttyKey.GHOSTTY_KEY_Z,
    PhysicalKeyboardKey.minus: vt.GhosttyKey.GHOSTTY_KEY_MINUS,
    PhysicalKeyboardKey.period: vt.GhosttyKey.GHOSTTY_KEY_PERIOD,
    PhysicalKeyboardKey.quote: vt.GhosttyKey.GHOSTTY_KEY_QUOTE,
    PhysicalKeyboardKey.semicolon: vt.GhosttyKey.GHOSTTY_KEY_SEMICOLON,
    PhysicalKeyboardKey.slash: vt.GhosttyKey.GHOSTTY_KEY_SLASH,

    // Functional Keys
    PhysicalKeyboardKey.altLeft: vt.GhosttyKey.GHOSTTY_KEY_ALT_LEFT,
    PhysicalKeyboardKey.altRight: vt.GhosttyKey.GHOSTTY_KEY_ALT_RIGHT,
    PhysicalKeyboardKey.backspace: vt.GhosttyKey.GHOSTTY_KEY_BACKSPACE,
    PhysicalKeyboardKey.capsLock: vt.GhosttyKey.GHOSTTY_KEY_CAPS_LOCK,
    PhysicalKeyboardKey.contextMenu: vt.GhosttyKey.GHOSTTY_KEY_CONTEXT_MENU,
    PhysicalKeyboardKey.controlLeft: vt.GhosttyKey.GHOSTTY_KEY_CONTROL_LEFT,
    PhysicalKeyboardKey.controlRight: vt.GhosttyKey.GHOSTTY_KEY_CONTROL_RIGHT,
    PhysicalKeyboardKey.enter: vt.GhosttyKey.GHOSTTY_KEY_ENTER,
    PhysicalKeyboardKey.metaLeft: vt.GhosttyKey.GHOSTTY_KEY_META_LEFT,
    PhysicalKeyboardKey.metaRight: vt.GhosttyKey.GHOSTTY_KEY_META_RIGHT,
    PhysicalKeyboardKey.shiftLeft: vt.GhosttyKey.GHOSTTY_KEY_SHIFT_LEFT,
    PhysicalKeyboardKey.shiftRight: vt.GhosttyKey.GHOSTTY_KEY_SHIFT_RIGHT,
    PhysicalKeyboardKey.space: vt.GhosttyKey.GHOSTTY_KEY_SPACE,
    PhysicalKeyboardKey.tab: vt.GhosttyKey.GHOSTTY_KEY_TAB,

    // Control Pad
    PhysicalKeyboardKey.delete: vt.GhosttyKey.GHOSTTY_KEY_DELETE,
    PhysicalKeyboardKey.end: vt.GhosttyKey.GHOSTTY_KEY_END,
    PhysicalKeyboardKey.home: vt.GhosttyKey.GHOSTTY_KEY_HOME,
    PhysicalKeyboardKey.insert: vt.GhosttyKey.GHOSTTY_KEY_INSERT,
    PhysicalKeyboardKey.pageDown: vt.GhosttyKey.GHOSTTY_KEY_PAGE_DOWN,
    PhysicalKeyboardKey.pageUp: vt.GhosttyKey.GHOSTTY_KEY_PAGE_UP,

    // Arrow Pad
    PhysicalKeyboardKey.arrowDown: vt.GhosttyKey.GHOSTTY_KEY_ARROW_DOWN,
    PhysicalKeyboardKey.arrowLeft: vt.GhosttyKey.GHOSTTY_KEY_ARROW_LEFT,
    PhysicalKeyboardKey.arrowRight: vt.GhosttyKey.GHOSTTY_KEY_ARROW_RIGHT,
    PhysicalKeyboardKey.arrowUp: vt.GhosttyKey.GHOSTTY_KEY_ARROW_UP,

    // Numpad
    PhysicalKeyboardKey.numLock: vt.GhosttyKey.GHOSTTY_KEY_NUM_LOCK,
    PhysicalKeyboardKey.numpad0: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_0,
    PhysicalKeyboardKey.numpad1: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_1,
    PhysicalKeyboardKey.numpad2: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_2,
    PhysicalKeyboardKey.numpad3: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_3,
    PhysicalKeyboardKey.numpad4: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_4,
    PhysicalKeyboardKey.numpad5: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_5,
    PhysicalKeyboardKey.numpad6: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_6,
    PhysicalKeyboardKey.numpad7: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_7,
    PhysicalKeyboardKey.numpad8: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_8,
    PhysicalKeyboardKey.numpad9: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_9,
    PhysicalKeyboardKey.numpadAdd: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_ADD,
    PhysicalKeyboardKey.numpadDecimal: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_DECIMAL,
    PhysicalKeyboardKey.numpadDivide: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_DIVIDE,
    PhysicalKeyboardKey.numpadEnter: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_ENTER,
    PhysicalKeyboardKey.numpadEqual: vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_EQUAL,
    PhysicalKeyboardKey.numpadMultiply:
        vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_MULTIPLY,
    PhysicalKeyboardKey.numpadSubtract:
        vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_SUBTRACT,

    // Function Section
    PhysicalKeyboardKey.escape: vt.GhosttyKey.GHOSTTY_KEY_ESCAPE,
    PhysicalKeyboardKey.f1: vt.GhosttyKey.GHOSTTY_KEY_F1,
    PhysicalKeyboardKey.f2: vt.GhosttyKey.GHOSTTY_KEY_F2,
    PhysicalKeyboardKey.f3: vt.GhosttyKey.GHOSTTY_KEY_F3,
    PhysicalKeyboardKey.f4: vt.GhosttyKey.GHOSTTY_KEY_F4,
    PhysicalKeyboardKey.f5: vt.GhosttyKey.GHOSTTY_KEY_F5,
    PhysicalKeyboardKey.f6: vt.GhosttyKey.GHOSTTY_KEY_F6,
    PhysicalKeyboardKey.f7: vt.GhosttyKey.GHOSTTY_KEY_F7,
    PhysicalKeyboardKey.f8: vt.GhosttyKey.GHOSTTY_KEY_F8,
    PhysicalKeyboardKey.f9: vt.GhosttyKey.GHOSTTY_KEY_F9,
    PhysicalKeyboardKey.f10: vt.GhosttyKey.GHOSTTY_KEY_F10,
    PhysicalKeyboardKey.f11: vt.GhosttyKey.GHOSTTY_KEY_F11,
    PhysicalKeyboardKey.f12: vt.GhosttyKey.GHOSTTY_KEY_F12,
    PhysicalKeyboardKey.f13: vt.GhosttyKey.GHOSTTY_KEY_F13,
    PhysicalKeyboardKey.f14: vt.GhosttyKey.GHOSTTY_KEY_F14,
    PhysicalKeyboardKey.f15: vt.GhosttyKey.GHOSTTY_KEY_F15,
    PhysicalKeyboardKey.f16: vt.GhosttyKey.GHOSTTY_KEY_F16,
    PhysicalKeyboardKey.f17: vt.GhosttyKey.GHOSTTY_KEY_F17,
    PhysicalKeyboardKey.f18: vt.GhosttyKey.GHOSTTY_KEY_F18,
    PhysicalKeyboardKey.f19: vt.GhosttyKey.GHOSTTY_KEY_F19,
    PhysicalKeyboardKey.f20: vt.GhosttyKey.GHOSTTY_KEY_F20,
    PhysicalKeyboardKey.f21: vt.GhosttyKey.GHOSTTY_KEY_F21,
    PhysicalKeyboardKey.f22: vt.GhosttyKey.GHOSTTY_KEY_F22,
    PhysicalKeyboardKey.f23: vt.GhosttyKey.GHOSTTY_KEY_F23,
    PhysicalKeyboardKey.f24: vt.GhosttyKey.GHOSTTY_KEY_F24,
    PhysicalKeyboardKey.printScreen: vt.GhosttyKey.GHOSTTY_KEY_PRINT_SCREEN,
    PhysicalKeyboardKey.scrollLock: vt.GhosttyKey.GHOSTTY_KEY_SCROLL_LOCK,
    PhysicalKeyboardKey.pause: vt.GhosttyKey.GHOSTTY_KEY_PAUSE,
  };

  /// 判断是否为应被终端拦截以防止焦点逃逸的导航/控制键。
  static bool isNavigationOrControlKey(vt.GhosttyKey key) => switch (key) {
    vt.GhosttyKey.GHOSTTY_KEY_TAB ||
    vt.GhosttyKey.GHOSTTY_KEY_ENTER ||
    vt.GhosttyKey.GHOSTTY_KEY_NUMPAD_ENTER ||
    vt.GhosttyKey.GHOSTTY_KEY_BACKSPACE ||
    vt.GhosttyKey.GHOSTTY_KEY_ESCAPE ||
    vt.GhosttyKey.GHOSTTY_KEY_ARROW_UP ||
    vt.GhosttyKey.GHOSTTY_KEY_ARROW_DOWN ||
    vt.GhosttyKey.GHOSTTY_KEY_ARROW_LEFT ||
    vt.GhosttyKey.GHOSTTY_KEY_ARROW_RIGHT ||
    vt.GhosttyKey.GHOSTTY_KEY_HOME ||
    vt.GhosttyKey.GHOSTTY_KEY_END ||
    vt.GhosttyKey.GHOSTTY_KEY_INSERT ||
    vt.GhosttyKey.GHOSTTY_KEY_DELETE ||
    vt.GhosttyKey.GHOSTTY_KEY_PAGE_UP ||
    vt.GhosttyKey.GHOSTTY_KEY_PAGE_DOWN ||
    vt.GhosttyKey.GHOSTTY_KEY_F1 ||
    vt.GhosttyKey.GHOSTTY_KEY_F2 ||
    vt.GhosttyKey.GHOSTTY_KEY_F3 ||
    vt.GhosttyKey.GHOSTTY_KEY_F4 ||
    vt.GhosttyKey.GHOSTTY_KEY_F5 ||
    vt.GhosttyKey.GHOSTTY_KEY_F6 ||
    vt.GhosttyKey.GHOSTTY_KEY_F7 ||
    vt.GhosttyKey.GHOSTTY_KEY_F8 ||
    vt.GhosttyKey.GHOSTTY_KEY_F9 ||
    vt.GhosttyKey.GHOSTTY_KEY_F10 ||
    vt.GhosttyKey.GHOSTTY_KEY_F11 ||
    vt.GhosttyKey.GHOSTTY_KEY_F12 => true,
    _ => false,
  };

  static const Map<vt.GhosttyKey, int> _usUnshiftedCodepoints = {
    vt.GhosttyKey.GHOSTTY_KEY_A: 0x61,
    vt.GhosttyKey.GHOSTTY_KEY_B: 0x62,
    vt.GhosttyKey.GHOSTTY_KEY_C: 0x63,
    vt.GhosttyKey.GHOSTTY_KEY_D: 0x64,
    vt.GhosttyKey.GHOSTTY_KEY_E: 0x65,
    vt.GhosttyKey.GHOSTTY_KEY_F: 0x66,
    vt.GhosttyKey.GHOSTTY_KEY_G: 0x67,
    vt.GhosttyKey.GHOSTTY_KEY_H: 0x68,
    vt.GhosttyKey.GHOSTTY_KEY_I: 0x69,
    vt.GhosttyKey.GHOSTTY_KEY_J: 0x6A,
    vt.GhosttyKey.GHOSTTY_KEY_K: 0x6B,
    vt.GhosttyKey.GHOSTTY_KEY_L: 0x6C,
    vt.GhosttyKey.GHOSTTY_KEY_M: 0x6D,
    vt.GhosttyKey.GHOSTTY_KEY_N: 0x6E,
    vt.GhosttyKey.GHOSTTY_KEY_O: 0x6F,
    vt.GhosttyKey.GHOSTTY_KEY_P: 0x70,
    vt.GhosttyKey.GHOSTTY_KEY_Q: 0x71,
    vt.GhosttyKey.GHOSTTY_KEY_R: 0x72,
    vt.GhosttyKey.GHOSTTY_KEY_S: 0x73,
    vt.GhosttyKey.GHOSTTY_KEY_T: 0x74,
    vt.GhosttyKey.GHOSTTY_KEY_U: 0x75,
    vt.GhosttyKey.GHOSTTY_KEY_V: 0x76,
    vt.GhosttyKey.GHOSTTY_KEY_W: 0x77,
    vt.GhosttyKey.GHOSTTY_KEY_X: 0x78,
    vt.GhosttyKey.GHOSTTY_KEY_Y: 0x79,
    vt.GhosttyKey.GHOSTTY_KEY_Z: 0x7A,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_0: 0x30,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_1: 0x31,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_2: 0x32,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_3: 0x33,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_4: 0x34,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_5: 0x35,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_6: 0x36,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_7: 0x37,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_8: 0x38,
    vt.GhosttyKey.GHOSTTY_KEY_DIGIT_9: 0x39,
    vt.GhosttyKey.GHOSTTY_KEY_BACKQUOTE: 0x60,
    vt.GhosttyKey.GHOSTTY_KEY_MINUS: 0x2D,
    vt.GhosttyKey.GHOSTTY_KEY_EQUAL: 0x3D,
    vt.GhosttyKey.GHOSTTY_KEY_BRACKET_LEFT: 0x5B,
    vt.GhosttyKey.GHOSTTY_KEY_BRACKET_RIGHT: 0x5D,
    vt.GhosttyKey.GHOSTTY_KEY_BACKSLASH: 0x5C,
    vt.GhosttyKey.GHOSTTY_KEY_SEMICOLON: 0x3B,
    vt.GhosttyKey.GHOSTTY_KEY_QUOTE: 0x27,
    vt.GhosttyKey.GHOSTTY_KEY_COMMA: 0x2C,
    vt.GhosttyKey.GHOSTTY_KEY_PERIOD: 0x2E,
    vt.GhosttyKey.GHOSTTY_KEY_SLASH: 0x2F,
    vt.GhosttyKey.GHOSTTY_KEY_SPACE: 0x20,
  };
}
