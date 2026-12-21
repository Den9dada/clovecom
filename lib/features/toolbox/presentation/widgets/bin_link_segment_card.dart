import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';

class BinLinkSegmentCard extends StatefulWidget {
  const BinLinkSegmentCard({
    super.key,
    required this.segment,
    required this.index,
    required this.color,
    required this.hasOverlap,
    this.overlapName,
    required this.onToggleEnabled,
    required this.onRemove,
    required this.onEditAddress,
    this.onEditName,
    this.onAlignmentChanged,
  });

  final BinLinkSegment segment;
  final int index;
  final Color color;
  final bool hasOverlap;
  final String? overlapName;
  final VoidCallback onToggleEnabled;
  final VoidCallback onRemove;
  final ValueChanged<String> onEditAddress;
  final ValueChanged<String>? onEditName;
  final ValueChanged<int>? onAlignmentChanged;

  @override
  State<BinLinkSegmentCard> createState() => _BinLinkSegmentCardState();
}

class _BinLinkSegmentCardState extends State<BinLinkSegmentCard> {
  var _editingName = false;
  late TextEditingController _nameCtrl;
  late TextEditingController _addrCtrl;
  final _nameFocus = FocusNode();
  final _addrFocus = FocusNode();

  static const _alignPresets = [
    (0, '无'),
    (1024, '1 KB'),
    (4096, '4 KB'),
    (65536, '64 KB'),
  ];

  static String _formatAddress(int address) =>
      '0x${address.toRadixString(16).toUpperCase()}';

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.segment.name);
    _addrCtrl = TextEditingController(
      text: _formatAddress(widget.segment.address),
    );
    _nameFocus.addListener(_onNameFocusLost);
    _addrFocus.addListener(_onAddrFocusLost);
  }

  @override
  void didUpdateWidget(BinLinkSegmentCard old) {
    super.didUpdateWidget(old);
    if (!_editingName && widget.segment.name != old.segment.name) {
      _nameCtrl.text = widget.segment.name;
    }
    if (!_addrFocus.hasFocus) {
      final formatted = _formatAddress(widget.segment.address);
      if (_addrCtrl.text != formatted) {
        _addrCtrl.text = formatted;
      }
    }
  }

  @override
  void dispose() {
    _nameFocus.removeListener(_onNameFocusLost);
    _addrFocus.removeListener(_onAddrFocusLost);
    _nameCtrl.dispose();
    _addrCtrl.dispose();
    _nameFocus.dispose();
    _addrFocus.dispose();
    super.dispose();
  }

  void _onNameFocusLost() {
    if (!_nameFocus.hasFocus && _editingName) {
      _commitName();
    }
  }

  void _onAddrFocusLost() {
    if (!_addrFocus.hasFocus) {
      _commitAddress();
    }
  }

  void _commitName() {
    final name = _nameCtrl.text.trim();
    if (name.isNotEmpty && name != widget.segment.name) {
      widget.onEditName?.call(name);
    } else {
      _nameCtrl.text = widget.segment.name;
    }
    setState(() => _editingName = false);
  }

  void _commitAddress() {
    final text = _addrCtrl.text.trim();
    final current = _formatAddress(widget.segment.address);
    if (text.isEmpty) {
      _addrCtrl.text = current;
      return;
    }
    if (text.toUpperCase() != current) {
      widget.onEditAddress(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final seg = widget.segment;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: tokens.bgControl,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(
          color: widget.hasOverlap ? tokens.statusError : tokens.borderSubtle,
          width: widget.hasOverlap ? 1.5 : 1,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: widget.onToggleEnabled,
              child: FluentTooltip(
                message: seg.enabled ? '点击禁用' : '点击启用',
                child: Container(
                  width: 16,
                  decoration: BoxDecoration(
                    color: seg.enabled ? widget.color : tokens.textSecondary,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(7),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          seg.isManual
                              ? FluentAppIcons.keyboard
                              : FluentAppIcons.file,
                          size: 16,
                          color: seg.enabled
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _editingName
                              ? FluentTextBox(
                                  controller: _nameCtrl,
                                  focusNode: _nameFocus,
                                  autofocus: true,
                                  height: 28,
                                  fontSize: FluentFontSizes.bodyMd,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  onSubmitted: (_) => _nameFocus.unfocus(),
                                )
                              : FluentTooltip(
                                  message: seg.name,
                                  child: GestureDetector(
                                    onTap: widget.onEditName != null
                                        ? () => setState(
                                            () => _editingName = true,
                                          )
                                        : null,
                                    child: Text(
                                      seg.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: fluentText(
                                        size: FluentFontSizes.bodyMd,
                                        color: seg.enabled
                                            ? tokens.textPrimary
                                            : tokens.textSecondary,
                                      ).copyWith(
                                        decoration: widget.onEditName != null
                                            ? TextDecoration.underline
                                            : null,
                                        decorationStyle:
                                            TextDecorationStyle.dotted,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(width: 4),
                        FluentButton.icon(
                          onPressed: widget.onRemove,
                          tooltip: '删除片段',
                          size: FluentButtonSize.sm,
                          icon: FluentAppIcons.close,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      children: [
                        _infoTag(context, '大小', seg.sizeFormatted),
                        _infoTag(context, 'CRC', seg.crcHex),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _addressAndAlignRow(context, tokens),
                    if (widget.hasOverlap && widget.overlapName != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            FluentAppIcons.warning,
                            size: 12,
                            color: tokens.statusError,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '与 ${widget.overlapName} 重叠',
                            style: fluentText(
                              size: FluentFontSizes.bodyXs,
                              color: tokens.statusError,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTag(BuildContext context, String label, String value) {
    final tokens = context.fluentTokens;
    return Text.rich(
      TextSpan(
        text: '$label: ',
        style: fluentText(
          size: FluentFontSizes.bodyMd,
          color: tokens.textSecondary,
        ),
        children: [
          TextSpan(
            text: value,
            style: fluentMono(
              size: FluentFontSizes.bodyMd,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _addressAndAlignRow(BuildContext context, FluentDesignTokens tokens) {
    const controlHeight = 28.0;
    final seg = widget.segment;
    final labelStyle = fluentText(
      size: FluentFontSizes.bodySm,
      color: tokens.textSecondary,
    );
    final hasPreset = _alignPresets.any((p) => p.$1 == seg.alignment);
    final items = <FluentComboItem<int>>[
      for (final p in _alignPresets)
        FluentComboItem<int>(value: p.$1, label: p.$2),
      if (!hasPreset)
        FluentComboItem<int>(value: seg.alignment, label: '自定义'),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text('地址', style: labelStyle),
        const SizedBox(width: 6),
        Expanded(
          child: FluentTextBox(
            controller: _addrCtrl,
            focusNode: _addrFocus,
            height: controlHeight,
            mono: true,
            fontSize: FluentFontSizes.bodyMd,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            onSubmitted: (_) => _addrFocus.unfocus(),
          ),
        ),
        const SizedBox(width: 8),
        Text('对齐', style: labelStyle),
        const SizedBox(width: 6),
        SizedBox(
          width: 78,
          child: FluentComboBox<int>(
            value: seg.alignment,
            height: controlHeight,
            expand: true,
            enabled: widget.onAlignmentChanged != null,
            onChanged: widget.onAlignmentChanged,
            items: items,
          ),
        ),
      ],
    );
  }
}
