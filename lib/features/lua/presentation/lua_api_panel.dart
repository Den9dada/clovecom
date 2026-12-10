import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';

/// 与开发文档共用接口正文，避免应用内说明与实际接口清单分别维护。
class LuaApiPanel extends StatefulWidget {
  const LuaApiPanel({super.key, required this.onClose, required this.onResize});
  final VoidCallback onClose;
  final ValueChanged<double> onResize;

  @override
  State<LuaApiPanel> createState() => _LuaApiPanelState();
}

class _LuaApiPanelState extends State<LuaApiPanel> {
  final _scroll = ScrollController();
  late final _documents = Future.wait([
    rootBundle.loadString('docs/development/lua-host-api.md'),
    rootBundle.loadString('docs/development/lua-script-guide.md'),
    rootBundle.loadString('docs/development/lua-ai-prompt.md'),
    rootBundle.loadString('docs/development/lua-general-ai-prompt.md'),
  ]);
  int _tab = 0;
  int _promptKind = 0; // 0=交互协议 1=通用脚本
  String _chapter = '';
  double _transparency = 0;
  double? _lastResizeGlobalY;
  static const double _maxTransparency = 0.85;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      key: const ValueKey('lua-api-panel'),
      color: tokens.bgElevated.withValues(alpha: 1 - _transparency),
      elevation: 6,
      shadowColor: tokens.shadowColor,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: tokens.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
              child: Row(
                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    size: 16,
                    color: tokens.accentPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lua说明',
                      style: traeworkText(
                        weight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                DsButton(
                  key: const ValueKey('lua-api-tab'),
                  label: 'API说明',
                  active: _tab == 0,
                  size: DsButtonSize.sm,
                  onPressed: () => _selectTab(0),
                ),
                const SizedBox(width: 6),
                DsButton(
                  key: const ValueKey('lua-usage-tab'),
                  label: '使用说明',
                  active: _tab == 1,
                  size: DsButtonSize.sm,
                  onPressed: () => _selectTab(1),
                ),
                const SizedBox(width: 6),
                DsButton(
                  key: const ValueKey('lua-ai-prompt-tab'),
                  label: 'Lua编辑提示词',
                  active: _tab == 2,
                  size: DsButtonSize.sm,
                  onPressed: () => _selectTab(2),
                ),
                const SizedBox(width: 12),
                DsButton.icon(
                  key: const ValueKey('lua-api-close'),
                  icon: Icons.close,
                  tooltip: '关闭面板',
                  size: DsButtonSize.sm,
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<List<String>>(
            future: _documents,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Lua说明载入失败，请重新打开面板'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docIndex = _tab == 2 ? (2 + _promptKind) : _tab;
              final currentDocument = snapshot.data![docIndex];
              final chapters = _chapters(currentDocument);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(
                      builder: (context, bounds) => Row(
                        children: [
                          Expanded(
                            child: DsSelect<String>(
                              key: const ValueKey('lua-api-chapters'),
                              expand: true,
                              value: _chapter,
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(_allChapterLabel),
                                ),
                                for (final chapter in chapters)
                                  DropdownMenuItem(
                                    value: chapter.title,
                                    child: Text(chapter.title),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() => _chapter = value);
                                if (_scroll.hasClients) _scroll.jumpTo(0);
                              },
                            ),
                          ),
                          if (_tab == 2) ...[
                            const SizedBox(width: 8),
                            DsButton(
                              key: const ValueKey('lua-prompt-interaction'),
                              label: '交互协议',
                              active: _promptKind == 0,
                              size: DsButtonSize.sm,
                              onPressed: () => _selectPromptKind(0),
                            ),
                            const SizedBox(width: 4),
                            DsButton(
                              key: const ValueKey('lua-prompt-general'),
                              label: '通用脚本',
                              active: _promptKind == 1,
                              size: DsButtonSize.sm,
                              onPressed: () => _selectPromptKind(1),
                            ),
                            const SizedBox(width: 8),
                            DsButton(
                              key: const ValueKey('lua-ai-prompt-copy'),
                              label: '复制',
                              tooltip: _promptKind == 0
                                  ? '复制交互协议 Lua 编辑提示词'
                                  : '复制通用脚本 Lua 编辑提示词',
                              icon: Icons.copy_outlined,
                              size: DsButtonSize.md,
                              onPressed: () => _copyPrompt(currentDocument),
                            ),
                          ],
                          if (bounds.maxWidth >= 420) ...[
                            const SizedBox(width: 8),
                            _buildTransparencyControl(tokens),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectionArea(
                      key: ValueKey(
                        'lua-api-selection-$_tab-$_promptKind-$_chapter',
                      ),
                      contextMenuBuilder: _buildContextMenu,
                      child: Scrollbar(
                        controller: _scroll,
                        thumbVisibility: true,
                        scrollbarOrientation: ScrollbarOrientation.right,
                        child: SingleChildScrollView(
                          key: const ValueKey('lua-api-content'),
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 0, 28, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final chapter in chapters)
                                if (_chapter.isEmpty ||
                                    chapter.title == _chapter) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 8,
                                      bottom: 12,
                                    ),
                                    child: Text(
                                      chapter.title,
                                      style: traeworkText(
                                        size: TraeWorkFontSizes.headingCompact,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  ..._body(chapter.lines),
                                  const Divider(height: 24),
                                ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        MouseRegion(
          cursor: SystemMouseCursors.resizeUpDown,
          child: GestureDetector(
            key: const ValueKey('lua-api-resize'),
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (details) {
              _lastResizeGlobalY = details.globalPosition.dy;
            },
            onVerticalDragUpdate: (details) {
              final currentY = details.globalPosition.dy;
              final previousY = _lastResizeGlobalY;
              _lastResizeGlobalY = currentY;
              if (previousY != null) {
                widget.onResize(currentY - previousY);
              }
            },
            onVerticalDragEnd: (_) => _lastResizeGlobalY = null,
            onVerticalDragCancel: () => _lastResizeGlobalY = null,
            child: SizedBox(
              height: 14,
              child: Center(
                child: Container(
                  width: 36,
                  height: 3,
                  decoration: BoxDecoration(
                    color: tokens.borderDefault,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
    );
  }

  String get _allChapterLabel => switch (_tab) {
    0 => '全部API说明',
    1 => '全部使用说明',
    _ => '全部提示词',
  };

  String get _introChapterTitle => switch (_tab) {
    0 => 'API约定',
    1 => '使用概览',
    _ => '提示词说明',
  };

  void _selectPromptKind(int kind) {
    if (_promptKind == kind) return;
    setState(() {
      _promptKind = kind;
      _chapter = '';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _copyPrompt(String prompt) async {
    await Clipboard.setData(ClipboardData(text: prompt));
    if (mounted) {
      final label = _promptKind == 0 ? '交互协议' : '通用脚本';
      showDsToast('已复制$label Lua 编辑提示词', kind: DsToastKind.success);
    }
  }

  void _setTransparency(double value) {
    final clamped = value.clamp(0.0, _maxTransparency);
    if ((clamped - _transparency).abs() < 0.001) return;
    setState(() => _transparency = clamped);
  }

  Widget _buildTransparencyControl(AppDesignTokens tokens) {
    final percent = (_transparency * 100).round();
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          final step = event.scrollDelta.dy > 0 ? -0.05 : 0.05;
          _setTransparency(_transparency + step);
        }
      },
      child: Tooltip(
        message: '拖动或滚轮调节面板透明度，点击“透明度”归零',
        child: Container(
          key: const ValueKey('lua-api-transparency'),
          height: AppControlHeight.md,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: tokens.bgCanvas,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: tokens.borderDefault),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MouseRegion(
                cursor: _transparency > 0
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                child: GestureDetector(
                  key: const ValueKey('lua-api-transparency-reset'),
                  onTap: _transparency > 0 ? () => _setTransparency(0) : null,
                  child: Text(
                    '透明度',
                    style: traeworkText(
                      size: TraeWorkFontSizes.bodySm,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 84,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: tokens.accentPrimary,
                    inactiveTrackColor: tokens.borderDefault,
                    thumbColor: tokens.accentPrimary,
                    overlayColor: tokens.accentSubtle,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5.5,
                      elevation: 1,
                      pressedElevation: 2,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 11,
                    ),
                    trackShape: const RoundedRectSliderTrackShape(),
                    showValueIndicator: ShowValueIndicator.never,
                  ),
                  child: Slider(
                    value: _transparency,
                    min: 0,
                    max: _maxTransparency,
                    onChanged: _setTransparency,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 30,
                child: Text(
                  '$percent%',
                  textAlign: TextAlign.right,
                  style: traeworkText(
                    size: TraeWorkFontSizes.bodySm,
                    color: _transparency > 0
                        ? tokens.accentPrimary
                        : tokens.textMuted,
                  ).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContextMenu(
    BuildContext context,
    SelectableRegionState selectableRegionState,
  ) {
    final entries =
        <({IconData icon, String label, String shortcut, VoidCallback? onTap})>[
          for (final item in selectableRegionState.contextMenuButtonItems)
            if (item.type == ContextMenuButtonType.copy)
              (
                icon: Icons.copy_outlined,
                label: '复制',
                shortcut: 'Ctrl+C',
                onTap: item.onPressed,
              )
            else if (item.type == ContextMenuButtonType.selectAll)
              (
                icon: Icons.select_all_outlined,
                label: '全选',
                shortcut: 'Ctrl+A',
                onTap: item.onPressed,
              ),
        ];
    if (entries.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    return CustomSingleChildLayout(
      delegate: DesktopTextSelectionToolbarLayoutDelegate(
        anchor: selectableRegionState.contextMenuAnchors.primaryAnchor,
      ),
      child: Material(
        key: const ValueKey('lua-api-context-menu'),
        color: tokens.bgElevated,
        elevation: 6,
        shadowColor: tokens.shadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgBorder,
          side: BorderSide(color: tokens.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 156),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final entry in entries)
                    InkWell(
                      onTap: entry.onTap,
                      borderRadius: AppRadius.smBorder,
                      hoverColor: tokens.bgHover,
                      highlightColor: tokens.bgActive,
                      splashColor: Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              entry.icon,
                              size: 15,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.label,
                                style: traeworkText(
                                  size: TraeWorkFontSizes.bodyMd,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              entry.shortcut,
                              style: traeworkText(
                                size: TraeWorkFontSizes.bodySm,
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<({String title, List<String> lines})> _chapters(String document) {
    final result = <({String title, List<String> lines})>[
      (title: _introChapterTitle, lines: <String>[]),
    ];
    for (final line in document.split('\n')) {
      if (line.startsWith('## ')) {
        result.add((title: line.substring(3).trim(), lines: <String>[]));
      } else if (!line.startsWith('# ')) {
        result.last.lines.add(line.trimRight());
      }
    }
    return result;
  }

  void _selectTab(int tab) {
    if (_tab == tab) return;
    setState(() {
      _tab = tab;
      _chapter = '';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // 正文仅使用说明文档已有的标题、段落、列表、表格和代码块格式。
  Iterable<Widget> _body(List<String> lines) sync* {
    final colors = Theme.of(context).colorScheme;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      if (line.startsWith('```')) {
        final code = <String>[];
        while (++i < lines.length && !lines[i].startsWith('```')) {
          code.add(lines[i]);
        }
        yield Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code.join('\n'),
              style: const TextStyle(
                fontFamily: 'Consolas',
                fontSize: TraeWorkFontSizes.bodyMd,
                height: 1.6,
              ),
            ),
          ),
        );
      } else if (line.startsWith('|')) {
        final rows = <List<String>>[];
        do {
          rows.add(lines[i].split('|').skip(1).toList()..removeLast());
          i++;
        } while (i < lines.length && lines[i].startsWith('|'));
        i--;
        for (final row in rows.skip(2)) {
          yield Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _paragraph(row.first.trim(), strong: true),
                for (var column = 1; column < row.length; column++)
                  _paragraph(
                    '${rows.first[column].trim()}：${row[column].trim()}',
                  ),
              ],
            ),
          );
        }
      } else if (line.startsWith('### ')) {
        yield Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(
            line.substring(4).trim(),
            style: traeworkText(
              size: TraeWorkFontSizes.bodyBase,
              weight: FontWeight.w600,
            ),
          ),
        );
      } else {
        yield Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _paragraph(
            line.startsWith('- ') ? '• ${line.substring(2)}' : line,
          ),
        );
      }
    }
  }

  Widget _paragraph(String text, {bool strong = false}) {
    final content = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (match) => match[1]!,
    );
    final spans = <InlineSpan>[];
    var end = 0;
    for (final match in RegExp(
      r'`([^`]+)`|\*\*([^*]+)\*\*',
    ).allMatches(content)) {
      if (match.start > end) {
        spans.add(TextSpan(text: content.substring(end, match.start)));
      }
      spans.add(
        TextSpan(
          text: match[1] ?? match[2],
          style: match[1] != null
              ? TextStyle(
                  fontFamily: 'Consolas',
                  color: Theme.of(context).colorScheme.primary,
                )
              : const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
      end = match.end;
    }
    if (end < content.length) spans.add(TextSpan(text: content.substring(end)));
    return Text.rich(
      TextSpan(children: spans),
      style: traeworkText(
        size: TraeWorkFontSizes.bodyMd,
        weight: strong ? FontWeight.w600 : FontWeight.w400,
      ).copyWith(height: 1.7),
    );
  }
}
