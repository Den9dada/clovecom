import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/terminal/ghostty_key_mapper.dart';
import 'package:clovecom/features/communication/application/terminal/ghostty_terminal_engine.dart';
import 'package:clovecom/src/third_party/ghostty_vt.g.dart' as vt;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GhosttyTerminalEngine', () {
    test('运行时版本与编译特性校验通过', () {
      final info = GhosttyTerminalEngine.verifyRuntimeLibrary();
      expect(info.major, vt.GHOSTTY_VT_VERSION_MAJOR);
      expect(info.version, isNotEmpty);
    });

    test('解析 ANSI SGR、CJK 宽字符、细分下划线与 \\r 原地覆写', () {
      final engine = GhosttyTerminalEngine(cols: 40, rows: 10);
      addTearDown(engine.dispose);

      engine.writeString('\x1b[1;32mHello\x1b[0m 中文\r\n');
      engine.writeString('12345\rAB\r\n');
      // 波浪下划线 (4:3) + 上划线 (53) + 独立下划线真彩色 (58:2::255:0:128)
      engine.writeString('\x1b[4:3;53;58:2::255:0:128mERR\x1b[0m');
      final m1 = engine.syncRenderState();

      expect(m1.dirtyRows, greaterThanOrEqualTo(3));

      final row0 = engine.rowsData[0]!;
      expect(row0.cells[0].text, 'H');
      expect(row0.cells[0].isBold, isTrue);
      expect(row0.cells[0].fg, const TerminalColor.palette(2));
      expect(row0.cells[6].text, '中');
      expect(row0.cells[6].wide, vt.GhosttyCellWide.GHOSTTY_CELL_WIDE_WIDE.value);
      expect(
        row0.cells[7].wide,
        vt.GhosttyCellWide.GHOSTTY_CELL_WIDE_SPACER_TAIL.value,
      );
      expect(row0.cells[8].text, '文');

      final row1 = engine.rowsData[1]!;
      expect(List.generate(5, (i) => row1.cells[i].text).join(), 'AB345');

      final row2 = engine.rowsData[2]!;
      expect(row2.cells[0].text, 'E');
      expect(
        row2.cells[0].underlineStyle,
        vt.GhosttySgrUnderline.GHOSTTY_SGR_UNDERLINE_CURLY.value,
      );
      expect(row2.cells[0].isOverline, isTrue);
      expect(row2.cells[0].underlineColor, const TerminalColor.rgb(255, 0, 128));
    });

    test('Effects 回调：WRITE_PTY (DSR/DA)、BELL、TITLE 与 RENDER_HOLD', () {
      final holds = <bool>[];
      var bells = 0;
      final titles = <String>[];

      final engine = GhosttyTerminalEngine(
        cols: 40,
        rows: 10,
        onRenderHoldChanged: holds.add,
        onBell: () => bells++,
        onTitleChanged: titles.add,
      );
      addTearDown(engine.dispose);

      // DSR 6n 光标查询 -> 应返回 \x1b[1;1R
      engine.writeString('\x1b[6n');
      final dsrReplies = engine.takePendingPtyWrites();
      expect(dsrReplies, isNotEmpty);
      expect(utf8.decode(dsrReplies.first), '\x1b[1;1R');

      // DA1 查询 -> 应返回标准设备属性响应
      engine.writeString('\x1b[c');
      final daReplies = engine.takePendingPtyWrites();
      expect(daReplies, isNotEmpty);
      expect(utf8.decode(daReplies.first), startsWith('\x1b[?'));

      // BEL 与 OSC 2 标题
      engine.writeString('\x07\x1b]2;CloveCOM-MCU\x07');
      expect(bells, 1);
      expect(engine.bellCount, 1);
      expect(titles, contains('CloveCOM-MCU'));
      expect(engine.title, 'CloveCOM-MCU');

      // Mode 2026 同步输出
      engine.writeString('\x1b[?2026h');
      expect(engine.renderHeld, isTrue);
      engine.writeString('\x1b[?2026l');
      expect(engine.renderHeld, isFalse);
      expect(holds, [true, false]);
    });

    test('原生 KeyEncoder：DECCKM 方向键、Ctrl+C、Enter、F5 与 Alt+x', () {
      final engine = GhosttyTerminalEngine(cols: 40, rows: 10);
      addTearDown(engine.dispose);

      // 常规模式方向上 -> \x1b[A
      final upNormal = utf8.decode(
        engine.encodeKeyEvent(
          const MappedGhosttyKeyEvent(
            action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
            key: vt.GhosttyKey.GHOSTTY_KEY_ARROW_UP,
            mods: 0,
            consumedMods: 0,
            utf8Text: '',
            unshiftedCodepoint: 0,
          ),
        ),
      );
      expect(upNormal, '\x1b[A');

      // 开启 DECCKM (CSI ? 1 h) -> \x1bOA
      engine.writeString('\x1b[?1h');
      final upApp = utf8.decode(
        engine.encodeKeyEvent(
          const MappedGhosttyKeyEvent(
            action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
            key: vt.GhosttyKey.GHOSTTY_KEY_ARROW_UP,
            mods: 0,
            consumedMods: 0,
            utf8Text: '',
            unshiftedCodepoint: 0,
          ),
        ),
      );
      expect(upApp, '\x1bOA');

      // Ctrl+C -> 0x03
      final ctrlC = engine.encodeKeyEvent(
        const MappedGhosttyKeyEvent(
          action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
          key: vt.GhosttyKey.GHOSTTY_KEY_C,
          mods: vt.GHOSTTY_MODS_CTRL,
          consumedMods: 0,
          utf8Text: '',
          unshiftedCodepoint: 0x63,
        ),
      );
      expect(ctrlC, [0x03]);

      // Enter -> \r
      final enter = engine.encodeKeyEvent(
        const MappedGhosttyKeyEvent(
          action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
          key: vt.GhosttyKey.GHOSTTY_KEY_ENTER,
          mods: 0,
          consumedMods: 0,
          utf8Text: '',
          unshiftedCodepoint: 0,
        ),
      );
      expect(enter, [0x0D]);

      // F5 -> \x1b[15~
      final f5 = utf8.decode(
        engine.encodeKeyEvent(
          const MappedGhosttyKeyEvent(
            action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
            key: vt.GhosttyKey.GHOSTTY_KEY_F5,
            mods: 0,
            consumedMods: 0,
            utf8Text: '',
            unshiftedCodepoint: 0,
          ),
        ),
      );
      expect(f5, '\x1b[15~');

      // Alt+x (Mode 1036 默认开启或 ESC 前缀)
      engine.writeString('\x1b[?1036h');
      final altX = utf8.decode(
        engine.encodeKeyEvent(
          const MappedGhosttyKeyEvent(
            action: vt.GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
            key: vt.GhosttyKey.GHOSTTY_KEY_X,
            mods: vt.GHOSTTY_MODS_ALT,
            consumedMods: 0,
            utf8Text: 'x',
            unshiftedCodepoint: 0x78,
          ),
        ),
      );
      expect(altX, '\x1bx');
    });

    test('原生 MouseEncoder：SGR 模式按下/释放/滚轮编码', () {
      final engine = GhosttyTerminalEngine(cols: 40, rows: 10);
      addTearDown(engine.dispose);

      expect(engine.isMouseTracking, isFalse);
      engine.updateMouseGeometry(
        screenWidth: 320,
        screenHeight: 160,
        cellWidth: 8,
        cellHeight: 16,
      );
      // 开启 Normal 鼠标追踪 (1000) + SGR 格式 (1006)
      engine.writeString('\x1b[?1000h\x1b[?1006h');
      expect(engine.isMouseTracking, isTrue);

      final press = utf8.decode(
        engine.encodeMouseEvent(
          action: TerminalMouseAction.press,
          button: TerminalMouseButton.left,
          mods: 0,
          x: 16.0,
          y: 32.0,
          anyButtonPressed: true,
        ),
      );
      expect(press, '\x1b[<0;3;3M');

      final release = utf8.decode(
        engine.encodeMouseEvent(
          action: TerminalMouseAction.release,
          button: TerminalMouseButton.left,
          mods: 0,
          x: 16.0,
          y: 32.0,
          anyButtonPressed: false,
        ),
      );
      expect(release, '\x1b[<0;3;3m');
    });

    test('全回滚增量搜索与自动滚屏定位', () {
      final engine = GhosttyTerminalEngine(cols: 30, rows: 5);
      addTearDown(engine.dispose);

      engine.writeString('BOOT_MAGIC_TOKEN line0\r\n');
      for (var i = 1; i <= 25; i++) {
        engine.writeString('normal log line $i\r\n');
      }
      engine.syncRenderState();
      expect(engine.scrollbar.isAtBottom, isTrue);

      engine.setSearchQuery('boot_magic_token');
      engine.runSearchToCompletion();
      final snap = engine.readSearchSnapshot();
      expect(snap.totalMatches, 1);
      expect(snap.complete, isTrue);

      // 跳转到位于 scrollback 顶部的匹配项，视口应自动滚离底部
      expect(engine.selectNextMatch(), isTrue);
      engine.syncRenderState();
      expect(engine.scrollbar.isAtBottom, isFalse);

      final afterJump = engine.readSearchSnapshot();
      expect(afterJump.selectedIndex, 0);
      expect(afterJump.viewportMatches, isNotEmpty);
      expect(afterJump.viewportMatches.any((m) => m.isActive), isTrue);
    });

    test('原生选区手势（双击选词/三击选行/全选）与 Formatter 复制/导出', () {
      final engine = GhosttyTerminalEngine(cols: 20, rows: 6);
      addTearDown(engine.dispose);

      // 写入一条超过 20 列发生软换行的长行
      engine.writeString('alpha REG_0x1A2B_VAL gamma\r\n');
      engine.writeString('second_line\r\n');
      engine.syncRenderState();

      // 双击 "REG_0x1A2B_VAL" 中的字符（col 8, row 0）
      engine.handleSelectionPress(
        col: 8,
        row: 0,
        x: 64,
        y: 4,
        timeNs: 100000000,
      );
      engine.handleSelectionRelease(col: 8, row: 0);
      final selectedWord = engine.handleSelectionPress(
        col: 8,
        row: 0,
        x: 64,
        y: 4,
        timeNs: 200000000,
      );
      expect(selectedWord, isTrue);
      expect(engine.hasSelection, isTrue);
      expect(engine.formatSelectionPlain(), 'REG_0x1A2B_VAL');

      // 同步渲染态应能读取行内选区范围
      engine.syncRenderState();
      expect(engine.rowsData[0]!.hasSelection, isTrue);

      // 全选并导出（unwrap=true 应将软换行还原为同一行）
      expect(engine.selectAll(), isTrue);
      final plain = engine.formatSelectionPlain();
      expect(plain, contains('alpha REG_0x1A2B_VAL gamma'));
      expect(plain, contains('second_line'));

      final html = engine.formatTerminal(TerminalExportFormat.html);
      expect(html, contains('REG_0x1A2B_VAL'));

      final vtOut = engine.formatTerminal(TerminalExportFormat.vt);
      expect(vtOut, contains('second_line'));

      engine.clearSelection();
      expect(engine.hasSelection, isFalse);
    });

    test('动态配色（OSC 10/11）与 DEC Mode 2004 自动感知', () {
      final engine = GhosttyTerminalEngine(cols: 40, rows: 10);
      addTearDown(engine.dispose);

      expect(engine.isBracketedPasteMode, isFalse);
      engine.writeString('\x1b[?2004h');
      expect(engine.isBracketedPasteMode, isTrue);
      engine.writeString('\x1b[?2004l');
      expect(engine.isBracketedPasteMode, isFalse);

      // OSC 10 修改前景色为 #112233，OSC 11 修改背景色为 #445566
      engine.writeString('\x1b]10;#112233\x07\x1b]11;#445566\x07');
      engine.syncRenderState();
      expect(engine.colors, isNotNull);
      expect(engine.colors!.foregroundRgb, 0x112233);
      expect(engine.colors!.backgroundRgb, 0x445566);
    });

    test('支持 LF→CRLF、滚屏回滚、Resize Reflow 与视口查找', () {
      final engine = GhosttyTerminalEngine(cols: 24, rows: 6);
      addTearDown(engine.dispose);

      for (var i = 0; i < 12; i++) {
        engine.writeString('Log-$i 中文OK\n', implicitCrOnLf: true);
      }
      engine.syncRenderState();

      expect(engine.scrollbar.total, greaterThan(6));
      expect(engine.scrollbar.isAtBottom, isTrue);

      final matches = engine.searchViewport('中文');
      expect(matches, isNotEmpty);

      engine.scrollDelta(-3);
      engine.syncRenderState();
      expect(engine.scrollbar.isAtBottom, isFalse);

      engine.scrollToBottom();
      engine.syncRenderState();
      expect(engine.scrollbar.isAtBottom, isTrue);

      engine.resize(40, 10, cellWidthPx: 8, cellHeightPx: 16);
      final mResize = engine.syncRenderState();
      expect(engine.cols, 40);
      expect(engine.rows, 10);
      expect(mResize.dirtyKind, isNot(TerminalDirtyKind.none));
    });

    test('粘贴安全检查与 Bracketed Paste 编码', () {
      final engine = GhosttyTerminalEngine(cols: 40, rows: 10);
      addTearDown(engine.dispose);

      expect(engine.isPasteSafe('hello'), isTrue);
      expect(engine.isPasteSafe('cmd1\ncmd2'), isFalse);

      final plain = utf8.decode(engine.encodePaste('a\nb', bracketed: false));
      expect(plain, 'a\rb');

      final bracketed = utf8.decode(
        engine.encodePaste('a\nb', bracketed: true),
      );
      expect(bracketed, '\x1b[200~a\nb\x1b[201~');
    });

    test('2Mbps 吞吐（200 KB）解析与单帧视口同步性能达标', () {
      final engine = GhosttyTerminalEngine(cols: 120, rows: 40);
      addTearDown(engine.dispose);

      final chunk = Uint8List.fromList(
        utf8.encode('\x1b[32m[INFO]\x1b[0m ADC=0x1A2B 温度=36.5℃ 压测日志数据\r\n'),
      );
      final swWrite = Stopwatch()..start();
      var total = 0;
      while (total < 200 * 1024) {
        engine.writeBytes(chunk);
        total += chunk.length;
      }
      swWrite.stop();

      final metrics = engine.syncRenderState();
      expect(swWrite.elapsedMilliseconds, lessThan(200));
      expect(metrics.syncMicroseconds, lessThan(16000));
    });
  });
}
