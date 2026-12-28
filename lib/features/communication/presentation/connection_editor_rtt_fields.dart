part of 'connection_editor.dart';

/// RTT 接口表单字段模块（从 [ConnectionEditor] 拆离以提升单接口维护局部性）。
extension _ConnectionEditorRttFields on _ConnectionEditorState {
  List<Widget> _rttFields() {
    final tokens = context.fluentTokens;
    return [
      _sectionLabel('驱动后端'),
      CoreListenableBuilder(
        listenable: widget.runtime,
        builder: (context, _) {
          final scan = widget.runtime.interfaceScan;
          final rttScan = scan?.rtt;
          final jlinkHint = scan == null
              ? '（正在检测本机 DLL...）'
              : rttScan!.hasJlinkDll
              ? '（推荐 · 已探测本机 DLL${rttScan.jlinkVersionHint != null ? ' ${rttScan.jlinkVersionHint}' : ''}）'
              : '（未检测到本机 DLL）';
          final probeRsHint = scan == null
              ? '（正在检测...）'
              : rttScan!.hasProbeRs
              ? '（已就绪 · ${rttScan.probes.length} 个探针）'
              : '（未检测到 Sidecar）';
          return _labeledField(
            '连接方式',
            Row(
              children: [
                Expanded(
                  child: FluentComboBox<String>(
                    key: const ValueKey('connection-rtt-backend'),
                    value: _rttBackend.name,
                    expand: true,
                    height: _ConnectionEditorState._controlHeight,
                    items: [
                      FluentComboItem<String>(
                        value: RttBackendKind.jlinkDll.name,
                        label: 'J-Link DLL 直连 $jlinkHint',
                      ),
                      FluentComboItem<String>(
                        value: RttBackendKind.probeRs.name,
                        label: 'probe-rs 多探针 $probeRsHint',
                      ),
                      FluentComboItem<String>(
                        value: RttBackendKind.tcpServer.name,
                        label: '本地 RTT Server (TCP · 支持 IDE 调试共存)',
                      ),
                    ],
                    onChanged: (value) => _updateState(
                      () => _rttBackend = RttBackendKind.values.byName(value),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: _ConnectionEditorState._controlHeight,
                  height: _ConnectionEditorState._controlHeight,
                  child: FluentButton.icon(
                    icon: FluentAppIcons.refresh,
                    tooltip: '刷新探针与 DLL 探测状态',
                    variant: FluentButtonVariant.standard,
                    size: FluentButtonSize.lg,
                    onPressed: widget.runtime.refreshInterfaceAvailability,
                  ),
                ),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 10),
      if (_rttBackend == RttBackendKind.tcpServer) ...[
        _sectionLabel('本地 RTT Server 参数'),
        Row(
          children: [
            FluentButton(
              size: FluentButtonSize.sm,
              label: 'J-Link (:19021)',
              onPressed: () => _updateState(() {
                _fields['rttTcpHost']!.text = '127.0.0.1';
                _fields['rttTcpPort']!.text = '19021';
              }),
            ),
            const SizedBox(width: 8),
            FluentButton(
              size: FluentButtonSize.sm,
              label: 'OpenOCD (:9090)',
              onPressed: () => _updateState(() {
                _fields['rttTcpHost']!.text = '127.0.0.1';
                _fields['rttTcpPort']!.text = '9090';
              }),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _field('rttTcpHost', '远端地址', hintText: '127.0.0.1'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                'rttTcpPort',
                '远端端口',
                hintText: '19021',
                number: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
      ] else ...[
        _sectionLabel(
          _rttBackend == RttBackendKind.jlinkDll
              ? 'J-Link 探针与目标'
              : 'probe-rs 探针与目标',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _labeledField(
                '目标芯片型号',
                Row(
                  children: [
                    Expanded(
                      child: FluentTextBox(
                        key: const ValueKey('connection-rttTargetDevice'),
                        controller: _fields['rttTargetDevice']!,
                        expand: true,
                        height: _ConnectionEditorState._controlHeight,
                        placeholder: '例如 STM32F407VG',
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: _ConnectionEditorState._controlHeight,
                      height: _ConnectionEditorState._controlHeight,
                      child: FluentButton.icon(
                        key: const ValueKey('connection-rtt-device-picker'),
                        icon: FluentAppIcons.list,
                        tooltip: '从芯片库选择目标芯片',
                        variant: FluentButtonVariant.standard,
                        size: FluentButtonSize.lg,
                        onPressed: () => unawaited(_pickRttTargetDevice()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                'rttProbeSerial',
                '探针序列号（可选）',
                hintText: '留空自动连接首个探针',
                optional: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _dropdownField(
                label: '调试接口',
                value: _rttDebugInterface.name,
                items: [
                  for (final iface in RttDebugInterface.values)
                    FluentComboItem<String>(
                      value: iface.name,
                      label: iface.label,
                    ),
                ],
                onChanged: (value) => _updateState(
                  () => _rttDebugInterface = RttDebugInterface.values.byName(
                    value,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Builder(
                builder: (_) {
                  final currentSpeed =
                      int.tryParse(_fields['rttSpeedKhz']!.text.trim()) ?? 4000;
                  final speeds = <int>[
                    ...RttInterfaceParams.commonSpeedsKhz,
                    if (!RttInterfaceParams.commonSpeedsKhz.contains(
                      currentSpeed,
                    ))
                      currentSpeed,
                  ]..sort();
                  return _dropdownField(
                    key: const ValueKey('connection-rttSpeedKhz'),
                    label: '调试速率',
                    value: '$currentSpeed',
                    items: [
                      for (final speed in speeds)
                        FluentComboItem<String>(
                          value: '$speed',
                          label: RttInterfaceParams.formatSpeedLabel(speed),
                        ),
                    ],
                    onChanged: (value) => _updateState(
                      () => _fields['rttSpeedKhz']!.text = value,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        if (_rttBackend == RttBackendKind.jlinkDll) ...[
          const SizedBox(height: 10),
          CoreListenableBuilder(
            listenable: widget.runtime,
            builder: (context, _) {
              final detected = widget.runtime.interfaceScan?.rtt.jlinkDllPath;
              return _field(
                'rttJlinkDllPath',
                'JLink_x64.dll 路径（可选）',
                hintText: detected != null && detected.isNotEmpty
                    ? '已自动探测：$detected'
                    : '留空自动从本机 SEGGER 安装目录探测',
                optional: true,
              );
            },
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: _checkboxRow(
              label: '无侵入热挂接（连接时不复位目标芯片）',
              value: _rttHotAttach,
              onChanged: (value) => _updateState(() => _rttHotAttach = value),
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          CoreListenableBuilder(
            listenable: widget.runtime,
            builder: (context, _) {
              final rttScan = widget.runtime.interfaceScan?.rtt;
              final probes = rttScan?.probes ?? const [];
              final current = _value('rttProbeSerial');
              final options = <String, String>{
                '': probes.isEmpty
                    ? '自动连接首个可用探针'
                    : '自动连接首个可用探针（共 ${probes.length} 个）',
                for (final probe in probes) probe.selector: probe.displayLabel,
                if (current.isNotEmpty &&
                    !probes.any((p) => p.selector == current))
                  current: '已指定 · $current',
              };
              final selectedProbe = probes
                  .where((p) => p.selector == current)
                  .firstOrNull;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _dropdownField(
                    key: const ValueKey('connection-rtt-probers-probe'),
                    label: '已发现的调试探针（CMSIS-DAP / ST-Link / ESP-JTAG / WCH-Link）',
                    value: options.containsKey(current) ? current : '',
                    items: [
                      for (final e in options.entries)
                        FluentComboItem<String>(value: e.key, label: e.value),
                    ],
                    onChanged: (value) => _updateState(
                      () => _fields['rttProbeSerial']!.text = value,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _checkboxRow(
                      label: '无侵入热挂接（连接时不复位目标芯片）',
                      value: _rttHotAttach,
                      onChanged: (value) =>
                          _updateState(() => _rttHotAttach = value),
                    ),
                  ),
                  if (selectedProbe?.isJlink == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      '提示：probe-rs 连接 J-Link 需使用 Zadig 切换 WinUSB 驱动（会影响 Keil/Ozone）；如用官方驱动推荐切回「J-Link DLL 直连」。',
                      style: fluentText(
                        size: FluentFontSizes.bodyXs,
                        color: tokens.statusWarning,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ],
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: _checkboxRow(
          label: _rttBackend == RttBackendKind.tcpServer
              ? '断开后自动重连（IDE 重启 RTT Server 后自动续接）'
              : 'USB 断开后自动重连（重新接入 USB 后自动续接；烧录/复位默认自动续接）',
          value: _rttAutoReconnect,
          onChanged: (value) => _updateState(() => _rttAutoReconnect = value),
        ),
      ),
      const SizedBox(height: 10),
      _sectionLabel('RTT 控制块与通道'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: _dropdownField(
              key: const ValueKey('connection-rtt-cb-mode'),
              label: '控制块定位 (_SEGGER_RTT)',
              value: _rttCbMode.name,
              items: [
                for (final mode in RttControlBlockMode.values)
                  FluentComboItem<String>(value: mode.name, label: mode.label),
              ],
              onChanged: (value) => _updateState(
                () => _rttCbMode = RttControlBlockMode.values.byName(value),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              'rttUpChannel',
              'Up 通道',
              hintText: '0',
              number: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              'rttDownChannel',
              'Down 通道',
              hintText: '0',
              number: true,
            ),
          ),
        ],
      ),
      if (_rttCbMode == RttControlBlockMode.exact) ...[
        const SizedBox(height: 10),
        _field('rttCbAddr', '控制块地址 (Hex)', hintText: '例如 0x20001240'),
      ] else if (_rttCbMode == RttControlBlockMode.range) ...[
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _field('rttCbAddr', '扫描起始地址', hintText: '0x20000000'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field('rttCbRangeSize', '扫描大小', hintText: '0x20000'),
            ),
          ],
        ),
      ] else if (_rttCbMode == RttControlBlockMode.elf) ...[
        const SizedBox(height: 10),
        _field('rttElfPath', '固件 .elf 路径', hintText: '例如 build/firmware.elf'),
        if (_rttBackend == RttBackendKind.tcpServer)
          Text(
            '本地解析 _SEGGER_RTT，服务器须支持 SetRTTAddr 指令。',
            style: TextStyle(color: tokens.statusWarning),
          ),
      ],
    ];
  }

  Future<void> _pickRttTargetDevice() async {
    final picked = await showRttDevicePickerDialog(
      context: context,
      backend: _rttBackend,
      initialDevice: _value('rttTargetDevice'),
      jlinkDllPath: _value('rttJlinkDllPath'),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    _updateState(() {
      _fields['rttTargetDevice']!.text = picked;
    });
  }
}
