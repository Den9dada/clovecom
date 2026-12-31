import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';

/// 类似 J-Flash Target Device Settings 的 Fluent 2 目标芯片选择弹窗。
///
/// 根据当前所选后端（J-Link DLL / probe-rs）实时加载真实芯片库，支持按厂商、内核与型号关键词联合筛选。
Future<String?> showRttDevicePickerDialog({
  required BuildContext context,
  required RttBackendKind backend,
  String? initialDevice,
  String? jlinkDllPath,
  Future<RttDeviceCatalogResult> Function({bool forceRefresh})? loader,
}) => showFluentDialog<String>(
  context: context,
  builder: (context) => _RttDevicePickerDialog(
    backend: backend,
    initialDevice: initialDevice?.trim() ?? '',
    jlinkDllPath: jlinkDllPath,
    loader: loader,
  ),
);

class _RttDevicePickerDialog extends StatefulWidget {
  const _RttDevicePickerDialog({
    required this.backend,
    required this.initialDevice,
    this.jlinkDllPath,
    this.loader,
  });

  final RttBackendKind backend;
  final String initialDevice;
  final String? jlinkDllPath;
  final Future<RttDeviceCatalogResult> Function({bool forceRefresh})? loader;

  @override
  State<_RttDevicePickerDialog> createState() => _RttDevicePickerDialogState();
}

class _RttDevicePickerDialogState extends State<_RttDevicePickerDialog> {
  static const String _kAll = '';

  final TextEditingController _queryController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _loading = true;
  String? _error;
  String _sourceLabel = '';
  List<RttTargetDeviceInfo> _allDevices = const [];
  List<String> _manufacturers = const [];
  List<String> _cores = const [];
  List<RttTargetDeviceInfo> _filtered = const [];

  String _selectedManufacturer = _kAll;
  String _selectedCore = _kAll;
  String? _selectedDeviceName;

  @override
  void initState() {
    super.initState();
    _selectedDeviceName = widget.initialDevice.isEmpty
        ? null
        : widget.initialDevice;
    _queryController.text = widget.initialDevice;
    _queryController.addListener(_applyFilters);
    unawaited(_loadDevices());
  }

  @override
  void dispose() {
    _queryController.removeListener(_applyFilters);
    _queryController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDevices({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = widget.loader != null
        ? await widget.loader!(forceRefresh: forceRefresh)
        : await RttDeviceCatalog.load(
            backend: widget.backend,
            jlinkDllPath: widget.jlinkDllPath,
            forceRefresh: forceRefresh,
          );
    if (!mounted) return;
    final manuSet = <String>{};
    final coreSet = <String>{};
    for (final d in result.devices) {
      manuSet.add(d.manufacturer);
      coreSet.add(d.core);
    }
    final manufacturers = manuSet.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final cores = coreSet.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    setState(() {
      _loading = false;
      _error = result.error;
      _sourceLabel = result.sourceLabel;
      _allDevices = result.devices;
      _manufacturers = manufacturers;
      _cores = cores;
      if (_selectedManufacturer != _kAll && !manuSet.contains(_selectedManufacturer)) {
        _selectedManufacturer = _kAll;
      }
      if (_selectedCore != _kAll && !coreSet.contains(_selectedCore)) {
        _selectedCore = _kAll;
      }
    });
    _applyFilters();
  }

  void _applyFilters() {
    final raw = _queryController.text.trim().toLowerCase();
    final terms = raw.isEmpty
        ? const <String>[]
        : raw.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final manu = _selectedManufacturer;
    final core = _selectedCore;

    final matches = <RttTargetDeviceInfo>[];
    for (final d in _allDevices) {
      if (manu != _kAll && d.manufacturer != manu) continue;
      if (core != _kAll && d.core != core) continue;
      if (terms.isNotEmpty) {
        final haystack = '${d.name} ${d.manufacturer} ${d.core}'.toLowerCase();
        var ok = true;
        for (final term in terms) {
          if (!haystack.contains(term)) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
      }
      matches.add(d);
    }

    if (!mounted) return;
    setState(() {
      _filtered = matches;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _confirm([String? name]) {
    final target = name ?? _selectedDeviceName;
    if (target == null || target.isEmpty) return;
    Navigator.of(context).pop(target);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Container(
          key: const ValueKey('rtt-device-picker-dialog'),
          width: 760,
          height: 540,
          decoration: fluentDialogSurfaceDecoration(tokens),
          padding: const EdgeInsets.all(1),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(
              Radius.circular(FluentRadius.dialog - 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 标题栏
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                  child: Row(
                    children: [
                      Text(
                        context.l10n.rttPickerTitle,
                        style: fluentText(
                          size: FluentFontSizes.headingSm,
                          weight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      if (_sourceLabel.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        FluentTag(
                          label: _allDevices.isEmpty
                              ? _sourceLabel
                              : context.l10n.rttPickerSummary(
                                  _sourceLabel,
                                  _allDevices.length,
                                ),
                          variant: FluentTagVariant.info,
                        ),
                      ],
                      const Spacer(),
                      FluentButton.icon(
                        icon: FluentAppIcons.refresh,
                        tooltip: context.l10n.rttPickerReloadTooltip,
                        size: FluentButtonSize.sm,
                        onPressed: _loading
                            ? null
                            : () => unawaited(_loadDevices(forceRefresh: true)),
                      ),
                      const SizedBox(width: 4),
                      FluentButton.icon(
                        icon: FluentAppIcons.close,
                        tooltip: context.l10n.commonClose,
                        size: FluentButtonSize.sm,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: tokens.borderSubtle),

                // 顶部列筛选栏（类似 J-Flash：厂商 / 型号 / 内核）
                Container(
                  color: tokens.bgSidebar,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: FluentComboBox<String>(
                          key: const ValueKey('rtt-device-filter-manufacturer'),
                          value: _selectedManufacturer,
                          expand: true,
                          height: 30,
                          items: [
                            FluentComboItem<String>(
                              value: _kAll,
                              label: context.l10n.rttPickerAllVendors,
                            ),
                            for (final manu in _manufacturers)
                              FluentComboItem<String>(
                                value: manu,
                                label: manu,
                              ),
                          ],
                          onChanged: (value) {
                            setState(() => _selectedManufacturer = value);
                            _applyFilters();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: FluentTextBox(
                          key: const ValueKey('rtt-device-filter-query'),
                          controller: _queryController,
                          autofocus: true,
                          placeholder: context.l10n.rttPickerSearchPlaceholder,
                          prefix: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Icon(
                              FluentAppIcons.search,
                              size: 13,
                              color: tokens.textMuted,
                            ),
                          ),
                          onSubmitted: (_) {
                            if (_filtered.length == 1) {
                              _confirm(_filtered.first.name);
                            } else if (_selectedDeviceName != null) {
                              _confirm();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: FluentComboBox<String>(
                          key: const ValueKey('rtt-device-filter-core'),
                          value: _selectedCore,
                          expand: true,
                          height: 30,
                          items: [
                            FluentComboItem<String>(
                              value: _kAll,
                              label: context.l10n.rttPickerAllCores,
                            ),
                            for (final core in _cores)
                              FluentComboItem<String>(
                                value: core,
                                label: core,
                              ),
                          ],
                          onChanged: (value) {
                            setState(() => _selectedCore = value);
                            _applyFilters();
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // 表头
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: tokens.bgControl,
                    border: Border(
                      top: BorderSide(color: tokens.borderSubtle),
                      bottom: BorderSide(color: tokens.borderSubtle),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _headerText(
                          context.l10n.rttPickerColVendor,
                          tokens,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: _headerText(
                          context.l10n.rttPickerColDevice,
                          tokens,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: _headerText(
                          context.l10n.rttPickerColCore,
                          tokens,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 76,
                        child: _headerText('Flash', tokens, alignRight: true),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 72,
                        child: _headerText('RAM', tokens, alignRight: true),
                      ),
                    ],
                  ),
                ),

                // 虚拟化芯片列表主体
                Expanded(
                  child: ColoredBox(
                    color: tokens.bgPanel,
                    child: _buildBody(tokens),
                  ),
                ),

                Container(height: 1, color: tokens.borderSubtle),

                // 底部操作栏
                Container(
                  color: tokens.bgSidebar,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _loading
                              ? context.l10n.rttPickerLoading
                              : _error != null
                              ? context.l10n.rttPickerLoadFailed
                              : context.l10n.rttPickerMatchedCount(
                                  _filtered.length,
                                  _allDevices.length,
                                  _selectedDeviceName != null
                                      ? context.l10n.rttPickerSelectedSuffix(
                                          _selectedDeviceName!,
                                        )
                                      : '',
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentText(
                            size: FluentFontSizes.bodySm,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FluentButton(
                        label: context.l10n.commonCancel,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      FluentButton(
                        key: const ValueKey('rtt-device-picker-confirm'),
                        label: context.l10n.commonOk,
                        variant: FluentButtonVariant.accent,
                        onPressed:
                            _selectedDeviceName != null &&
                                _selectedDeviceName!.isNotEmpty
                            ? _confirm
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerText(
    String label,
    FluentDesignTokens tokens, {
    bool alignRight = false,
  }) => Text(
    label,
    textAlign: alignRight ? TextAlign.right : TextAlign.left,
    style: fluentText(
      size: FluentFontSizes.bodySm,
      weight: FontWeight.w600,
      color: tokens.textSecondary,
    ),
  );

  Widget _buildBody(FluentDesignTokens tokens) {
    if (_loading) {
      return const Center(child: FluentProgressRing());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FluentEmptyState(
            icon: FluentAppIcons.warning,
            title: context.l10n.rttPickerLoadErrorTitle,
            description: _error!,
          ),
        ),
      );
    }
    if (_filtered.isEmpty) {
      return Center(
        child: FluentEmptyState(
          icon: FluentAppIcons.search,
          title: context.l10n.rttPickerEmptyTitle,
          description: context.l10n.rttPickerEmptyDesc,
        ),
      );
    }

    return FluentScrollbar(
      controller: _scrollController,
      child: ListView.builder(
        controller: _scrollController,
        itemCount: _filtered.length,
        itemExtent: 30,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemBuilder: (context, index) {
          final device = _filtered[index];
          final selected = device.name == _selectedDeviceName;
          return _RttDeviceRow(
            device: device,
            selected: selected,
            onTap: () => setState(() => _selectedDeviceName = device.name),
            onDoubleTap: () => _confirm(device.name),
          );
        },
      ),
    );
  }
}

class _RttDeviceRow extends StatefulWidget {
  const _RttDeviceRow({
    required this.device,
    required this.selected,
    required this.onTap,
    required this.onDoubleTap,
  });

  final RttTargetDeviceInfo device;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  State<_RttDeviceRow> createState() => _RttDeviceRowState();
}

class _RttDeviceRowState extends State<_RttDeviceRow> {
  bool _hovered = false;
  Duration? _lastTapStamp;
  Offset? _lastTapPosition;

  void _handlePointerDown(PointerDownEvent event) {
    if ((event.buttons & kPrimaryButton) == 0 && event.buttons != 0) return;
    final now = event.timeStamp;
    final prev = _lastTapStamp;
    final prevPos = _lastTapPosition;
    if (prev != null &&
        prevPos != null &&
        now - prev <= kDoubleTapTimeout &&
        (event.position - prevPos).distance <= kDoubleTapSlop) {
      _lastTapStamp = null;
      _lastTapPosition = null;
      widget.onTap();
      widget.onDoubleTap();
      return;
    }
    _lastTapStamp = now;
    _lastTapPosition = event.position;
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final d = widget.device;
    final bg = widget.selected
        ? tokens.accentSubtle
        : _hovered
        ? tokens.bgHover
        : const Color(0x00000000);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handlePointerDown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: FluentRadius.controlBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      d.manufacturer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Text(
                      d.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentMono(
                        size: FluentFontSizes.bodySm,
                        weight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: widget.selected
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: Text(
                      d.core,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 76,
                    child: Text(
                      d.flashLabel,
                      textAlign: TextAlign.right,
                      style: fluentMono(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 72,
                    child: Text(
                      d.ramLabel,
                      textAlign: TextAlign.right,
                      style: fluentMono(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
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
