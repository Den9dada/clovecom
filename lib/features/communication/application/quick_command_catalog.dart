import 'dart:async';
import 'dart:convert';

import 'package:clovecom_core/features/communication/application/communication_configuration_store.dart';
import 'package:clovecom_core/shared/platform/configuration_file.dart';
import 'package:flutter/foundation.dart';

import '../../protocol_editor/protocol_editor.dart';
import 'communication_sessions.dart'
    show CommunicationNoticeKind, QuickCommandKind, SessionSendChecksum;
import 'session_send_codec.dart';

/// 快捷指令排序方式。
enum QuickCommandSortMode { nameAsc, nameDesc, kind }

/// 快捷指令条目（支持字符串、十六进制、文件数据源及批量发送配置）。
class SessionQuickCommand {
  const SessionQuickCommand({
    required this.name,
    required this.payload,
    QuickCommandKind? kind,
    bool hex = false,
    this.appendCR = false,
    this.appendLF = false,
    this.checksum = SessionSendChecksum.none,
    this.filePath,
    this.protocolId,
    this.enabled = false,
    this.delayMs = 500,
    this.repeatCount = 1,
  }) : kind = kind ?? (hex ? QuickCommandKind.hex : QuickCommandKind.text);

  final String name;
  final String payload;
  final QuickCommandKind kind;
  final bool appendCR;
  final bool appendLF;
  final SessionSendChecksum checksum;

  /// 文件数据源的本地文件路径（仅 `kind == QuickCommandKind.file` 时有效）。
  final String? filePath;

  /// 文件发送所选交互协议 ID（关联 `ProtocolLibrary` 中的交互协议）。
  final String? protocolId;

  /// 是否参与批量发送。
  final bool enabled;

  /// 批量发送时该条指令发送后的延迟（毫秒）。
  final int delayMs;

  /// 批量发送时该条指令的重复发送次数（至少为 1）。
  final int repeatCount;

  bool get hex => kind == QuickCommandKind.hex;
  bool get isFile => kind == QuickCommandKind.file;

  /// 展示名称：名称留空时按从上往下的固定序号（01、02...）作为默认名称。
  String displayName(int index) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return (index + 1).toString().padLeft(2, '0');
  }

  SessionQuickCommand copyWith({
    String? name,
    String? payload,
    QuickCommandKind? kind,
    bool? appendCR,
    bool? appendLF,
    SessionSendChecksum? checksum,
    String? filePath,
    String? protocolId,
    bool? enabled,
    int? delayMs,
    int? repeatCount,
  }) => SessionQuickCommand(
    name: name ?? this.name,
    payload: payload ?? this.payload,
    kind: kind ?? this.kind,
    appendCR: appendCR ?? this.appendCR,
    appendLF: appendLF ?? this.appendLF,
    checksum: checksum ?? this.checksum,
    filePath: filePath ?? this.filePath,
    protocolId: protocolId ?? this.protocolId,
    enabled: enabled ?? this.enabled,
    delayMs: delayMs ?? this.delayMs,
    repeatCount: repeatCount ?? this.repeatCount,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'kind': kind.name,
    'payload': payload,
    'appendCR': appendCR,
    'appendLF': appendLF,
    'checksum': checksum.name,
    if (filePath != null) 'filePath': filePath,
    if (protocolId != null) 'protocolId': protocolId,
    'enabled': enabled,
    'delayMs': delayMs,
    'repeatCount': repeatCount,
  };

  static SessionQuickCommand? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final payload = raw['payload'];
    if (name is! String || payload is! String) return null;
    final rawKind = raw['kind'];
    final kind = QuickCommandKind.values
        .where((value) => value.name == rawKind)
        .firstOrNull;
    if (kind == null) return null;
    final rawChecksum = raw['checksum'];
    final checksum = rawChecksum is String
        ? SessionSendChecksum.values.firstWhere(
            (v) => v.name == rawChecksum,
            orElse: () => SessionSendChecksum.none,
          )
        : SessionSendChecksum.none;
    final rawDelay = raw['delayMs'];
    final delayMs = rawDelay is num ? rawDelay.toInt().clamp(0, 3600000) : 500;
    final rawRepeat = raw['repeatCount'];
    final repeatCount = rawRepeat is num
        ? rawRepeat.toInt().clamp(1, 999999)
        : 1;
    return SessionQuickCommand(
      name: name,
      payload: payload,
      kind: kind,
      appendCR: raw['appendCR'] is bool ? raw['appendCR'] as bool : false,
      appendLF: raw['appendLF'] is bool ? raw['appendLF'] as bool : false,
      checksum: checksum,
      filePath: raw['filePath'] is String ? raw['filePath'] as String : null,
      protocolId: raw['protocolId'] is String
          ? raw['protocolId'] as String
          : null,
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : false,
      delayMs: delayMs,
      repeatCount: repeatCount,
    );
  }
}

/// 工作区级快捷指令目录深模块：
/// 统一持有快捷指令列表、独立持久化防抖、协议引用校验与删除联动解绑。
class QuickCommandCatalog extends ChangeNotifier {
  QuickCommandCatalog({
    this.store,
    ProtocolLibrary? protocolLibrary,
    void Function(String message, {required CommunicationNoticeKind kind})?
    onNotice,
  }) : _onNotice = onNotice {
    if (protocolLibrary != null) {
      attachProtocolLibrary(protocolLibrary);
    }
    ready = _restore();
  }

  final CommunicationConfigurationStore? store;
  void Function(String message, {required CommunicationNoticeKind kind})?
  _onNotice;

  final _commands = <SessionQuickCommand>[];
  Timer? _persisting;
  Future<void> _write = Future.value();
  bool _disposed = false;
  String? outputError;
  late final Future<void> ready;

  ProtocolLibrary? _protocolLibrary;
  VoidCallback? _unregisterProtocolRef;
  StreamSubscription<ProtocolDeletedEvent>? _protocolDeletedSub;

  List<SessionQuickCommand> get commands => List.unmodifiable(_commands);

  void setNoticeSink(
    void Function(String message, {required CommunicationNoticeKind kind})?
    onNotice,
  ) {
    _onNotice = onNotice;
  }

  void attachProtocolLibrary(ProtocolLibrary? library) {
    if (identical(_protocolLibrary, library)) return;
    _detachProtocolLibrary();
    _protocolLibrary = library;
    if (library != null) {
      _unregisterProtocolRef = library.registerReferenceCheck(
        referencesProtocol,
      );
      _protocolDeletedSub = library.onProtocolDeleted.listen(
        _handleProtocolDeleted,
      );
    }
  }

  void _detachProtocolLibrary() {
    _unregisterProtocolRef?.call();
    _unregisterProtocolRef = null;
    unawaited(_protocolDeletedSub?.cancel());
    _protocolDeletedSub = null;
    _protocolLibrary = null;
  }

  bool referencesProtocol(String protocolId) =>
      _commands.any((cmd) => cmd.isFile && cmd.protocolId == protocolId);

  void _handleProtocolDeleted(ProtocolDeletedEvent event) {
    if (_disposed || !event.isInteraction) return;
    var cleared = 0;
    for (var i = 0; i < _commands.length; i++) {
      final cmd = _commands[i];
      if (cmd.isFile && cmd.protocolId == event.id) {
        _commands[i] = SessionQuickCommand(
          name: cmd.name,
          payload: cmd.payload,
          kind: cmd.kind,
          appendCR: cmd.appendCR,
          appendLF: cmd.appendLF,
          checksum: cmd.checksum,
          filePath: cmd.filePath,
          protocolId: null,
          enabled: cmd.enabled,
          delayMs: cmd.delayMs,
          repeatCount: cmd.repeatCount,
        );
        cleared++;
      }
    }
    if (cleared > 0) {
      _changed();
      _onNotice?.call(
        '协议「${event.name}」已删除，$cleared 条文件快捷指令需重新选择协议',
        kind: CommunicationNoticeKind.warning,
      );
    }
  }

  Future<void> _restore() async {
    final s = store;
    if (s == null) return;
    try {
      final raw = await s.read();
      if (_disposed || raw == null) return;
      final stored = decodeQuickCommandsJson(raw);
      _commands
        ..clear()
        ..addAll(stored);
      notifyListeners();
    } catch (error) {
      if (!_disposed) {
        outputError = '快捷指令配置读取失败：$error';
        notifyListeners();
      }
    }
  }

  void add(SessionQuickCommand command) {
    _commands.add(command);
    _changed();
  }

  void update(int index, SessionQuickCommand command) {
    if (index < 0 || index >= _commands.length) return;
    _commands[index] = command;
    _changed();
  }

  void remove(int index) {
    if (index < 0 || index >= _commands.length) return;
    _commands.removeAt(index);
    _changed();
  }

  void removeMany(Iterable<int> indices) {
    final valid =
        indices
            .where((i) => i >= 0 && i < _commands.length)
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    if (valid.isEmpty) return;
    for (final index in valid) {
      _commands.removeAt(index);
    }
    _changed();
  }

  void clear() {
    if (_commands.isEmpty) return;
    _commands.clear();
    _changed();
  }

  void sort(QuickCommandSortMode mode) {
    if (_commands.length < 2) return;
    _commands.sort(
      (a, b) => switch (mode) {
        QuickCommandSortMode.nameAsc => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        QuickCommandSortMode.nameDesc => b.name.toLowerCase().compareTo(
          a.name.toLowerCase(),
        ),
        QuickCommandSortMode.kind => () {
          final byKind = a.kind.index.compareTo(b.kind.index);
          if (byKind != 0) return byKind;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        }(),
      },
    );
    _changed();
  }

  void replaceAll(List<SessionQuickCommand> commands) {
    _commands
      ..clear()
      ..addAll(commands);
    _changed();
  }

  void appendAll(List<SessionQuickCommand> commands) {
    if (commands.isEmpty) return;
    _commands.addAll(commands);
    _changed();
  }

  Future<void> saveNow() async {
    if (store == null || _disposed) return;
    _persisting?.cancel();
    _persisting = null;
    await _writeCommands();
  }

  Future<void> flush() async {
    if (_persisting?.isActive == true) {
      _persisting!.cancel();
      _writeCommands();
    }
    await _write;
  }

  void _changed() {
    if (_disposed) return;
    if (store != null) {
      _persisting?.cancel();
      _persisting = Timer(const Duration(milliseconds: 500), _writeCommands);
    }
    notifyListeners();
  }

  Future<void> _writeCommands() {
    final s = store;
    if (s == null) return Future<void>.value();
    final snapshot = List<SessionQuickCommand>.unmodifiable(_commands);
    final write = _write.then((_) async {
      final existing = await s.read();
      if (existing != null) {
        decodeQuickCommandsJson(existing);
      }
      await s.write(encodeQuickCommandsJson(snapshot));
    });
    _write = write.catchError((Object error) {
      if (_disposed) return;
      outputError = '快捷指令配置保存失败：$error';
      notifyListeners();
    });
    return write;
  }

  @override
  void dispose() {
    _disposed = true;
    _detachProtocolLibrary();
    unawaited(flush());
    super.dispose();
  }
}

/// 编码快捷指令列表为标准可导出的 JSON 文本。
String encodeQuickCommandsJson(List<SessionQuickCommand> commands) {
  return const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'commands': [for (final cmd in commands) cmd.toJson()],
  });
}

/// 解析当前版本的快捷指令配置文件。
List<SessionQuickCommand> decodeQuickCommandsJson(String raw) {
  final root = readConfigurationObject(
    jsonDecode(raw.replaceFirst(RegExp(r'^\uFEFF'), '')),
    name: '快捷指令配置',
    currentVersion: 1,
  );
  final rawList = root['commands'];
  if (rawList is! List) {
    throw const FormatException('快捷指令配置文件缺少 commands 列表');
  }

  return [
    for (final item in rawList)
      SessionQuickCommand.fromJson(item) ??
          (throw const FormatException('包含无效的快捷指令')),
  ];
}
