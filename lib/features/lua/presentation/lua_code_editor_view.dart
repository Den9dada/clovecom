import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/lua.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/traework_theme.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';

/// 基于 `re_editor` + `re_highlight` (`langLua`) 的 Lua 代码编辑器组件。
///
/// 统一使用打包字体 `MapleMonoCN`，自动适配 CloveCOM 明暗主题令牌，
/// 内置行号、代码折叠、当前行高亮、括号闭合、缩进/反缩进、撤销重做以及
/// 基于设计系统定制的查找/替换栏。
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
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyword = isDark ? const Color(0xFFC792EA) : const Color(0xFF7C3AED);
    final string = isDark ? const Color(0xFFC3E88D) : const Color(0xFF15803D);
    final number = isDark ? const Color(0xFFF78C6C) : const Color(0xFFB45309);
    final comment = tokens.textMuted;
    final builtIn = isDark ? const Color(0xFF82AAFF) : const Color(0xFF1D4ED8);
    final title = isDark ? const Color(0xFF89DDFF) : const Color(0xFF0369A1);
    final literal = isDark ? const Color(0xFFFF5370) : const Color(0xFFBE123C);

    return {
      'root': TextStyle(color: tokens.textPrimary),
      'keyword': TextStyle(color: keyword, fontWeight: FontWeight.w600),
      'built_in': TextStyle(color: builtIn),
      'literal': TextStyle(color: literal, fontWeight: FontWeight.w600),
      'number': TextStyle(color: number),
      'string': TextStyle(color: string),
      'comment': TextStyle(color: comment, fontStyle: FontStyle.italic),
      'doctag': TextStyle(color: builtIn, fontWeight: FontWeight.w600),
      'title': TextStyle(color: title),
      'title.function': TextStyle(color: title, fontWeight: FontWeight.w600),
      'params': TextStyle(color: tokens.textSecondary),
      'operator': TextStyle(color: tokens.textSecondary),
      'punctuation': TextStyle(color: tokens.textSecondary),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final highlightTheme = buildHighlightTheme(context);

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
        fontFamily: 'MapleMonoCN',
        fontSize: TraeWorkFontSizes.bodyCompact,
        fontHeight: 1.55,
        textColor: tokens.textPrimary,
        backgroundColor: tokens.bgCanvas,
        selectionColor: tokens.accentPrimary.withValues(
          alpha: isDark ? 0.34 : 0.26,
        ),
        highlightColor: tokens.statusWarning.withValues(
          alpha: isDark ? 0.38 : 0.34,
        ),
        cursorColor: tokens.accentPrimary,
        cursorLineColor: tokens.accentPrimary.withValues(
          alpha: isDark ? 0.45 : 0.38,
        ),
        chunkIndicatorColor: tokens.textMuted,
        codeTheme: CodeHighlightTheme(
          languages: {'lua': CodeHighlightThemeMode(mode: langLua)},
          theme: highlightTheme,
        ),
      ),
      indicatorBuilder:
          (context, editingController, chunkController, notifier) {
            return Container(
              color: tokens.bgCanvas,
              padding: const EdgeInsets.only(left: 6, right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultCodeLineNumber(
                    controller: editingController,
                    notifier: notifier,
                    textStyle: TextStyle(
                      fontFamily: 'MapleMonoCN',
                      fontSize: TraeWorkFontSizes.bodySm,
                      color: tokens.textMuted,
                    ),
                    focusedTextStyle: TextStyle(
                      fontFamily: 'MapleMonoCN',
                      fontSize: TraeWorkFontSizes.bodySm,
                      fontWeight: FontWeight.w600,
                      color: tokens.accentPrimary,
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
      leadingDivider: VerticalDivider(
        width: 1,
        thickness: 1,
        color: tokens.borderDefault,
      ),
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
              DsButton.icon(
                icon: value.replaceMode
                    ? Icons.expand_more
                    : Icons.chevron_right,
                tooltip: value.replaceMode ? '收起替换' : '展开替换',
                size: DsButtonSize.sm,
                onPressed: controller.toggleMode,
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 220,
                child: DsInput(
                  controller: controller.findInputController,
                  placeholder: '查找…',
                  onSubmitted: (_) => controller.nextMatch(),
                ),
              ),
              const SizedBox(width: 6),
              DsButton(
                label: 'Aa',
                tooltip: '区分大小写',
                size: DsButtonSize.sm,
                active: value.option.caseSensitive,
                onPressed: controller.toggleCaseSensitive,
              ),
              const SizedBox(width: 4),
              DsButton(
                label: '.*',
                tooltip: '正则表达式',
                size: DsButtonSize.sm,
                active: value.option.regex,
                onPressed: controller.toggleRegex,
              ),
              const SizedBox(width: 8),
              if (matchLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    matchLabel,
                    style: traeworkText(
                      size: TraeWorkFontSizes.bodySm,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              DsButton.icon(
                icon: Icons.keyboard_arrow_up,
                tooltip: '上一处',
                size: DsButtonSize.sm,
                onPressed: matchCount > 0 ? controller.previousMatch : null,
              ),
              const SizedBox(width: 4),
              DsButton.icon(
                icon: Icons.keyboard_arrow_down,
                tooltip: '下一处',
                size: DsButtonSize.sm,
                onPressed: matchCount > 0 ? controller.nextMatch : null,
              ),
              const Spacer(),
              DsButton.icon(
                icon: Icons.close,
                tooltip: '关闭查找 (Esc)',
                size: DsButtonSize.sm,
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
                  child: DsInput(
                    controller: controller.replaceInputController,
                    placeholder: '替换为…',
                    onSubmitted: (_) => controller.replaceMatch(),
                  ),
                ),
                const SizedBox(width: 6),
                DsButton(
                  label: '替换',
                  size: DsButtonSize.sm,
                  onPressed: matchCount > 0 ? controller.replaceMatch : null,
                ),
                const SizedBox(width: 4),
                DsButton(
                  label: '全部替换',
                  size: DsButtonSize.sm,
                  onPressed:
                      matchCount > 0 ? controller.replaceAllMatches : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
