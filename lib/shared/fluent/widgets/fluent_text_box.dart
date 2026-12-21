/// 纯 `EditableText` 实现的 Fluent 2 文本输入框与可选择文本。
///
/// 零 `material_ui` / `TextField` / `InputDecoration` 依赖：
/// - 标志性 Fluent 2 外观：`4px` 圆角、`bgInput` 底色、`1px` 细边与底部 `2px` 强调色焦点条；
/// - 完整桌面文本编辑交互：鼠标拖拽选区、双击选词、三击选行、Shift+点击扩选、
///   右键 Fluent 上下文菜单（剪切 / 复制 / 粘贴 / 全选）；
/// - 原生支持多行、等宽字体、只读/禁用、密码、占位符、标签与错误提示。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_icons.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import 'fluent_flyout.dart';

const Color _kTransparent = Color(0x00000000);

/// Fluent 2 文本输入框。
class FluentTextBox extends StatefulWidget {
  const FluentTextBox({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.placeholder,
    this.label,
    this.errorText,
    this.prefix,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.autofocus = false,
    this.expand = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.mono = false,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.padding,
    this.height,
    this.scrollController,
    this.fontSize,
  });

  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final String? placeholder;
  final String? label;
  final String? errorText;
  final Widget? prefix;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final bool autofocus;
  final bool expand;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final bool mono;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final ScrollController? scrollController;
  final double? fontSize;

  @override
  State<FluentTextBox> createState() => _FluentTextBoxState();
}

class _FluentTextBoxState extends State<FluentTextBox>
    implements TextSelectionGestureDetectorBuilderDelegate {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;
  ScrollController? _ownScrollController;
  late final _FluentTextSelectionGestureDetectorBuilder _gestureBuilder =
      _FluentTextSelectionGestureDetectorBuilder(delegate: this);

  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();

  bool _focused = false;
  bool _hovered = false;
  bool _isEmpty = true;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController(
        text: widget.initialValue ?? '',
      ));

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  ScrollController get _scrollController =>
      widget.scrollController ?? (_ownScrollController ??= ScrollController());

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => widget.enabled;

  @override
  void initState() {
    super.initState();
    _isEmpty = _controller.text.isEmpty;
    _controller.addListener(_onControllerChanged);
    _focusNode.addListener(_onFocusChanged);
    _focused = _focusNode.hasFocus;
  }

  @override
  void didUpdateWidget(covariant FluentTextBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(
        _onControllerChanged,
      );
      if (widget.controller == null && oldWidget.controller != null) {
        _ownController = TextEditingController(
          text: oldWidget.controller!.text,
        );
      }
      _controller.addListener(_onControllerChanged);
      _isEmpty = _controller.text.isEmpty;
    } else if (widget.controller == null &&
        oldWidget.initialValue != widget.initialValue &&
        _controller.text != (widget.initialValue ?? '')) {
      _controller.text = widget.initialValue ?? '';
      _isEmpty = _controller.text.isEmpty;
    }

    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(_onFocusChanged);
      _focusNode.addListener(_onFocusChanged);
      _focused = _focusNode.hasFocus;
    }
  }

  void _onControllerChanged() {
    final empty = _controller.text.isEmpty;
    if (empty != _isEmpty && mounted) {
      setState(() => _isEmpty = empty);
    }
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus != _focused && mounted) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    (widget.controller ?? _ownController)?.removeListener(_onControllerChanged);
    (widget.focusNode ?? _ownFocusNode)?.removeListener(_onFocusChanged);
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    _ownScrollController?.dispose();
    super.dispose();
  }

  List<TextInputFormatter>? _effectiveFormatters() {
    final base = widget.inputFormatters;
    final maxLen = widget.maxLength;
    if (maxLen == null) return base;
    return [
      ...?base,
      LengthLimitingTextInputFormatter(maxLen),
    ];
  }

  void _showContextMenuAt(Offset globalPosition) {
    final editable = editableTextKey.currentState;
    if (!widget.enabled || editable == null) return;
    final value = editable.textEditingValue;
    final hasSelection = !value.selection.isCollapsed;
    final canEdit = widget.enabled && !widget.readOnly;

    final entries = <FluentMenuEntry<String>>[
      if (canEdit && hasSelection && !widget.obscureText)
        FluentMenuItem(
          value: 'cut',
          label: '剪切',
          icon: FluentAppIcons.cut,
          onTap: () => editable.cutSelection(SelectionChangedCause.toolbar),
        ),
      if (hasSelection && !widget.obscureText)
        FluentMenuItem(
          value: 'copy',
          label: '复制',
          icon: FluentAppIcons.copy,
          onTap: () => editable.copySelection(SelectionChangedCause.toolbar),
        ),
      if (canEdit)
        FluentMenuItem(
          value: 'paste',
          label: '粘贴',
          icon: FluentAppIcons.paste,
          onTap: () => editable.pasteText(SelectionChangedCause.toolbar),
        ),
      if (value.text.isNotEmpty) ...[
        const FluentMenuDivider(),
        FluentMenuItem(
          value: 'selectAll',
          label: '全选',
          icon: FluentAppIcons.selectAll,
          onTap: () => editable.selectAll(SelectionChangedCause.toolbar),
        ),
      ],
    ];
    if (entries.isEmpty) return;

    showFluentContextMenu<String>(
      context: context,
      globalPosition: globalPosition,
      entries: entries,
      minWidth: 156,
    );
  }

  Widget _buildContextMenu(
    BuildContext context,
    EditableTextState editableTextState,
  ) => const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final theme = context.fluent;
    final tokens = theme.tokens;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final isSingleLine = widget.maxLines == 1;
    final effectiveHeight =
        widget.height ?? (isSingleLine ? FluentControlHeight.md : null);
    final fontSize = widget.fontSize ?? FluentFontSizes.bodyMd;
    final textStyle = (widget.mono ? fluentMono : fluentText)(
      size: fontSize,
      color: widget.enabled ? tokens.textPrimary : tokens.textDisabled,
    );
    final placeholderStyle = (widget.mono ? fluentMono : fluentText)(
      size: fontSize,
      color: tokens.textMuted,
    );

    final bgColor = !widget.enabled
        ? tokens.controlFillDisabled
        : _focused
        ? tokens.bgPanel
        : _hovered
        ? tokens.controlFillSecondary
        : tokens.bgInput;

    final borderColor = hasError
        ? tokens.statusError
        : !widget.enabled
        ? tokens.borderSubtle
        : _focused
        ? tokens.borderDefault
        : _hovered
        ? tokens.borderStrong
        : tokens.controlStrokeDefault;

    final bottomAccentColor = hasError
        ? tokens.statusError
        : _focused
        ? tokens.accentPrimary
        : _kTransparent;

    final editable = EditableText(
      key: editableTextKey,
      controller: _controller,
      focusNode: _focusNode,
      scrollController: _scrollController,
      readOnly: widget.readOnly || !widget.enabled,
      autofocus: widget.autofocus,
      obscureText: widget.obscureText,
      keyboardType:
          widget.keyboardType ??
          (isSingleLine ? TextInputType.text : TextInputType.multiline),
      textInputAction:
          widget.textInputAction ??
          (isSingleLine ? TextInputAction.done : TextInputAction.newline),
      inputFormatters: _effectiveFormatters(),
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      textAlign: widget.textAlign,
      style: textStyle,
      cursorColor: tokens.accentPrimary,
      backgroundCursorColor: tokens.bgHover,
      selectionColor: theme.selectionColor,
      cursorWidth: 1.5,
      selectionControls: emptyTextSelectionControls,
      contextMenuBuilder: widget.enabled ? _buildContextMenu : null,
      rendererIgnoresPointer: true,
      enableInteractiveSelection: widget.enabled,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
    );

    final contentPadding =
        widget.padding ??
        EdgeInsets.symmetric(
          horizontal: FluentSpacing.s8,
          vertical: isSingleLine ? 0 : 6,
        );

    Widget fieldBody = ClipRRect(
      borderRadius: FluentRadius.controlBorder,
      child: Stack(
        alignment: isSingleLine ? Alignment.centerLeft : Alignment.topLeft,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: FluentRadius.controlBorder,
                border: Border.all(color: borderColor),
              ),
            ),
          ),
          // Fluent 2 标志性底部 2px 强调色焦点条。
          if (widget.enabled && (hasError || _focused))
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 2,
              child: ColoredBox(color: bottomAccentColor),
            ),
          Padding(
            padding: contentPadding,
            child: Row(
              crossAxisAlignment: isSingleLine
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                if (widget.prefix != null) ...[
                  widget.prefix!,
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Stack(
                    alignment: isSingleLine
                        ? Alignment.centerLeft
                        : Alignment.topLeft,
                    children: [
                      if (_isEmpty &&
                          widget.placeholder != null &&
                          widget.placeholder!.isNotEmpty)
                        IgnorePointer(
                          child: Text(
                            widget.placeholder!,
                            maxLines: isSingleLine ? 1 : widget.maxLines,
                            overflow: TextOverflow.ellipsis,
                            style: placeholderStyle,
                          ),
                        ),
                      editable,
                    ],
                  ),
                ),
                if (widget.suffix != null) ...[
                  const SizedBox(width: 4),
                  widget.suffix!,
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (effectiveHeight != null) {
      fieldBody = SizedBox(height: effectiveHeight, child: fieldBody);
    }

    Widget interactive = MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.text
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _gestureBuilder.buildGestureDetector(
        behavior: HitTestBehavior.opaque,
        child: fieldBody,
      ),
    );

    interactive = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.expand ? double.infinity : 260,
        minHeight: effectiveHeight ?? FluentControlHeight.md,
      ),
      child: interactive,
    );

    if (widget.label == null && !hasError) return interactive;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.expand
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              weight: FontWeight.w500,
              color: widget.enabled ? tokens.textSecondary : tokens.textDisabled,
            ),
          ),
          const SizedBox(height: FluentSpacing.s4),
        ],
        interactive,
        if (hasError) ...[
          const SizedBox(height: FluentSpacing.s4),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              widget.errorText!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.statusError,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _FluentTextSelectionGestureDetectorBuilder
    extends TextSelectionGestureDetectorBuilder {
  _FluentTextSelectionGestureDetectorBuilder({required super.delegate});

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    final state = delegate as _FluentTextBoxState;
    if (state.widget.enabled) {
      state.widget.onTap?.call();
      state._focusNode.requestFocus();
    }
    super.onSingleTapUp(details);
  }

  @override
  void onSecondaryTapDown(TapDownDetails details) {
    final state = delegate as _FluentTextBoxState;
    if (state.widget.enabled) {
      state._focusNode.requestFocus();
      state._showContextMenuAt(details.globalPosition);
    }
  }

  @override
  void onSecondaryTap() {
    // 禁用基类默认 selectPosition，右键菜单统一由 onSecondaryTapDown 触发。
  }
}

/// 纯 `flutter/widgets.dart` 可选择文本（替代 Material `SelectableText`）。
class FluentSelectableText extends StatefulWidget {
  const FluentSelectableText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  State<FluentSelectableText> createState() => _FluentSelectableTextState();
}

class _FluentSelectableTextState extends State<FluentSelectableText> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.fluent;
    return SelectableRegion(
      focusNode: _focusNode,
      selectionControls: emptyTextSelectionControls,
      child: Text(
        widget.data,
        style: widget.style ?? theme.typography.body,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
      ),
    );
  }
}
