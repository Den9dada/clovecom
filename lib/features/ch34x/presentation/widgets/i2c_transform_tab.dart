// Transform 子页 — 原始 I2C 收发 + I2C 设备探测

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/i2c_tool_viewmodel.dart';

class I2cTransformTab extends StatefulWidget {
  const I2cTransformTab({super.key});

  @override
  State<I2cTransformTab> createState() => _I2cTransformTabState();
}

class _I2cTransformTabState extends State<I2cTransformTab> {
  final _devAddrCtrl = TextEditingController(text: '07');
  final _regAddrCtrl = TextEditingController(text: '00');
  final _writeDataCtrl = TextEditingController();
  final _readLenCtrl = TextEditingController(text: '1');
  double _logHeight = 200;
  static const double _logMinHeight = 80;
  static const double _logMaxHeight = 600;

  @override
  void dispose() {
    _devAddrCtrl.dispose();
    _regAddrCtrl.dispose();
    _writeDataCtrl.dispose();
    _readLenCtrl.dispose();
    super.dispose();
  }

  int get _devAddr => int.tryParse(_devAddrCtrl.text.trim(), radix: 16) ?? 0x07;
  int get _regAddr => int.tryParse(_regAddrCtrl.text.trim(), radix: 16) ?? 0x00;
  int get _readLen =>
      int.tryParse(_readLenCtrl.text.trim())?.clamp(0, 256) ?? 1;

  Future<void> _doRead() => context.read<I2cToolViewModel>().transformRead(
    _devAddr,
    _regAddr,
    _readLen,
  );

  Future<void> _doWrite() => context.read<I2cToolViewModel>().transformWriteHex(
    _devAddr,
    _regAddr,
    _writeDataCtrl.text,
  );

  Future<void> _doScan() => context.read<I2cToolViewModel>().i2cScan();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<I2cToolViewModel>();
    final tokens = context.fluentTokens;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 800;

        final leftPanel = SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 配置区
              FluentCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'I2C 通信配置',
                      style: fluentText(
                        size: FluentFontSizes.headingXs,
                        weight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _hexField('设备地址', _devAddrCtrl, 2, tokens),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _hexField('寄存器地址', _regAddrCtrl, 2, tokens),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 70,
                          child: _numField('读取长度', _readLenCtrl, tokens),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('写入数据 (HEX)', style: _labelStyle(tokens)),
                    const SizedBox(height: 4),
                    FluentTextBox(
                      controller: _writeDataCtrl,
                      maxLines: 3,
                      minLines: 3,
                      mono: true,
                      placeholder: '例: 1A FF 00',
                      fontSize: FluentFontSizes.bodyCompact,
                      padding: const EdgeInsets.all(8),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9a-fA-F\s]'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // 操作按钮
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FluentButton(
                      label: '读取',
                      icon: FluentAppIcons.download,
                      variant: FluentButtonVariant.accent,
                      expand: true,
                      onPressed: vm.isBusy || !vm.isConnected ? null : _doRead,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FluentButton(
                      label: '写入',
                      icon: FluentAppIcons.upload,
                      expand: true,
                      onPressed: vm.isBusy || !vm.isConnected ? null : _doWrite,
                    ),
                  ),
                ],
              ),
              // I2C 设备探测
              const SizedBox(height: 12),
              FluentCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'I2C 设备探测',
                          style: fluentText(
                            size: FluentFontSizes.headingXs,
                            weight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        if (vm.isBusScanning)
                          const FluentProgressRing(size: 14, strokeWidth: 2)
                        else
                          FluentButton(
                            label: '开始扫描',
                            icon: FluentAppIcons.radar,
                            variant: FluentButtonVariant.subtle,
                            size: FluentButtonSize.sm,
                            onPressed: vm.isConnected ? _doScan : null,
                          ),
                      ],
                    ),
                    if (vm.isBusScanning ||
                        vm.foundBusAddresses.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      FluentProgressBar(value: vm.busScanProgress / 128),
                      const SizedBox(height: 4),
                      Text(
                        vm.isBusScanning
                            ? '扫描中... ${vm.busScanProgress}/128'
                            : '发现 ${vm.foundBusAddresses.length} 个设备',
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textPrimary,
                        ),
                      ),
                      if (vm.foundBusAddresses.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: vm.foundBusAddresses
                              .map(
                                (a) => FluentTag(
                                  label:
                                      '0x${a.toRadixString(16).toUpperCase().padLeft(2, '0')}',
                                  variant: FluentTagVariant.success,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );

        // 日志
        final logs = List.unmodifiable(vm.operationLog);
        final okCount = logs.where((l) => l.success).length;
        final failCount = logs.where((l) => !l.success).length;
        final logPanel = FluentCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(
                      FluentAppIcons.history,
                      size: 14,
                      color: tokens.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '通信日志',
                      style: fluentText(
                        size: FluentFontSizes.bodyMd,
                        weight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '✓$okCount  ✗$failCount',
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
                      ),
                    ),
                    if (logs.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      FluentButton.icon(
                        icon: FluentAppIcons.deleteSweep,
                        size: FluentButtonSize.sm,
                        tooltip: '清除日志',
                        onPressed: () =>
                            context.read<I2cToolViewModel>().clearLog(),
                      ),
                    ],
                  ],
                ),
              ),
              const FluentDivider(),
              Expanded(
                child: logs.isEmpty
                    ? Center(
                        child: Text(
                          '等待操作...',
                          style: fluentText(
                            size: FluentFontSizes.bodyMd,
                            color: tokens.textSecondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        primary: false,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        itemCount: logs.length,
                        separatorBuilder: (_, _) => const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: FluentDivider(),
                        ),
                        itemBuilder: (_, i) {
                          final log = logs[i];
                          final time =
                              '${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}:${log.timestamp.second.toString().padLeft(2, '0')}';
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  time,
                                  style: fluentMono(
                                    size: FluentFontSizes.dataAnnotation,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  log.success
                                      ? FluentAppIcons.checkCircleFilled
                                      : FluentAppIcons.errorFilled,
                                  size: 12,
                                  color: log.success
                                      ? tokens.statusSuccess
                                      : tokens.statusError,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        log.description,
                                        style: fluentText(
                                          size: FluentFontSizes.bodySm,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                      if (log.errorMessage != null)
                                        Text(
                                          log.errorMessage!,
                                          style: fluentText(
                                            size: FluentFontSizes.bodyXs,
                                            color: tokens.statusError,
                                          ),
                                        ),
                                      if (log.data != null &&
                                          log.data!.isNotEmpty)
                                        Text(
                                          log.hexData,
                                          style: fluentMono(
                                            size: FluentFontSizes.bodyXs,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );

        if (isWide) {
          return Row(
            children: [
              SizedBox(width: 340, child: leftPanel),
              const FluentDivider.vertical(),
              Expanded(child: logPanel),
            ],
          );
        }
        const dividerHeight = 6.0;
        final availableHeight = (constraints.maxHeight - dividerHeight).clamp(
          0.0,
          constraints.maxHeight,
        );
        final maxLogHeight = (availableHeight * 0.65).clamp(0.0, _logMaxHeight);
        final minLogHeight = _logMinHeight.clamp(0.0, maxLogHeight);
        final logHeight = _logHeight.clamp(minLogHeight, maxLogHeight);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: leftPanel),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => setState(() {
                _logHeight = (logHeight - d.delta.dy).clamp(
                  minLogHeight,
                  maxLogHeight,
                );
              }),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeRow,
                child: Container(
                  height: dividerHeight,
                  color: tokens.bgHover,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 3,
                      decoration: BoxDecoration(
                        color: tokens.borderDefault,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: logHeight, child: logPanel),
          ],
        );
      },
    );
  }

  Widget _hexField(
    String label,
    TextEditingController ctrl,
    int maxLen,
    FluentDesignTokens tokens,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        FluentTextBox(
          controller: ctrl,
          height: 28,
          mono: true,
          textAlign: TextAlign.center,
          fontSize: FluentFontSizes.bodyCompact,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          inputFormatters: [
            LengthLimitingTextInputFormatter(maxLen),
            FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
          ],
        ),
      ],
    );
  }

  Widget _numField(
    String label,
    TextEditingController ctrl,
    FluentDesignTokens tokens,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        FluentTextBox(
          controller: ctrl,
          height: 28,
          textAlign: TextAlign.center,
          fontSize: FluentFontSizes.bodyCompact,
          keyboardType: TextInputType.number,
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
      ],
    );
  }

  TextStyle _labelStyle(FluentDesignTokens tokens) => fluentText(
    size: FluentFontSizes.bodySm,
    color: tokens.textSecondary,
  );
}
