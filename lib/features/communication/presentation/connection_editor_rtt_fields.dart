part of 'connection_editor.dart';

/// RTT 接口表单字段模块（从 [ConnectionEditor] 拆离以提升单接口维护局部性）。
extension _ConnectionEditorRttFields on _ConnectionEditorState {
  List<Widget> _rttFields() {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    return [
      _sectionLabel(l10n.rttSectionBackend),
      CoreListenableBuilder(
        listenable: widget.runtime,
        builder: (context, _) {
          final scan = widget.runtime.interfaceScan;
          final rttScan = scan?.rtt;
          final jlinkHint = scan == null
              ? l10n.rttHintDetectingDll
              : rttScan!.hasJlinkDll
              ? l10n.rttHintDllDetected(
                  rttScan.jlinkVersionHint != null
                      ? ' ${rttScan.jlinkVersionHint}'
                      : '',
                )
              : l10n.rttHintDllNotFound;
          final probeRsHint = scan == null
              ? l10n.rttHintDetecting
              : rttScan!.hasProbeRs
              ? l10n.rttHintProbesReady(rttScan.probes.length)
              : l10n.rttHintSidecarMissing;
          return _labeledField(
            l10n.rttFieldBackendMode,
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
                        label: '${l10n.rttBackendJlinkDll} $jlinkHint',
                      ),
                      FluentComboItem<String>(
                        value: RttBackendKind.probeRs.name,
                        label: '${l10n.rttBackendProbeRs} $probeRsHint',
                      ),
                      FluentComboItem<String>(
                        value: RttBackendKind.tcpServer.name,
                        label: l10n.rttBackendTcpServerDetail,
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
                    tooltip: l10n.rttRefreshProbeStatusTooltip,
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
        _sectionLabel(l10n.rttSectionLocalServerParams),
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
              child: _field(
                'rttTcpHost',
                l10n.connFieldRemoteHost,
                hintText: '127.0.0.1',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                'rttTcpPort',
                l10n.connFieldRemotePort,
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
              ? l10n.rttSectionJlinkProbeTarget
              : l10n.rttSectionProbeRsProbeTarget,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _labeledField(
                l10n.rttFieldTargetDevice,
                Row(
                  children: [
                    Expanded(
                      child: FluentTextBox(
                        key: const ValueKey('connection-rttTargetDevice'),
                        controller: _fields['rttTargetDevice']!,
                        expand: true,
                        height: _ConnectionEditorState._controlHeight,
                        placeholder: l10n.rttFieldTargetDeviceHint,
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: _ConnectionEditorState._controlHeight,
                      height: _ConnectionEditorState._controlHeight,
                      child: FluentButton.icon(
                        key: const ValueKey('connection-rtt-device-picker'),
                        icon: FluentAppIcons.list,
                        tooltip: l10n.rttPickDeviceTooltip,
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
                l10n.rttFieldProbeSerialOptional,
                hintText: l10n.rttFieldProbeSerialHint,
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
                label: l10n.rttFieldDebugInterface,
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
                    label: l10n.rttFieldDebugSpeed,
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
                l10n.rttFieldJlinkDllPathOptional,
                hintText: detected != null && detected.isNotEmpty
                    ? l10n.rttFieldJlinkDllAutoDetected(detected)
                    : l10n.rttFieldJlinkDllAutoHint,
                optional: true,
              );
            },
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: _checkboxRow(
              label: l10n.rttFieldHotAttach,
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
                    ? l10n.rttAutoFirstProbe
                    : l10n.rttAutoFirstProbeCount(probes.length),
                for (final probe in probes) probe.selector: probe.displayLabel,
                if (current.isNotEmpty &&
                    !probes.any((p) => p.selector == current))
                  current: l10n.rttProbeSelectedPrefix(current),
              };
              final selectedProbe = probes
                  .where((p) => p.selector == current)
                  .firstOrNull;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _dropdownField(
                    key: const ValueKey('connection-rtt-probers-probe'),
                    label: l10n.rttFieldDiscoveredProbes,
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
                      label: l10n.rttFieldHotAttach,
                      value: _rttHotAttach,
                      onChanged: (value) =>
                          _updateState(() => _rttHotAttach = value),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _checkboxRow(
                      label: '窗口失焦时自动释放探针（供 Keil 等外部烧录）',
                      value: _rttReleaseProbeOnBlur,
                      onChanged: (value) =>
                          _updateState(() => _rttReleaseProbeOnBlur = value),
                    ),
                  ),
                  if (selectedProbe?.isJlink == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.rttProbeRsJlinkWarning,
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
        const SizedBox(height: 10),
        _labeledField(
          '烧录固件路径（可选）',
          Row(
            children: [
              Expanded(
                child: FluentTextBox(
                  key: const ValueKey('connection-rttFirmwarePath'),
                  controller: _fields['rttFirmwarePath']!,
                  expand: true,
                  height: _ConnectionEditorState._controlHeight,
                  placeholder: '留空则工具栏烧录按键禁用，支持 .elf / .axf / .hex / .bin',
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: _ConnectionEditorState._controlHeight,
                height: _ConnectionEditorState._controlHeight,
                child: FluentButton.icon(
                  key: const ValueKey('connection-rtt-firmware-picker'),
                  icon: FluentAppIcons.folderOpen,
                  tooltip: '选择烧录固件文件',
                  variant: FluentButtonVariant.standard,
                  size: FluentButtonSize.lg,
                  onPressed: () => unawaited(_pickRttFirmwareFile()),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: _checkboxRow(
          label: _rttBackend == RttBackendKind.tcpServer
              ? l10n.rttAutoReconnectTcp
              : l10n.rttAutoReconnectUsb,
          value: _rttAutoReconnect,
          onChanged: (value) => _updateState(() => _rttAutoReconnect = value),
        ),
      ),
      const SizedBox(height: 10),
      _sectionLabel(l10n.rttSectionControlBlockChannels),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: _dropdownField(
              key: const ValueKey('connection-rtt-cb-mode'),
              label: l10n.rttFieldCbLocation,
              value: _rttCbMode.name,
              items: [
                for (final mode in RttControlBlockMode.values)
                  FluentComboItem<String>(
                    value: mode.name,
                    label: mode.localizedLabel(l10n),
                  ),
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
              l10n.rttFieldUpChannel,
              hintText: '0',
              number: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              'rttDownChannel',
              l10n.rttFieldDownChannel,
              hintText: '0',
              number: true,
            ),
          ),
        ],
      ),
      if (_rttCbMode == RttControlBlockMode.exact) ...[
        const SizedBox(height: 10),
        _field(
          'rttCbAddr',
          l10n.rttFieldCbAddressHex,
          hintText: l10n.rttFieldCbAddressHint,
        ),
      ] else if (_rttCbMode == RttControlBlockMode.range) ...[
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _field(
                'rttCbAddr',
                l10n.rttFieldScanStartAddr,
                hintText: '0x20000000',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                'rttCbRangeSize',
                l10n.rttFieldScanSize,
                hintText: '0x20000',
              ),
            ),
          ],
        ),
      ] else if (_rttCbMode == RttControlBlockMode.elf) ...[
        const SizedBox(height: 10),
        _field(
          'rttElfPath',
          l10n.rttFieldElfPath,
          hintText: l10n.rttFieldElfPathHint,
        ),
        if (_rttBackend == RttBackendKind.tcpServer)
          Text(
            l10n.rttElfServerNote,
            style: TextStyle(color: tokens.statusWarning),
          ),
      ],
    ];
  }

  Future<void> _pickRttFirmwareFile() async {
    final picked = await FileDialogs.openFile(
        filter: const FileDialogFilter(
          '固件文件 (.elf / .axf / .hex / .bin)',
          ['elf', 'axf', 'hex', 'ihex', 'bin'],
        ),
    );
    if (!mounted || picked == null || picked.path.trim().isEmpty) return;
    _updateState(() {
      _fields['rttFirmwarePath']!.text = picked.path.trim();
    });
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
