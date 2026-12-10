import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/theme/app_design_tokens.dart';
import 'package:clovecom/shared/design_system/widgets/app_dropdown.dart';
import 'package:material_ui/material_ui.dart';

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';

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
    final cs = Theme.of(context).colorScheme;
    final seg = widget.segment;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: widget.hasOverlap ? cs.error : cs.outlineVariant,
          width: widget.hasOverlap ? 1.5 : 1,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: widget.onToggleEnabled,
              child: Tooltip(
                message: seg.enabled ? '点击禁用' : '点击启用',
                child: Container(
                  width: 16,
                  decoration: BoxDecoration(
                    color: seg.enabled ? widget.color : cs.onSurfaceVariant,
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
                              ? Icons.keyboard_outlined
                              : Icons.insert_drive_file_outlined,
                          size: 16,
                          color: seg.enabled ? cs.primary : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _editingName
                              ? SizedBox(
                                  height: 28,
                                  child: TextField(
                                    controller: _nameCtrl,
                                    focusNode: _nameFocus,
                                    autofocus: true,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    onSubmitted: (_) {
                                      _nameFocus.unfocus();
                                    },
                                  ),
                                )
                              : Tooltip(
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: seg.enabled
                                                ? null
                                                : cs.onSurfaceVariant,
                                            decoration:
                                                widget.onEditName != null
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
                        SizedBox(
                          height: 20,
                          width: 20,
                          child: IconButton(
                            onPressed: widget.onRemove,
                            tooltip: '删除片段',
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            icon: Icon(
                              Icons.close,
                              size: 14,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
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
                    _addressAndAlignRow(context, cs),
                    if (widget.hasOverlap && widget.overlapName != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.warning_amber, size: 12, color: cs.error),
                          const SizedBox(width: 4),
                          Text(
                            '与 ${widget.overlapName} 重叠',
                            style: Theme.of(
                              context,
                            ).textTheme.labelSmall?.copyWith(color: cs.error),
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

  Widget _infoTag(
    BuildContext context,
    String label,
    String value, {
    VoidCallback? onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Text.rich(
        TextSpan(
          text: '$label: ',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          children: [
            TextSpan(
              text: value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontFamily: 'Consolas',
                fontFamilyFallback: const ['Menlo', 'Courier New', 'MiSans'],
                color: onTap != null ? cs.primary : null,
                decoration: onTap != null ? TextDecoration.underline : null,
                decorationStyle: TextDecorationStyle.dotted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addressAndAlignRow(BuildContext context, ColorScheme cs) {
    const controlHeight = 28.0;
    final tokens = context.tokens;
    final seg = widget.segment;
    final labelStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final hasPreset = _alignPresets.any((p) => p.$1 == seg.alignment);
    final items = <DropdownMenuItem<int>>[
      for (final p in _alignPresets)
        DropdownMenuItem<int>(value: p.$1, child: Text(p.$2)),
      if (!hasPreset)
        DropdownMenuItem<int>(value: seg.alignment, child: const Text('自定义')),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text('地址', style: labelStyle),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: controlHeight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _addrFocus.requestFocus,
              child: ListenableBuilder(
                listenable: _addrFocus,
                builder: (context, _) => InputDecorator(
                  expands: true,
                  isFocused: _addrFocus.hasFocus,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: tokens.bgInput,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: _addrCtrl,
                      focusNode: _addrFocus,
                      maxLines: 1,
                      style: traeworkMono(
                        size: TraeWorkFontSizes.bodyMd,
                        color: tokens.textPrimary,
                      ),
                      decoration: null,
                      cursorColor: tokens.accentPrimary,
                      onSubmitted: (_) => _addrFocus.unfocus(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text('对齐', style: labelStyle),
        const SizedBox(width: 6),
        SizedBox(
          width: 78,
          height: controlHeight,
          child: AppDropdownFormField<int>(
            value: seg.alignment,
            onChanged: widget.onAlignmentChanged == null
                ? null
                : (v) {
                    if (v != null) widget.onAlignmentChanged!(v);
                  },
            style: traeworkText(
              size: TraeWorkFontSizes.bodyMd,
              color: tokens.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: tokens.bgInput,
              contentPadding: const EdgeInsets.only(left: 8, right: 2),
              constraints: const BoxConstraints.tightFor(height: controlHeight),
            ),
            items: items,
          ),
        ),
      ],
    );
  }
}
