/// Fluent 2 常用桌面控件集合（纯 `flutter/widgets.dart`，零 `material_ui` 依赖）。
///
/// 包含：ProgressRing / ProgressBar / Checkbox / ToggleSwitch / Radio / Slider /
/// Divider / Card / Tag / TogglePill / ListItem / SubTabBar / EmptyState /
/// Expander / SegmentedControl。
library;

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_icons.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import '../../workbench/window_chrome_insets.dart';
import 'fluent_interaction.dart';
import 'fluent_tooltip.dart';

const Color _kTransparent = Color(0x00000000);
const Color _kWhite = Color(0xFFFFFFFF);

/// Fluent 2 环形进度指示器。
class FluentProgressRing extends StatefulWidget {
  const FluentProgressRing({
    super.key,
    this.value,
    this.size = 20,
    this.strokeWidth = 2.0,
    this.color,
  });

  /// 0.0–1.0 为确定进度；null 为循环旋转不确定态。
  final double? value;
  final double size;
  final double strokeWidth;
  final Color? color;

  @override
  State<FluentProgressRing> createState() => _FluentProgressRingState();
}

class _FluentProgressRingState extends State<FluentProgressRing>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant FluentProgressRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value == null) != (widget.value == null)) {
      _syncController();
    }
  }

  void _syncController() {
    if (widget.value == null) {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      )..repeat();
    } else {
      _controller?.dispose();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final activeColor = widget.color ?? tokens.accentPrimary;
    final trackColor = tokens.borderSubtle;
    final ctrl = _controller;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _ProgressRingPainter(
            animation: ctrl,
            staticProgress: ctrl == null
                ? (widget.value ?? 0).clamp(0.0, 1.0)
                : null,
            color: activeColor,
            trackColor: trackColor,
            strokeWidth: widget.strokeWidth,
          ),
        ),
      ),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  _ProgressRingPainter({
    required this.animation,
    required this.staticProgress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  }) : _trackPaint = Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth
         ..color = trackColor,
       _activePaint = Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth
         ..strokeCap = StrokeCap.round
         ..color = color,
       super(repaint: animation);

  final Animation<double>? animation;
  final double? staticProgress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final Paint _trackPaint;
  final Paint _activePaint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);

    canvas.drawOval(arcRect, _trackPaint);

    final double progress;
    final double rotation;
    final anim = animation;
    if (anim != null) {
      final t = anim.value;
      progress = 0.25 + 0.45 * math.sin(t * math.pi).abs();
      rotation = t * math.pi * 2 - math.pi / 2;
    } else {
      progress = staticProgress ?? 0;
      rotation = -math.pi / 2;
    }
    canvas.drawArc(
      arcRect,
      rotation,
      progress * math.pi * 2,
      false,
      _activePaint,
    );
  }

  @override
  bool shouldRepaint(_ProgressRingPainter old) =>
      old.animation != animation ||
      old.staticProgress != staticProgress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

/// Fluent 2 线性进度条。
class FluentProgressBar extends StatefulWidget {
  const FluentProgressBar({
    super.key,
    this.value,
    this.height = 3,
    this.color,
    this.backgroundColor,
  });

  final double? value;
  final double height;
  final Color? color;
  final Color? backgroundColor;

  @override
  State<FluentProgressBar> createState() => _FluentProgressBarState();
}

class _FluentProgressBarState extends State<FluentProgressBar>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant FluentProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value == null) != (widget.value == null)) {
      _syncController();
    }
  }

  void _syncController() {
    if (widget.value == null) {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..repeat();
    } else {
      _controller?.dispose();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final fg = widget.color ?? tokens.accentPrimary;
    final bg = widget.backgroundColor ?? tokens.borderSubtle;
    final ctrl = _controller;

    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: CustomPaint(
          painter: _ProgressBarPainter(
            animation: ctrl,
            value: ctrl == null ? (widget.value ?? 0).clamp(0.0, 1.0) : null,
            color: fg,
            backgroundColor: bg,
          ),
        ),
      ),
    );
  }
}

class _ProgressBarPainter extends CustomPainter {
  _ProgressBarPainter({
    required this.animation,
    required this.value,
    required this.color,
    required this.backgroundColor,
  }) : _bgPaint = Paint()..color = backgroundColor,
       _fgPaint = Paint()..color = color,
       super(repaint: animation);

  final Animation<double>? animation;
  final double? value;
  final Color color;
  final Color backgroundColor;
  final Paint _bgPaint;
  final Paint _fgPaint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final r = Radius.circular(size.height);
    final track = RRect.fromRectAndRadius(Offset.zero & size, r);
    canvas.drawRRect(track, _bgPaint);

    final anim = animation;
    if (anim == null) {
      final w = size.width * (value ?? 0);
      if (w <= 0) return;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), r),
        _fgPaint,
      );
      return;
    }

    final t = Curves.easeInOut.transform(anim.value);
    final barW = size.width * 0.34;
    final rawLeft = -barW + (size.width + barW) * t;
    final left = rawLeft.clamp(0.0, size.width);
    final right = (rawLeft + barW).clamp(0.0, size.width);
    if (right <= left) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(left, 0, right, size.height),
        r,
      ),
      _fgPaint,
    );
  }

  @override
  bool shouldRepaint(_ProgressBarPainter old) =>
      old.animation != animation ||
      old.value != value ||
      old.color != color ||
      old.backgroundColor != backgroundColor;
}

/// Fluent 2 复选框（18×18 圆角 4px，支持三态与可选文本标签）。
class FluentCheckbox extends StatefulWidget {
  const FluentCheckbox({
    super.key,
    required this.value,
    this.onChanged,
    this.label,
    this.tristate = false,
  });

  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final String? label;
  final bool tristate;

  @override
  State<FluentCheckbox> createState() => _FluentCheckboxState();
}

class _FluentCheckboxState extends State<FluentCheckbox> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  void _toggle() {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    if (widget.tristate) {
      if (widget.value == false) {
        onChanged(true);
      } else if (widget.value == true) {
        onChanged(null);
      } else {
        onChanged(false);
      }
    } else {
      onChanged(!(widget.value ?? false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onChanged != null;
    final checked = widget.value == true;
    final indeterminate = widget.value == null;
    final filled = checked || indeterminate;

    final boxBg = !enabled
        ? (filled ? tokens.textDisabled : tokens.controlFillDisabled)
        : filled
        ? (_pressed
              ? tokens.accentFillPressed
              : _hovered
              ? tokens.accentFillHover
              : tokens.accentFill)
        : (_pressed
              ? tokens.bgActive
              : _hovered
              ? tokens.bgHover
              : tokens.bgInput);

    final boxBorder = !enabled
        ? tokens.borderSubtle
        : _focused
        ? tokens.accentPrimary
        : filled
        ? _kTransparent
        : (_hovered ? tokens.borderStrong : tokens.controlStrokeDefault);

    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: boxBg,
        borderRadius: FluentRadius.controlBorder,
        border: Border.all(
          color: boxBorder,
          width: _focused && enabled ? 1.5 : 1,
        ),
      ),
      child: filled
          ? Icon(
              indeterminate ? FluentAppIcons.remove : FluentAppIcons.check,
              size: 12,
              color: enabled ? tokens.accentFillFg : tokens.bgPanel,
            )
          : null,
    );

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        box,
        if (widget.label != null) ...[
          const SizedBox(width: FluentSpacing.s8),
          Flexible(
            child: Text(
              widget.label!,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: enabled ? tokens.textPrimary : tokens.textDisabled,
              ),
            ),
          ),
        ],
      ],
    );

    return Semantics(
      container: true,
      enabled: enabled,
      checked: checked,
      mixed: indeterminate,
      label: widget.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _toggle();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: enabled ? _toggle : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: row,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fluent 2 开关（38×20 胶囊轨道，悬停拇指放大）。
class FluentToggleSwitch extends StatefulWidget {
  const FluentToggleSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.label,
    this.description,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final String? description;

  @override
  State<FluentToggleSwitch> createState() => _FluentToggleSwitchState();
}

class _FluentToggleSwitchState extends State<FluentToggleSwitch> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentToggleSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  void _toggle() {
    widget.onChanged?.call(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onChanged != null;
    final on = widget.value;

    final trackBg = !enabled
        ? tokens.controlFillDisabled
        : on
        ? (_pressed
              ? tokens.accentFillPressed
              : _hovered
              ? tokens.accentFillHover
              : tokens.accentFill)
        : (_pressed
              ? tokens.borderStrong
              : _hovered
              ? tokens.borderDefault
              : tokens.borderDefault.withValues(alpha: tokens.isDark ? 0.75 : 0.85));

    final trackBorder = !enabled
        ? tokens.borderSubtle
        : _focused
        ? tokens.accentPrimary
        : _kTransparent;

    final thumbSize = _pressed ? 14.5 : 14.0;
    final thumbColor = !enabled
        ? tokens.textDisabled
        : on
        ? tokens.accentFillFg
        : tokens.bgElevated;

    final track = AnimatedContainer(
      duration: tokens.motionDuration(const Duration(milliseconds: 140)),
      width: 34,
      height: 18,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: trackBg,
        borderRadius: FluentRadius.fullBorder,
        border: Border.all(color: trackBorder, width: _focused ? 1.5 : 0.5),
        boxShadow: _focused
            ? tokens.shadowsOrNull([
                BoxShadow(color: tokens.focusRing, spreadRadius: 2),
              ])
            : null,
      ),
      child: AnimatedAlign(
        duration: tokens.motionDuration(const Duration(milliseconds: 140)),
        curve: Curves.easeOutCubic,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: tokens.motionDuration(const Duration(milliseconds: 100)),
          width: _pressed ? thumbSize + 2 : thumbSize,
          height: thumbSize,
          decoration: BoxDecoration(
            color: thumbColor,
            borderRadius: FluentRadius.fullBorder,
            boxShadow: enabled
                ? tokens.shadowsOrNull([
                    BoxShadow(
                      color: tokens.shadowColor.withValues(alpha: 0.28),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ])
                : null,
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      enabled: enabled,
      toggled: on,
      label: widget.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _toggle();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: enabled ? _toggle : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  track,
                  if (widget.label != null) ...[
                    const SizedBox(width: FluentSpacing.s8),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.label!,
                            style: fluentText(
                              size: FluentFontSizes.bodyMd,
                              color: enabled
                                  ? tokens.textPrimary
                                  : tokens.textDisabled,
                            ),
                          ),
                          if (widget.description != null)
                            Text(
                              widget.description!,
                              style: fluentText(
                                size: FluentFontSizes.bodySm,
                                color: tokens.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fluent 2 单选圆钮。
class FluentRadioChoice extends StatefulWidget {
  const FluentRadioChoice({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<FluentRadioChoice> createState() => _FluentRadioChoiceState();
}

class _FluentRadioChoiceState extends State<FluentRadioChoice> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentRadioChoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onTap != null;
    final selected = widget.selected;

    final outerBg = !enabled
        ? tokens.controlFillDisabled
        : selected
        ? (_pressed
              ? tokens.accentFillPressed
              : _hovered
              ? tokens.accentFillHover
              : tokens.accentFill)
        : (_pressed
              ? tokens.bgActive
              : _hovered
              ? tokens.bgHover
              : tokens.bgInput);

    final outerBorder = !enabled
        ? tokens.borderSubtle
        : _focused
        ? tokens.accentPrimary
        : selected
        ? _kTransparent
        : (_hovered ? tokens.borderStrong : tokens.controlStrokeDefault);

    final innerDot = selected ? (_pressed ? 6.0 : (_hovered ? 9.0 : 8.0)) : 0.0;

    return Semantics(
      container: true,
      enabled: enabled,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      label: widget.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap?.call();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: outerBg,
                      border: Border.all(
                        color: outerBorder,
                        width: _focused ? 1.5 : 1,
                      ),
                    ),
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        width: innerDot,
                        height: innerDot,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: enabled ? tokens.accentFillFg : tokens.bgPanel,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.label,
                    style: fluentText(
                      size: FluentFontSizes.bodyMd,
                      color: enabled ? tokens.textPrimary : tokens.textDisabled,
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
}

/// Fluent 2 水平滑块（纯手势 + 键盘方向键支持，零 Material `Slider` 依赖）。
class FluentSlider extends StatefulWidget {
  const FluentSlider({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.onChanged,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;

  @override
  State<FluentSlider> createState() => _FluentSliderState();
}

class _FluentSliderState extends State<FluentSlider> {
  final FocusNode _focusNode = FocusNode();
  bool _hovered = false;
  bool _dragging = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null && (_hovered || _dragging || _focused)) {
      _hovered = false;
      _dragging = false;
      _focused = false;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  double get _range => (widget.max - widget.min).abs() < 1e-9
      ? 1.0
      : widget.max - widget.min;

  double get _normalized => ((widget.value - widget.min) / _range).clamp(0, 1);

  double get _stepFraction {
    final div = widget.divisions;
    return (div != null && div > 0) ? 1.0 / div : 0.05;
  }

  void _emitFraction(double fraction) {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final clamped = fraction.clamp(0.0, 1.0);
    final div = widget.divisions;
    final nextFraction = (div != null && div > 0)
        ? (clamped * div).round() / div
        : clamped;
    onChanged(widget.min + nextFraction * _range);
  }

  void _stepBy(int direction) {
    _emitFraction(_normalized + direction * _stepFraction);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onChanged != null;
    final frac = _normalized;
    final dotSize = _dragging ? 8.0 : (_hovered ? 11.0 : 9.0);
    final incVal =
        (widget.min + (_normalized + _stepFraction).clamp(0.0, 1.0) * _range)
            .toStringAsFixed(2);
    final decVal =
        (widget.min + (_normalized - _stepFraction).clamp(0.0, 1.0) * _range)
            .toStringAsFixed(2);

    return Semantics(
      container: true,
      enabled: enabled,
      slider: true,
      value: widget.value.toStringAsFixed(2),
      increasedValue: incVal,
      decreasedValue: decVal,
      onIncrease: enabled ? () => _stepBy(1) : null,
      onDecrease: enabled ? () => _stepBy(-1) : null,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          focusNode: _focusNode,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.arrowRight): _SliderStepIntent(1),
            SingleActivator(LogicalKeyboardKey.arrowUp): _SliderStepIntent(1),
            SingleActivator(LogicalKeyboardKey.arrowLeft): _SliderStepIntent(-1),
            SingleActivator(LogicalKeyboardKey.arrowDown): _SliderStepIntent(-1),
          },
          actions: <Type, Action<Intent>>{
            _SliderStepIntent: CallbackAction<_SliderStepIntent>(
              onInvoke: (intent) {
                _stepBy(intent.direction);
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: LayoutBuilder(
          builder: (context, constraints) {
            const thumbOuter = 18.0;
            final usable = (constraints.maxWidth - thumbOuter).clamp(
              1.0,
              double.infinity,
            );
            final thumbLeft = frac * usable;

            void updateFromDx(double dx) {
              _focusNode.requestFocus();
              _emitFraction((dx - thumbOuter / 2) / usable);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapDown: enabled
                  ? (d) => updateFromDx(d.localPosition.dx)
                  : null,
              onHorizontalDragStart: enabled
                  ? (d) {
                      setState(() => _dragging = true);
                      updateFromDx(d.localPosition.dx);
                    }
                  : null,
              onHorizontalDragUpdate: enabled
                  ? (d) => updateFromDx(d.localPosition.dx)
                  : null,
              onHorizontalDragEnd: enabled
                  ? (_) => setState(() => _dragging = false)
                  : null,
              onHorizontalDragCancel: enabled
                  ? () => setState(() => _dragging = false)
                  : null,
              child: SizedBox(
                height: 24,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Positioned(
                      left: thumbOuter / 2,
                      right: thumbOuter / 2,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: tokens.borderDefault,
                          borderRadius: FluentRadius.fullBorder,
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbOuter / 2,
                      width: thumbLeft,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: enabled
                              ? tokens.accentFill
                              : tokens.textDisabled,
                          borderRadius: FluentRadius.fullBorder,
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbLeft,
                      child: Container(
                        width: thumbOuter,
                        height: thumbOuter,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.bgElevated,
                          border: Border.all(
                            color: _focused
                                ? tokens.accentPrimary
                                : tokens.controlStrokeDefault,
                            width: _focused ? 1.5 : 1,
                          ),
                          boxShadow: tokens.shadowsOrNull([
                            BoxShadow(
                              color: tokens.shadowColor,
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]),
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: tokens.motionDuration(
                              const Duration(milliseconds: 80),
                            ),
                            width: dotSize,
                            height: dotSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: enabled
                                  ? tokens.accentFill
                                  : tokens.textDisabled,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        ),
      ),
    );
  }
}

class _SliderStepIntent extends Intent {
  const _SliderStepIntent(this.direction);
  final int direction;
}

/// 统一 1px 细分割线。
class FluentDivider extends StatelessWidget {
  const FluentDivider({
    super.key,
    this.axis = Axis.horizontal,
    this.thickness = 1,
    this.color,
    this.margin,
  });

  const FluentDivider.vertical({
    super.key,
    this.thickness = 1,
    this.color,
    this.margin,
  }) : axis = Axis.vertical;

  final Axis axis;
  final double thickness;
  final Color? color;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final line = ColoredBox(
      color: color ?? context.fluentTokens.borderSubtle,
      child: axis == Axis.horizontal
          ? SizedBox(height: thickness, width: double.infinity)
          : SizedBox(width: thickness, height: double.infinity),
    );
    if (margin == null) return line;
    return Padding(padding: margin!, child: line);
  }
}

/// 统一轻量化分组卡片（`radius-overlay: 8px` + 1px `borderSubtle`）。
class FluentCard extends StatelessWidget {
  const FluentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(FluentSpacing.s12),
    this.color,
    this.borderColor,
    this.borderRadius = FluentRadius.overlayBorder,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? tokens.bgControl,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor ?? tokens.borderSubtle),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 状态标签语义。
enum FluentTagVariant { neutral, brand, success, warning, error, info }

/// 统一柔和低饱和状态徽标。
class FluentTag extends StatelessWidget {
  const FluentTag({
    super.key,
    required this.label,
    this.variant = FluentTagVariant.neutral,
    this.icon,
  });

  final String label;
  final FluentTagVariant variant;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final (bg, fg) = switch (variant) {
      FluentTagVariant.neutral => (tokens.bgHover, tokens.textSecondary),
      FluentTagVariant.brand => (tokens.accentSubtle, tokens.accentPrimary),
      FluentTagVariant.success => (
        tokens.statusSuccessBg,
        tokens.statusSuccess,
      ),
      FluentTagVariant.warning => (
        tokens.statusWarningBg,
        tokens.statusWarning,
      ),
      FluentTagVariant.error => (tokens.statusErrorBg, tokens.statusError),
      FluentTagVariant.info => (tokens.statusInfoBg, tokens.statusInfo),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: FluentRadius.smBorder,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 11, color: fg),
              const SizedBox(width: FluentSpacing.s4),
            ],
            Text(
              label,
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                color: fg,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 紧凑胶囊切换按钮。
class FluentTogglePill extends StatefulWidget {
  const FluentTogglePill({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.icon,
    this.tooltip,
    this.height = FluentControlHeight.sm,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? tooltip;
  final double height;

  @override
  State<FluentTogglePill> createState() => _FluentTogglePillState();
}

class _FluentTogglePillState extends State<FluentTogglePill> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentTogglePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onTap != null;
    final selected = widget.selected;
    final bg = !enabled
        ? _kTransparent
        : selected
        ? (_pressed
              ? tokens.accentSelectedPressed
              : _hovered
              ? tokens.accentSelectedHover
              : tokens.accentSubtle)
        : _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : _kTransparent;
    final border = enabled && _focused
        ? tokens.accentPrimary
        : selected
        ? tokens.accentBorder
        : (_hovered && enabled ? tokens.borderSubtle : _kTransparent);
    final fg = !enabled
        ? tokens.textDisabled
        : selected
        ? tokens.accentPrimary
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

    Widget pill = Semantics(
      container: true,
      button: true,
      toggled: selected,
      enabled: enabled,
      label: widget.tooltip ?? widget.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap?.call();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: widget.onTap,
            child: Container(
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: FluentRadius.mdBorder,
                border: Border.all(
                  color: border,
                  width: enabled && _focused ? 1.5 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 13, color: fg),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    widget.label,
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      pill = FluentTooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

/// 可选列表项（遵循 macOS HIG 圆角胶囊柔和选中高亮）。
class FluentListItem extends StatefulWidget {
  const FluentListItem({
    super.key,
    required this.child,
    this.selected = false,
    this.onTap,
    this.onSecondaryTapUp,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.margin = EdgeInsets.zero,
    this.showIndicator = false,
  });

  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final bool showIndicator;

  @override
  State<FluentListItem> createState() => _FluentListItemState();
}

class _FluentListItemState extends State<FluentListItem> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onTap != null;
    final bg = widget.selected
        ? (_pressed
              ? tokens.accentSelectedPressed
              : _hovered && enabled
              ? tokens.accentSelectedHover
              : tokens.accentSubtle)
        : _pressed
        ? tokens.bgActive
        : _hovered && enabled
        ? tokens.bgHover
        : _kTransparent;

    return Padding(
      padding: widget.margin,
      child: Semantics(
        container: true,
        selected: widget.selected,
        enabled: enabled,
        button: enabled,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
          onExit: enabled ? (_) => setState(() => _hovered = false) : null,
          child: FocusableActionDetector(
            enabled: enabled,
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onTap?.call();
                  return null;
                },
              ),
            },
            onShowFocusHighlight: (v) {
              if (_focused != v) setState(() => _focused = v);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled
                  ? (_) => setState(() => _pressed = true)
                  : null,
              onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
              onTapCancel: enabled
                  ? () => setState(() => _pressed = false)
                  : null,
              onTap: widget.onTap,
              onSecondaryTapUp: widget.onSecondaryTapUp,
              child: Container(
                height: widget.height,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: FluentRadius.mdBorder,
                  border: enabled && _focused
                      ? Border.all(color: tokens.accentPrimary, width: 1.5)
                      : null,
                ),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (widget.selected && widget.showIndicator)
                      Positioned(
                        left: 2,
                        child: Container(
                          width: 3,
                          height: 16,
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary,
                            borderRadius: FluentRadius.fullBorder,
                          ),
                        ),
                      ),
                    Padding(
                      padding: widget.padding,
                      child: IconTheme.merge(
                        data: IconThemeData(
                          color: widget.selected
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                        ),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: enabled || widget.selected
                                ? tokens.textPrimary
                                : tokens.textDisabled,
                          ),
                          child: widget.child,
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
    );
  }
}

/// 顶部二级标签项。
class FluentSubTabItem {
  const FluentSubTabItem({
    required this.id,
    required this.label,
    this.icon,
    this.badge,
  });

  final String id;
  final String label;
  final IconData? icon;
  final String? badge;
}

/// Fluent 2 顶部二级导航条（36px 高，底部 `2px` 圆角强调色指示线）。
class FluentSubTabBar extends StatelessWidget {
  const FluentSubTabBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.trailing,
    this.adaptWindowChrome = false,
  });

  final List<FluentSubTabItem> items;
  final String selectedId;
  final ValueChanged<String> onSelected;
  final Widget? trailing;
  final bool adaptWindowChrome;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final chrome = adaptWindowChrome
        ? WindowChromeInsets.of(context)
        : WindowChromeInsetsData.zero;
    final barHeight = adaptWindowChrome && chrome.topBarHeight > 0
        ? chrome.topBarHeight
        : FluentControlHeight.bar;
    final tabScroll = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in items)
            _FluentSubTabButton(
              item: item,
              selected: item.id == selectedId,
              onTap: () => onSelected(item.id),
            ),
        ],
      ),
    );
    return Container(
      height: barHeight,
      padding: EdgeInsets.only(
        left: FluentSpacing.s12 + chrome.leadingInset,
        right: FluentSpacing.s12 + chrome.trailingInset,
      ),
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: adaptWindowChrome
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      const Positioned.fill(child: WindowDragArea()),
                      Align(alignment: Alignment.centerLeft, child: tabScroll),
                    ],
                  )
                : tabScroll,
          ),
          if (trailing != null) ...[
            const SizedBox(width: FluentSpacing.s8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class _FluentSubTabButton extends StatefulWidget {
  const _FluentSubTabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FluentSubTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_FluentSubTabButton> createState() => _FluentSubTabButtonState();
}

class _FluentSubTabButtonState extends State<_FluentSubTabButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final fg = widget.selected
        ? tokens.textPrimary
        : _hovered
        ? tokens.textPrimary
        : tokens.textSecondary;
    final bg = _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : _kTransparent;

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: FocusableActionDetector(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onTap,
            child: SizedBox(
              height: FluentControlHeight.bar,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: FluentRadius.controlBorder,
                        border: _focused
                            ? Border.all(color: tokens.accentPrimary, width: 1.5)
                            : null,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.item.icon != null) ...[
                                Icon(
                                  widget.item.icon,
                                  size: 14,
                                  color: widget.selected
                                      ? tokens.accentPrimary
                                      : fg,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                widget.item.label,
                                style: fluentText(
                                  size: FluentFontSizes.bodyMd,
                                  weight: widget.selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: fg,
                                ),
                              ),
                              if (widget.item.badge != null) ...[
                                const SizedBox(width: 6),
                                FluentTag(
                                  label: widget.item.badge!,
                                  variant: widget.selected
                                      ? FluentTagVariant.brand
                                      : FluentTagVariant.neutral,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.selected)
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 0,
                      height: 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary,
                          borderRadius: FluentRadius.fullBorder,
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
}

/// 统一空状态占位。
class FluentEmptyState extends StatelessWidget {
  const FluentEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FluentSpacing.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: tokens.textMuted),
            const SizedBox(height: FluentSpacing.s12),
            Text(
              title,
              style: fluentText(
                size: FluentFontSizes.headingXs,
                weight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (description != null) ...[
              const SizedBox(height: FluentSpacing.s4),
              Text(
                description!,
                style: fluentText(
                  size: FluentFontSizes.bodyMd,
                  color: tokens.textMuted,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: FluentSpacing.s16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Fluent 2 折叠面板（基于 Flutter 3.50.1 纯 `widgets.dart` 的 [Expansible]）。
class FluentExpander extends StatefulWidget {
  const FluentExpander({
    super.key,
    required this.header,
    required this.child,
    this.initiallyExpanded = false,
    this.padding = const EdgeInsets.all(FluentSpacing.s12),
  });

  final Widget header;
  final Widget child;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry padding;

  @override
  State<FluentExpander> createState() => _FluentExpanderState();
}

class _FluentExpanderState extends State<FluentExpander> {
  late final ExpansibleController _controller = ExpansibleController();

  @override
  void initState() {
    super.initState();
    if (widget.initiallyExpanded) {
      _controller.expand();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgControl,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Expansible(
        controller: _controller,
        animationStyle: const AnimationStyle(
          curve: Curves.easeOutCubic,
          duration: Duration(milliseconds: 160),
          reverseDuration: Duration(milliseconds: 120),
        ),
        headerBuilder: (context, animation) => FluentInteraction(
          showBorder: false,
          borderRadius: FluentRadius.overlayBorder,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          onTap: _controller.toggle,
          child: Row(
            children: [
              Expanded(child: widget.header),
              RotationTransition(
                turns: Tween<double>(begin: 0, end: 0.5).animate(animation),
                child: Icon(
                  FluentAppIcons.chevronDown,
                  size: 14,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
        bodyBuilder: (context, animation) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FluentDivider(),
            Padding(padding: widget.padding, child: widget.child),
          ],
        ),
      ),
    );
  }
}

/// macOS HIG 风格分段选择控件（凹槽轨道 + 带微阴影的悬浮滑块）。
class FluentSegmentedControl<T> extends StatelessWidget {
  const FluentSegmentedControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.height = FluentControlHeight.md,
  });

  final List<({T value, String label, IconData? icon})> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return Container(
      height: height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.bgHover,
        borderRadius: FluentRadius.mdBorder,
        border: Border.all(color: tokens.borderSubtle, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            _SegmentedItem<T>(
              label: item.label,
              icon: item.icon,
              selected: item.value == selected,
              onTap: () => onChanged(item.value),
            ),
        ],
      ),
    );
  }
}

class _SegmentedItem<T> extends StatefulWidget {
  const _SegmentedItem({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SegmentedItem<T>> createState() => _SegmentedItemState<T>();
}

class _SegmentedItemState<T> extends State<_SegmentedItem<T>> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final selected = widget.selected;
    final fg = selected
        ? tokens.textPrimary
        : _hovered
        ? tokens.textPrimary
        : tokens.textSecondary;

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: FocusableActionDetector(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: widget.onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected
                    ? tokens.bgElevated
                    : (_hovered ? tokens.bgHover : _kTransparent),
                borderRadius: const BorderRadius.all(Radius.circular(5)),
                border: _focused
                    ? Border.all(color: tokens.accentPrimary, width: 1.2)
                    : (selected
                          ? Border.all(color: tokens.borderSubtle, width: 0.5)
                          : null),
                boxShadow: selected
                    ? tokens.shadowsOrNull([
                        BoxShadow(
                          color: tokens.controlShadow,
                          blurRadius: 2,
                          offset: const Offset(0, 1),
                        ),
                      ])
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 13, color: fg),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        widget.label,
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: fg,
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

/// 保证引用到的常量被静态检查认可（避免未使用警告）。
Color get fluentTransparentColor => _kTransparent;
Color get fluentWhiteColor => _kWhite;
