/// Fluent 2 对话框与异步反馈动作（纯 `showGeneralDialog` 实现，零 `AlertDialog` 依赖）。
library;

import 'package:flutter/widgets.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import 'fluent_button.dart';
import 'fluent_text_box.dart';

/// 异步反馈深模块：防重入、失败保留错误、忙碌复位与销毁守卫。
class FluentDialogAction extends ChangeNotifier {
  bool _disposed = false;
  bool _busy = false;
  String? _error;

  bool get busy => _busy;
  String? get error => _error;

  Future<bool> run(
    Future<void> Function() operation, {
    void Function(Object error)? onFailed,
  }) async {
    if (_busy || _disposed) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    var succeeded = false;
    try {
      await operation();
      succeeded = true;
    } catch (failure) {
      _error = '$failure';
      if (!_disposed) onFailed?.call(failure);
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
    return succeeded;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 弹出模态对话框（无背景压暗遮罩，120ms 淡入与微缩放动效）。
Future<T?> showFluentDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String? barrierLabel,
  Color? barrierColor,
}) {
  final effectiveBarrierLabel =
      barrierLabel ?? AppLocalizations.of(context).dialogBarrierClose;
  final softwareRendering = context.softwareRendering;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: effectiveBarrierLabel,
    barrierColor: barrierColor ?? const Color(0x00000000),
    transitionDuration: softwareRendering
        ? Duration.zero
        : const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        SafeArea(child: builder(dialogContext)),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (softwareRendering) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 统一模态窗口表面装饰（供 `FluentDialog`、设置窗口、新建会话与芯片选择器共享）。
///
/// 须套在 `ClipRRect` 外层使用，确保双层弥散阴影不被裁剪；描边采用 `borderDefault`
/// 以在无背景压暗遮罩时仍保持清晰、柔和的桌面浮窗轮廓。
BoxDecoration fluentDialogSurfaceDecoration(
  FluentDesignTokens tokens, {
  Color? color,
}) => BoxDecoration(
  color: color ?? tokens.bgElevated,
  borderRadius: FluentRadius.dialogBorder,
  border: Border.all(color: tokens.borderDefault),
  boxShadow: tokens.shadowsOrNull([
    BoxShadow(
      color: tokens.shadowColor.withValues(alpha: tokens.isDark ? 0.56 : 0.18),
      blurRadius: 36,
      spreadRadius: 2,
      offset: const Offset(0, 12),
    ),
    BoxShadow(
      color: tokens.shadowColor.withValues(alpha: tokens.isDark ? 0.36 : 0.10),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ]),
);

/// WinUI 3 ContentDialog 双区布局：上方 elevated 主体区 + 下方独立按钮底栏。
class FluentDialog extends StatelessWidget {
  const FluentDialog({
    super.key,
    required this.title,
    required this.content,
    this.actions,
    this.busy = false,
    this.error,
    this.contentPadding,
    this.maxWidth = 520,
    this.minWidth = 320,
    this.insetPadding = const EdgeInsets.all(24),
  });

  final Widget title;
  final Widget content;
  final List<Widget>? actions;
  final bool busy;
  final String? error;
  final EdgeInsetsGeometry? contentPadding;
  final double maxWidth;
  final double minWidth;
  final EdgeInsets insetPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return PopScope(
      canPop: !busy,
      child: Center(
        child: Padding(
          padding: insetPadding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
            child: DecoratedBox(
              decoration: fluentDialogSurfaceDecoration(tokens),
              child: Padding(
                padding: const EdgeInsets.all(1),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(FluentRadius.dialog - 1),
                  ),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                      child: DefaultTextStyle(
                        style: fluentText(
                          size: FluentFontSizes.headingSm,
                          weight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                        child: title,
                      ),
                    ),
                    Flexible(
                      child: Padding(
                        padding:
                            contentPadding ??
                            const EdgeInsets.fromLTRB(20, 0, 20, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Flexible(
                              child: AbsorbPointer(
                                absorbing: busy,
                                child: ExcludeFocus(
                                  excluding: busy,
                                  child: content,
                                ),
                              ),
                            ),
                            if (error != null) ...[
                              const SizedBox(height: 12),
                              FluentErrorMessage(error!),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (actions != null && actions!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.dialogFooterBg,
                          border: Border(
                            top: BorderSide(color: tokens.borderSubtle),
                          ),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: actions!,
                        ),
                      ),
                  ],
                ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 语义错误提示文字（带 liveRegion 播报）。
class FluentErrorMessage extends StatelessWidget {
  const FluentErrorMessage(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Text(
      message,
      style: fluentText(
        size: FluentFontSizes.bodySm,
        color: context.fluentTokens.statusError,
      ),
    ),
  );
}

/// 命名输入对话框。
class FluentNameDialog extends StatefulWidget {
  const FluentNameDialog({
    super.key,
    required this.title,
    required this.initialName,
    required this.onConfirm,
    this.emptyMessage,
  });

  final String title;
  final String initialName;
  final ValueChanged<String> onConfirm;
  final String? emptyMessage;

  @override
  State<FluentNameDialog> createState() => _FluentNameDialogState();
}

class _FluentNameDialogState extends State<FluentNameDialog> {
  late final _controller = TextEditingController(text: widget.initialName);
  String? _error;
  bool _submitted = false;

  void _confirm() {
    if (_submitted) return;
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(
        () => _error =
            widget.emptyMessage ??
            AppLocalizations.of(context).dialogNamePlaceholder,
      );
      return;
    }
    try {
      widget.onConfirm(name);
      _submitted = true;
      Navigator.of(context).pop();
    } catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FluentDialog(
      title: Text(widget.title),
      content: FluentTextBox(
        controller: _controller,
        placeholder: l10n.dialogNamePlaceholder,
        expand: true,
        autofocus: true,
        errorText: _error,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        FluentButton(
          label: l10n.commonCancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        FluentButton(
          label: l10n.commonOk,
          variant: FluentButtonVariant.accent,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
