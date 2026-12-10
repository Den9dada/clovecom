import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/theme/app_design_tokens.dart';
import 'package:clovecom_core/shared/binary/bin_fill_pattern.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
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
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final local = overlay.globalToLocal(globalPosition);
  // 令 right > left，避免点击窗口右半区时 showMenu 默认向左展开；
  // 靠近窗口右/下边界时仍由 Flutter 菜单布局自动钳位。
  final position = RelativeRect.fromLTRB(
    local.dx,
    local.dy,
    local.dx + 1,
    0,
  );

  PopupMenuItem<HexViewerAction> item({
    required HexViewerAction value,
    required String label,
    String? shortcut,
    IconData? icon,
    required bool enabled,
  }) {
    return PopupMenuItem<HexViewerAction>(
      value: value,
      enabled: enabled,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: _ContextMenuItemRow(
        label: label,
        shortcut: shortcut,
        icon: icon,
        enabled: enabled,
      ),
    );
  }

  return showMenu<HexViewerAction>(
    context: context,
    position: position,
    elevation: 6,
    items: <PopupMenuEntry<HexViewerAction>>[
      item(
        value: HexViewerAction.undo,
        label: '撤销(U)',
        shortcut: 'Ctrl+Z',
        icon: Icons.undo,
        enabled: canUndo,
      ),
      const PopupMenuDivider(height: 8),
      item(
        value: HexViewerAction.cut,
        label: '剪切(T)',
        shortcut: 'Ctrl+X',
        icon: Icons.content_cut,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.copy,
        label: '复制(C)',
        shortcut: 'Ctrl+C',
        icon: Icons.content_copy,
        enabled: hasSelection,
      ),
      item(
        value: HexViewerAction.insertPaste,
        label: '插入式粘贴(I)',
        shortcut: 'Ctrl+V',
        icon: Icons.content_paste,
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
        icon: Icons.close,
        enabled: hasSelection,
      ),
      const PopupMenuDivider(height: 8),
      item(
        value: HexViewerAction.fillSelection,
        label: '填充选区...',
        enabled: hasSelection,
      ),
      const PopupMenuDivider(height: 8),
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
      const PopupMenuDivider(height: 8),
      item(
        value: HexViewerAction.exportBin,
        label: '导出BIN',
        icon: Icons.save_alt_outlined,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportHex,
        label: '导出HEX...',
        icon: Icons.code_outlined,
        enabled: hasFile,
      ),
      item(
        value: HexViewerAction.exportBatchBin,
        label: '批量导出BIN',
        icon: Icons.drive_folder_upload_outlined,
        enabled: hasBatch,
      ),
      item(
        value: HexViewerAction.exportBatchHex,
        label: '批量导出HEX...',
        icon: Icons.drive_folder_upload_outlined,
        enabled: hasBatch,
      ),
    ],
  );
}

class _ContextMenuItemRow extends StatelessWidget {
  const _ContextMenuItemRow({
    required this.label,
    required this.enabled,
    this.shortcut,
    this.icon,
  });

  final String label;
  final String? shortcut;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = enabled ? cs.onSurface : cs.onSurface.withValues(alpha: 0.38);
    final shortcutFg = enabled
        ? cs.onSurfaceVariant
        : cs.onSurface.withValues(alpha: 0.30);

    return SizedBox(
      width: 220,
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: icon != null
                ? Icon(icon, size: 15, color: fg)
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: fg),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (shortcut != null) ...[
            const SizedBox(width: 12),
            Text(
              shortcut!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: shortcutFg,
                fontSize: TraeWorkFontSizes.bodySm,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 打开「填充选区」对话框，返回各轮覆写配置；取消时返回 `null`。
Future<List<BinFillPass>?> showFillSelectionDialog(
  BuildContext context, {
  required int selectionLength,
}) {
  return showDialog<List<BinFillPass>>(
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
    // 校验当前输入框的数值完整性。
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
    final cs = Theme.of(context).colorScheme;
    final current = _currentPass;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '填充选区（${widget.selectionLength} B）',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                              color: cs.surface,
                              border: Border.all(color: cs.outlineVariant),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: ListView.builder(
                              itemCount: _passes.length,
                              itemBuilder: (context, index) {
                                final selected = index == _selectedIndex;
                                return InkWell(
                                  onTap: () => _selectPass(index),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    color: selected
                                        ? cs.primary.withValues(alpha: 0.18)
                                        : null,
                                    child: Text(
                                      '第 ${index + 1} 次',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: selected
                                                ? cs.primary
                                                : cs.onSurface,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                          ),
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
                                child: OutlinedButton(
                                  onPressed: _addPass,
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    minimumSize: const Size(0, 28),
                                  ),
                                  child: const Text('添加(A)'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _passes.length > 1
                                      ? _removeSelectedPass
                                      : null,
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    minimumSize: const Size(0, 28),
                                  ),
                                  child: const Text('删除(D)'),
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
                          _RadioOptionRow(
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
                            child: TextField(
                              key: const ValueKey('fill_hex_input'),
                              controller: _hexController,
                              enabled:
                                  current.kind == BinFillPassKind.hexPattern,
                              style: traeworkMono(
                                size: TraeWorkFontSizes.bodyCompact,
                                color: cs.onSurface,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: '如 00 或 DE AD',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                              ),
                              onChanged: (value) {
                                _updateCurrentPass(
                                  current.copyWith(hexPattern: value),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 10),
                          _RadioOptionRow(
                            selected:
                                current.kind == BinFillPassKind.randomBytes,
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
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                SizedBox(
                                  width: 52,
                                  child: TextField(
                                    key: const ValueKey('fill_min_input'),
                                    controller: _minController,
                                    enabled: current.kind ==
                                        BinFillPassKind.randomBytes,
                                    textAlign: TextAlign.right,
                                    style: traeworkMono(
                                      size: TraeWorkFontSizes.bodyCompact,
                                      color: cs.onSurface,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 6,
                                      ),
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
                                const Text('-'),
                                SizedBox(
                                  width: 52,
                                  child: TextField(
                                    key: const ValueKey('fill_max_input'),
                                    controller: _maxController,
                                    enabled: current.kind ==
                                        BinFillPassKind.randomBytes,
                                    textAlign: TextAlign.right,
                                    style: traeworkMono(
                                      size: TraeWorkFontSizes.bodyCompact,
                                      color: cs.onSurface,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 6,
                                      ),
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
                    OutlinedButton(
                      onPressed: () => _applyPreset(BinFillPattern.zeroPreset()),
                      child: const Text('写入零字节(Z)'),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      onPressed: () => _applyPreset(BinFillPattern.dodPreset()),
                      child: const Text('国防部标准(D)'),
                    ),
                  ],
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: cs.error),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(onPressed: _onConfirm, child: const Text('确定')),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
  return showDialog<HexByteRange>(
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
    final cs = Theme.of(context).colorScheme;
    final monoStyle = traeworkMono(
      size: TraeWorkFontSizes.bodyCompact,
      color: cs.onSurface,
    );

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择范围',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('起始位置(S):', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              TextField(
                key: const ValueKey('select_range_start'),
                controller: _startController,
                textAlign: TextAlign.right,
                style: monoStyle,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
                onChanged: _onStartChanged,
              ),
              const SizedBox(height: 10),
              _RadioOptionRow(
                selected: _mode == _RangeBoundMode.endOffset,
                label: '终止位置(E):',
                onTap: () => setState(() => _mode = _RangeBoundMode.endOffset),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const ValueKey('select_range_end'),
                controller: _endController,
                enabled: _mode == _RangeBoundMode.endOffset,
                textAlign: TextAlign.right,
                style: monoStyle,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
                onChanged: _onEndChanged,
              ),
              const SizedBox(height: 10),
              _RadioOptionRow(
                selected: _mode == _RangeBoundMode.length,
                label: '长度(L):',
                onTap: () => setState(() => _mode = _RangeBoundMode.length),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const ValueKey('select_range_length'),
                controller: _lengthController,
                enabled: _mode == _RangeBoundMode.length,
                textAlign: TextAlign.right,
                style: monoStyle,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
                onChanged: _onLengthChanged,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: cs.outlineVariant),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _RadioOptionRow(
                      selected: _radix == _RangeRadix.hex,
                      label: '十六进制',
                      onTap: () => _switchRadix(_RangeRadix.hex),
                    ),
                    _RadioOptionRow(
                      selected: _radix == _RangeRadix.dec,
                      label: '十进制',
                      onTap: () => _switchRadix(_RangeRadix.dec),
                    ),
                    _RadioOptionRow(
                      selected: _radix == _RangeRadix.oct,
                      label: '八进制',
                      onTap: () => _switchRadix(_RangeRadix.oct),
                    ),
                  ],
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: cs.error),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(onPressed: _onConfirm, child: const Text('确定')),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogGroupBox extends StatelessWidget {
  const _DialogGroupBox({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _RadioOptionRow extends StatelessWidget {
  const _RadioOptionRow({
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 16,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
