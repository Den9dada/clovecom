import 'package:clovecom_core/shared/binary/bin_fill_pattern.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/hxe_viewmodel.dart';
import 'hex_ascii_viewer.dart';

/// 将字节列表格式化为空格分隔的大写十六进制文本（如 `0A FF 10`）。
String formatBinHexBytes(List<int> bytes, [int start = 0, int? end]) =>
    HxeViewModel.formatHexBytes(bytes, start, end);

/// 解析剪贴板文本为字节序列：优先按十六进制解析，格式不符时回退为 UTF-8 字节。
List<int> parseBinClipboardBytes(String text) =>
    HxeViewModel.parseClipboardBytes(text);

/// 将字节偏移格式化为与地址列一致的大写十六进制字符串（至少 8 位）。
String formatBinOffset(int offset) => HxeViewModel.formatOffset(offset);

/// 在指定全局坐标弹出 HxE 数据区右键菜单。
Future<HexViewerAction?> showBinEditorContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required bool canUndo,
  required bool hasSelection,
  required bool hasFile,
  required bool hasBytes,
  bool hasBatch = false,
}) {
  final tokens = context.fluentTokens;

  Widget shortcutTrailing(String text, bool enabled) => Text(
    text,
    style: fluentText(
      size: FluentFontSizes.bodySm,
      color: enabled ? tokens.textSecondary : tokens.textDisabled,
    ),
  );

  FluentMenuItem<HexViewerAction> item({
    required HexViewerAction value,
    required String label,
    String? shortcut,
    IconData? icon,
    required bool enabled,
  }) {
    return FluentMenuItem<HexViewerAction>(
      value: value,
      label: label,
      icon: icon,
      enabled: enabled,
      trailing: shortcut != null ? shortcutTrailing(shortcut, enabled) : null,
    );
  }

  return showFluentContextMenu<HexViewerAction>(
    context: context,
    globalPosition: globalPosition,
    minWidth: 230,
    maxWidth: 320,
    maxHeight: 520,
    entries: <FluentMenuEntry<HexViewerAction>>[
      item(
        value: HexViewerAction.undo,
        label: context.l10n.binMenuUndo,
        shortcut: 'Ctrl+Z',
        icon: FluentAppIcons.undo,
        enabled: canUndo,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.cut,
        label: context.l10n.binMenuCut,
        shortcut: 'Ctrl+X',
        icon: FluentAppIcons.cut,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.copy,
        label: context.l10n.binMenuCopy,
        shortcut: 'Ctrl+C',
        icon: FluentAppIcons.copy,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.insertPaste,
        label: context.l10n.binMenuPasteInsert,
        shortcut: 'Ctrl+V',
        icon: FluentAppIcons.paste,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.overwritePaste,
        label: context.l10n.binMenuPasteOverwrite,
        shortcut: 'Ctrl+B',
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.delete,
        label: context.l10n.binMenuDelete,
        shortcut: 'Del',
        icon: FluentAppIcons.close,
        enabled: hasSelection,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.fillSelection,
        label: context.l10n.binMenuFillSelection,
        enabled: hasSelection,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.selectRange,
        label: context.l10n.binMenuSelectRange,
        shortcut: 'Ctrl+E',
        enabled: hasBytes,
      ),
      item(
        value: HexViewerAction.selectAll,
        label: context.l10n.binMenuSelectAll,
        shortcut: 'Ctrl+A',
        enabled: hasBytes,
      ),
      item(
        value: HexViewerAction.copyOffset,
        label: context.l10n.binMenuCopyOffset,
        shortcut: 'Alt+Ins',
        enabled: hasBytes,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.exportBin,
        label: context.l10n.binMenuExportBin,
        icon: FluentAppIcons.documentDownload,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportHex,
        label: context.l10n.binMenuExportHex,
        icon: FluentAppIcons.code,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportBatchBin,
        label: context.l10n.binMenuBatchExportBin,
        icon: FluentAppIcons.folderUpload,
        enabled: hasBatch,
      ),
      item(
        value: HexViewerAction.exportBatchHex,
        label: context.l10n.binMenuBatchExportHex,
        icon: FluentAppIcons.folderUpload,
        enabled: hasBatch,
      ),
    ],
  );
}

/// 打开「填充选区」对话框，返回各轮覆写配置；取消时返回 `null`。
Future<List<BinFillPass>?> showFillSelectionDialog(
  BuildContext context, {
  required int selectionLength,
}) {
  return showFluentDialog<List<BinFillPass>>(
    context: context,
    builder: (_) => _FillSelectionDialog(selectionLength: selectionLength),
  );
}

class _FillSelectionDialog extends StatefulWidget {
  const _FillSelectionDialog({required this.selectionLength});

  final int selectionLength;

  @override
  State<_FillSelectionDialog> createState() => _FillSelectionDialogState();
}

class _FillSelectionDialogState extends State<_FillSelectionDialog> {
  final List<BinFillPass> _passes = <BinFillPass>[
    const BinFillPass.random(minByte: 0, maxByte: 255),
  ];
  int _selectedIndex = 0;

  late final TextEditingController _hexController;
  late final TextEditingController _minController;
  late final TextEditingController _maxController;
  String? _errorMessage;

  BinFillPass get _currentPass => _passes[_selectedIndex];

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController();
    _minController = TextEditingController();
    _maxController = TextEditingController();
    _syncControllersFromCurrent();
  }

  @override
  void dispose() {
    _hexController.dispose();
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  void _syncControllersFromCurrent() {
    final pass = _currentPass;
    _hexController.text = pass.hexPattern;
    _minController.text = pass.minByte.toString();
    _maxController.text = pass.maxByte.toString();
  }

  void _updateCurrentPass(BinFillPass updated) {
    _passes[_selectedIndex] = updated;
    _errorMessage = null;
  }

  void _selectPass(int index) {
    if (index < 0 || index >= _passes.length) return;
    setState(() {
      _selectedIndex = index;
      _errorMessage = null;
      _syncControllersFromCurrent();
    });
  }

  void _addPass() {
    setState(() {
      _passes.add(const BinFillPass.hex('00'));
      _selectedIndex = _passes.length - 1;
      _errorMessage = null;
      _syncControllersFromCurrent();
    });
  }

  void _removeSelectedPass() {
    if (_passes.length <= 1) return;
    setState(() {
      _passes.removeAt(_selectedIndex);
      if (_selectedIndex >= _passes.length) {
        _selectedIndex = _passes.length - 1;
      }
      _errorMessage = null;
      _syncControllersFromCurrent();
    });
  }

  void _applyPreset(List<BinFillPass> preset) {
    setState(() {
      _passes
        ..clear()
        ..addAll(preset);
      _selectedIndex = 0;
      _errorMessage = null;
      _syncControllersFromCurrent();
    });
  }

  void _onConfirm() {
    if (_currentPass.kind == BinFillPassKind.randomBytes) {
      final minVal = int.tryParse(_minController.text.trim());
      final maxVal = int.tryParse(_maxController.text.trim());
      if (minVal == null || maxVal == null) {
        setState(() {
          _errorMessage = context.l10n.binFillErrRandomRange(
            _selectedIndex + 1,
          );
        });
        return;
      }
      _passes[_selectedIndex] = _currentPass.copyWith(
        minByte: minVal,
        maxByte: maxVal,
      );
    }

    try {
      BinFillPattern.generate(length: 1, passes: _passes);
    } on FormatException catch (e) {
      setState(() => _errorMessage = e.message);
      return;
    }

    Navigator.of(context).pop(List<BinFillPass>.unmodifiable(_passes));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final current = _currentPass;

    return FluentDialog(
      maxWidth: 520,
      minWidth: 460,
      error: _errorMessage,
      title: Row(
        children: [
          Expanded(child: Text(l10n.binFillDialogTitle(widget.selectionLength))),
          FluentButton.icon(
            icon: FluentAppIcons.close,
            size: FluentButtonSize.sm,
            tooltip: l10n.commonClose,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧：次数列表与添加/删除
              SizedBox(
                width: 170,
                child: _DialogGroupBox(
                  title: l10n.binFillPassesTitle,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 112,
                        decoration: BoxDecoration(
                          color: tokens.bgCanvas,
                          border: Border.all(color: tokens.borderSubtle),
                          borderRadius: FluentRadius.controlBorder,
                        ),
                        child: ListView.builder(
                          itemCount: _passes.length,
                          itemBuilder: (context, index) {
                            final selected = index == _selectedIndex;
                            return FluentListItem(
                              selected: selected,
                              height: 28,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              margin: EdgeInsets.zero,
                              onTap: () => _selectPass(index),
                              child: Text(
                                l10n.binFillPassLabel(index + 1),
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  color: selected
                                      ? tokens.accentPrimary
                                      : tokens.textPrimary,
                                  weight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FluentButton(
                              label: l10n.binFillAdd,
                              size: FluentButtonSize.sm,
                              expand: true,
                              onPressed: _addPass,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FluentButton(
                              label: l10n.commonDelete,
                              size: FluentButtonSize.sm,
                              expand: true,
                              onPressed: _passes.length > 1
                                  ? _removeSelectedPass
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // 右侧：覆写内容
              Expanded(
                child: _DialogGroupBox(
                  title: l10n.binFillOverwriteContent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FluentRadioChoice(
                        selected: current.kind == BinFillPassKind.hexPattern,
                        label: l10n.binFillHexLabel,
                        onTap: () => setState(() {
                          _updateCurrentPass(
                            current.copyWith(
                              kind: BinFillPassKind.hexPattern,
                              hexPattern: current.hexPattern.isEmpty
                                  ? '00'
                                  : current.hexPattern,
                            ),
                          );
                          _hexController.text = _currentPass.hexPattern;
                        }),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 22),
                        child: FluentTextBox(
                          key: const ValueKey('fill_hex_input'),
                          controller: _hexController,
                          enabled: current.kind == BinFillPassKind.hexPattern,
                          mono: true,
                          height: 30,
                          fontSize: FluentFontSizes.bodyCompact,
                          placeholder: l10n.binFillHexPlaceholder,
                          onChanged: (value) {
                            _updateCurrentPass(
                              current.copyWith(hexPattern: value),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      FluentRadioChoice(
                        selected: current.kind == BinFillPassKind.randomBytes,
                        label: l10n.binFillRandomLabel,
                        onTap: () => setState(() {
                          _updateCurrentPass(
                            current.copyWith(
                              kind: BinFillPassKind.randomBytes,
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 22),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 6,
                          children: [
                            Text(
                              l10n.binFillRangeDecimal,
                              style: fluentText(
                                size: FluentFontSizes.bodySm,
                                color: tokens.textSecondary,
                              ),
                            ),
                            SizedBox(
                              width: 56,
                              child: FluentTextBox(
                                key: const ValueKey('fill_min_input'),
                                controller: _minController,
                                enabled:
                                    current.kind == BinFillPassKind.randomBytes,
                                mono: true,
                                height: 28,
                                textAlign: TextAlign.right,
                                fontSize: FluentFontSizes.bodyCompact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                onChanged: (value) {
                                  final parsed = int.tryParse(value.trim());
                                  if (parsed != null) {
                                    _updateCurrentPass(
                                      current.copyWith(minByte: parsed),
                                    );
                                  }
                                },
                              ),
                            ),
                            Text(
                              '-',
                              style: fluentText(color: tokens.textPrimary),
                            ),
                            SizedBox(
                              width: 56,
                              child: FluentTextBox(
                                key: const ValueKey('fill_max_input'),
                                controller: _maxController,
                                enabled:
                                    current.kind == BinFillPassKind.randomBytes,
                                mono: true,
                                height: 28,
                                textAlign: TextAlign.right,
                                fontSize: FluentFontSizes.bodyCompact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                onChanged: (value) {
                                  final parsed = int.tryParse(value.trim());
                                  if (parsed != null) {
                                    _updateCurrentPass(
                                      current.copyWith(maxByte: parsed),
                                    );
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _DialogGroupBox(
            title: l10n.binFillPresetsTitle,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FluentButton(
                  label: l10n.binFillPresetZero,
                  onPressed: () => _applyPreset(BinFillPattern.zeroPreset()),
                ),
                const SizedBox(width: 12),
                FluentButton(
                  label: l10n.binFillPresetDod,
                  onPressed: () => _applyPreset(BinFillPattern.dodPreset()),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FluentButton(
          label: l10n.commonCancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        FluentButton(
          label: l10n.commonOk,
          variant: FluentButtonVariant.accent,
          onPressed: _onConfirm,
        ),
      ],
    );
  }
}

/// 选择范围进制。
enum _RangeRadix { hex, dec, oct }

/// 选择范围终点模式。
enum _RangeBoundMode { endOffset, length }

/// 打开「选择范围」对话框，返回合法闭区间 `[start, end]`；取消时返回 `null`。
Future<HexByteRange?> showSelectRangeDialog(
  BuildContext context, {
  required int totalBytes,
  required int initialStart,
  required int initialEnd,
}) {
  return showFluentDialog<HexByteRange>(
    context: context,
    builder: (_) => _SelectRangeDialog(
      totalBytes: totalBytes,
      initialStart: initialStart,
      initialEnd: initialEnd,
    ),
  );
}

class _SelectRangeDialog extends StatefulWidget {
  const _SelectRangeDialog({
    required this.totalBytes,
    required this.initialStart,
    required this.initialEnd,
  });

  final int totalBytes;
  final int initialStart;
  final int initialEnd;

  @override
  State<_SelectRangeDialog> createState() => _SelectRangeDialogState();
}

class _SelectRangeDialogState extends State<_SelectRangeDialog> {
  _RangeRadix _radix = _RangeRadix.hex;
  _RangeBoundMode _mode = _RangeBoundMode.length;

  late final TextEditingController _startController;
  late final TextEditingController _endController;
  late final TextEditingController _lengthController;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final maxOffset = widget.totalBytes > 0 ? widget.totalBytes - 1 : 0;
    final start = widget.initialStart.clamp(0, maxOffset);
    final end = widget.initialEnd.clamp(start, maxOffset);
    final length = end - start + 1;
    _startController = TextEditingController(text: _format(start, _radix));
    _endController = TextEditingController(text: _format(end, _radix));
    _lengthController = TextEditingController(text: _format(length, _radix));
  }

  @override
  void dispose() {
    _startController.dispose();
    _endController.dispose();
    _lengthController.dispose();
    super.dispose();
  }

  int _radixValue(_RangeRadix r) => switch (r) {
    _RangeRadix.hex => 16,
    _RangeRadix.dec => 10,
    _RangeRadix.oct => 8,
  };

  String _format(int value, _RangeRadix r) =>
      value.toRadixString(_radixValue(r)).toUpperCase();

  int? _parse(String text, _RangeRadix r) {
    var trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (r == _RangeRadix.hex &&
        (trimmed.startsWith('0x') || trimmed.startsWith('0X'))) {
      trimmed = trimmed.substring(2);
    }
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed, radix: _radixValue(r));
  }

  void _switchRadix(_RangeRadix next) {
    if (next == _radix) return;
    final start = _parse(_startController.text, _radix);
    final end = _parse(_endController.text, _radix);
    final length = _parse(_lengthController.text, _radix);
    setState(() {
      _radix = next;
      if (start != null && start >= 0) {
        _startController.text = _format(start, next);
      }
      if (end != null && end >= 0) {
        _endController.text = _format(end, next);
      }
      if (length != null && length >= 0) {
        _lengthController.text = _format(length, next);
      }
      _errorMessage = null;
    });
  }

  void _onStartChanged(String _) {
    final start = _parse(_startController.text, _radix);
    if (start == null || start < 0) return;
    if (_mode == _RangeBoundMode.length) {
      final length = _parse(_lengthController.text, _radix);
      if (length != null && length >= 1) {
        _endController.text = _format(start + length - 1, _radix);
      }
    } else {
      final end = _parse(_endController.text, _radix);
      if (end != null && end >= start) {
        _lengthController.text = _format(end - start + 1, _radix);
      }
    }
    if (_errorMessage != null) setState(() => _errorMessage = null);
  }

  void _onEndChanged(String _) {
    final start = _parse(_startController.text, _radix);
    final end = _parse(_endController.text, _radix);
    if (start != null && end != null && end >= start) {
      _lengthController.text = _format(end - start + 1, _radix);
    }
    if (_errorMessage != null) setState(() => _errorMessage = null);
  }

  void _onLengthChanged(String _) {
    final start = _parse(_startController.text, _radix);
    final length = _parse(_lengthController.text, _radix);
    if (start != null && length != null && length >= 1) {
      _endController.text = _format(start + length - 1, _radix);
    }
    if (_errorMessage != null) setState(() => _errorMessage = null);
  }

  void _onConfirm() {
    final l10n = context.l10n;
    if (widget.totalBytes <= 0) {
      setState(() => _errorMessage = l10n.binRangeErrEmpty);
      return;
    }
    final start = _parse(_startController.text, _radix);
    if (start == null || start < 0) {
      setState(() => _errorMessage = l10n.binRangeErrStartInvalid);
      return;
    }

    int end;
    if (_mode == _RangeBoundMode.endOffset) {
      final parsedEnd = _parse(_endController.text, _radix);
      if (parsedEnd == null || parsedEnd < start) {
        setState(() => _errorMessage = l10n.binRangeErrEndBeforeStart);
        return;
      }
      end = parsedEnd;
    } else {
      final length = _parse(_lengthController.text, _radix);
      if (length == null || length <= 0) {
        setState(() => _errorMessage = l10n.binRangeErrLengthPositive);
        return;
      }
      end = start + length - 1;
    }

    final maxOffset = widget.totalBytes - 1;
    if (start > maxOffset || end > maxOffset) {
      setState(() {
        _errorMessage = l10n.binRangeErrOutOfBounds(_format(maxOffset, _radix));
      });
      return;
    }

    Navigator.of(context).pop((start: start, end: end));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;

    return FluentDialog(
      maxWidth: 340,
      minWidth: 300,
      error: _errorMessage,
      title: Row(
        children: [
          Expanded(child: Text(l10n.binRangeDialogTitle)),
          FluentButton.icon(
            icon: FluentAppIcons.close,
            size: FluentButtonSize.sm,
            tooltip: l10n.commonClose,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FluentTextBox(
            key: const ValueKey('select_range_start'),
            controller: _startController,
            label: l10n.binRangeStartLabel,
            mono: true,
            textAlign: TextAlign.right,
            fontSize: FluentFontSizes.bodyCompact,
            onChanged: _onStartChanged,
          ),
          const SizedBox(height: 10),
          FluentRadioChoice(
            selected: _mode == _RangeBoundMode.endOffset,
            label: l10n.binRangeEndLabel,
            onTap: () => setState(() => _mode = _RangeBoundMode.endOffset),
          ),
          const SizedBox(height: 4),
          FluentTextBox(
            key: const ValueKey('select_range_end'),
            controller: _endController,
            enabled: _mode == _RangeBoundMode.endOffset,
            mono: true,
            textAlign: TextAlign.right,
            fontSize: FluentFontSizes.bodyCompact,
            onChanged: _onEndChanged,
          ),
          const SizedBox(height: 10),
          FluentRadioChoice(
            selected: _mode == _RangeBoundMode.length,
            label: l10n.binRangeLengthLabel,
            onTap: () => setState(() => _mode = _RangeBoundMode.length),
          ),
          const SizedBox(height: 4),
          FluentTextBox(
            key: const ValueKey('select_range_length'),
            controller: _lengthController,
            enabled: _mode == _RangeBoundMode.length,
            mono: true,
            textAlign: TextAlign.right,
            fontSize: FluentFontSizes.bodyCompact,
            onChanged: _onLengthChanged,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: tokens.borderSubtle),
              borderRadius: FluentRadius.controlBorder,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                FluentRadioChoice(
                  selected: _radix == _RangeRadix.hex,
                  label: l10n.binRangeRadixHex,
                  onTap: () => _switchRadix(_RangeRadix.hex),
                ),
                FluentRadioChoice(
                  selected: _radix == _RangeRadix.dec,
                  label: l10n.binRangeRadixDec,
                  onTap: () => _switchRadix(_RangeRadix.dec),
                ),
                FluentRadioChoice(
                  selected: _radix == _RangeRadix.oct,
                  label: l10n.binRangeRadixOct,
                  onTap: () => _switchRadix(_RangeRadix.oct),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FluentButton(
          label: l10n.commonCancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        FluentButton(
          label: l10n.commonOk,
          variant: FluentButtonVariant.accent,
          onPressed: _onConfirm,
        ),
      ],
    );
  }
}

class _DialogGroupBox extends StatelessWidget {
  const _DialogGroupBox({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border.all(color: tokens.borderSubtle),
        borderRadius: FluentRadius.overlayBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: tokens.textSecondary,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
