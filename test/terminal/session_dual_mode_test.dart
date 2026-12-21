import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/session/session_mode_switcher.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionDisplay 双模式持久化', () {
    test('默认进入调试模式并兼容旧版 JSON 恢复', () {
      final display = SessionDisplay(DisplayConfig());
      expect(display.mode, SessionViewMode.debug);
      expect(display.terminalLocalEcho, isFalse);
      expect(display.terminalImplicitCrOnLf, isTrue);
      expect(display.terminalEnterSequence, TerminalEnterSequence.cr);
      expect(display.terminalFixedCols, isNull);
      expect(display.terminalBracketedPaste, isFalse);

      // 兼容不含双模式字段的旧配置
      display.restore({'hex': true, 'fontSize': 15});
      expect(display.mode, SessionViewMode.debug);
      expect(display.hex, isTrue);
      expect(display.fontSize, 15);
    });

    test('完整序列化与反序列化终端模式配置', () {
      final source = SessionDisplay(DisplayConfig())
        ..mode = SessionViewMode.terminal
        ..terminalLocalEcho = true
        ..terminalImplicitCrOnLf = false
        ..terminalEnterSequence = TerminalEnterSequence.crlf
        ..terminalFixedCols = 80
        ..terminalBracketedPaste = true;

      final restored = SessionDisplay(DisplayConfig())
        ..restore(Map<String, dynamic>.from(source.toJson()));

      expect(restored.mode, SessionViewMode.terminal);
      expect(restored.terminalLocalEcho, isTrue);
      expect(restored.terminalImplicitCrOnLf, isFalse);
      expect(restored.terminalEnterSequence, TerminalEnterSequence.crlf);
      expect(restored.terminalFixedCols, 80);
      expect(restored.terminalBracketedPaste, isTrue);
    });
  });

  group('SessionModeSwitcher 组件', () {
    testWidgets('点击分段切换触发模式变更回调', (tester) async {
      SessionViewMode current = SessionViewMode.debug;
      await tester.pumpWidget(
        FluentApp(
          home: StatefulBuilder(
            builder: (context, setState) => SessionModeSwitcher(
              sessionId: 's1',
              mode: current,
              onChanged: (next) => setState(() => current = next),
              foreground: const Color(0xFF000000),
              accent: const Color(0xFF0078D4),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('session-mode-terminal-s1')));
      await tester.pump();
      expect(current, SessionViewMode.terminal);

      await tester.tap(find.byKey(const ValueKey('session-mode-debug-s1')));
      await tester.pump();
      expect(current, SessionViewMode.debug);
    });
  });
}
