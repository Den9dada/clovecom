import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/serial_port_model.dart';
import '../../services/serial/serial_write_result.dart';
import '../io/recording.dart';
import 'communication_configuration_store.dart';
import 'communication_runtime.dart';
import 'quick_commands_store.dart';
import 'session_history.dart';
import 'session_layout.dart';

/// 通信会话的数据视图模式。
enum SessionViewMode { debug, terminal }

/// 调试模式文本解码编码。
enum SessionTextEncoding {
  utf8('UTF-8'),
  gbk('GBK'),
  gb18030('GB18030'),
  ascii('ASCII');

  const SessionTextEncoding(this.label);
  final String label;
}

/// 调试模式视图投影分包策略（非破坏性，不改变底层 RawPacket）。
enum SessionFramingMode {
  raw('原始块'),
  timeout('超时断帧'),
  newline('按换行断行');

  const SessionFramingMode(this.label);
  final String label;
}

/// 发送区自动附加校验算法。
enum SessionSendChecksum {
  none('无校验'),
  crc16Modbus('CRC-16/Modbus'),
  crc32('CRC-32'),
  checksum8('Checksum8'),
  xor8('XOR8');

  const SessionSendChecksum(this.label);
  final String label;
}

/// 快捷指令数据类型：T（ASCII 字符串）、H（十六进制）、F（文件数据源）。
enum QuickCommandKind {
  text('T', 'ASCII'),
  hex('H', '十六进制'),
  file('F', '文件');

  const QuickCommandKind(this.code, this.label);
  final String code;
  final String label;
}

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
    'hex': hex,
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
    final legacyHex = raw['hex'] is bool ? raw['hex'] as bool : false;
    final kind = rawKind is String
        ? QuickCommandKind.values.firstWhere(
            (v) => v.name == rawKind,
            orElse: () =>
                legacyHex ? QuickCommandKind.hex : QuickCommandKind.text,
          )
        : (legacyHex ? QuickCommandKind.hex : QuickCommandKind.text);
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
      protocolId:
          raw['protocolId'] is String ? raw['protocolId'] as String : null,
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : false,
      delayMs: delayMs,
      repeatCount: repeatCount,
    );
  }
}

/// 终端模式 Enter 键发送的行尾序列。
enum TerminalEnterSequence {
  cr('\r', 'CR'),
  lf('\n', 'LF'),
  crlf('\r\n', 'CRLF');

  const TerminalEnterSequence(this.sequence, this.label);
  final String sequence;
  final String label;
}

class SessionDisplay {
  SessionDisplay(DisplayConfig defaults)
    : hex = defaults.receiveHex,
      wrap = defaults.autoWrap,
      follow = defaults.autoScroll,
      hideReceive = defaults.hideReceive,
      sendHex = defaults.sendHex,
      appendCR = defaults.appendCR,
      appendLF = defaults.appendLF,
      loopMs = defaults.loopInterval;
  static const int minFrameGapMs = 1;
  static const int maxFrameGapMs = 10000;

  // ===== 共享外观与左边距栏（双模式共用）=====
  SessionViewMode mode = SessionViewMode.debug;
  double fontSize = 13;
  bool gutterPadding = true,
      lineNumbers = true,
      timestamps = true,
      timestampMillis = false,
      wideGutterPadding = false;

  // ===== 调试模式配置 =====
  bool hex, wrap, follow, hideReceive, sendHex, appendCR, appendLF;
  int loopMs;
  bool directionMarks = true, directionArrows = false;
  bool hexAscii = false;
  SessionTextEncoding encoding = SessionTextEncoding.utf8;
  SessionFramingMode framing = SessionFramingMode.raw;
  int frameGapMs = 20;
  bool sendBarCollapsed = false;
  double sendBarHeight = 96;
  SessionSendChecksum sendChecksum = SessionSendChecksum.none;

  // ===== 终端模式配置 =====
  bool terminalLocalEcho = false;
  bool terminalImplicitCrOnLf = true;
  TerminalEnterSequence terminalEnterSequence = TerminalEnterSequence.cr;
  int? terminalFixedCols;
  bool terminalBracketedPaste = false;
  bool terminalSemanticHighlight = true;

  // ===== 兼容保留：旧版每会话快捷指令（UI 已统一收口至工作区右侧边栏）=====
  List<SessionQuickCommand> quickCommands = [];

  void restore(Map<String, dynamic> json) {
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    hex = flag('hex', hex);
    wrap = flag('wrap', wrap);
    follow = flag('follow', follow);
    hideReceive = flag('hideReceive', hideReceive);
    sendHex = flag('sendHex', sendHex);
    appendCR = flag('appendCR', appendCR);
    appendLF = flag('appendLF', appendLF);
    if (json['loopMs'] case final int value) loopMs = value.clamp(1, 3600000);
    if (json['fontSize'] case final num value) {
      fontSize = value.toDouble().clamp(8, 32);
    }
    gutterPadding = flag('gutterPadding', gutterPadding);
    lineNumbers = flag('lineNumbers', lineNumbers);
    directionMarks = flag('directionMarks', directionMarks);
    timestamps = flag('timestamps', timestamps);
    timestampMillis = flag('timestampMillis', timestampMillis);
    wideGutterPadding = flag('wideGutterPadding', wideGutterPadding);
    directionArrows = flag('directionArrows', directionArrows);
    if (json['mode'] case final String rawMode) {
      mode = SessionViewMode.values.firstWhere(
        (m) => m.name == rawMode,
        orElse: () => mode,
      );
    }
    hexAscii = flag('hexAscii', hexAscii);
    if (json['encoding'] case final String rawEnc) {
      encoding = SessionTextEncoding.values.firstWhere(
        (e) => e.name == rawEnc,
        orElse: () => encoding,
      );
    }
    if (json['framing'] case final String rawFraming) {
      framing = SessionFramingMode.values.firstWhere(
        (f) => f.name == rawFraming,
        orElse: () => framing,
      );
    }
    if (json['frameGapMs'] case final int gap) {
      frameGapMs = gap.clamp(minFrameGapMs, maxFrameGapMs);
    }
    sendBarCollapsed = flag('sendBarCollapsed', sendBarCollapsed);
    if (json['sendBarHeight'] case final num height) {
      sendBarHeight = height.toDouble().clamp(64, 360);
    }
    if (json['sendChecksum'] case final String rawChecksum) {
      sendChecksum = SessionSendChecksum.values.firstWhere(
        (c) => c.name == rawChecksum,
        orElse: () => sendChecksum,
      );
    }
    if (json['quickCommands'] case final List rawCommands) {
      quickCommands = [
        for (final item in rawCommands) ?SessionQuickCommand.fromJson(item),
      ];
    }
    terminalLocalEcho = flag('terminalLocalEcho', terminalLocalEcho);
    terminalImplicitCrOnLf = flag(
      'terminalImplicitCrOnLf',
      terminalImplicitCrOnLf,
    );
    if (json['terminalEnterSequence'] case final String rawEnter) {
      terminalEnterSequence = TerminalEnterSequence.values.firstWhere(
        (e) => e.name == rawEnter,
        orElse: () => terminalEnterSequence,
      );
    }
    if (json['terminalFixedCols'] case final int cols) {
      terminalFixedCols = cols.clamp(40, 240);
    } else if (json.containsKey('terminalFixedCols') &&
        json['terminalFixedCols'] == null) {
      terminalFixedCols = null;
    }
    terminalBracketedPaste = flag(
      'terminalBracketedPaste',
      terminalBracketedPaste,
    );
    terminalSemanticHighlight = flag(
      'terminalSemanticHighlight',
      terminalSemanticHighlight,
    );
  }

  Map<String, Object?> toJson() => {
    'hex': hex,
    'wrap': wrap,
    'follow': follow,
    'hideReceive': hideReceive,
    'sendHex': sendHex,
    'appendCR': appendCR,
    'appendLF': appendLF,
    'loopMs': loopMs,
    'fontSize': fontSize,
    'gutterPadding': gutterPadding,
    'lineNumbers': lineNumbers,
    'directionMarks': directionMarks,
    'timestamps': timestamps,
    'timestampMillis': timestampMillis,
    'wideGutterPadding': wideGutterPadding,
    'directionArrows': directionArrows,
    'mode': mode.name,
    'hexAscii': hexAscii,
    'encoding': encoding.name,
    'framing': framing.name,
    'frameGapMs': frameGapMs,
    'sendBarCollapsed': sendBarCollapsed,
    'sendBarHeight': sendBarHeight,
    'sendChecksum': sendChecksum.name,
    'quickCommands': [for (final cmd in quickCommands) cmd.toJson()],
    'terminalLocalEcho': terminalLocalEcho,
    'terminalImplicitCrOnLf': terminalImplicitCrOnLf,
    'terminalEnterSequence': terminalEnterSequence.name,
    'terminalFixedCols': terminalFixedCols,
    'terminalBracketedPaste': terminalBracketedPaste,
    'terminalSemanticHighlight': terminalSemanticHighlight,
  };
}

/// 每条连接只有一个会话读取游标。记录进入历史后立即释放待处理队列中的引用。
class _RecentInput {
  _RecentInput(this._resize);

  final void Function(int) _resize;
  final _packets = ListQueue<RawPacket>();
  int next = 0, _bytes = 0;
  int get first => next - _packets.length;
  RawPacket? get oldest => _packets.firstOrNull;

  RawPacket take() {
    final packet = _packets.removeFirst();
    final cost = packet.bytes.length + 128;
    _bytes -= cost;
    _resize(-cost);
    return packet;
  }

  void consume(int count, void Function(RawPacket) accept) {
    var cost = 0;
    try {
      for (var index = 0; index < count; index++) {
        final packet = _packets.removeFirst();
        cost += packet.bytes.length + 128;
        accept(packet);
      }
    } finally {
      _bytes -= cost;
      _resize(-cost);
    }
  }

  void add(RawPacket packet) {
    _packets.addLast(packet);
    next++;
    final cost = packet.bytes.length + 128;
    _bytes += cost;
    _resize(cost);
    while (_packets.length > 2048 || _bytes > 2 * 1024 * 1024) {
      take();
    }
  }

  void clear() {
    _packets.clear();
    _resize(-_bytes);
    _bytes = 0;
  }
}

/// 一个已经打开的会话。页面或扩展功能可直接使用有来源的接收和定向写入。
class OpenCommunicationSession extends ChangeNotifier {
  OpenCommunicationSession._(
    this.runtime,
    this.id,
    this._input,
    this.display,
    this._requestRefresh,
    Future<Directory> Function() historyRoot,
    int historyMaxBytes,
  ) : _cursor = _input.next {
    history = SessionHistory(
      historyRoot,
      _changed,
      connectionId: id,
      maxBytes: historyMaxBytes,
    );
    _stopObserving = runtime.observeTimedSessionWrites(id, _onWritten);
  }

  final CommunicationRuntime runtime;
  final String id;
  final _RecentInput _input;
  final SessionDisplay display;
  late final SessionHistory history;
  late final VoidCallback _stopObserving;
  static const _receiveBatch = 128;
  static const _boundaryByteLimit = 2 * 1024 * 1024;
  final _recordBoundaries = ListQueue<({int through, SessionRecord record})>();
  int _boundaryBytes = 0;
  final _latest = ListQueue<SessionRecord>();
  List<SessionRecord>? _latestSnapshot;
  int _latestBytes = 0;
  int _cursor;
  int receivedBytes = 0, sentBytes = 0;
  int receivedPackets = 0, sentPackets = 0;
  int missedInputPackets = 0;
  int serialReceiveOverruns = 0;
  bool _closed = false;
  bool get closed => _closed;
  ConnectionSnapshot? get connection => runtime.connectionFor(id);
  String draft = '';
  final void Function(OpenCommunicationSession) _requestRefresh;
  ({int sequence, int byteOffset, double offset})? historyAnchor;
  int? get firstLatestSequence => _latest.firstOrNull?.sequence;
  int? get latestSequence => _latest.lastOrNull?.sequence;
  List<SessionRecord> get latest =>
      _latestSnapshot ??= List.unmodifiable(_latest);

  final _stopPacketObservers = <VoidCallback>{};
  final _closeListeners = <VoidCallback>{};
  final _attachments = <Type, Object>{};

  /// 获取或按需创建绑定本会话生命周期的扩展状态（例如终端状态机），随会话关闭自动释放。
  T attachResource<T extends Object>(
    T Function() create, {
    void Function(T resource)? onClose,
  }) {
    final existing = _attachments[T];
    if (existing is T) return existing;
    final created = create();
    _attachments[T] = created;
    if (onClose != null) {
      _closeListeners.add(() => onClose(created));
    }
    return created;
  }

  T? findAttachment<T extends Object>() {
    final existing = _attachments[T];
    return existing is T ? existing : null;
  }

  /// 观察本会话的新输入。关闭或暂停时撤销观察，避免在订阅内隐式积压。
  Stream<RawPacket> get packets => Stream.multi((controller) {
    if (_closed) {
      unawaited(controller.close());
      return;
    }
    late final StreamSubscription<RawPacket> subscription;
    late final VoidCallback stop;
    Future<void> cancel() {
      _stopPacketObservers.remove(stop);
      return subscription.cancel();
    }

    stop = () {
      unawaited(cancel());
      unawaited(controller.close());
    };

    subscription = runtime.packets.listen((packet) {
      if (!_closed && packet.connectionId == id) controller.addSync(packet);
    }, onDone: stop);
    _stopPacketObservers.add(stop);
    controller.onCancel = cancel;
    controller.onPause = stop;
  }, isBroadcast: true);

  Future<SerialWriteResult> write(Uint8List bytes) => _closed
      ? Future.value(SerialWriteResult.failure('会话已关闭', acceptedBytes: 0))
      : runtime.writeTo(id, bytes);

  void startLoop(Uint8List bytes) {
    if (_closed) return;
    runtime.startLoop(
      id,
      bytes,
      interval: Duration(milliseconds: display.loopMs),
    );
  }

  void updateLoop(Uint8List bytes) {
    if (!_closed) runtime.updateLoopData(id, bytes);
  }

  void stopLoop() => runtime.stopLoop(id);

  ProtocolTaskStart? beginTask(ProtocolTaskKind kind) {
    if (_closed) return null;
    return runtime.beginProtocolTask(id, kind);
  }

  Future<void> sendFile(
    File file,
    String name, {
    int packetSize = 1024,
    int intervalMs = 0,
  }) async {
    if (_closed) return;
    await runtime.fileTransfers.startSend(
      load: file.readAsBytes,
      fileName: name,
      connectionId: id,
      packetSize: packetSize,
      intervalMs: intervalMs,
    );
  }

  Future<void> receiveFile({
    String directory = '',
    String savePath = '',
  }) async {
    if (_closed) return;
    await runtime.fileTransfers.startReceive(
      defaultDirectory: directory,
      savePath: savePath,
      connectionId: id,
    );
  }

  void _changed() {
    if (!_closed && hasListeners) _requestRefresh(this);
  }

  void _publish() {
    if (!_closed) notifyListeners();
  }

  void _onWritten(Uint8List bytes, int epoch, DateTime timestamp) {
    if (_closed) return;
    sentPackets++;
    sentBytes += bytes.length;
    _recordAtReceiveBoundary(
      sentPacket: RawPacket.fromInput(
        TransportInput.takeOwned(bytes),
        connectionId: id,
        receivedAt: timestamp,
        epoch: epoch,
        sequence: 0,
      ),
    );
    _changed();
  }

  bool _hasPendingRecords() =>
      _cursor != _input.next || _recordBoundaries.isNotEmpty;

  void _recordAtReceiveBoundary({RawPacket? sentPacket, String? notice}) {
    // 短接收队列立即处理。发送回执只在确实需要排队时才包装为记录。
    if (_recordBoundaries.isEmpty &&
        _input.next - _input.first <= _receiveBatch) {
      _drain(notify: false);
      if (sentPacket != null) {
        _remember(history.appendPacket(sentPacket, sent: true));
      } else {
        _record(SessionRecord(null, notice: notice));
      }
      return;
    }
    final record = SessionRecord(
      sentPacket,
      sent: sentPacket != null,
      notice: notice,
    );
    final cost = record.cost;
    // 超出回执内存预算时先消费积压，保留原有的收发顺序。
    if (_boundaryBytes + cost > _boundaryByteLimit) {
      _drain(notify: false);
      _record(record);
      return;
    }
    _recordBoundaries.addLast((through: _input.next, record: record));
    _boundaryBytes += cost;
  }

  bool _drain({int? limit, bool notify = true}) {
    if (_closed || !_hasPendingRecords()) return false;
    var remaining = limit;
    while (remaining == null || remaining > 0) {
      final boundary = _recordBoundaries.firstOrNull;
      final through = boundary?.through ?? _input.next;
      if (_cursor == through) {
        if (boundary == null) break;
        _recordBoundaries.removeFirst();
        _boundaryBytes -= boundary.record.cost;
        _record(boundary.record);
      } else if (_cursor < _input.first) {
        // 覆盖范围可能跨过发送确认。分段报告缺口，保留原来的收发顺序。
        final lostUntil = through < _input.first ? through : _input.first;
        final count = lostUntil - _cursor;
        _cursor = lostUntil;
        missedInputPackets += count;
        _record(SessionRecord(null, notice: '历史缺口：页内缓冲覆盖了 $count 条记录'));
      } else {
        // 同一发送回执或缺口之前连续消费，批次内无需重复检查边界。
        final span = through - _cursor;
        final count = remaining == null || remaining >= span ? span : remaining;
        _input.consume(count, _acceptReceived);
        if (remaining != null) remaining -= count;
        continue;
      }
      if (remaining != null) remaining--;
    }
    if (notify) _changed();
    return _hasPendingRecords();
  }

  void _acceptReceived(RawPacket packet) {
    _cursor++;
    receivedPackets++;
    receivedBytes += packet.bytes.length;
    _remember(history.appendPacket(packet));
  }

  void _record(SessionRecord record) => _remember(history.append(record));

  void _remember(SessionRecord record) {
    _latestSnapshot = null;
    _latest.add(record);
    _latestBytes += record.cost;
    while (_latest.length > 400 || _latestBytes > 2 * 1024 * 1024) {
      _latestBytes -= _latest.removeFirst().cost;
    }
  }

  Future<void> exportTo(File destination) {
    _drain();
    return history.exportTo(destination);
  }

  Future<void> clear() async {
    _cursor = _input.next;
    _input.clear();
    _recordBoundaries.clear();
    _boundaryBytes = 0;
    missedInputPackets = 0;
    serialReceiveOverruns = 0;
    _latest.clear();
    _latestSnapshot = null;
    _latestBytes = 0;
    historyAnchor = null;
    _changed();
    await history.clear();
  }

  Future<void> _close({required bool stopTasks}) async {
    if (_closed) return;
    _closed = true;
    _input.clear();
    _recordBoundaries.clear();
    _boundaryBytes = 0;
    _stopObserving();
    for (final stop in _stopPacketObservers.toList()) {
      stop();
    }
    for (final cleanup in _closeListeners.toList()) {
      cleanup();
    }
    _closeListeners.clear();
    _attachments.clear();
    if (stopTasks) {
      runtime.discardLoop(id);
      final task = runtime.taskFor(id);
      if (task != null) unawaited(task.cancel('会话已关闭'));
      runtime.fileTransfers.discard(id);
      runtime.firmwareUpgrades.discard(id);
    }
    _latest.clear();
    _latestSnapshot = null;
    draft = '';
    dispose();
    await history.close();
  }
}

/// 会话与连接一一对应，分组移动不会重建会话记录器。
class CommunicationSessions extends ChangeNotifier {
  CommunicationSessions({
    required this.runtime,
    required this.defaults,
    this.store,
    QuickCommandsStore? quickCommandsStore,
    Future<Directory> Function()? historyRoot,
    this.historyMaxBytes = SessionHistory.defaultMaxBytes,
  }) : quickCommandsStore =
           quickCommandsStore ?? (store != null ? FileQuickCommandsStore() : null),
       _historyRoot = historyRoot ?? SessionHistoryDirectory.open {
    _detachReceiver = runtime.attachSessionWorkspace(
      _shutdown,
      onReceiveGap: _onReceiveGap,
    );
    _receive = runtime.packets.listen(_onReceive);
    runtime.workspaceChanges.addListener(_sync);
    ready = _restore();
  }

  final CommunicationRuntime runtime;
  final DisplayConfig Function() defaults;
  final CommunicationConfigurationStore? store;
  final QuickCommandsStore? quickCommandsStore;
  final Future<Directory> Function() _historyRoot;
  final int historyMaxBytes;
  late final Future<void> ready;
  late final StreamSubscription<RawPacket> _receive;
  late final VoidCallback _detachReceiver;
  final _pendingInput = <String>{};
  int _inputBytes = 0;
  int get pendingInputBytes => _inputBytes;
  final _opened = <String, OpenCommunicationSession>{};
  final _display = <String, SessionDisplay>{};
  final _tagColors = <String, int>{};
  final _tagIcons = <String, String>{};
  Timer? _draining, _persisting, _quickCommandsPersisting, _refreshing;
  bool _drainScheduledSoon = false;
  Set<OpenCommunicationSession> _dirty = {};
  final _quickCommands = <SessionQuickCommand>[];
  String? _activeSessionId;
  Future<void> _write = Future.value();
  Future<void> _quickCommandsWrite = Future.value();
  bool _disposed = false, _ready = false, _syncing = false;
  bool get initialized => _ready;
  String? outputError;
  SessionLayout layout = SessionGroup();
  Map<String, ConnectionSnapshot> connections = {};
  OpenCommunicationSession? operator [](String id) => _opened[id];
  Iterable<ConnectionSnapshot> get unopened => runtime.snapshot.connections
      .where((connection) => !_opened.containsKey(connection.id));

  static const _tagPalette = [
    0xff008b9a,
    0xff3975d5,
    0xff9256c8,
    0xffcf6824,
    0xff288854,
    0xffc44777,
    0xff7251bf,
    0xffa47c15,
    0xff486b9f,
    0xffaa4f3c,
  ];

  static const defaultTagIcon = 'square';

  int tagColor(String id) => _tagColors[id] ?? _tagPalette.first;

  String tagIcon(String id) => _tagIcons[id] ?? defaultTagIcon;

  int nextTagColor() {
    final used = _tagColors.values.toSet();
    for (final color in _tagPalette) {
      if (!used.contains(color)) return color;
    }
    // 调色板用尽后继续分配不同的 RGB 颜色。
    var rgb = 0x39858c;
    while (used.contains(0xff000000 | rgb)) {
      rgb = (rgb + 0x5b3d29) & 0xffffff;
    }
    return 0xff000000 | rgb;
  }

  void setTagColor(String id, int color) {
    if (!connections.containsKey(id) || _tagColors[id] == color) return;
    _tagColors[id] = color;
    _changed();
  }

  void setTagIcon(String id, String iconKey) {
    if (!connections.containsKey(id) || tagIcon(id) == iconKey) return;
    if (iconKey == defaultTagIcon) {
      _tagIcons.remove(id);
    } else {
      _tagIcons[id] = iconKey;
    }
    _changed();
  }

  Future<void> _restore() async {
    try {
      await runtime.initialize();
      final data = await store?.read();
      if (_disposed) return;
      final parsed = data == null ? null : jsonDecode(data);
      if (parsed case final Map<String, dynamic> json) {
        layout = SessionLayout.fromJson(json['layout']) ?? SessionGroup();
        if (json['tagColors'] case final Map<String, dynamic> colors) {
          for (final entry in colors.entries) {
            if (entry.value case final int color
                when color >= 0xff000000 && color <= 0xffffffff) {
              _tagColors[entry.key] = color;
            }
          }
        }
        if (json['tagIcons'] case final Map<String, dynamic> icons) {
          for (final entry in icons.entries) {
            if (entry.value case final String iconKey when iconKey.isNotEmpty) {
              _tagIcons[entry.key] = iconKey;
            }
          }
        }
        if (json['display'] case final Map<String, dynamic> settings) {
          for (final entry in settings.entries) {
            if (entry.value case final Map<String, dynamic> display) {
              _display[entry.key] = SessionDisplay(defaults())
                ..restore(display);
            }
          }
        }
        if (json['quickCommands'] case final List rawQuickCommands) {
          _quickCommands
            ..clear()
            ..addAll([
              for (final item in rawQuickCommands)
                ?SessionQuickCommand.fromJson(item),
            ]);
        }
      }
    } catch (error) {
      outputError = '会话布局读取失败：$error';
    }
    if (_disposed) return;
    if (quickCommandsStore != null) {
      try {
        final stored = await quickCommandsStore!.load();
        if (_disposed) return;
        if (stored != null) {
          _quickCommands
            ..clear()
            ..addAll(stored);
        } else if (_quickCommands.isNotEmpty) {
          // 首次迁移旧布局中的快捷指令到独立配置文件。
          await quickCommandsStore!.save(List.unmodifiable(_quickCommands));
        }
      } catch (error) {
        if (!_disposed) {
          outputError = '快捷指令配置读取失败：$error';
        }
      }
    }
    if (_disposed) return;
    _ready = true;
    _refreshConnections();
    final restored = <String>{};
    for (final group in layout.groups.toList()) {
      for (final id in group.tabs.toList()) {
        if (!connections.containsKey(id) || !restored.add(id)) {
          group.remove(id);
        } else {
          _create(id);
        }
      }
    }
    _normalize();
    _sync();
    unawaited(
      _historyRoot().then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
  }

  void _refreshConnections() {
    connections = {
      for (final connection in runtime.snapshot.connections)
        connection.id: connection,
    };
  }

  void _sync() {
    if (_disposed || !_ready || _syncing) return;
    _syncing = true;
    try {
      _refreshConnections();
      final inactive = {
        ..._display.keys,
        ..._tagColors.keys,
        ..._tagIcons.keys,
        ..._opened.keys,
      }.difference(connections.keys.toSet());
      for (final id in inactive) {
        unawaited(_removeTab(id));
        _display.remove(id);
        _tagColors.remove(id);
        _tagIcons.remove(id);
      }
      var assigned = false;
      for (final id in connections.keys) {
        if (_tagColors.containsKey(id)) continue;
        _tagColors[id] = nextTagColor();
        assigned = true;
      }
      if (assigned || inactive.isNotEmpty) _save();
    } finally {
      _syncing = false;
    }
    notifyListeners();
  }

  void _onReceiveGap(String id, String reason) {
    final session = _opened[id];
    if (session == null || session.closed) return;
    // 缺口排在已经收到的包之后，恢复数据仍由正常的接收队列写入。
    session.serialReceiveOverruns++;
    session._recordAtReceiveBoundary(notice: '历史缺口：$reason');
    session._changed();
  }

  void _resizeInputs(int delta) => _inputBytes += delta;

  void _onReceive(RawPacket packet) {
    final session = _opened[packet.connectionId];
    if (session == null || session.closed) return;
    session._input.add(packet);
    while (_inputBytes > 8 * 1024 * 1024) {
      final oldest = _opened.values
          .map((session) => session._input)
          .where((buffer) => buffer.oldest != null)
          .reduce(
            (first, second) =>
                first.oldest!.receivedAt.isBefore(second.oldest!.receivedAt)
                ? first
                : second,
          );
      oldest.take();
    }
    _pendingInput.add(packet.connectionId);
    final input = session._input;
    _scheduleInputDrain(
      soon:
          _inputBytes >= 256 * 1024 ||
          input.next - input.first >= OpenCommunicationSession._receiveBatch,
    );
  }

  void _scheduleInputDrain({required bool soon}) {
    if (_draining != null && (_drainScheduledSoon || !soon)) return;
    _draining?.cancel();
    _drainScheduledSoon = soon;
    // 低流量延迟合批，突发积压在下一事件轮开始轮转。
    _draining = Timer(
      soon ? Duration.zero : const Duration(milliseconds: 12),
      _drainInput,
    );
  }

  void _drainInput() {
    _draining = null;
    _drainScheduledSoon = false;
    // 每轮处理有限的会话和记录，给界面帧及其他事件留出执行机会。
    for (var round = 0; round < 4 && _pendingInput.isNotEmpty; round++) {
      final id = _pendingInput.first;
      _pendingInput.remove(id);
      if (_opened[id]?._drain(limit: OpenCommunicationSession._receiveBatch) ??
          false) {
        _pendingInput.add(id);
      }
    }
    if (_pendingInput.isNotEmpty) {
      _scheduleInputDrain(soon: true);
    }
  }

  void _requestRefresh(OpenCommunicationSession session) {
    if (_disposed) return;
    _dirty.add(session);
    // 同一批可见会话在同一帧节拍内发布，避免双倍攒批引发单帧尖刺。
    _refreshing ??= Timer(const Duration(milliseconds: 16), () {
      _refreshing = null;
      final batch = _dirty;
      _dirty = {};
      for (final item in batch) {
        item._publish();
      }
    });
  }

  void _create(String id) {
    _opened[id] = OpenCommunicationSession._(
      runtime,
      id,
      _RecentInput(_resizeInputs),
      _display.putIfAbsent(id, () => SessionDisplay(defaults())),
      _requestRefresh,
      _historyRoot,
      historyMaxBytes,
    );
  }

  void _normalize() => layout = layout.pruneEmpty() ?? SessionGroup();

  void open(String id, SessionGroup group) {
    if (_disposed || !layout.groups.contains(group)) return;
    final connection = runtime.connectionFor(id);
    if (connection == null) return;
    if (_opened.containsKey(id)) {
      activate(
        layout.groups.firstWhere((element) => element.tabs.contains(id)),
        id,
      );
      return;
    }
    connections[id] = connection;
    _create(id);
    group.add(id);
    _changed();
  }

  /// 工作区级快捷指令列表（跨会话共享并随布局持久化）。
  List<SessionQuickCommand> get quickCommands =>
      List.unmodifiable(_quickCommands);

  /// 当前激活的已打开通信会话（优先返回最近激活的标签，否则取首个非空会话组）。
  OpenCommunicationSession? get activeSession {
    final preferred = _activeSessionId;
    if (preferred != null && _opened.containsKey(preferred)) {
      return _opened[preferred];
    }
    for (final group in layout.groups) {
      final id = group.active;
      if (id != null && _opened.containsKey(id)) return _opened[id];
    }
    return null;
  }

  void addQuickCommand(SessionQuickCommand command) {
    _quickCommands.add(command);
    _quickCommandsChanged();
  }

  void updateQuickCommand(int index, SessionQuickCommand command) {
    if (index < 0 || index >= _quickCommands.length) return;
    _quickCommands[index] = command;
    _quickCommandsChanged();
  }

  void removeQuickCommand(int index) {
    if (index < 0 || index >= _quickCommands.length) return;
    _quickCommands.removeAt(index);
    _quickCommandsChanged();
  }

  void clearQuickCommands() {
    if (_quickCommands.isEmpty) return;
    _quickCommands.clear();
    _quickCommandsChanged();
  }

  void sortQuickCommands(QuickCommandSortMode mode) {
    if (_quickCommands.length < 2) return;
    _quickCommands.sort((a, b) => switch (mode) {
      QuickCommandSortMode.nameAsc =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      QuickCommandSortMode.nameDesc =>
        b.name.toLowerCase().compareTo(a.name.toLowerCase()),
      QuickCommandSortMode.kind => () {
        final byKind = a.kind.index.compareTo(b.kind.index);
        if (byKind != 0) return byKind;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }(),
    });
    _quickCommandsChanged();
  }

  void replaceQuickCommands(List<SessionQuickCommand> commands) {
    _quickCommands
      ..clear()
      ..addAll(commands);
    _quickCommandsChanged();
  }

  void appendQuickCommands(List<SessionQuickCommand> commands) {
    if (commands.isEmpty) return;
    _quickCommands.addAll(commands);
    _quickCommandsChanged();
  }

  Future<void> saveQuickCommandsNow() async {
    if (quickCommandsStore == null || _disposed) return;
    _quickCommandsPersisting?.cancel();
    _quickCommandsPersisting = null;
    _writeQuickCommands();
    await _quickCommandsWrite;
  }

  void activate(SessionGroup group, String id) {
    if (!group.tabs.contains(id)) return;
    final changed = group.active != id || _activeSessionId != id;
    group.active = id;
    _activeSessionId = id;
    if (changed) _changed();
  }

  Future<void> connect(String id, SessionGroup group) async {
    open(id, group);
    if (_opened.containsKey(id) &&
        runtime.connectionFor(id)?.completelyClosed == true) {
      await runtime.openConnection(id);
    }
  }

  Future<void> close(String id) async {
    if (!_opened.containsKey(id)) return;
    if (runtime.connectionFor(id) case final connection?
        when !connection.completelyClosed) {
      await runtime.closeConnection(id);
    }
    await _removeTab(id);
  }

  Future<void> _removeTab(String id) async {
    final session = _opened.remove(id);
    if (session == null) return;
    _pendingInput.remove(id);
    for (final group in layout.groups) {
      group.remove(id);
    }
    _normalize();
    final released = _release(session, stopTasks: true);
    _changed();
    await released;
  }

  Future<void> _release(
    OpenCommunicationSession session, {
    required bool stopTasks,
  }) async {
    try {
      _dirty.remove(session);
      await session._close(stopTasks: stopTasks);
    } catch (error) {
      if (_disposed) return;
      outputError = '会话历史清理失败：$error';
      notifyListeners();
    }
  }

  void move(String id, SessionGroup target, SessionDrop drop) {
    if (!_opened.containsKey(id) || !layout.groups.contains(target)) return;
    final source = layout.groups.firstWhere((group) => group.tabs.contains(id));
    if (drop == SessionDrop.tabs && identical(source, target)) {
      activate(target, id);
      return;
    }
    if (identical(source, target) && source.tabs.length == 1) return;
    source.remove(id);
    if (drop == SessionDrop.tabs) {
      target.add(id);
    } else {
      final newGroup = SessionGroup([id]);
      final before = drop == SessionDrop.left || drop == SessionDrop.top;
      layout = layout.replace(
        target,
        SessionSplit(
          before ? newGroup : target,
          before ? target : newGroup,
          horizontal: drop == SessionDrop.left || drop == SessionDrop.right,
        ),
      );
    }
    _normalize();
    _changed();
  }

  void merge(SessionGroup group) {
    final target = layout.neighbor(group);
    if (target == null) return;
    final active = group.active;
    for (final id in group.tabs.toList()) {
      target.add(id);
      group.remove(id);
    }
    target.active = active ?? target.active;
    _normalize();
    _changed();
  }

  void resize(SessionSplit split, double ratio) {
    split.ratio = ratio.clamp(0.1, 0.9);
    _changed();
  }

  void saveDisplay() => _save();

  void _changed() {
    _save();
    if (!_disposed && !_syncing) notifyListeners();
  }

  void _quickCommandsChanged() {
    _saveQuickCommands();
    if (!_disposed && !_syncing) notifyListeners();
  }

  void _save() {
    if (store == null || !_ready || _disposed) return;
    _persisting?.cancel();
    _persisting = Timer(const Duration(milliseconds: 350), () {
      _persisting = null;
      _writeLayout();
    });
  }

  void _saveQuickCommands() {
    if (quickCommandsStore == null || !_ready || _disposed) return;
    _quickCommandsPersisting?.cancel();
    _quickCommandsPersisting = Timer(const Duration(milliseconds: 250), () {
      _quickCommandsPersisting = null;
      _writeQuickCommands();
    });
  }

  void _writeLayout() {
    final contents = jsonEncode({
      'layout': layout.toJson(),
      'tagColors': _tagColors,
      'tagIcons': _tagIcons,
      'display': _display.map((id, display) => MapEntry(id, display.toJson())),
    });
    _write = _write.then((_) => store!.write(contents)).catchError((
      Object error,
    ) {
      if (_disposed) return;
      outputError = '会话布局保存失败：$error';
      notifyListeners();
    });
  }

  void _writeQuickCommands() {
    if (quickCommandsStore == null) return;
    final snapshot = List<SessionQuickCommand>.unmodifiable(_quickCommands);
    _quickCommandsWrite = _quickCommandsWrite
        .then((_) => quickCommandsStore!.save(snapshot))
        .catchError((Object error) {
          if (_disposed) return;
          outputError = '快捷指令配置保存失败：$error';
          notifyListeners();
        });
  }

  Future<void> flushLayout() async {
    if (_persisting?.isActive == true) {
      _persisting!.cancel();
      _writeLayout();
    }
    if (_quickCommandsPersisting?.isActive == true) {
      _quickCommandsPersisting!.cancel();
      _writeQuickCommands();
    }
    await Future.wait([_write, _quickCommandsWrite]);
  }

  Future<void> _shutdown() async {
    await flushLayout();
    await Future.wait(
      _opened.values.map((session) => _release(session, stopTasks: false)),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(flushLayout());
    _draining?.cancel();
    _refreshing?.cancel();
    _dirty.clear();
    _pendingInput.clear();
    runtime.workspaceChanges.removeListener(_sync);
    _detachReceiver();
    unawaited(_receive.cancel());
    for (final session in _opened.values) {
      unawaited(_release(session, stopTasks: false));
    }
    _opened.clear();
    super.dispose();
  }
}
