import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../application/communication_sessions.dart';

const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBlack = Color(0xFF000000);
const Color _kTransparent = Color(0x00000000);

/// 会话标签可选图标条目。
class SessionTagIconOption {
  const SessionTagIconOption(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;

  String localizedLabel(AppLocalizations l10n) => switch (key) {
    'square' => l10n.tagIconSquare,
    'circle' => l10n.tagIconCircle,
    'terminal' => l10n.tagIconTerminal,
    'usb' => l10n.tagIconSerial,
    'memory' => l10n.tagIconChip,
    'developer_board' => l10n.tagIconBoard,
    'router' => l10n.tagIconNetwork,
    'lan' => l10n.tagIconLan,
    'sensors' => l10n.tagIconSensor,
    'bolt' => l10n.tagIconPower,
    'bug_report' => l10n.tagIconDebug,
    'bookmark' => l10n.tagIconBookmark,
    _ => label,
  };
}

/// 面向通信调试场景的会话标签图标集合。
const sessionTagIconOptions = <SessionTagIconOption>[
  SessionTagIconOption('square', '方块', FluentAppIcons.squareFilled),
  SessionTagIconOption('circle', '圆点', FluentAppIcons.circleFilled),
  SessionTagIconOption('terminal', '终端', FluentAppIcons.terminal),
  SessionTagIconOption('usb', '串口', FluentAppIcons.usb),
  SessionTagIconOption('memory', '芯片', FluentAppIcons.memory),
  SessionTagIconOption('developer_board', '开发板', FluentAppIcons.navCh34x),
  SessionTagIconOption('router', '网络', FluentAppIcons.router),
  SessionTagIconOption('lan', '局域网', FluentAppIcons.lan),
  SessionTagIconOption('sensors', '传感器', FluentAppIcons.sensors),
  SessionTagIconOption('bolt', '电源', FluentAppIcons.bolt),
  SessionTagIconOption('bug_report', '调试', FluentAppIcons.bug),
  SessionTagIconOption('bookmark', '书签', FluentAppIcons.bookmark),
];

IconData sessionTagIconData(String key) {
  for (final option in sessionTagIconOptions) {
    if (option.key == key) return option.icon;
  }
  return FluentAppIcons.squareFilled;
}

/// 取色板预设颜色（复用 `CommunicationSessions.tagPresetColors` 单一真相源）。
const sessionTagPresetColors = CommunicationSessions.tagPresetColors;

String formatTagColorHex(int argb) =>
    '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// 会话标签配置控件：左侧图标选择按钮 + 右侧十六进制颜色输入与取色板入口。
class SessionTagField extends StatefulWidget {
  const SessionTagField({
    super.key,
    required this.initialColor,
    required this.initialIcon,
    required this.defaultIconKey,
    required this.onColorChanged,
    required this.onIconChanged,
  });

  final int initialColor;
  final String initialIcon;
  final String defaultIconKey;
  final ValueChanged<String> onColorChanged;
  final ValueChanged<String> onIconChanged;

  @override
  State<SessionTagField> createState() => _SessionTagFieldState();
}

class _SessionTagFieldState extends State<SessionTagField> {
  late final TextEditingController _colorController;
  late String _iconKey;

  @override
  void initState() {
    super.initState();
    _iconKey = widget.initialIcon;
    _colorController = TextEditingController(
      text: formatTagColorHex(widget.initialColor),
    );
  }

  @override
  void dispose() {
    _colorController.dispose();
    super.dispose();
  }

  int? _parseColor(String text) {
    final hex = text.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return 0xff000000 | int.parse(hex, radix: 16);
  }

  Color get _previewColor =>
      Color(_parseColor(_colorController.text) ?? widget.initialColor);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final previewColor = _previewColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.tagFieldLabel,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            weight: FontWeight.w500,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            FluentTooltip(
              message: l10n.tagPickIconTooltip,
              child: SizedBox(
                width: 34,
                height: 34,
                child: FluentInteraction(
                  key: const ValueKey('session-tag-icon-button'),
                  variant: FluentInteractionVariant.standard,
                  semanticsButton: true,
                  semanticsLabel: l10n.tagPickIconTooltip,
                  borderRadius: FluentRadius.mdBorder,
                  onTap: () async {
                    final picked = await showSessionTagIconPicker(
                      context,
                      selectedKey: _iconKey,
                      color: previewColor,
                    );
                    if (picked != null && mounted) {
                      setState(() => _iconKey = picked);
                      widget.onIconChanged(picked);
                    }
                  },
                  child: Center(
                    child: Icon(
                      sessionTagIconData(_iconKey),
                      size: _iconKey == widget.defaultIconKey ? 11 : 16,
                      color: previewColor,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FluentTextBox(
                key: const ValueKey('session-tag-color-input'),
                controller: _colorController,
                expand: true,
                height: 34,
                mono: true,
                placeholder: '#RRGGBB',
                prefix: FluentTooltip(
                  message: l10n.tagPickColorTooltip,
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: FluentInteraction(
                      key: const ValueKey('session-tag-color-picker-button'),
                      semanticsButton: true,
                      semanticsLabel: l10n.tagPickColorTooltip,
                      borderRadius: FluentRadius.smBorder,
                      onTap: () async {
                        final picked = await showSessionTagColorPicker(
                          context,
                          initialColor: previewColor,
                        );
                        if (picked != null && mounted) {
                          final nextHex = formatTagColorHex(picked);
                          _colorController.text = nextHex;
                          setState(() {});
                          widget.onColorChanged(nextHex);
                        }
                      },
                      child: Center(
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: previewColor,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: tokens.textPrimary.withValues(alpha: 0.25),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                onChanged: (value) {
                  setState(() {});
                  widget.onColorChanged(value);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 弹出图标选择面板，返回选中的图标键名。
Future<String?> showSessionTagIconPicker(
  BuildContext context, {
  required String selectedKey,
  required Color color,
}) {
  return showFluentDialog<String>(
    context: context,
    builder: (context) {
      final l10n = context.l10n;
      final tokens = context.fluentTokens;
      return FluentDialog(
        minWidth: 320,
        maxWidth: 320,
        insetPadding: const EdgeInsets.all(20),
        title: Row(
          children: [
            Expanded(child: Text(l10n.tagPickIconTooltip)),
            FluentButton.icon(
              icon: FluentAppIcons.close,
              tooltip: l10n.commonClose,
              size: FluentButtonSize.sm,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        content: SizedBox(
          key: const ValueKey('session-tag-icon-picker-dialog'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in sessionTagIconOptions)
                _IconOptionTile(
                  option: option,
                  selected: option.key == selectedKey,
                  color: color,
                  tokens: tokens,
                  onTap: () => Navigator.pop(context, option.key),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _IconOptionTile extends StatelessWidget {
  const _IconOptionTile({
    required this.option,
    required this.selected,
    required this.color,
    required this.tokens,
    required this.onTap,
  });

  final SessionTagIconOption option;
  final bool selected;
  final Color color;
  final FluentDesignTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = option.localizedLabel(l10n);
    final isSquare = option.key == 'square';
    return FluentTooltip(
      message: label,
      child: SizedBox(
        width: 42,
        height: 42,
        child: FluentInteraction(
          key: ValueKey('session-tag-icon-option-${option.key}'),
          selected: selected,
          variant: FluentInteractionVariant.standard,
          semanticsButton: true,
          semanticsLabel: label,
          borderRadius: FluentRadius.mdBorder,
          onTap: onTap,
          child: Center(
            child: Icon(option.icon, size: isSquare ? 12 : 18, color: color),
          ),
        ),
      ),
    );
  }
}

/// 弹出取色板（HSV 面板 + 预设色块），返回选中的 ARGB 整数。
Future<int?> showSessionTagColorPicker(
  BuildContext context, {
  required Color initialColor,
}) => showFluentDialog<int>(
  context: context,
  builder: (context) =>
      _SessionTagColorPickerDialog(initialColor: initialColor),
);

class _SessionTagColorPickerDialog extends StatefulWidget {
  const _SessionTagColorPickerDialog({required this.initialColor});

  final Color initialColor;

  @override
  State<_SessionTagColorPickerDialog> createState() =>
      _SessionTagColorPickerDialogState();
}

class _SessionTagColorPickerDialogState
    extends State<_SessionTagColorPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initialColor);

  Color get _current => _hsv.toColor();

  void _updateSaturationValue(Offset localPosition, Size size) {
    final s = (localPosition.dx / size.width).clamp(0.0, 1.0);
    final v = 1.0 - (localPosition.dy / size.height).clamp(0.0, 1.0);
    setState(() => _hsv = _hsv.withSaturation(s).withValue(v));
  }

  void _updateHue(double dx, double width) {
    final hue = (dx / width).clamp(0.0, 1.0) * 360.0;
    setState(() => _hsv = _hsv.withHue(hue));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final currentColor = _current;
    final currentArgb = currentColor.toARGB32();
    final hex = formatTagColorHex(currentArgb);

    return FluentDialog(
      minWidth: 300,
      maxWidth: 300,
      insetPadding: const EdgeInsets.all(20),
      title: Row(
        children: [
          Expanded(child: Text(l10n.tagPickColorTitle)),
          FluentButton.icon(
            icon: FluentAppIcons.close,
            tooltip: l10n.commonClose,
            size: FluentButtonSize.sm,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: Column(
        key: const ValueKey('session-tag-color-picker-dialog'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final boxSize = Size(constraints.maxWidth, 140);
              return GestureDetector(
                onPanDown: (d) =>
                    _updateSaturationValue(d.localPosition, boxSize),
                onPanUpdate: (d) =>
                    _updateSaturationValue(d.localPosition, boxSize),
                child: ClipRRect(
                  borderRadius: FluentRadius.mdBorder,
                  child: SizedBox(
                    width: boxSize.width,
                    height: boxSize.height,
                    child: CustomPaint(
                      painter: _SvPalettePainter(
                        hue: _hsv.hue,
                        saturation: _hsv.saturation,
                        value: _hsv.value,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                onPanDown: (d) => _updateHue(d.localPosition.dx, width),
                onPanUpdate: (d) => _updateHue(d.localPosition.dx, width),
                child: SizedBox(
                  height: 16,
                  width: width,
                  child: CustomPaint(painter: _HueBarPainter(hue: _hsv.hue)),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in sessionTagPresetColors)
                GestureDetector(
                  key: ValueKey(
                    'session-tag-preset-${formatTagColorHex(preset)}',
                  ),
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      setState(() => _hsv = HSVColor.fromColor(Color(preset))),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Color(preset),
                      borderRadius: FluentRadius.smBorder,
                      border: Border.all(
                        color: currentArgb == preset
                            ? tokens.textPrimary
                            : tokens.textPrimary.withValues(alpha: 0.2),
                        width: currentArgb == preset ? 2 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: currentColor,
                  borderRadius: FluentRadius.smBorder,
                  border: Border.all(
                    color: tokens.textPrimary.withValues(alpha: 0.2),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hex,
                  style: fluentMono(
                    size: FluentFontSizes.bodyMd,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        FluentButton(
          label: l10n.commonCancel,
          onPressed: () => Navigator.pop(context),
        ),
        FluentButton(
          label: l10n.commonOk,
          variant: FluentButtonVariant.accent,
          onPressed: () => Navigator.pop(context, currentArgb),
        ),
      ],
    );
  }
}

class _SvPalettePainter extends CustomPainter {
  const _SvPalettePainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  final double hue;
  final double saturation;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final hueColor = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [_kWhite, hueColor])
            .createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kTransparent, _kBlack],
        ).createShader(rect),
    );
    final thumb = Offset(saturation * size.width, (1 - value) * size.height);
    canvas.drawCircle(
      thumb,
      6,
      Paint()
        ..color = _kWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      thumb,
      4.5,
      Paint()
        ..color = _kBlack.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SvPalettePainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.saturation != saturation ||
      oldDelegate.value != value;
}

class _HueBarPainter extends CustomPainter {
  const _HueBarPainter({required this.hue});

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xffff0000),
            Color(0xffffff00),
            Color(0xff00ff00),
            Color(0xff00ffff),
            Color(0xff0000ff),
            Color(0xffff00ff),
            Color(0xffff0000),
          ],
        ).createShader(rect),
    );
    final x = (hue / 360.0).clamp(0.0, 1.0) * size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x.clamp(4, size.width - 4), size.height / 2),
          width: 6,
          height: size.height,
        ),
        const Radius.circular(3),
      ),
      Paint()
        ..color = _kWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _HueBarPainter oldDelegate) =>
      oldDelegate.hue != hue;
}
