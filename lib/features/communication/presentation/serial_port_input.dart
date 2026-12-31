import 'package:flutter/widgets.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../application/serial/serial_port_catalog.dart';

/// 菜单直接监听目录快照，展开期间仍能响应设备插拔。
class SerialPortInput extends StatefulWidget {
  const SerialPortInput({
    super.key,
    required this.directory,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final SerialPortDirectory directory;
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  State<SerialPortInput> createState() => _SerialPortInputState();
}

class _SerialPortInputState extends State<SerialPortInput> {
  final _link = LayerLink();
  late final TextEditingController _controller;
  OverlayEntry? _menu;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant SerialPortInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
    if (!widget.enabled) _closeMenu();
  }

  void _closeMenu() {
    _menu?.remove();
    _menu?.dispose();
    _menu = null;
  }

  void _toggleMenu() {
    if (_menu != null) {
      _closeMenu();
      return;
    }
    final box = context.findRenderObject()! as RenderBox;
    final theme = FluentTheme.of(context);
    _menu = OverlayEntry(
      builder: (_) => FluentTheme(
        data: theme,
        child: Builder(
          builder: (overlayContext) {
            final tokens = overlayContext.fluentTokens;
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeMenu,
                  ),
                ),
                CompositedTransformFollower(
                  link: _link,
                  showWhenUnlinked: false,
                  offset: Offset(0, box.size.height + 4),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: box.size.width,
                      maxWidth: box.size.width > 460.0
                          ? box.size.width
                          : 460.0,
                      maxHeight: 320,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.bgElevated,
                        borderRadius: FluentRadius.overlayBorder,
                        border: Border.all(color: tokens.surfaceStrokeFlyout),
                        boxShadow: [
                          BoxShadow(
                            color: tokens.shadowColor,
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: FluentRadius.overlayBorder,
                        child: AnimatedBuilder(
                          animation: widget.directory,
                          builder: (context, _) {
                            final scan = widget.directory.snapshot;
                            return Padding(
                              padding: const EdgeInsets.all(4),
                              child: SingleChildScrollView(
                                primary: false,
                                child: IntrinsicWidth(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (widget.directory.warning != null)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          child: Text(
                                            widget.directory.warning!,
                                            style: fluentText(
                                              size: FluentFontSizes.bodyMd,
                                              color: tokens.statusError,
                                            ),
                                          ),
                                        ),
                                      if (scan.devices.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          child: Text(
                                            context.l10n.commSerialPortEmpty,
                                            style: fluentText(
                                              size: FluentFontSizes.bodyMd,
                                              color: tokens.textSecondary,
                                            ),
                                          ),
                                        ),
                                      for (final port in scan.devices)
                                        _portTile(port, tokens),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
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
    );
    Overlay.of(context).insert(_menu!);
  }

  Widget _portTile(PortDetailInfo port, FluentDesignTokens tokens) =>
      FluentListItem(
        selected: port.portName == widget.value,
        onTap: () {
          _closeMenu();
          _controller.text = port.portName;
          widget.onChanged(port.portName);
        },
        child: Text(
          port.displayText,
          style: fluentText(
            size: FluentFontSizes.bodyMd,
            color: tokens.textPrimary,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: _link,
    child: FluentTextBox(
      controller: _controller,
      enabled: widget.enabled,
      expand: true,
      placeholder: context.l10n.commSerialPortPlaceholder,
      padding: const EdgeInsets.only(left: 10, right: 2),
      onChanged: (value) => widget.onChanged(value.trim().toUpperCase()),
      suffix: FluentButton.icon(
        icon: FluentAppIcons.chevronDown,
        tooltip: context.l10n.commSerialPortSelectTooltip,
        size: FluentButtonSize.sm,
        onPressed: widget.enabled ? _toggleMenu : null,
      ),
    ),
  );

  @override
  void dispose() {
    _closeMenu();
    _controller.dispose();
    super.dispose();
  }
}
