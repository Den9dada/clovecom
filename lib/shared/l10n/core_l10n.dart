import 'package:clovecom_core/clovecom_core.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';

/// 将 `clovecom_core` 枚举与结构化消息统一映射为当前语言的 UI 文案。
extension RttBackendKindL10n on RttBackendKind {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    RttBackendKind.jlinkDll => l10n.rttBackendJlinkDll,
    RttBackendKind.probeRs => l10n.rttBackendProbeRs,
    RttBackendKind.tcpServer => l10n.rttBackendTcpServer,
  };
}

extension RttControlBlockModeL10n on RttControlBlockMode {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    RttControlBlockMode.auto => l10n.rttControlBlockModeAuto,
    RttControlBlockMode.range => l10n.rttControlBlockModeRange,
    RttControlBlockMode.exact => l10n.rttControlBlockModeExact,
    RttControlBlockMode.elf => l10n.rttControlBlockModeElf,
  };
}

extension LuaScriptCategoryL10n on LuaScriptCategory {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    LuaScriptCategory.interaction => l10n.luaCategoryInteraction,
    LuaScriptCategory.general => l10n.luaCategoryGeneral,
  };
}

extension InterfaceKindL10n on InterfaceKind {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    InterfaceKind.serial => l10n.interfaceKindSerial,
    InterfaceKind.nic => l10n.interfaceKindNic,
    InterfaceKind.rtt => l10n.interfaceKindRtt,
  };
}

extension UdpModeL10n on UdpMode {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    UdpMode.unicast => l10n.udpModeUnicast,
    UdpMode.broadcast => l10n.udpModeBroadcast,
  };
}

extension LinkStateL10n on LinkState {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    LinkState.connecting => l10n.linkStateConnecting,
    LinkState.connected => l10n.linkStateConnected,
    LinkState.retrying => l10n.linkStateRetrying,
    LinkState.disconnected => l10n.linkStateDisconnected,
  };
}

/// 将 [CoreMessage] 映射为当前语言文案，未匹配时回退至 [CoreMessage.fallback]。
String localizeCoreMessage(AppLocalizations l10n, CoreMessage message) =>
    switch (message.code) {
      CoreMessageCodes.connectionIdEmpty => l10n.coreErrConnectionIdEmpty,
      CoreMessageCodes.connectionNameEmpty => l10n.coreErrConnectionNameEmpty,
      CoreMessageCodes.flowControlInvalid => l10n.coreErrFlowControlInvalid,
      CoreMessageCodes.udpPeerInvalid => l10n.coreErrUdpPeerInvalid,
      CoreMessageCodes.serialConfigInvalid => l10n.coreErrSerialConfigInvalid,
      CoreMessageCodes.networkConfigInvalid =>
        l10n.coreErrNetworkConfigInvalid,
      CoreMessageCodes.hexParseInvalid => l10n.coreErrHexParseInvalid,
      CoreMessageCodes.protocolInUse => l10n.coreErrProtocolInUse,
      _ => message.fallback,
    };

/// 将任意异常/错误对象转换为适合 GUI 展示的当前语言文本。
String localizeCoreError(BuildContext context, Object error) =>
    localizeCoreErrorWith(AppLocalizations.of(context), error);

/// 将纯 Dart 核心层或草稿校验输出的默认中文消息在非中文语言下转译为英文。
String localizeCoreText(AppLocalizations l10n, String text) {
  if (l10n.localeName == 'zh' || text.isEmpty) return text;
  var out = text;
  const exactAndPrefix = <(String, String)>[
    ('生成失败：', 'Generation failed: '),
    ('消息类型 ', 'Message type '),
    ('默认消息', 'Default Message'),
    ('帧尾定界需要首位帧头和末位从末尾定位的帧尾', 'Tail-delimited framing requires a leading header and a trailing end-anchored tail'),
    ('长度定界需要有效长度字段', 'Length-delimited framing requires a valid length field'),
    ('固定长度模式需要固定总帧长', 'Fixed-length framing requires a fixed total frame length'),
    ('协议至少需要一个消息类型', 'Protocol must have at least one message type'),
    ('消息类型名称不能为空', 'Message type name cannot be empty'),
    ('消息类型名称重复', 'Duplicate message type name'),
    ('消息类型嵌套或标识/名称重复：', 'Nested message type or duplicate ID/name: '),
    ('用于识别的固定字段必须位于可变载荷之前', 'Fixed identification fields must precede variable-length payload'),
    ('字段名称重复', 'Duplicate field name'),
    ('字段属性未知', 'Unknown field property'),
    ('字段索引越界', 'Field index out of range'),
    ('自动长度字段必须是无固定值的数据或跳过字段', 'Auto-length field must be a data or skip field without a fixed value'),
    ('实际偏移由报文长度确定', 'Actual offset is determined by frame length'),
    ('覆盖范围模式的帧长由字段值确定', 'Frame length in coverage mode is determined by field values'),
    ('总帧长无法由长度字段规则表达', 'Total frame length cannot be represented by the length field rule'),
    ('帧长无效', 'Invalid frame length'),
    ('请输入完整的十六进制字节', 'Enter complete hexadecimal bytes'),
    ('不支持的协议版本', 'Unsupported protocol version'),
    ('协议文件必须是 JSON 对象', 'Protocol file must be a JSON object'),
    ('解析协议不存在或尚未保存', 'Parser protocol not found or not saved'),
    ('消息类型不存在：', 'Message type not found: '),
    ('固定字节不匹配：', 'Fixed bytes mismatch: '),
    ('校验失败：', 'Checksum mismatch: '),
    ('数值不是有限值：', 'Value is not finite: '),
    ('协议草稿字段类型无效：', 'Invalid protocol draft field type: '),
    ('未知或只读的协议属性：', 'Unknown or read-only protocol property: '),
    ('片段地址重叠: ', 'Overlapping segment addresses: '),
    (' 字节数不匹配', ' byte count mismatch'),
    (' 必须为有限数值', ' must be a finite number'),
    (' 超出 float32 范围', ' exceeds float32 range'),
    (' 必须为整数', ' must be an integer'),
    (' 超出字段范围', ' exceeds field range'),
    (' 不是数值', ' is not a number'),
    ('：', ': '),
  ];
  for (final (zh, en) in exactAndPrefix) {
    if (out.contains(zh)) {
      out = out.replaceAll(zh, en);
    }
  }
  return out;
}

/// 将内置默认消息类型名在非中文环境下映射为英文显示名。
String localizeProtocolMessageName(AppLocalizations l10n, String name) =>
    l10n.localeName != 'zh' && name == '默认消息' ? 'Default Message' : name;

String localizeCoreErrorWith(AppLocalizations l10n, Object error) {
  if (error is LocalizableCoreError) {
    return localizeCoreMessage(l10n, error.coreMessage);
  }
  if (error is CoreMessage) {
    return localizeCoreMessage(l10n, error);
  }
  final raw = error is FormatException
      ? error.message
      : error is StateError
      ? error.message
      : error.toString();
  final mapped = switch (raw) {
    '连接标识不能为空' => l10n.coreErrConnectionIdEmpty,
    '连接名称不能为空' || '数据源名称不能为空' => l10n.coreErrConnectionNameEmpty,
    '流控模式无效' => l10n.coreErrFlowControlInvalid,
    'UDP 固定对端必须包含有效地址和端口' => l10n.coreErrUdpPeerInvalid,
    '串口配置无效' => l10n.coreErrSerialConfigInvalid,
    '网络地址或端口无效' => l10n.coreErrNetworkConfigInvalid,
    _ => null,
  };
  if (mapped != null) return mapped;
  return localizeCoreText(l10n, raw);
}
