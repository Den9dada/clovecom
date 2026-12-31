/// 跨包结构化本地化消息：保留中文 [fallback] 以兼容 CLI、日志与既有测试，
/// GUI 展示层可根据 [code] 与 [params] 映射为当前语言的 ARB 文案。
class CoreMessage {
  const CoreMessage(
    this.code, {
    required this.fallback,
    this.params = const <String, Object?>{},
  });

  final String code;
  final String fallback;
  final Map<String, Object?> params;

  @override
  String toString() => fallback;
}

/// 可携带结构化 [CoreMessage] 的错误/异常接口，便于 GUI 统一本地化。
abstract interface class LocalizableCoreError {
  CoreMessage get coreMessage;
}

/// 携带结构化 [CoreMessage] 的通用核心异常。
class CoreLocalizedException implements Exception, LocalizableCoreError {
  const CoreLocalizedException(this.coreMessage);

  @override
  final CoreMessage coreMessage;

  @override
  String toString() => coreMessage.fallback;
}

/// 跨包共享的结构化消息码。
abstract final class CoreMessageCodes {
  static const String connectionIdEmpty = 'core.connection.id_empty';
  static const String connectionNameEmpty = 'core.connection.name_empty';
  static const String flowControlInvalid = 'core.connection.flow_control_invalid';
  static const String udpPeerInvalid = 'core.connection.udp_peer_invalid';
  static const String serialConfigInvalid = 'core.connection.serial_config_invalid';
  static const String networkConfigInvalid = 'core.connection.network_config_invalid';
  static const String hexParseInvalid = 'core.binary.hex_parse_invalid';
  static const String protocolInUse = 'core.protocol.in_use';
  static const String configLoadFailed = 'core.config.load_failed';
  static const String configSaveFailed = 'core.config.save_failed';
}
