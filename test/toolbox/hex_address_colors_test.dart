import 'package:clovecom/features/toolbox/application/hxe_viewmodel.dart';
import 'package:clovecom/features/toolbox/presentation/tools/hxe_tool.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/hex_ascii_viewer.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/shared/binary/binary.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final _viewer = find.byType(HexAsciiViewer);
final _rows = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is HexEditorPainter,
);

HexEditorPainter _firstRow(WidgetTester tester) =>
    tester.widget<CustomPaint>(_rows.first).painter! as HexEditorPainter;

// 对比实际提交给画布的段落与缓存字形，避免依赖平台字体或抗锯齿像素。
List<Object?> _paragraphs(void Function(Canvas) paint) {
  final canvas = TestRecordingCanvas();
  paint(canvas);
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawParagraph)
        call.invocation.positionalArguments.first,
  ];
}

void _expectGlyphs(HexEditorPainter row, List<TextPainter> expected) {
  final drawn = _paragraphs(
    (canvas) => row.paint(canvas, const Size(1200, 26)),
  );
  // 首个段落是行地址，之后每个字节依次画 HEX 与 ASCII。
  expect(
    drawn.skip(1),
    _paragraphs((canvas) {
      for (final glyph in expected) {
        glyph.paint(canvas, Offset.zero);
      }
    }),
  );
}

Future<HxeViewModel> _openDocument(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final vm = tester.element(_viewer).read<HxeViewModel>();
  // 逻辑内容为 11 FF FF 22，只有第二个 FF 是空洞。
  vm.loadHexContent(
    name: 'gap.hex',
    path: 'gap.hex',
    content: ':0200100011FFDE\n:0100130022CA\n:00000001FF',
  );
  await tester.pumpAndSettle();
  return vm;
}

void main() {
  testWidgets('只标记地址空洞，悬停说明原有 FF 属于有效数据', (tester) async {
    await tester.pumpWidget(const FluentApp(home: HxeTool()));
    await _openDocument(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    final target = find.text('地址空洞');
    final hint = find.textContaining('文件原有的 FF 属于有效数据');
    await mouse.moveTo(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();
    expect(hint, findsOneWidget);
    expect(
      tester.getBottomLeft(hint).dy,
      lessThan(tester.getTopLeft(target).dy),
    );
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(hint, findsNothing);
  });

  testWidgets('窄窗口中的同色自定义主题使用备用色，图例不溢出', (tester) async {
    final base = FluentThemeData.fallbackLight.wincTheme;
    final theme = FluentThemeData.fromWinc(
      WincThemeDefinition(
        id: 'hxe-equal-colors',
        name: '同色测试',
        series: base.series,
        tokens: base.tokens.copyWith(textDim: base.tokens.text),
        isCustom: true,
      ),
    );
    tester.view.physicalSize = const Size(220, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      FluentApp(
        theme: theme,
        locale: const Locale('en'),
        home: const HxeTool(),
      ),
    );
    await _openDocument(tester);
    final cache = _firstRow(tester).cache;
    expect(cache.hexColor, theme.tokens.textPrimary);
    expect(cache.holeColor, theme.tokens.accentPrimary);
    final rect = tester.getRect(find.text('Address gap'));
    expect(rect.right, lessThanOrEqualTo(220));
    expect(rect.bottom, lessThanOrEqualTo(300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('其他预览保留原有文本高亮，不把 FF 自动着色', (tester) async {
    final data = IntelHexParser.parse(
      ':0200100011FFDE\n:0100130022CA\n:00000001FF',
    ).bytes;
    await tester.pumpWidget(
      FluentApp(
        home: HexAsciiViewer(
          bytes: data,
          highlightedTextRanges: const [(start: 3, end: 3)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = _firstRow(tester);
    final c = row.cache;
    expect(find.text('地址空洞'), findsNothing);
    expect(c.holeColor, isNull);
    _expectGlyphs(row, [
      c.hexTP[17],
      c.ascTP[17],
      c.hexTP[255],
      c.ascTP[255],
      c.hexTP[255],
      c.ascTP[255],
      c.hexHighlightTP[34],
      c.ascHighlightTP[34],
    ]);
  });

  testWidgets('两栏仅空洞使用占位样式，原有 FF 和其他有效字节在选区与明暗主题下显示一致', (tester) async {
    final themes = [
      FluentThemeData.fallbackLight,
      FluentThemeData.fallbackDark,
    ];
    for (final theme in themes) {
      final dark = theme.tokens.isDark;
      await tester.pumpWidget(
        FluentApp(
          theme: theme,
          locale: Locale(dark ? 'en' : 'zh'),
          home: const HxeTool(),
        ),
      );
      if (!dark) await _openDocument(tester);
      await tester.pumpAndSettle();
      expect(find.text(dark ? 'Address gap' : '地址空洞'), findsOneWidget);
      final c = _firstRow(tester).cache;
      expect(c.hexHoleTP!.text!.style!.color, theme.tokens.textMuted);
      expect(c.ascHoleTP!.text!.style!.color, theme.tokens.textMuted);
      expect(c.hexTP[255].text!.style, c.hexTP[17].text!.style);
      expect(c.ascTP[255].text!.style, c.ascTP[17].text!.style);
      expect(c.holeColor, isNot(c.hexColor));
      expect(find.text('FF'), findsOneWidget);
      expect(tester.widget<Text>(find.text('FF')).style?.color, c.holeColor);
      final expected = [
        c.hexTP[17],
        c.ascTP[17],
        c.hexTP[255],
        c.ascTP[255],
        c.hexHoleTP!,
        c.ascHoleTP!,
        c.hexTP[34],
        c.ascTP[34],
      ];
      _expectGlyphs(_firstRow(tester), expected);
      tester.widget<HexAsciiViewer>(_viewer).controller!.selectRange(1, 2);
      await tester.pump();
      final selected = _firstRow(tester);
      expect((selected.selectionStart, selected.selectionEnd), (1, 2));
      _expectGlyphs(selected, expected);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('编辑空洞时草稿按普通字节显示，补齐、撤销及切换连续文件会更新配色', (tester) async {
    await tester.pumpWidget(const FluentApp(home: HxeTool()));
    final vm = await _openDocument(tester);
    final row = _firstRow(tester);
    final rect = tester.getRect(_rows.first);
    final x = row.hPad + row.addressColWidth + row.gap + 7 * row.charWidth;
    await tester.tapAt(Offset(rect.left + x, rect.center.dy));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    final draft = _firstRow(tester);
    expect(draft.draftByte, 0xFF);
    expect((vm.bytes as SparseBytes).dataByteAt(2), isNull);
    final c = draft.cache;
    _expectGlyphs(draft, [
      c.hexTP[17],
      c.ascTP[17],
      c.hexTP[255],
      c.ascTP[255],
      c.hexTP[255],
      c.ascTP[255],
      c.hexTP[34],
      c.ascTP[34],
    ]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    expect(vm.bytes[2], 0xFA);
    expect(find.text('地址空洞'), findsNothing);
    vm.undoLast();
    await tester.pumpAndSettle();
    expect(find.text('地址空洞'), findsOneWidget);
    expect((vm.bytes as SparseBytes).dataByteAt(2), isNull);
    vm.loadBinBytes(name: 'ff.bin', path: 'ff.bin', bytes: [255]);
    await tester.pumpAndSettle();
    expect(find.text('地址空洞'), findsNothing);
    final dense = _firstRow(tester);
    _expectGlyphs(dense, [dense.cache.hexTP[255], dense.cache.ascTP[255]]);
    vm.switchToFile(0);
    await tester.pumpAndSettle();
    expect(find.text('地址空洞'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
