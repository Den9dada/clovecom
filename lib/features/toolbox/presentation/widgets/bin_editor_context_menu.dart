import 'dart:convert';

import 'package:clovecom_core/shared/binary/bin_fill_pattern.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import 'hex_ascii_viewer.dart';

/// 将字节列表格式化为空格分隔的大写十六进制文本（如 `0A FF 10`）。
String formatBinHexBytes(List<int> bytes) {
  if (bytes.isEmpty) return '';
  final buffer = StringBuffer();
  for (var i = 0; i < bytes.length; i++) {
    if (i > 0) buffer.write(' ');
    buffer.write((bytes[i] & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase());
  }
  return buffer.toString();
}

/// 解析剪贴板文本为字节序列：优先按十六进制解析，格式不符时回退为 UTF-8 字节。
List<int> parseBinClipboardBytes(String text) {
  if (text.isEmpty) return const [];
  try {
    final parsed = HexTextParser.parseBytes(text);
    if (parsed.isNotEmpty) return parsed;
  } on FormatException {
    // 非十六进制文本，回退为 UTF-8 原始字节。
  }
  return utf8.encode(text);
}

/// 将字节偏移格式化为与地址列一致的大写十六进制字符串（至少 8 位）。
String formatBinOffset(int offset) {
  final safe = offset < 0 ? 0 : offset;
  final raw = safe.toRadixString(16).toUpperCase();
  return raw.length < 8 ? raw.padLeft(8, '0') : raw;
}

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
        label: '撤销(U)',
        shortcut: 'Ctrl+Z',
        icon: FluentAppIcons.undo,
        enabled: canUndo,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.cut,
        label: '剪切(T)',
        shortcut: 'Ctrl+X',
        icon: FluentAppIcons.cut,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.copy,
        label: '复制(C)',
        shortcut: 'Ctrl+C',
        icon: FluentAppIcons.copy,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.insertPaste,
        label: '插入式粘贴(I)',
        shortcut: 'Ctrl+V',
        icon: FluentAppIcons.paste,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.overwritePaste,
        label: '覆盖式粘贴(W)',
        shortcut: 'Ctrl+B',
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.delete,
        label: '删除(D)',
        shortcut: 'Del',
        icon: FluentAppIcons.close,
        enabled: hasSelection,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.fillSelection,
        label: '填充选区...',
        enabled: hasSelection,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.selectRange,
        label: '选择范围(B)...',
        shortcut: 'Ctrl+E',
        enabled: hasBytes,
      ),
      item(
        value: HexViewerAction.selectAll,
        label: '全选(A)',
        shortcut: 'Ctrl+A',
        enabled: hasBytes,
      ),
      item(
        value: HexViewerAction.copyOffset,
        label: '复制当前位置(O)',
        shortcut: 'Alt+Ins',
        enabled: hasBytes,
      ),
      const FluentMenuDivider(),
      item(
        value: HexViewerAction.exportBin,
        label: '导出BIN',
        icon: FluentAppIcons.documentDownload,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportHex,
        label: '导出HEX...',
        icon: FluentAppIcons.code,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportBatchBin,
        label: '批量导出BIN',
        icon: FluentAppIcons.folderUpload,
        enabled: hasBatch,
      ),
      item(
        value: HexViewerAction.exportBatchHex,
        label: '批量导出HEX...',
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
          _errorMessage = '第 ${_selectedIndex + 1} 次随机字节范围必须为整数（0 - 255）';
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
    final tokens = context.fluentTokens;
    final current = _currentPass;

    return FluentDialog(
      maxWidth: 520,
      minWidth: 460,
      error: _errorMessage,
      title: Row(
        children: [
          Expanded(child: Text('填充选区（${widget.selectionLength} B）')),
          FluentButton.icon(
            icon: FluentAppIcons.close,
            size: FluentButtonSize.sm,
            tooltip: '关闭',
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
                  title: '次数',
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
                                '第 ${index + 1} 次',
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
                              label: '添加(A)',
                              size: FluentButtonSize.sm,
                              expand: true,
                              onPressed: _addPass,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FluentButton(
                              label: '删除(D)',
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
                  title: '覆写内容',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FluentRadioChoice(
                        selected: current.kind == BinFillPassKind.hexPattern,
                        label: '十六进制值(X):',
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
                          placeholder: '如 00 或 DE AD',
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
                        label: '随机字节(R):',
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
                              '范围（十进制）：',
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
            title: '预置覆写方法',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FluentButton(
                  label: '写入零字节(Z)',
                  onPressed: () => _applyPreset(BinFillPattern.zeroPreset()),
                ),
                const SizedBox(width: 12),
                FluentButton(
                  label: '国防部标准(D)',
                  onPressed: () => _applyPreset(BinFillPattern.dodPreset()),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FluentButton(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        FluentButton(
          label: '确定',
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
    if (widget.totalBytes <= 0) {
      setState(() => _errorMessage = '当前数据为空，无法选择范围');
      return;
    }
    final start = _parse(_startController.text, _radix);
    if (start == null || start < 0) {
      setState(() => _errorMessage = '起始位置格式无效');
      return;
    }

    int end;
    if (_mode == _RangeBoundMode.endOffset) {
      final parsedEnd = _parse(_endController.text, _radix);
      if (parsedEnd == null || parsedEnd < start) {
        setState(() => _errorMessage = '终止位置必须大于等于起始位置');
        return;
      }
      end = parsedEnd;
    } else {
      final length = _parse(_lengthController.text, _radix);
      if (length == null || length <= 0) {
        setState(() => _errorMessage = '长度必须大于 0');
        return;
      }
      end = start + length - 1;
    }

    final maxOffset = widget.totalBytes - 1;
    if (start > maxOffset || end > maxOffset) {
      setState(() {
        _errorMessage =
            '范围超出数据边界（有效偏移 0 - ${_format(maxOffset, _radix)}）';
      });
      return;
    }

    Navigator.of(context).pop((start: start, end: end));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    return FluentDialog(
      maxWidth: 340,
      minWidth: 300,
      error: _errorMessage,
      title: Row(
        children: [
          const Expanded(child: Text('选择范围')),
          FluentButton.icon(
            icon: FluentAppIcons.close,
            size: FluentButtonSize.sm,
            tooltip: '关闭',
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
            label: '起始位置(S):',
            mono: true,
            textAlign: TextAlign.right,
            fontSize: FluentFontSizes.bodyCompact,
            onChanged: _onStartChanged,
          ),
          const SizedBox(height: 10),
          FluentRadioChoice(
            selected: _mode == _RangeBoundMode.endOffset,
            label: '终止位置(E):',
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
            label: '长度(L):',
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
                  label: '十六进制',
                  onTap: () => _switchRadix(_RangeRadix.hex),
                ),
                FluentRadioChoice(
                  selected: _radix == _RangeRadix.dec,
                  label: '十进制',
                  onTap: () => _switchRadix(_RangeRadix.dec),
                ),
                FluentRadioChoice(
                  selected: _radix == _RangeRadix.oct,
                  label: '八进制',
                  onTap: () => _switchRadix(_RangeRadix.oct),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FluentButton(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        FluentButton(
          label: '确定',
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
