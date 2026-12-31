import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';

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
  final _selectionFocus = FocusNode();
  Future<List<String>>? _documents;
  String? _loadedLanguageCode;
  int _tab = 0;
  int _promptKind = 0; // 0=交互协议 1=通用脚本
  String _chapter = '';
  double _transparency = 0;
  double? _lastResizeGlobalY;
  static const double _maxTransparency = 0.85;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = Localizations.localeOf(context).languageCode;
    if (_loadedLanguageCode != languageCode) {
      _loadedLanguageCode = languageCode;
      _chapter = '';
      final prefix = languageCode == 'zh'
          ? 'docs/development'
          : 'docs/development/en';
      _documents = Future.wait([
        rootBundle.loadString('$prefix/lua-host-api.md'),
        rootBundle.loadString('$prefix/lua-script-guide.md'),
        rootBundle.loadString('$prefix/lua-ai-prompt.md'),
        rootBundle.loadString('$prefix/lua-general-ai-prompt.md'),
      ]);
    }
  }

  @override
  void dispose() {
    _selectionFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    return DecoratedBox(
      key: const ValueKey('lua-api-panel'),
      decoration: BoxDecoration(
        color: tokens.bgElevated.withValues(alpha: 1 - _transparency),
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.surfaceStrokeFlyout),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: FluentRadius.overlayBorder,
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: FluentSpacing.s12),
                child: Row(
                  children: [
                    Icon(
                      FluentAppIcons.book,
                      size: 16,
                      color: tokens.accentPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.luaDocsTitle,
                        style: fluentText(
                          weight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    FluentButton(
                      key: const ValueKey('lua-api-tab'),
                      label: l10n.luaDocsTabApi,
                      active: _tab == 0,
                      size: FluentButtonSize.sm,
                      onPressed: () => _selectTab(0),
                    ),
                    const SizedBox(width: 6),
                    FluentButton(
                      key: const ValueKey('lua-usage-tab'),
                      label: l10n.luaDocsTabGuide,
                      active: _tab == 1,
                      size: FluentButtonSize.sm,
                      onPressed: () => _selectTab(1),
                    ),
                    const SizedBox(width: 6),
                    FluentButton(
                      key: const ValueKey('lua-ai-prompt-tab'),
                      label: l10n.luaDocsTabPrompts,
                      active: _tab == 2,
                      size: FluentButtonSize.sm,
                      onPressed: () => _selectTab(2),
                    ),
                    const SizedBox(width: 12),
                    FluentButton.icon(
                      key: const ValueKey('lua-api-close'),
                      icon: FluentAppIcons.close,
                      tooltip: l10n.luaDocsCloseTooltip,
                      size: FluentButtonSize.sm,
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
            ),
            const FluentDivider(),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _documents,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text(l10n.luaDocsLoadFailed));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: FluentProgressRing());
                  }
                  final docIndex = _tab == 2 ? (2 + _promptKind) : _tab;
                  final currentDocument = snapshot.data![docIndex];
                  final chapters = _chapters(currentDocument, l10n);
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: LayoutBuilder(
                          builder: (context, bounds) => Row(
                            children: [
                              Expanded(
                                child: FluentComboBox<String>(
                                  key: const ValueKey('lua-api-chapters'),
                                  expand: true,
                                  value: _chapter,
                                  items: [
                                    FluentComboItem(
                                      value: '',
                                      label: _allChapterLabel(l10n),
                                    ),
                                    for (final chapter in chapters)
                                      FluentComboItem(
                                        value: chapter.title,
                                        label: chapter.title,
                                      ),
                                  ],
                                  onChanged: (value) {
                                    setState(() => _chapter = value);
                                    if (_scroll.hasClients) _scroll.jumpTo(0);
                                  },
                                ),
                              ),
                              if (_tab == 2) ...[
                                const SizedBox(width: 8),
                                FluentButton(
                                  key: const ValueKey('lua-prompt-interaction'),
                                  label: l10n.luaCategoryInteraction,
                                  active: _promptKind == 0,
                                  size: FluentButtonSize.sm,
                                  onPressed: () => _selectPromptKind(0),
                                ),
                                const SizedBox(width: 4),
                                FluentButton(
                                  key: const ValueKey('lua-prompt-general'),
                                  label: l10n.luaCategoryGeneral,
                                  active: _promptKind == 1,
                                  size: FluentButtonSize.sm,
                                  onPressed: () => _selectPromptKind(1),
                                ),
                                const SizedBox(width: 8),
                                FluentButton(
                                  key: const ValueKey('lua-ai-prompt-copy'),
                                  label: l10n.commonCopy,
                                  tooltip: _promptKind == 0
                                      ? l10n.luaDocsCopyInteractionPromptTooltip
                                      : l10n.luaDocsCopyGeneralPromptTooltip,
                                  icon: FluentAppIcons.copy,
                                  size: FluentButtonSize.md,
                                  onPressed: () => _copyPrompt(currentDocument),
                                ),
                              ],
                              if (bounds.maxWidth >= 420) ...[
                                const SizedBox(width: 8),
                                _buildTransparencyControl(tokens, l10n),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: SelectableRegion(
                          key: ValueKey(
                            'lua-api-selection-$_tab-$_promptKind-$_chapter',
                          ),
                          focusNode: _selectionFocus,
                          selectionControls: emptyTextSelectionControls,
                          contextMenuBuilder: _buildContextMenu,
                          child: FluentScrollbar(
                            controller: _scroll,
                            thumbVisibility: true,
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
                                          style: fluentText(
                                            size: FluentFontSizes.headingCompact,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      ..._body(chapter.lines),
                                      const FluentDivider(
                                        margin: EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                      ),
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
      ),
    );
  }

  String _allChapterLabel(AppLocalizations l10n) => switch (_tab) {
    0 => l10n.luaDocsAllApi,
    1 => l10n.luaDocsAllGuide,
    _ => l10n.luaDocsAllPrompts,
  };

  String _introChapterTitle(AppLocalizations l10n) => switch (_tab) {
    0 => l10n.luaDocsIntroApi,
    1 => l10n.luaDocsIntroGuide,
    _ => l10n.luaDocsIntroPrompts,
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
      final l10n = context.l10n;
      final label = _promptKind == 0
          ? l10n.luaCategoryInteraction
          : l10n.luaCategoryGeneral;
      showFluentToast(
        l10n.luaDocsCopiedPrompt(label),
        kind: FluentToastKind.success,
      );
    }
  }

  void _setTransparency(double value) {
    final clamped = value.clamp(0.0, _maxTransparency);
    if ((clamped - _transparency).abs() < 0.001) return;
    setState(() => _transparency = clamped);
  }

  Widget _buildTransparencyControl(
    FluentDesignTokens tokens,
    AppLocalizations l10n,
  ) {
    final percent = (_transparency * 100).round();
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          final step = event.scrollDelta.dy > 0 ? -0.05 : 0.05;
          _setTransparency(_transparency + step);
        }
      },
      child: FluentTooltip(
        message: l10n.luaDocsTransparencyTooltip,
        child: Container(
          key: const ValueKey('lua-api-transparency'),
          height: FluentControlHeight.md,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: tokens.bgCanvas,
            borderRadius: FluentRadius.controlBorder,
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
                    l10n.luaDocsTransparencyLabel,
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 84,
                child: FluentSlider(
                  value: _transparency,
                  min: 0,
                  max: _maxTransparency,
                  onChanged: _setTransparency,
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 30,
                child: Text(
                  '$percent%',
                  textAlign: TextAlign.right,
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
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
    final l10n = context.l10n;
    final entries =
        <({IconData icon, String label, String shortcut, VoidCallback? onTap})>[
          for (final item in selectableRegionState.contextMenuButtonItems)
            if (item.type == ContextMenuButtonType.copy)
              (
                icon: FluentAppIcons.copy,
                label: l10n.commonCopy,
                shortcut: 'Ctrl+C',
                onTap: item.onPressed,
              )
            else if (item.type == ContextMenuButtonType.selectAll)
              (
                icon: FluentAppIcons.selectAll,
                label: l10n.commonSelectAll,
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
      child: DecoratedBox(
        key: const ValueKey('lua-api-context-menu'),
        decoration: BoxDecoration(
          color: tokens.bgElevated,
          borderRadius: FluentRadius.overlayBorder,
          border: Border.all(color: tokens.surfaceStrokeFlyout),
          boxShadow: [
            BoxShadow(
              color: tokens.shadowColor,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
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
                    FluentInteraction(
                      showBorder: false,
                      borderRadius: FluentRadius.smBorder,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      onTap: entry.onTap,
                      child: Row(
                        children: [
                          Icon(
                            entry.icon,
                            size: 14,
                            color: tokens.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              entry.label,
                              style: fluentText(
                                size: FluentFontSizes.bodyMd,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            entry.shortcut,
                            style: fluentText(
                              size: FluentFontSizes.bodySm,
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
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

  List<({String title, List<String> lines})> _chapters(
    String document,
    AppLocalizations l10n,
  ) {
    final result = <({String title, List<String> lines})>[
      (title: _introChapterTitle(l10n), lines: <String>[]),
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

  Iterable<Widget> _body(List<String> lines) sync* {
    final tokens = context.tokens;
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
            color: tokens.code.background,
            border: Border.all(color: tokens.borderSubtle),
            borderRadius: FluentRadius.mdBorder,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code.join('\n'),
              style: fluentMono(
                size: FluentFontSizes.bodyMd,
                color: tokens.code.plain,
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
              color: tokens.bgControl,
              borderRadius: FluentRadius.mdBorder,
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
            style: fluentText(
              size: FluentFontSizes.bodyBase,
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
    final tokens = context.tokens;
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
              ? fluentMono(
                  size: FluentFontSizes.bodyMd,
                  color: tokens.accentPrimary,
                )
              : const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
      end = match.end;
    }
    if (end < content.length) spans.add(TextSpan(text: content.substring(end)));
    return Text.rich(
      TextSpan(children: spans),
      style: fluentText(
        size: FluentFontSizes.bodyMd,
        weight: strong ? FontWeight.w600 : FontWeight.w400,
        height: 1.7,
      ),
    );
  }
}
