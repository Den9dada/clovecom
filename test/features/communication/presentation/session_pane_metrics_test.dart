import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/session/session_pane_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionPaneMetrics', () {
    test('窄窗渐进隐藏与专注模式保持单一事实来源', () {
      final tiny = SessionPaneMetrics.resolve(
        width: 220,
        height: 30,
        focusMode: false,
        sendMode: SessionSendMode.data,
        sendBarCollapsed: false,
        preferredSendHeight: 140,
      );
      expect(tiny.showTabBar, isFalse);
      expect(tiny.showToolbar, isFalse);
      expect(tiny.showSendBar, isFalse);
      expect(tiny.compactSendBar, isTrue);

      final mid = SessionPaneMetrics.resolve(
        width: 300,
        height: 80,
        focusMode: false,
        sendMode: SessionSendMode.data,
        sendBarCollapsed: false,
        preferredSendHeight: 140,
      );
      expect(mid.showTabBar, isTrue);
      expect(mid.showToolbar, isTrue);
      expect(mid.showSendBar, isFalse);
      expect(mid.compactSendBar, isFalse);

      final focused = SessionPaneMetrics.resolve(
        width: 800,
        height: 600,
        focusMode: true,
        sendMode: SessionSendMode.data,
        sendBarCollapsed: false,
        preferredSendHeight: 140,
      );
      expect(focused.showTabBar, isFalse);
      expect(focused.showToolbar, isFalse);
      expect(focused.showSendBar, isFalse);
    });

    test('文件传输模式在中等高度下保证数据区至少保留 64px 可见，不发生挤压冲突', () {
      final medium = SessionPaneMetrics.resolve(
        width: 500,
        height: 240,
        focusMode: false,
        sendMode: SessionSendMode.fileTransfer,
        sendBarCollapsed: false,
        preferredSendHeight: 260,
      );
      expect(medium.showSendBar, isTrue);
      expect(240 - medium.sendBarHeight, greaterThanOrEqualTo(64));
      expect(medium.maxSendHeight, 176);

      final tall = SessionPaneMetrics.resolve(
        width: 600,
        height: 800,
        focusMode: false,
        sendMode: SessionSendMode.data,
        sendBarCollapsed: false,
        preferredSendHeight: 360,
      );
      expect(tall.maxSendHeight, SessionPaneMetrics.maxSendBarHeight);
      expect(tall.sendBarHeight, 360);
    });

    test('折叠态发送栏固定返回 24px 高度', () {
      final collapsed = SessionPaneMetrics.resolve(
        width: 500,
        height: 500,
        focusMode: false,
        sendMode: SessionSendMode.fileTransfer,
        sendBarCollapsed: true,
        preferredSendHeight: 240,
      );
      expect(collapsed.sendBarHeight, SessionPaneMetrics.collapsedSendBarHeight);
    });
  });
}
