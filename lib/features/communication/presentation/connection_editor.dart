import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/shared/transport/connection_definition.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/platform/file_dialogs.dart';
import 'rtt_device_picker_dialog.dart';
import '../../../shared/platform/core_listenable_bridge.dart';

part 'connection_editor_rtt_fields.dart';

String connectionProtocolLabel(
  InterfaceProtocol p, [
  AppLocalizations? l10n,
]) => switch (p) {
  InterfaceProtocol.tcpClient => l10n?.connProtoTcpClient ?? 'TCP 客户端',
  InterfaceProtocol.tcpServer => l10n?.connProtoTcpServer ?? 'TCP 服务端',
  InterfaceProtocol.udp => 'UDP',
};

typedef ConnectionEndpoint = ({
  InterfaceKind kind,
  String address,
  String name,
});

class ConnectionEditor extends StatefulWidget {
  const ConnectionEditor({
    super.key,
    this.definition,
    required this.runtime,
    this.onError,
    this.tagColorField,
    required this.onSubmit,
    required this.builder,
  });

  final ConnectionDefinition? definition;
  final CommunicationRuntime runtime;
  final ValueChanged<Object>? onError;
  final Widget? tagColorField;
  final ValueChanged<ConnectionDefinition> onSubmit;
  final Widget Function(VoidCallback connect, Widget fields) builder;

  @override
  State<ConnectionEditor> createState() => _ConnectionEditorState();
}

class _ConnectionEditorState extends State<ConnectionEditor> {
  static final _interfaceParameterCards =
      <String, List<Widget> Function(_ConnectionEditorState)>{
        'serial': (editor) => editor._serialFields(),
        'tcpClient': (editor) => editor._tcpClientFields(),
        'tcpServer': (_) => const [],
        'udp': (editor) => editor._udpFields(),
      };
  final _serialForm = GlobalKey<FormState>();
  final _networkForm = GlobalKey<FormState>();
  final _rttForm = GlobalKey<FormState>();
  final _serialScroll = ScrollController();
  final _networkScroll = ScrollController();
  final _rttScroll = ScrollController();
  late int _tabIndex;

  bool get _isSerial => _tabIndex == 0;
  bool get _isRtt => _tabIndex == 2;
  final Map<String, TextEditingController> _fields = {};
  late String _networkKind;
  final _networkBindings = <String, ({String? nic, String localPort})>{};
  bool _carryNicToNextProtocol = false;
  late String _parity;
  late String _flow;
  late bool _autoReconnect;
  late bool _broadcast;
  late RttBackendKind _rttBackend;
  late RttDebugInterface _rttDebugInterface;
  late RttControlBlockMode _rttCbMode;
  late bool _rttHotAttach;
  late bool _rttReleaseProbeOnBlur;
  late bool _rttAutoReconnect;

  @override
  void initState() {
    super.initState();
    final d = widget.definition;
    final serial = d?.serial;
    final rtt = d?.rtt;
    final isSerial = d == null ? true : d.isSerial;
    final isRtt = d?.isRtt ?? false;
    _tabIndex = isRtt ? 2 : (isSerial ? 0 : 1);
    _networkKind = d?.protocol?.name ?? 'tcpClient';
    _networkBindings.addAll({
      'tcpClient': (
        nic: d != null && !d.isSerial && !d.isRtt ? d.tcpClient.nicKey : null,
        localPort: '${d?.tcpClient.localPort ?? 0}',
      ),
      'tcpServer': (
        nic: d != null && !d.isSerial && !d.isRtt ? d.tcpServer.nicKey : null,
        localPort: '${d?.tcpServer.localPort ?? 0}',
      ),
      'udp': (
        nic: d != null && !d.isSerial && !d.isRtt ? d.udp.nicKey : null,
        localPort: '${d?.udp.localPort ?? 0}',
      ),
    });
    _parity = serial?.parity.toString() ?? '0';
    _flow = serial?.flowControl ?? 'none';
    _autoReconnect = d?.tcpClient.autoReconnect ?? false;
    _broadcast = d?.udp.mode == UdpMode.broadcast;
    final defaultRttBackend =
        widget.runtime.interfaceScan?.rtt.recommendedBackend ??
        RttBackendKind.jlinkDll;
    _rttBackend = rtt?.backend ?? defaultRttBackend;
    _rttDebugInterface = rtt?.debugInterface ?? RttDebugInterface.swd;
    _rttCbMode = rtt?.controlBlockMode ?? RttControlBlockMode.auto;
    _rttHotAttach = rtt?.hotAttach ?? true;
    _rttReleaseProbeOnBlur = rtt?.releaseProbeOnBlur ?? false;
    _rttAutoReconnect = rtt?.autoReconnect ?? true;
    final initial = {
      'name': d?.name ?? '',
      'port': serial?.serialPort ?? '',
      'baud': '${serial?.baudRate ?? 115200}',
      'dataBits': '${serial?.dataBits ?? 8}',
      'stopBits': '${serial?.stopBits ?? 1}',
      'nic': switch (d?.protocol) {
        InterfaceProtocol.tcpClient => d!.tcpClient.nicKey,
        InterfaceProtocol.tcpServer => d!.tcpServer.nicKey,
        InterfaceProtocol.udp => d!.udp.nicKey,
        _ => '',
      },
      'localPort':
          '${switch (d?.protocol) {
            InterfaceProtocol.tcpClient => d!.tcpClient.localPort,
            InterfaceProtocol.tcpServer => d!.tcpServer.localPort,
            InterfaceProtocol.udp => d!.udp.localPort,
            _ => 0,
          }}',
      'host': d?.tcpClient.remoteHost ?? '127.0.0.1',
      'remotePort': '${d?.tcpClient.remotePort ?? 9000}',
      'unicastHost': d?.udp.unicastHost ?? '',
      'unicastPort': '${d?.udp.unicastPort ?? 9000}',
      'broadcastHost': d?.udp.broadcastHost ?? '255.255.255.255',
      'broadcastPort': '${d?.udp.broadcastPort ?? 9000}',
      'rttProbeSerial': rtt?.probeSerial ?? '',
      'rttTargetDevice': rtt?.targetDevice ?? '',
      'rttSpeedKhz': '${rtt?.speedKhz ?? 4000}',
      'rttJlinkDllPath': rtt?.jlinkDllPath ?? '',
      'rttTcpHost': rtt?.tcpHost ?? '127.0.0.1',
      'rttTcpPort': '${rtt?.tcpPort ?? 19021}',
      'rttCbAddr': rtt?.controlBlockAddress ?? '',
      'rttCbRangeSize': rtt?.controlBlockRangeSize ?? '0x20000',
      'rttElfPath': rtt?.elfPath ?? '',
      'rttFirmwarePath': rtt?.firmwarePath ?? '',
      'rttUpChannel': '${rtt?.upChannel ?? 0}',
      'rttDownChannel': '${rtt?.downChannel ?? 0}',
    };
    for (final e in initial.entries) {
      _fields[e.key] = TextEditingController(text: e.value);
    }
  }

  @override
  void dispose() {
    _serialScroll.dispose();
    _networkScroll.dispose();
    _rttScroll.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _fields[key]!.text.trim();
  int _number(String key) => int.parse(_value(key));
  String get _name {
    final name = _value('name');
    if (name.isNotEmpty) return name;
    if (_isSerial) return _value('port').toUpperCase();
    if (_isRtt) {
      return _buildRttParams().summaryLabel;
    }
    final protocol = connectionProtocolLabel(
      InterfaceProtocol.values.byName(_networkKind),
      context.l10n,
    );
    return '$protocol ${_value('nic')}'.trim();
  }

  RttInterfaceParams _buildRttParams() => RttInterfaceParams(
    backend: _rttBackend,
    probeSerial: _value('rttProbeSerial'),
    targetDevice: _value('rttTargetDevice'),
    debugInterface: _rttDebugInterface,
    speedKhz: int.tryParse(_value('rttSpeedKhz')) ?? 4000,
    jlinkDllPath: _value('rttJlinkDllPath'),
    hotAttach: _rttHotAttach,
    releaseProbeOnBlur: _rttReleaseProbeOnBlur,
    tcpHost: _value('rttTcpHost'),
    tcpPort: int.tryParse(_value('rttTcpPort')) ?? 19021,
    autoReconnect: _rttAutoReconnect,
    controlBlockMode: _rttCbMode,
    controlBlockAddress: _value('rttCbAddr'),
    controlBlockRangeSize: _value('rttCbRangeSize'),
    elfPath: _value('rttElfPath'),
    firmwarePath: _value('rttFirmwarePath'),
    upChannel: int.tryParse(_value('rttUpChannel')) ?? 0,
    downChannel: int.tryParse(_value('rttDownChannel')) ?? 0,
  );

  static const double _controlHeight = 34;

  Widget _labeledField(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: fluentText(
          size: FluentFontSizes.bodySm,
          weight: FontWeight.w500,
          color: context.fluentTokens.textSecondary,
        ),
      ),
      const SizedBox(height: 5),
      child,
    ],
  );

  Widget _sectionLabel(String title) {
    final tokens = context.fluentTokens;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Row(
        children: [
          Text(
            title,
            style: fluentText(
              size: FluentFontSizes.sectionLabel,
              weight: FontWeight.w600,
              letterSpacing: 0.6,
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 1, color: tokens.borderSubtle)),
        ],
      ),
    );
  }

  Widget _interfaceSelector({required bool serial}) => CoreListenableBuilder(
    listenable: widget.runtime,
    builder: (context, _) {
      final l10n = context.l10n;
      final scan = widget.runtime.interfaceScan;
      final address = _value(serial ? 'port' : 'nic');
      final options = serial
          ? <String, String>{
              for (final port in scan?.serialPorts ?? [])
                port.portName.toUpperCase(): l10n.connSerialPrefix(
                  port.displayText,
                ),
              '': l10n.connSerialManual,
            }
          : <String, String>{
              '': l10n.connFieldAutoSelect,
              for (final nic in scan?.nics ?? [])
                nic.ip: l10n.connNicPrefix(nic.label),
              if (address.isNotEmpty && !(scan?.containsNic(address) ?? false))
                address: l10n.connNicPrefix(address),
            };
      final lookup = serial ? address.toUpperCase() : address;
      return _labeledField(
        serial ? l10n.connSerialInterface : l10n.connNicInterface,
        Row(
          children: [
            Expanded(
              child: FluentComboBox<String>(
                key: ValueKey(
                  serial
                      ? 'connection-serial-interface'
                      : 'connection-network-interface',
                ),
                value: options.containsKey(lookup) ? lookup : '',
                expand: true,
                height: _controlHeight,
                items: [
                  for (final option in options.entries)
                    FluentComboItem<String>(
                      value: option.key,
                      label: option.value,
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _fields[serial ? 'port' : 'nic']!.text = value;
                    if (!serial) _carryNicToNextProtocol = true;
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: _controlHeight,
              height: _controlHeight,
              child: FluentButton.icon(
                icon: FluentAppIcons.refresh,
                tooltip: l10n.connRefreshInterfacesTooltip,
                variant: FluentButtonVariant.standard,
                size: FluentButtonSize.lg,
                onPressed: widget.runtime.refreshInterfaceAvailability,
              ),
            ),
          ],
        ),
      );
    },
  );

  void _rememberBinding() {
    _networkBindings[_networkKind] = (
      nic: _value('nic'),
      localPort: _value('localPort'),
    );
  }

  void _selectProtocol(String protocol) {
    _rememberBinding();
    _networkKind = protocol;
    final binding = _networkBindings[protocol]!;
    if (!_carryNicToNextProtocol && binding.nic != null) {
      _fields['nic']!.text = binding.nic!;
    }
    _carryNicToNextProtocol = false;
    _fields['localPort']!.text = binding.localPort;
  }

  int _localPort(String protocol) {
    final text = _networkBindings[protocol]!.localPort;
    final port = text.isEmpty ? 0 : int.tryParse(text);
    if (port == null || !isValidLocalPort(port)) {
      final l10n = context.l10n;
      throw FormatException(
        l10n.connLocalPortRangeError(
          connectionProtocolLabel(
            InterfaceProtocol.values.byName(protocol),
            l10n,
          ),
        ),
      );
    }
    return port;
  }

  Widget _field(
    String key,
    String label, {
    String? hintText,
    bool number = false,
    bool optional = false,
    bool readOnly = false,
  }) => _labeledField(
    label,
    FormField<String>(
      initialValue: _fields[key]!.text,
      validator: (_) {
        final l10n = context.l10n;
        final value = _fields[key]!.text.trim();
        if (value.isEmpty && !optional) return l10n.connFieldRequired(label);
        if (number && value.isNotEmpty && int.tryParse(value) == null) {
          return l10n.connFieldIntegerRequired;
        }
        return null;
      },
      builder: (field) => FluentTextBox(
        key: ValueKey('connection-$key'),
        controller: _fields[key],
        readOnly: readOnly,
        expand: true,
        height: _controlHeight,
        placeholder: hintText,
        errorText: field.errorText,
        keyboardType: number ? TextInputType.number : null,
        onChanged: (value) {
          field.didChange(value);
          if (key == 'port') setState(() {});
        },
      ),
    ),
  );

  void _submit() {
    final form = _isSerial
        ? _serialForm
        : (_isRtt ? _rttForm : _networkForm);
    if (form.currentState?.validate() != true) return;
    try {
      final id =
          widget.definition?.id ??
          'connection-${DateTime.now().microsecondsSinceEpoch}';
      ConnectionDefinition d;
      if (_isSerial) {
        final params = SerialInterfaceParams(
          serialPort: _value('port').toUpperCase(),
          baudRate: _number('baud'),
          dataBits: _number('dataBits'),
          stopBits: _number('stopBits'),
          parity: int.parse(_parity),
          flowControl: _flow,
        );
        final previous = widget.definition;
        d = previous?.isSerial == true
            ? previous!.withSerialParams(_name, params)
            : ConnectionDefinition.forSerial(
                id: id,
                name: _name,
                params: params,
              );
      } else if (_isRtt) {
        final params = _buildRttParams();
        final previous = widget.definition;
        d = previous?.isRtt == true
            ? previous!.withRttParams(_name, params)
            : ConnectionDefinition.forRtt(
                id: id,
                name: _name,
                params: params,
              );
      } else {
        _rememberBinding();
        final p = InterfaceProtocol.values.byName(_networkKind);
        final client = TcpClientPrefs(
          nicKey: _networkBindings['tcpClient']!.nic ?? '',
          localPort: _localPort('tcpClient'),
          remoteHost: _value('host'),
          remotePort: _number('remotePort'),
          autoReconnect: _autoReconnect,
        );
        final server = TcpServerPrefs(
          nicKey: _networkBindings['tcpServer']!.nic ?? '',
          localPort: _localPort('tcpServer'),
        );
        final udp = UdpPrefs(
          nicKey: _networkBindings['udp']!.nic ?? '',
          localPort: _localPort('udp'),
          mode: _broadcast ? UdpMode.broadcast : UdpMode.unicast,
          unicastHost: _value('unicastHost'),
          unicastPort: _number('unicastPort'),
          broadcastHost: _value('broadcastHost'),
          broadcastPort: _number('broadcastPort'),
        );
        d = ConnectionDefinition.network(
          id: id,
          name: _name,
          protocol: p,
          tcpClient: client,
          tcpServer: server,
          udp: udp,
        );
      }
      final invalid = widget.runtime.interfaceRegistry
          .driver(d.driverId)
          .validate(d);
      if (invalid != null) throw FormatException(invalid);
      widget.onSubmit(d);
    } catch (error) {
      final onError = widget.onError;
      if (onError == null) {
        showFluentToast('$error', kind: FluentToastKind.error);
      } else {
        onError(error);
      }
    }
  }

  Widget _dropdownField({
    Key? key,
    required String label,
    required String value,
    required List<FluentComboItem<String>> items,
    required ValueChanged<String> onChanged,
  }) => _labeledField(
    label,
    FluentComboBox<String>(
      key: key,
      value: value,
      expand: true,
      height: _controlHeight,
      items: items,
      onChanged: onChanged,
    ),
  );

  Widget _checkboxRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final tokens = context.fluentTokens;
    return Semantics(
      container: true,
      excludeSemantics: true,
      checked: value,
      label: label,
      button: true,
      child: FluentInteraction(
        showBorder: false,
        borderRadius: FluentRadius.mdBorder,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        onTap: () => onChanged(!value),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: value ? tokens.accentFill : tokens.bgElevated,
                borderRadius: FluentRadius.controlBorder,
                border: Border.all(
                  color: value ? tokens.accentFill : tokens.borderStrong,
                  width: 1.5,
                ),
              ),
              child: value
                  ? Icon(
                      FluentAppIcons.check,
                      size: 12,
                      color: tokens.accentFillFg,
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _protocolSelector() {
    final l10n = context.l10n;
    return _dropdownField(
      key: const ValueKey('connection-protocol'),
      label: l10n.connInterfaceProtocol,
      value: _networkKind,
      items: [
        for (final protocol in InterfaceProtocol.values)
          FluentComboItem<String>(
            value: protocol.name,
            label: connectionProtocolLabel(protocol, l10n),
          ),
      ],
      onChanged: (value) => setState(() => _selectProtocol(value)),
    );
  }

  List<Widget> _serialFields() {
    final l10n = context.l10n;
    return [
      _sectionLabel(l10n.connSerialInterface),
      _interfaceSelector(serial: true),
      const SizedBox(height: 10),
      _sectionLabel(l10n.connSectionBusAttributes),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(
              'port',
              l10n.connFieldSerialPort,
              hintText: l10n.connFieldSerialPortHint,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: _field('baud', l10n.connFieldBaudRate, number: true)),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field('dataBits', l10n.connFieldDataBits, number: true),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field('stopBits', l10n.connFieldStopBits, number: true),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _dropdownField(
              label: l10n.connFieldParity,
              value: _parity,
              items: [
                for (final entry in SerialInterfaceParams.parityLabels.entries)
                  FluentComboItem<String>(
                    value: '${entry.key}',
                    label: entry.value,
                  ),
              ],
              onChanged: (value) => setState(() => _parity = value),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _dropdownField(
              label: l10n.connFieldFlowControl,
              value: _flow,
              items: [
                for (final entry
                    in SerialInterfaceParams.flowControlLabels.entries)
                  FluentComboItem<String>(
                    value: entry.key,
                    label: entry.value,
                  ),
              ],
              onChanged: (value) => setState(() => _flow = value),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _networkFields() {
    final l10n = context.l10n;
    return [
      _interfaceSelector(serial: false),
      const SizedBox(height: 8),
      _protocolSelector(),
      const SizedBox(height: 8),
      _sectionLabel(l10n.connSectionLinkParams),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(
              'nic',
              l10n.connFieldLocalIp,
              hintText: l10n.connFieldAutoSelect,
              optional: true,
              readOnly: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              'localPort',
              l10n.connFieldLocalPortAuto,
              number: true,
              optional: true,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      ..._interfaceParameterCards[_networkKind]!(this),
    ];
  }

  List<Widget> _tcpClientFields() {
    final l10n = context.l10n;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _field('host', l10n.connFieldRemoteHost)),
          const SizedBox(width: 12),
          Expanded(
            child: _field('remotePort', l10n.connFieldRemotePort, number: true),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: _checkboxRow(
          label: l10n.connFieldAutoReconnect,
          value: _autoReconnect,
          onChanged: (value) => setState(() => _autoReconnect = value),
        ),
      ),
    ];
  }

  List<Widget> _udpFields() {
    final l10n = context.l10n;
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: _checkboxRow(
          label: l10n.connFieldUdpBroadcast,
          value: _broadcast,
          onChanged: (value) => setState(() => _broadcast = value),
        ),
      ),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(
              _broadcast ? 'broadcastHost' : 'unicastHost',
              l10n.connFieldDestHost,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(
              _broadcast ? 'broadcastPort' : 'unicastPort',
              l10n.connFieldDestPort,
              number: true,
            ),
          ),
        ],
      ),
    ];
  }

  void _updateState(VoidCallback fn) => setState(fn);

  Widget _tabButton(int index, String label) {
    final tokens = context.fluentTokens;
    final selected = _tabIndex == index;
    return Expanded(
      child: SizedBox(
        height: 28,
        child: FluentInteraction(
          selected: selected,
          semanticsButton: true,
          borderRadius: FluentRadius.mdBorder,
          onTap: () => setState(() => _tabIndex = index),
          child: Center(
            child: Text(
              label,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                weight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabForm(
    GlobalKey<FormState> key,
    ScrollController controller,
    List<Widget> fields,
  ) => Form(
    key: key,
    child: SingleChildScrollView(
      controller: controller,
      primary: false,
      // 右侧预留 14px 滚动条槽位，避免桌面滚动条覆盖表单控件与刷新按钮。
      padding: const EdgeInsets.fromLTRB(0, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: fields,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    return widget.builder(
      _submit,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _field(
                  'name',
                  l10n.connFieldSessionNameOptional,
                  hintText: l10n.connFieldSessionNameHint,
                  optional: true,
                ),
              ),
              if (widget.tagColorField case final field?) ...[
                const SizedBox(width: 12),
                SizedBox(width: 196, child: field),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Container(
            key: const ValueKey('connection-mode-tabs'),
            height: 36,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: tokens.bgSidebar,
              borderRadius: FluentRadius.overlayBorder,
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: [
                _tabButton(0, l10n.connTabSerial),
                _tabButton(1, l10n.connTabNetwork),
                _tabButton(2, 'RTT'),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                _tabForm(
                  _serialForm,
                  _serialScroll,
                  _interfaceParameterCards['serial']!(this),
                ),
                _tabForm(_networkForm, _networkScroll, _networkFields()),
                _tabForm(_rttForm, _rttScroll, _rttFields()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
