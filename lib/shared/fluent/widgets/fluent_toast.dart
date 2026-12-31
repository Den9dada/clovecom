/// Fluent 2 全局 Toast 提示系统（遵循 ADR-0003，取代 `DsToast`）。
///
/// 不变量：
/// - 固定于窗口左下角（16px 边距），自下而上堆叠，最多 4 条；
/// - 3 秒倒计时进度条，悬停暂停、离开续跑，单击立即淡出；
/// - 同文同语义去重，自动剥离 `FormatException:` / `Bad state:` 前缀；
/// - 挂在 `FluentApp.builder` 层，位于 `Navigator` 之上。
library;

import 'package:flutter/widgets.dart';

import '../theme/fluent_icons.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';

/// Toast 语义类型。
enum FluentToastKind {
  error(FluentAppIcons.error),
  warning(FluentAppIcons.warning),
  success(FluentAppIcons.checkCircle),
  info(FluentAppIcons.info);

  const FluentToastKind(this.icon);
  final IconData icon;

  Color resolveColor(FluentDesignTokens tokens) => switch (this) {
    FluentToastKind.error => tokens.statusError,
    FluentToastKind.warning => tokens.statusWarning,
    FluentToastKind.success => tokens.statusSuccess,
    FluentToastKind.info => tokens.statusInfo,
  };
}

/// 全局 Fluent Toast 宿主。
class FluentToastHost extends StatefulWidget {
  const FluentToastHost({super.key, required this.child});

  final Widget child;

  @override
  State<FluentToastHost> createState() => FluentToastHostState();
}

class FluentToastHostState extends State<FluentToastHost> {
  static final GlobalKey<FluentToastHostState> rootKey =
      GlobalKey<FluentToastHostState>();

  static const int _maxVisible = 4;

  int _nextId = 0;
  final List<_FluentToastEntry> _toasts = [];

  void show(String message, FluentToastKind kind) {
    final normalized = message.trim().replaceFirst(
      RegExp(r'^(?:FormatException:|Bad state:)\s*'),
      '',
    );
    if (!mounted ||
        normalized.isEmpty ||
        _toasts.any((t) => t.message == normalized && t.kind == kind)) {
      return;
    }
    setState(() {
      _toasts.add(
        _FluentToastEntry(id: _nextId++, message: normalized, kind: kind),
      );
      while (_toasts.length > _maxVisible) {
        _toasts.removeAt(0);
      }
    });
  }

  void _dismiss(int id) {
    if (!mounted) return;
    setState(() => _toasts.removeWhere((t) => t.id == id));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: FluentSpacing.s16,
          bottom: FluentSpacing.s16,
          child: RepaintBoundary(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final toast in _toasts)
                  _FluentToastCard(
                    key: ValueKey(toast.id),
                    entry: toast,
                    onDismiss: () => _dismiss(toast.id),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FluentToastEntry {
  _FluentToastEntry({
    required this.id,
    required this.message,
    required this.kind,
  });

  final int id;
  final String message;
  final FluentToastKind kind;
}

class _FluentToastCard extends StatefulWidget {
  const _FluentToastCard({
    super.key,
    required this.entry,
    required this.onDismiss,
  });

  final _FluentToastEntry entry;
  final VoidCallback onDismiss;

  @override
  State<_FluentToastCard> createState() => _FluentToastCardState();
}

class _FluentToastCardState extends State<_FluentToastCard>
    with TickerProviderStateMixin {
  static const Duration _lifetime = Duration(seconds: 3);
  static const Duration _fade = Duration(milliseconds: 180);

  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: _lifetime,
  );
  late final AnimationController _opacity = AnimationController(
    vsync: this,
    duration: _fade,
    value: 0,
  );
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _opacity.forward();
    _progress.addStatusListener(_onProgressStatus);
    _progress.forward();
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _dismiss();
  }

  void _dismiss() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _progress.stop();
    _opacity.reverse().whenComplete(() {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _progress.removeStatusListener(_onProgressStatus);
    _progress.dispose();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final accent = widget.entry.kind.resolveColor(tokens);

    return Padding(
      padding: const EdgeInsets.only(top: FluentSpacing.s8),
      child: FadeTransition(
        opacity: _opacity,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            if (!_dismissing) _progress.stop();
          },
          onExit: (_) {
            if (!_dismissing && _progress.value < 1) _progress.forward();
          },
          child: GestureDetector(
            onTap: _dismiss,
            child: Semantics(
              container: true,
              liveRegion: true,
              label: widget.entry.message,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
                child: ClipRRect(
                  borderRadius: FluentRadius.overlayBorder,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.bgElevated,
                      borderRadius: FluentRadius.overlayBorder,
                      border: Border.all(color: tokens.surfaceStrokeFlyout),
                      boxShadow: tokens.shadowsOrNull([
                        BoxShadow(
                          color: tokens.shadowColor,
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.entry.kind.icon,
                                size: 16,
                                color: accent,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  widget.entry.message,
                                  style: fluentText(
                                    size: FluentFontSizes.bodyMd,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        RepaintBoundary(
                          child: SizedBox(
                            height: 3,
                            child: CustomPaint(
                              painter: _ToastCountdownPainter(
                                progress: _progress,
                                color: accent,
                              ),
                              size: const Size(double.infinity, 3),
                            ),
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
      ),
    );
  }
}

class _ToastCountdownPainter extends CustomPainter {
  _ToastCountdownPainter({required this.progress, required this.color})
    : _paint = Paint()..color = color,
      super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final Paint _paint;

  @override
  void paint(Canvas canvas, Size size) {
    final factor = (1.0 - progress.value).clamp(0.0, 1.0);
    if (factor <= 0 || size.isEmpty) return;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * factor, size.height),
      _paint,
    );
  }

  @override
  bool shouldRepaint(_ToastCountdownPainter old) =>
      old.progress != progress || old.color != color;
}

/// 在任意位置触发全局 Fluent Toast（无需 `BuildContext`）。
void showFluentToast(
  String message, {
  FluentToastKind kind = FluentToastKind.error,
}) {
  FluentToastHostState.rootKey.currentState?.show(message, kind);
}
