import 'package:clovecom/features/communication/application/terminal/ghostty_key_mapper.dart';
import 'package:clovecom/features/communication/presentation/terminal/ghostty_mouse_mapper.dart';
import 'package:clovecom/features/communication/application/terminal/terminal_engine.dart';
import 'package:clovecom/src/third_party/ghostty_vt.g.dart' as vt;
import 'package:clovecom/shared/design_system/theme/terminal_color_schemes.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_text_highlighter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GhosttyKeyMapper', () {
    test('映射常用物理键与功能键', () {
      expect(
        GhosttyKeyMapper.mapPhysicalKey(PhysicalKeyboardKey.keyA),
        vt.GhosttyKey.GHOSTTY_KEY_A,
      );
      expect(
        GhosttyKeyMapper.mapPhysicalKey(PhysicalKeyboardKey.enter),
        vt.GhosttyKey.GHOSTTY_KEY_ENTER,
      );
      expect(
        GhosttyKeyMapper.mapPhysicalKey(PhysicalKeyboardKey.arrowUp),
        vt.GhosttyKey.GHOSTTY_KEY_ARROW_UP,
      );
      expect(
        GhosttyKeyMapper.mapPhysicalKey(PhysicalKeyboardKey.f12),
        vt.GhosttyKey.GHOSTTY_KEY_F12,
      );
    });

    test('过滤 C0 控制字符与 DEL，不作为 utf8 传入', () {
      const ctrlC = KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.keyC,
        logicalKey: LogicalKeyboardKey.keyC,
        character: '\x03',
        timeStamp: Duration.zero,
      );
      final mapped = GhosttyKeyMapper.fromFlutterKeyEvent(ctrlC);
      expect(mapped.key, vt.GhosttyKey.GHOSTTY_KEY_C);
      expect(mapped.utf8Text, isEmpty);
      expect(mapped.unshiftedCodepoint, 0x63);
    });
  });

  group('GhosttyMouseMapper', () {
    test('映射按钮掩码、滚轮方向与鼠标光标形状', () {
      expect(
        GhosttyMouseMapper.buttonFromMask(kPrimaryMouseButton),
        TerminalMouseButton.left,
      );
      expect(
        GhosttyMouseMapper.buttonFromMask(kSecondaryMouseButton),
        TerminalMouseButton.right,
      );
      expect(
        GhosttyMouseMapper.wheelButton(-120),
        TerminalMouseButton.wheelUp,
      );
      expect(
        GhosttyMouseMapper.wheelButton(120),
        TerminalMouseButton.wheelDown,
      );
      expect(
        GhosttyMouseMapper.toFlutterCursor(TerminalMouseCursor.pointer),
        SystemMouseCursors.click,
      );
      expect(
        GhosttyMouseMapper.toFlutterCursor(TerminalMouseCursor.text),
        SystemMouseCursors.text,
      );
    });
  });

  group('matchTerminalSemanticHighlights', () {
    test('高亮嵌入式 Shell 提示符、日志级别与十六进制数值', () {
      final scheme = defaultTerminalColorScheme;
      final promptSpans = matchTerminalSemanticHighlights(
        'dengrf:/\$ sysinfo 0x1A2B OK',
        scheme,
      );
      expect(promptSpans.length, 3);
      expect(promptSpans[0].color, scheme.rx);
      expect(promptSpans[0].bold, isTrue);
      expect(promptSpans[1].color, scheme.number);
      expect(promptSpans[2].color, scheme.info);

      final logSpans = matchTerminalSemanticHighlights(
        '[E/I2C] bus FAIL addr 0x50',
        scheme,
      );
      expect(logSpans.any((s) => s.color == scheme.notice), isTrue);
      expect(logSpans.any((s) => s.color == scheme.number), isTrue);
    });
  });
}
