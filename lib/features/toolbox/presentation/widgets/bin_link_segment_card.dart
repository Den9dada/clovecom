import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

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
    this.onToggleAddressLocked,
    this.onAlignmentChanged,
    this.onEditHexData,
    this.onToggleWriteMode,
    this.isDragging = false,
    this.dragAreaBuilder,
  });

  final BinLinkSegment segment;
  final int index;
  final Color color;
  final bool hasOverlap;
  final String? overlapName;
  final VoidCallback onToggleEnabled;
  final VoidCallback onRemove;
  final ValueChanged<String> onEditAddress;
  final VoidCallback? onToggleAddressLocked;
  final ValueChanged<int>? onAlignmentChanged;
  final String? Function(String hexText)? onEditHexData;
  final VoidCallback? onToggleWriteMode;
  final bool isDragging;

  /// 将非输入区域（文件名与元数据区）包装为可拖拽手势区的构建器。
  final Widget Function(
    BuildContext context,
    GlobalKey cardKey,
    Widget child,
  )?
  dragAreaBuilder;

  @override
  State<BinLinkSegmentCard> createState() => _BinLinkSegmentCardState();
}

class _BinLinkSegmentCardState extends State<BinLinkSegmentCard> {
  final _cardKey = GlobalKey();
  late TextEditingController _addrCtrl;
  late TextEditingController _alignCtrl;
  late TextEditingController _dataCtrl;
  final _addrFocus = FocusNode();
  final _alignFocus = FocusNode();
  final _dataFocus = FocusNode();
  String? _dataError;

  static const _alignPresets = <(int, String)>[
    (0, '无'),
    (16, '16 B'),
    (256, '256 B'),
    (512, '512 B'),
    (1024, '1 KB'),
    (2048, '2 KB'),
    (4096, '4 KB'),
    (8192, '8 KB'),
    (16384, '16 KB'),
    (32768, '32 KB'),
    (65536, '64 KB'),
    (131072, '128 KB'),
    (262144, '256 KB'),
  ];

  static String _formatAddress(int address) =>
      '0x${address.toRadixString(16).toUpperCase()}';

  static String _formatAlignment(int alignment) {
    if (alignment <= 0) return AppL10n.isZh ? '无' : 'None';
    if (alignment >= 1048576 && alignment % 1048576 == 0) {
      return '${alignment ~/ 1048576} MB';
    }
    if (alignment >= 1024 && alignment % 1024 == 0) {
      return '${alignment ~/ 1024} KB';
    }
    return '$alignment B';
  }

  /// 解析用户就地输入的对齐值：支持 `无`/`0`、`0x1000`、`512B`、`4K`/`4KB`、`1M`/`1MB` 或纯整数。
  static int? _parseAlignment(String raw) {
    final text = raw.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (text.isEmpty || text == '无' || text == 'NONE' || text == '0') return 0;
    if (text.startsWith('0X')) {
      final parsed = int.tryParse(text.substring(2), radix: 16);
      return parsed != null && parsed >= 0 ? parsed : null;
    }
    final match = RegExp(r'^(\d+)(KB|K|MB|M|B)?$').firstMatch(text);
    if (match == null) return null;
    final numVal = int.tryParse(match.group(1)!);
    if (numVal == null || numVal < 0) return null;
    return switch (match.group(2)) {
      'K' || 'KB' => numVal * 1024,
      'M' || 'MB' => numVal * 1048576,
      _ => numVal,
    };
  }

  @override
  void initState() {
    super.initState();
    _addrCtrl = TextEditingController(
      text: _formatAddress(widget.segment.address),
    );
    _alignCtrl = TextEditingController(
      text: _formatAlignment(widget.segment.alignment),
    );
    _dataCtrl = TextEditingController(
      text: widget.segment.isManual
          ? formatHexBytes(widget.segment.bytes)
          : '',
    );
    _addrFocus.addListener(_onAddrFocusLost);
    _alignFocus.addListener(_onAlignFocusLost);
    _dataFocus.addListener(_onDataFocusLost);
  }

  @override
  void didUpdateWidget(BinLinkSegmentCard old) {
    super.didUpdateWidget(old);
    if (!_addrFocus.hasFocus) {
      final formatted = _formatAddress(widget.segment.address);
      if (_addrCtrl.text != formatted) {
        _addrCtrl.text = formatted;
      }
    }
    if (!_alignFocus.hasFocus) {
      final formatted = _formatAlignment(widget.segment.alignment);
      if (_alignCtrl.text != formatted) {
        _alignCtrl.text = formatted;
      }
    }
    if (widget.segment.isManual &&
        !_dataFocus.hasFocus &&
        !identical(old.segment.bytes, widget.segment.bytes)) {
      final formatted = formatHexBytes(widget.segment.bytes);
      if (_dataCtrl.text != formatted) {
        _dataCtrl.text = formatted;
      }
      _dataError = null;
    }
  }

  @override
  void dispose() {
    _addrFocus.removeListener(_onAddrFocusLost);
    _alignFocus.removeListener(_onAlignFocusLost);
    _dataFocus.removeListener(_onDataFocusLost);
    _addrCtrl.dispose();
    _alignCtrl.dispose();
    _dataCtrl.dispose();
    _addrFocus.dispose();
    _alignFocus.dispose();
    _dataFocus.dispose();
    super.dispose();
  }

  void _onAddrFocusLost() {
    if (!_addrFocus.hasFocus) {
      _commitAddress();
    }
  }

  void _onAlignFocusLost() {
    if (!_alignFocus.hasFocus) {
      _commitAlignment();
    }
  }

  void _onDataFocusLost() {
    if (!_dataFocus.hasFocus && widget.segment.isManual) {
      final err = widget.onEditHexData?.call(_dataCtrl.text);
      if (err == null) {
        final normalized = formatHexBytes(widget.segment.bytes);
        if (_dataCtrl.text != normalized) {
          _dataCtrl.text = normalized;
        }
      }
      if (mounted && err != _dataError) {
        setState(() => _dataError = err);
      }
    }
  }

  void _onDataChanged(String text) {
    final err = widget.onEditHexData?.call(text);
    // 输入过程中若正在输入半字节等未完成状态，不立即弹出红字；合法时立即清除错误并实时刷新预览。
    if (err == null && _dataError != null) {
      setState(() => _dataError = null);
    }
  }

  void _commitAddress() {
    if (widget.segment.addressLocked) {
      _addrCtrl.text = _formatAddress(widget.segment.address);
      return;
    }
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

  void _commitAlignment() {
    final parsed = _parseAlignment(_alignCtrl.text);
    if (parsed == null) {
      _alignCtrl.text = _formatAlignment(widget.segment.alignment);
      return;
    }
    _alignCtrl.text = _formatAlignment(parsed);
    if (parsed != widget.segment.alignment) {
      widget.onAlignmentChanged?.call(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final seg = widget.segment;

    final metaAndOverlap = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 底部行：大小 + CRC + 对齐填充数
        Wrap(
          spacing: 12,
          runSpacing: 2,
          children: [
            _infoTag(context, context.l10n.binLinkTagSize, seg.sizeFormatted),
            _infoTag(context, 'CRC', seg.crcHex),
            if (seg.alignedEndAddress > seg.endAddress)
              _infoTag(
                context,
                context.l10n.binLinkTagFill,
                _formatAlignment(seg.alignedEndAddress - seg.endAddress),
              ),
          ],
        ),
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
              Expanded(
                child: Text(
                  context.l10n.binLinkOverlapWith(widget.overlapName!),
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyXs,
                    color: tokens.statusError,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );

    Widget wrapDragZone(Widget child) => widget.dragAreaBuilder != null
        ? widget.dragAreaBuilder!(
            context,
            _cardKey,
            MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: ColoredBox(
                color: const Color(0x00000000),
                child: child,
              ),
            ),
          )
        : child;

    final Widget lowerBody;
    if (seg.isManual) {
      // 数据段卡片：中下部为 HEX 数据输入框（不可触发拖拽），底部左侧为拖拽元数据条、右侧为插入/覆盖二值切换键。
      lowerBody = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 6, 0),
            child: FluentTextBox(
              controller: _dataCtrl,
              focusNode: _dataFocus,
              mono: true,
              fontSize: FluentFontSizes.bodySm,
              minLines: 2,
              maxLines: 3,
              expand: true,
              inputFormatters: const [_HexDataInputFormatter()],
              placeholder: context.l10n.binLinkHexInputPlaceholder,
              errorText: _dataError,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              onChanged: _onDataChanged,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: wrapDragZone(
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 5, 4, 6),
                    child: metaAndOverlap,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 6, 6),
                child: _writeModeToggle(context, tokens),
              ),
            ],
          ),
        ],
      );
    } else {
      // 文件片段卡片：中底部文件名与元数据区整体作为拖拽排序区。
      lowerBody = wrapDragZone(
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    FluentAppIcons.file,
                    size: 14,
                    color: seg.enabled
                        ? tokens.accentPrimary
                        : tokens.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FluentTooltip(
                      message: seg.name,
                      child: Text(
                        seg.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentText(
                          size: FluentFontSizes.bodyMd,
                          weight: FontWeight.w500,
                          color: seg.enabled
                              ? tokens.textPrimary
                              : tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              metaAndOverlap,
            ],
          ),
        ),
      );
    }

    return Opacity(
      opacity: widget.isDragging ? 0.22 : 1.0,
      child: Container(
        key: _cardKey,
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
                  message: seg.enabled
                      ? context.l10n.binLinkToggleDisable
                      : context.l10n.binLinkToggleEnable,
                  child: Container(
                    width: 14,
                    decoration: BoxDecoration(
                      color: seg.enabled ? widget.color : tokens.textSecondary,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(FluentRadius.overlay - 1),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部行：地址 + 对齐（可就地输入/下拉）+ 删除（不触发卡片拖拽）
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 6, 0),
                      child: _topControlsRow(context, tokens),
                    ),
                    // 中底部内容区
                    lowerBody,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topControlsRow(BuildContext context, FluentDesignTokens tokens) {
    final l10n = context.l10n;
    const controlHeight = 26.0;
    final seg = widget.segment;
    final labelStyle = fluentText(
      size: FluentFontSizes.bodySm,
      color: tokens.textSecondary,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(l10n.binLinkAddressLabel, style: labelStyle),
        const SizedBox(width: 5),
        Expanded(
          child: FluentTextBox(
            controller: _addrCtrl,
            focusNode: _addrFocus,
            readOnly: seg.addressLocked,
            height: controlHeight,
            mono: true,
            fontSize: FluentFontSizes.bodySm,
            padding: const EdgeInsets.fromLTRB(7, 0, 2, 0),
            onSubmitted: (_) => _addrFocus.unfocus(),
            suffix: FluentTooltip(
              message: seg.addressLocked
                  ? l10n.binLinkAddressLockedTooltip
                  : l10n.binLinkAddressUnlockTooltip,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggleAddressLocked == null
                    ? null
                    : () {
                        if (_addrFocus.hasFocus) {
                          _addrFocus.unfocus();
                        }
                        widget.onToggleAddressLocked?.call();
                      },
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    width: 20,
                    height: controlHeight - 4,
                    decoration: seg.addressLocked
                        ? BoxDecoration(
                            color: tokens.accentPrimary.withValues(alpha: 0.14),
                            borderRadius: FluentRadius.smBorder,
                          )
                        : null,
                    alignment: Alignment.center,
                    child: Icon(
                      seg.addressLocked
                          ? FluentAppIcons.lock
                          : FluentAppIcons.unlock,
                      size: 12,
                      color: seg.addressLocked
                          ? tokens.accentPrimary
                          : tokens.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(l10n.binLinkAlignLabel, style: labelStyle),
        const SizedBox(width: 5),
        SizedBox(
          width: 88,
          child: FluentTextBox(
            controller: _alignCtrl,
            focusNode: _alignFocus,
            enabled: widget.onAlignmentChanged != null && !seg.isOverwrite,
            height: controlHeight,
            mono: true,
            fontSize: FluentFontSizes.bodySm,
            placeholder: seg.isOverwrite
                ? l10n.binLinkAlignDisabledPlaceholder
                : l10n.binLinkAlignPlaceholder,
            padding: const EdgeInsets.fromLTRB(7, 0, 2, 0),
            onSubmitted: (_) => _alignFocus.unfocus(),
            suffix: FluentMenuButton<int>(
              tooltip: seg.isOverwrite
                  ? l10n.binLinkAlignOverwriteTooltip
                  : l10n.binLinkAlignSelectTooltip,
              enabled: widget.onAlignmentChanged != null && !seg.isOverwrite,
              alignEnd: true,
              minWidth: 108,
              entriesBuilder: () => [
                for (final (value, label) in _alignPresets)
                  FluentMenuItem<int>(
                    value: value,
                    label: value == 0 ? l10n.binLinkAlignNone : label,
                    selected: seg.alignment == value,
                  ),
              ],
              onSelected: (value) {
                _alignCtrl.text = _formatAlignment(value);
                widget.onAlignmentChanged?.call(value);
              },
              child: SizedBox(
                width: 20,
                height: controlHeight - 4,
                child: Icon(
                  FluentAppIcons.chevronDown,
                  size: 12,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        FluentButton.icon(
          onPressed: widget.onRemove,
          tooltip: l10n.binLinkDeleteSegmentTooltip,
          size: FluentButtonSize.sm,
          icon: FluentAppIcons.close,
        ),
      ],
    );
  }

  Widget _writeModeToggle(BuildContext context, FluentDesignTokens tokens) {
    final l10n = context.l10n;
    final isOverwrite = widget.segment.isOverwrite;
    return FluentTooltip(
      message: isOverwrite
          ? l10n.binLinkModeOverwriteTooltip
          : l10n.binLinkModeInsertTooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleWriteMode,
        child: MouseRegion(
          cursor: widget.onToggleWriteMode != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: Container(
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isOverwrite
                  ? tokens.accentPrimary.withValues(alpha: 0.14)
                  : tokens.bgInput,
              borderRadius: FluentRadius.smBorder,
              border: Border.all(
                color: isOverwrite
                    ? tokens.accentPrimary.withValues(alpha: 0.5)
                    : tokens.borderSubtle,
              ),
            ),
            child: Text(
              isOverwrite ? l10n.binLinkModeOverwrite : l10n.binLinkModeInsert,
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                weight: isOverwrite ? FontWeight.w600 : FontWeight.w500,
                color: isOverwrite
                    ? tokens.accentPrimary
                    : tokens.textSecondary,
              ),
            ),
          ),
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
          size: FluentFontSizes.bodySm,
          color: tokens.textSecondary,
        ),
        children: [
          TextSpan(
            text: value,
            style: fluentMono(
              size: FluentFontSizes.bodySm,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 数据段 HEX 输入格式化器：
/// - 连续键入 HEX 字符时自动大写并每 2 位插入空格；
/// - 单个半字节后按空格自动前补 `0`（如 `1 ` -> `01 `）；
/// - 粘贴 `0x01, 0x02` / `01-02` / `48656C6C6F` 等格式时自动规范化；
/// - 退格删除时不做干扰，保持光标顺滑。
class _HexDataInputFormatter extends TextInputFormatter {
  const _HexDataInputFormatter();

  static final _hexChar = RegExp(r'^[0-9a-fA-F]$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final newText = newValue.text;
    final oldText = oldValue.text;
    if (newText.isEmpty) return newValue;
    // 删除操作直接放行，避免退格被自动补空格卡住。
    if (newText.length < oldText.length) return newValue;

    final cursor = newValue.selection.baseOffset;
    final delta = newText.length - oldText.length;

    // 多字符粘贴：尝试按宽松 HEX 规则规范化。
    if (delta > 1) {
      try {
        final parsed = HexTextParser.parseBytesFlexible(newText);
        if (parsed.isEmpty) return newValue;
        final formatted = formatHexBytes(parsed);
        return TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      } on FormatException {
        return newValue;
      }
    }

    // 单字符键入：
    if (delta == 1 && cursor > 0 && cursor <= newText.length) {
      final inserted = newText[cursor - 1];
      if (inserted == ' ' || inserted == '\n') {
        // 单个半字节后敲空格：自动前补 0（如 `12 1 ` -> `12 01 `）。
        final before = newText.substring(0, cursor - 1);
        final after = newText.substring(cursor);
        final match = RegExp(r'(^|\s)([0-9a-fA-F])$').firstMatch(before);
        if (match != null) {
          final prefix = before.substring(0, before.length - 1);
          final digit = match.group(2)!.toUpperCase();
          final next = '${prefix}0$digit$inserted$after';
          return TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: cursor + 1),
          );
        }
        return newValue;
      }

      if (!_hexChar.hasMatch(inserted)) {
        return oldValue;
      }

      final upper = inserted.toUpperCase();
      final before = newText.substring(0, cursor - 1);
      final after = newText.substring(cursor);
      // 若光标前已有连续 2 位 HEX 字符，则在新字符前自动插入空格。
      if (RegExp(r'(^|\s)[0-9a-fA-F]{2}$').hasMatch(before)) {
        final next = '$before $upper$after';
        return TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: cursor + 1),
        );
      }
      if (upper != inserted) {
        final next = '$before$upper$after';
        return TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: cursor),
        );
      }
    }

    return newValue;
  }
}
