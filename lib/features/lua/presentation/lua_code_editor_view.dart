import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/lua.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final code = tokens.code;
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
        textColor: code.plain,
        backgroundColor: code.background,
        selectionColor: code.selection,
        highlightColor: code.searchMatch,
        cursorColor: code.cursor,
        cursorLineColor: code.highlightLine,
        chunkIndicatorColor: code.lineNumber,
        codeTheme: CodeHighlightTheme(
          languages: {'lua': CodeHighlightThemeMode(mode: langLua)},
          theme: highlightTheme,
        ),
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
                      fontFamily: 'MapleMonoCN',
                      fontSize: TraeWorkFontSizes.bodySm,
                      color: code.lineNumber,
                    ),
                    focusedTextStyle: TextStyle(
                      fontFamily: 'MapleMonoCN',
                      fontSize: TraeWorkFontSizes.bodySm,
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
