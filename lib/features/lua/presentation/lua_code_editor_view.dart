import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/lua.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';

/// 基于 `re_editor` + `re_highlight` (`langLua`) 的 Lua 代码编辑器组件（纯 Fluent 2 壳）。
class LuaCodeEditorView extends StatelessWidget {
  const LuaCodeEditorView({
    super.key,
    required this.controller,
    required this.findController,
    required this.focusNode,
    this.onChanged,
  });

  final CodeLineEditingController controller;
  final CodeFindController findController;
  final FocusNode focusNode;
  final ValueChanged<CodeLineEditingValue>? onChanged;

  static Map<String, TextStyle> buildHighlightTheme(BuildContext context) {
    final code = context.tokens.code;

    return {
      'root': TextStyle(color: code.plain),
      'keyword': TextStyle(color: code.keyword, fontWeight: FontWeight.w600),
      'built_in': TextStyle(color: code.builtIn),
      'type': TextStyle(color: code.type),
      'literal': TextStyle(color: code.literal, fontWeight: FontWeight.w600),
      'number': TextStyle(color: code.number),
      'string': TextStyle(color: code.string),
      'comment': TextStyle(color: code.comment, fontStyle: FontStyle.italic),
      'doctag': TextStyle(color: code.decorator, fontWeight: FontWeight.w600),
      'meta': TextStyle(color: code.decorator),
      'title': TextStyle(color: code.function),
      'title.function': TextStyle(
        color: code.function,
        fontWeight: FontWeight.w600,
      ),
      'property': TextStyle(color: code.property),
      'attr': TextStyle(color: code.property),
      'params': TextStyle(color: code.plain),
      'operator': TextStyle(color: code.operator),
      'punctuation': TextStyle(color: code.plain),
    };
  }

  static final Expando<CodeHighlightTheme> _themeCache =
      Expando<CodeHighlightTheme>('luaCodeHighlightTheme');

  static CodeHighlightTheme _resolveCodeTheme(
    BuildContext context,
    CodeSyntaxTokens code,
  ) {
    return _themeCache[code] ??= CodeHighlightTheme(
      languages: {'lua': CodeHighlightThemeMode(mode: langLua)},
      theme: buildHighlightTheme(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final code = tokens.code;
    final codeTheme = _resolveCodeTheme(context, code);

    return CodeEditor(
      key: const ValueKey('lua-re-editor'),
      controller: controller,
      findController: findController,
      focusNode: focusNode,
      wordWrap: false,
      autocompleteSymbols: true,
      onChanged: onChanged,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      style: CodeEditorStyle(
        fontFamily: AppTypography.monoFontFamily,
        fontSize: FluentFontSizes.bodyCompact,
        fontHeight: 1.55,
        textColor: code.plain,
        backgroundColor: code.background,
        selectionColor: code.selection,
        highlightColor: code.searchMatch,
        cursorColor: code.cursor,
        cursorLineColor: code.highlightLine,
        chunkIndicatorColor: code.lineNumber,
        codeTheme: codeTheme,
      ),
      indicatorBuilder:
          (context, editingController, chunkController, notifier) {
            return Container(
              color: code.gutterBackground,
              padding: const EdgeInsets.only(left: 6, right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultCodeLineNumber(
                    controller: editingController,
                    notifier: notifier,
                    textStyle: TextStyle(
                      fontFamily: AppTypography.monoFontFamily,
                      fontSize: FluentFontSizes.bodySm,
                      color: code.lineNumber,
                    ),
                    focusedTextStyle: TextStyle(
                      fontFamily: AppTypography.monoFontFamily,
                      fontSize: FluentFontSizes.bodySm,
                      fontWeight: FontWeight.w600,
                      color: code.focusedLineNumber,
                    ),
                  ),
                  DefaultCodeChunkIndicator(
                    width: 16,
                    controller: chunkController,
                    notifier: notifier,
                  ),
                ],
              ),
            );
          },
      leadingDivider: FluentDivider.vertical(color: tokens.borderDefault),
      findBuilder: (context, controller, readOnly) =>
          _LuaFindPanel(controller: controller, readOnly: readOnly),
    );
  }
}

class _LuaFindPanel extends StatelessWidget implements PreferredSizeWidget {
  const _LuaFindPanel({required this.controller, required this.readOnly});

  final CodeFindController controller;
  final bool readOnly;

  @override
  Size get preferredSize => Size(
    double.infinity,
    controller.value == null
        ? 0
        : (controller.value!.replaceMode ? 76.0 : 40.0),
  );

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    if (value == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final tokens = context.tokens;
    final matchCount = value.result?.matches.length ?? 0;
    final currentIndex =
        value.result != null && matchCount > 0 ? value.result!.index + 1 : 0;
    final matchLabel = value.option.pattern.isEmpty
        ? ''
        : '$currentIndex / $matchCount';

    return Container(
      key: const ValueKey('lua-find-panel'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(bottom: BorderSide(color: tokens.borderDefault)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              FluentButton.icon(
                icon: value.replaceMode
                    ? FluentAppIcons.chevronDown
                    : FluentAppIcons.chevronRight,
                tooltip: value.replaceMode
                    ? l10n.editorCollapseReplace
                    : l10n.editorExpandReplace,
                size: FluentButtonSize.sm,
                onPressed: controller.toggleMode,
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 220,
                child: FluentTextBox(
                  controller: controller.findInputController,
                  placeholder: l10n.editorFindPlaceholder,
                  onSubmitted: (_) => controller.nextMatch(),
                ),
              ),
              const SizedBox(width: 6),
              FluentButton(
                label: 'Aa',
                tooltip: l10n.editorCaseSensitive,
                size: FluentButtonSize.sm,
                active: value.option.caseSensitive,
                onPressed: controller.toggleCaseSensitive,
              ),
              const SizedBox(width: 4),
              FluentButton(
                label: '.*',
                tooltip: l10n.editorRegex,
                size: FluentButtonSize.sm,
                active: value.option.regex,
                onPressed: controller.toggleRegex,
              ),
              const SizedBox(width: 8),
              if (matchLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    matchLabel,
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              FluentButton.icon(
                icon: FluentAppIcons.chevronUp,
                tooltip: l10n.editorPrevMatch,
                size: FluentButtonSize.sm,
                onPressed: matchCount > 0 ? controller.previousMatch : null,
              ),
              const SizedBox(width: 4),
              FluentButton.icon(
                icon: FluentAppIcons.chevronDown,
                tooltip: l10n.editorNextMatch,
                size: FluentButtonSize.sm,
                onPressed: matchCount > 0 ? controller.nextMatch : null,
              ),
              const Spacer(),
              FluentButton.icon(
                icon: FluentAppIcons.close,
                tooltip: l10n.editorCloseFind,
                size: FluentButtonSize.sm,
                onPressed: controller.close,
              ),
            ],
          ),
          if (value.replaceMode && !readOnly) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const SizedBox(width: 30),
                SizedBox(
                  width: 220,
                  child: FluentTextBox(
                    controller: controller.replaceInputController,
                    placeholder: l10n.editorReplacePlaceholder,
                    onSubmitted: (_) => controller.replaceMatch(),
                  ),
                ),
                const SizedBox(width: 6),
                FluentButton(
                  label: l10n.editorReplace,
                  size: FluentButtonSize.sm,
                  onPressed: matchCount > 0 ? controller.replaceMatch : null,
                ),
                const SizedBox(width: 4),
                FluentButton(
                  label: l10n.editorReplaceAll,
                  size: FluentButtonSize.sm,
                  onPressed: matchCount > 0
                      ? controller.replaceAllMatches
                      : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
