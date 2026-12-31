// New Register 子页 — 手动创建寄存器定义并导出 Excel

import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/i2c_tool_viewmodel.dart';
import '../../domain/i2c_register_map.dart';
import 'i2c_register_list.dart';

class I2cNewRegisterTab extends StatefulWidget {
  const I2cNewRegisterTab({super.key});
  @override
  State<I2cNewRegisterTab> createState() => _I2cNewRegisterTabState();
}

class _I2cNewRegisterTabState extends State<I2cNewRegisterTab> {
  final _moduleCtrl = TextEditingController(text: 'New Module');
  final _versionCtrl = TextEditingController(text: 'V1.0');
  final _ifCtrl = TextEditingController(text: 'I2C');
  final _speedCtrl = TextEditingController(text: '400');
  final _addrCtrl = TextEditingController(text: '0x00');
  final _baseCtrl = TextEditingController(text: '0x00000000');
  final List<_Reg> _regs = [];
  int? _selIdx;
  final Set<int> _checked = {};
  List<I2cRegister>? _cache;

  List<I2cRegister> get _mapped {
    _cache ??= _regs.map((r) => r.reg).toList();
    return _cache!;
  }

  Future<void> _export() async {
    final cfg = I2cChipConfig(
      moduleName: _moduleCtrl.text.isEmpty ? 'New' : _moduleCtrl.text.trim(),
      version: _versionCtrl.text.trim(),
      interfaceType: _ifCtrl.text.isEmpty ? 'I2C' : _ifCtrl.text.trim(),
      speed: int.tryParse(_speedCtrl.text) ?? 400,
      deviceAddress: I2cRegisterMap.parseAddress(_addrCtrl.text),
      baseAddress: I2cRegisterMap.parseAddress(_baseCtrl.text),
    );
    final map = I2cRegisterMap(
      filePath: '',
      chipConfig: cfg,
      registers: _mapped,
    );
    final r = await FileDialogs.savePath(
      filter: FileDialogFilter(context.l10n.ch34xExcelFilter, const ['xlsx']),
      suggestedName: '${cfg.moduleName}.xlsx',
    );
    if (r != null && mounted) {
      await context.read<I2cToolViewModel>().exportNewMap(map, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    return ToolSplitView(
      controlsWidth: 260,
      controls: _chipForm(tokens, l10n),
      result: ToolSplitView(
        controlsWidth: 240,
        compactBreakpoint: 500,
        compactResultFlex: 1,
        controls: _regList(tokens, l10n),
        result: _selIdx != null
            ? _editor(_selIdx!, l10n)
            : Center(
                child: SingleChildScrollView(
                  child: FluentEmptyState(
                    icon: FluentAppIcons.tune,
                    title: l10n.ch34xNoRegSelectedTitle,
                    description: l10n.ch34xNoRegSelectedDesc,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _chipForm(FluentDesignTokens tokens, AppLocalizations l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.ch34xChipConfigTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyCompact,
                    weight: FontWeight.w600,
                    color: tokens.accentPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FluentButton(
                label: l10n.ch34xExportExcel,
                size: FluentButtonSize.sm,
                onPressed: _regs.isEmpty ? null : _export,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _tf(l10n.ch34xFieldModuleName, _moduleCtrl, tokens),
          Row(
            children: [
              Expanded(child: _tf(l10n.ch34xFieldVersion, _versionCtrl, tokens)),
              const SizedBox(width: 8),
              Expanded(
                child: _tf(l10n.ch34xFieldInterfaceType, _ifCtrl, tokens),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _tf(l10n.ch34xFieldSpeedKhz, _speedCtrl, tokens),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _tf(l10n.ch34xInfoDeviceAddr, _addrCtrl, tokens),
              ),
            ],
          ),
          _tf(l10n.ch34xInfoBaseAddr, _baseCtrl, tokens),
        ],
      ),
    );
  }

  Widget _regList(FluentDesignTokens tokens, AppLocalizations l10n) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              FluentButton.icon(
                size: FluentButtonSize.sm,
                tooltip: _checked.length == _regs.length && _regs.isNotEmpty
                    ? l10n.ch34xDeselectAll
                    : l10n.commonSelectAll,
                onPressed: () => setState(() {
                  if (_checked.length == _regs.length) {
                    _checked.clear();
                  } else {
                    for (int i = 0; i < _regs.length; i++) {
                      _checked.add(i);
                    }
                  }
                }),
                icon: _regs.isEmpty
                    ? FluentAppIcons.checkboxUnchecked
                    : _checked.length == _regs.length
                    ? FluentAppIcons.checkboxChecked
                    : _checked.isEmpty
                    ? FluentAppIcons.checkboxUnchecked
                    : FluentAppIcons.checkboxIndeterminate,
              ),
              if (_checked.isNotEmpty)
                Text(
                  '${_checked.length}/${_regs.length}',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: tokens.accentPrimary,
                  ),
                ),
              const SizedBox(width: 4),
              Expanded(
                child: FluentButton(
                  label: l10n.ch34xAddRegister,
                  icon: FluentAppIcons.add,
                  variant: FluentButtonVariant.accent,
                  size: FluentButtonSize.sm,
                  expand: true,
                  onPressed: () {
                    setState(() => _regs.add(_Reg()));
                    _cache = null;
                  },
                ),
              ),
              if (_checked.isNotEmpty) ...[
                const SizedBox(width: 4),
                Expanded(
                  child: FluentButton(
                    label: l10n.ch34xDeleteCount(_checked.length),
                    icon: FluentAppIcons.delete,
                    variant: FluentButtonVariant.danger,
                    size: FluentButtonSize.sm,
                    expand: true,
                    onPressed: () => setState(() {
                      final s = _checked.toList()
                        ..sort((a, b) => b.compareTo(a));
                      for (final i in s) {
                        _regs.removeAt(i);
                      }
                      _checked.clear();
                      _selIdx = null;
                      _cache = null;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: I2cRegisterList(
            registers: _mapped,
            selectedIndex: _selIdx,
            showCheckbox: true,
            checkedIndices: _checked,
            onSelect: (i) => setState(() => _selIdx = i),
            onDoubleTap: (i) => setState(() => _selIdx = i),
            onToggleCheck: (i) => setState(
              () => _checked.contains(i) ? _checked.remove(i) : _checked.add(i),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bitWidthSel(
    _Reg r,
    FluentDesignTokens tokens,
    AppLocalizations l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.ch34xBitWidthLabel,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 3),
        FluentSegmentedControl<int>(
          height: 28,
          selected: r.bitWidth,
          onChanged: (v) => setState(() {
            r.bitWidth = v;
            _cache = null;
          }),
          items: const [
            (value: 8, label: '8', icon: null),
            (value: 16, label: '16', icon: null),
          ],
        ),
      ],
    );
  }

  Widget _tf(
    String label,
    TextEditingController c,
    FluentDesignTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          FluentTextBox(
            controller: c,
            height: 30,
            fontSize: FluentFontSizes.bodyMd,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ],
      ),
    );
  }

  Widget _editor(int idx, AppLocalizations l10n) {
    final r = _regs[idx];
    final tokens = context.fluentTokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.ch34xRegEditTitle,
                style: fluentText(
                  size: FluentFontSizes.bodyCompact,
                  weight: FontWeight.w600,
                  color: tokens.accentPrimary,
                ),
              ),
              const Spacer(),
              FluentButton.icon(
                icon: FluentAppIcons.delete,
                variant: FluentButtonVariant.danger,
                size: FluentButtonSize.sm,
                tooltip: l10n.ch34xDeleteRegisterTooltip,
                onPressed: () => setState(() {
                  _regs.removeAt(idx);
                  _selIdx = null;
                  _cache = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _tf(l10n.ch34xFieldRegName, r.nCtrl, tokens)),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: _tf(l10n.ch34xFieldOffsetHex, r.oCtrl, tokens),
              ),
              const SizedBox(width: 8),
              _bitWidthSel(r, tokens, l10n),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                l10n.ch34xBitFieldSectionTitle,
                style: fluentText(
                  size: FluentFontSizes.bodyMd,
                  weight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              const Spacer(),
              FluentButton(
                label: r.canAddBitField
                    ? l10n.ch34xAddBitField
                    : l10n.ch34xBitFieldFull,
                variant: FluentButtonVariant.subtle,
                size: FluentButtonSize.sm,
                onPressed: r.canAddBitField
                    ? () {
                        setState(() {
                          r.addBitField();
                        });
                        _cache = null;
                      }
                    : null,
              ),
            ],
          ),
          if (r.f.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                l10n.ch34xNoBitFieldHint,
                style: fluentText(
                  size: FluentFontSizes.bodySm,
                  color: tokens.textSecondary,
                ),
              ),
            )
          else
            ...r.f.asMap().entries.map((e) {
              final b = e.value;
              return Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: tokens.borderSubtle),
                  borderRadius: FluentRadius.controlBorder,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: _tf(l10n.ch34xFieldName, b.nCtrl, tokens)),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 52,
                          child: _tf(l10n.ch34xFieldHighBit, b.hCtrl, tokens),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 52,
                          child: _tf(l10n.ch34xFieldLowBit, b.lCtrl, tokens),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 40,
                          height: 30,
                          child: FluentInteraction(
                            variant: FluentInteractionVariant.standard,
                            semanticsButton: true,
                            borderRadius: FluentRadius.smBorder,
                            onTap: () =>
                                setState(() => b.a = b.a == 'RW' ? 'R' : 'RW'),
                            child: Center(
                              child: Text(
                                b.a,
                                style: fluentText(
                                  size: FluentFontSizes.bodyMd,
                                  weight: FontWeight.w700,
                                  color: b.a == 'R'
                                      ? tokens.statusWarning
                                      : tokens.statusInfo,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _tf(l10n.ch34xFieldDescription, b.dCtrl, tokens),
                        ),
                        FluentButton.icon(
                          icon: FluentAppIcons.close,
                          variant: FluentButtonVariant.subtle,
                          size: FluentButtonSize.sm,
                          tooltip: l10n.ch34xRemoveBitFieldTooltip,
                          onPressed: () {
                            setState(() => r.f.removeAt(e.key));
                            _cache = null;
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _moduleCtrl.dispose();
    _versionCtrl.dispose();
    _ifCtrl.dispose();
    _speedCtrl.dispose();
    _addrCtrl.dispose();
    _baseCtrl.dispose();
    for (final r in _regs) {
      r.dispose();
    }
    super.dispose();
  }
}

class _Reg {
  final nCtrl = TextEditingController();
  final oCtrl = TextEditingController(text: '0x00');
  final List<_Bf> f = [];
  int bitWidth = 8; // 8 或 16

  /// 为新位域自动计算高位起始值（到位 0 为止）
  int _nextMsb() {
    if (f.isEmpty) return bitWidth - 1;
    int lowest = bitWidth;
    for (final bf in f) {
      final h = int.tryParse(bf.hCtrl.text.trim());
      if (h == null) continue;
      final lText = bf.lCtrl.text.trim();
      final lsb = lText.isEmpty ? h : (int.tryParse(lText) ?? h).clamp(0, h);
      if (lsb < lowest) lowest = lsb;
    }
    return lowest - 1;
  }

  bool get canAddBitField => _nextMsb() >= 0;

  _Bf? addBitField() {
    final msb = _nextMsb();
    if (msb < 0) return null;
    final bf = _Bf(msb: msb);
    f.add(bf);
    return bf;
  }

  I2cRegister get reg {
    return I2cRegister(
      name: nCtrl.text.isEmpty ? 'REG' : nCtrl.text,
      offset: I2cRegisterMap.parseAddress(oCtrl.text),
      bitWidth: bitWidth,
      bitFields: f.map((x) => x.bf).toList(),
    );
  }

  void dispose() {
    nCtrl.dispose();
    oCtrl.dispose();
    for (final x in f) {
      x.dispose();
    }
  }
}

class _Bf {
  final nCtrl = TextEditingController();
  final hCtrl = TextEditingController();
  final lCtrl = TextEditingController();
  final dCtrl = TextEditingController();
  String a = 'RW';

  _Bf({required int msb}) {
    hCtrl.text = '$msb';
  }

  I2cRegisterBitField get bf {
    final h = int.tryParse(hCtrl.text.trim()) ?? 7;
    final lText = lCtrl.text.trim();
    final l = lText.isEmpty ? h : (int.tryParse(lText) ?? h).clamp(0, h);
    return I2cRegisterBitField(
      msb: h,
      lsb: l,
      fieldName: nCtrl.text.isEmpty ? 'FIELD' : nCtrl.text,
      access: a,
      description: dCtrl.text,
    );
  }

  void dispose() {
    nCtrl.dispose();
    hCtrl.dispose();
    lCtrl.dispose();
    dCtrl.dispose();
  }
}
