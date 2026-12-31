import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:clovecom_core/shared/platform/observable.dart';
import '../../protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import '../../../shared/l10n/l10n.dart';
import 'communication_sessions.dart';
import 'session_send_codec.dart';

/// 单条会话发送历史记录（随 `OpenCommunicationSession` 内存存活，最多保留 50 条）。
class SendHistoryEntry {
  const SendHistoryEntry({
    required this.draft,
    required this.hex,
    required this.appendCR,
    required this.appendLF,
    required this.checksum,
  });

  final String draft;
  final bool hex;
  final bool appendCR;
  final bool appendLF;
  final SessionSendChecksum checksum;
}

/// 会话发送或循环操作的结构化结果。
class SessionSendOutcome {
  const SessionSendOutcome.ok()
    : succeeded = true,
      errorMessage = null,
      isWarning = false;
  const SessionSendOutcome.failed(this.errorMessage, {this.isWarning = false})
    : succeeded = false;

  final bool succeeded;
  final String? errorMessage;
  final bool isWarning;
}

/// 绑定单条 `OpenCommunicationSession` 的发送编排深模块。
///
/// 挂接于通信会话资源生命周期：
/// - 双模式（调试 ↔ 终端）切换时保留 50 条发送历史；
/// - 统一承担线缆编码预览、HEX/文本无损互转、格式化、循环草稿热更新、防重入发送与协议构帧写入；
/// - 以强类型接口替代字符串分发，避免空分支静默失效。
class SessionSendController extends ChangeNotifier {
  SessionSendController._(this.session) {
    _observeLoop();
    _observeProtocolTask();
    _observeProtocolCatalog();
  }

  static const int maxHistory = 50;

  static SessionSendController of(OpenCommunicationSession session) {
    return session.attachSendController(() => SessionSendController._(session));
  }

  final OpenCommunicationSession session;
  final List<SendHistoryEntry> _history = [];
  bool _sending = false;
  bool _disposed = false;
  CoreListenable? _loopChanges;
  CoreListenable? _taskChanges;
  CoreListenable? _catalogChanges;
  bool _loopActive = false;

  // 文件传输 / 交互协议扩展区下的会话级工作状态（随会话内存存活，切换模式保留）。
  ProtocolTaskKind _transferKind = ProtocolTaskKind.fileSend;
  String _transferFilePath = '';
  String _transferDirectory = '';

  SessionDisplay get display => session.display;
  SessionSendMode get sendMode => display.sendMode;
  List<SendHistoryEntry> get history => List.unmodifiable(_history);
  bool get sending => _sending;
  bool get loopActive => session.runtime.isLoopActive(session.id);
  ProtocolLibrary? get protocolLibrary => session.protocolLibrary;
  ProtocolTaskSnapshot? get taskSnapshot =>
      session.runtime.protocolTasks.taskFor(session.id);

  ProtocolTaskKind get transferKind => _transferKind;
  String get transferFilePath => _transferFilePath;
  String get transferDirectory => _transferDirectory;
  String? transferProtocolIdFor(ProtocolTaskKind kind) =>
      session.transferProtocolIds[kind];

  bool referencesProtocol(String protocolId) =>
      session.referencesProtocol(protocolId);

  bool clearDeletedProtocol(String protocolId) {
    if (_disposed) return false;
    final cleared = session.clearDeletedProtocol(protocolId);
    if (cleared) notifyListeners();
    return cleared;
  }

  static Set<InteractionPurpose> purposesFor(ProtocolTaskKind kind) =>
      switch (kind) {
        ProtocolTaskKind.fileSend => const {InteractionPurpose.fileSend},
        ProtocolTaskKind.fileReceive => const {InteractionPurpose.fileReceive},
        ProtocolTaskKind.interaction => const {InteractionPurpose.control},
      };

  static String? defaultProtocolNameFor(ProtocolTaskKind kind) =>
      switch (kind) {
        ProtocolTaskKind.fileSend => rawBinaryProtocolName,
        ProtocolTaskKind.fileReceive => rawBinaryReceiveProtocolName,
        ProtocolTaskKind.interaction => null,
      };

  /// 读取当前扩展区可选交互协议（直接命中协议库 O(1) 缓存）。
  List<InteractionProtocol> transferProtocols([ProtocolTaskKind? kind]) {
    final library = protocolLibrary;
    if (library == null) return const [];
    return library.interactionsFor(purposes: purposesFor(kind ?? _transferKind));
  }

  /// 解析当前扩展区有效的交互协议 ID（优先当前选中，其次默认回退名，最后取首项）。
  String? resolvedTransferProtocolId([ProtocolTaskKind? kind]) {
    final library = protocolLibrary;
    if (library == null) return null;
    final targetKind = kind ?? _transferKind;
    return library.resolveInteractionId(
      preferredId: session.transferProtocolIds[targetKind],
      purposes: purposesFor(targetKind),
      fallbackName: defaultProtocolNameFor(targetKind),
    );
  }

  /// 解析协议、校验路径并启动扩展区交互协议任务，返回结构化结果。
  Future<SessionSendOutcome> startTransferTaskValidated({
    ProtocolLibrary? libraryOverride,
    ProtocolTaskKind? kind,
    String? filePath,
    String? directoryPath,
  }) async {
    if (_disposed || session.closed) {
      return SessionSendOutcome.failed(
        AppL10n.isZh ? '会话已关闭' : 'Session is closed',
      );
    }
    final connection = session.connection;
    if (taskSnapshot?.isActive == true ||
        connection == null ||
        !canSend(connection)) {
      return SessionSendOutcome.failed(
        AppL10n.isZh ? '当前连接不可发送' : 'Current connection cannot send',
        isWarning: true,
      );
    }
    final library = protocolLibrary ?? libraryOverride;
    if (library == null) {
      return SessionSendOutcome.failed(
        AppL10n.isZh ? '协议库尚未就绪' : 'Protocol library is not ready',
      );
    }
    final targetKind = kind ?? _transferKind;
    final protocolId =
        resolvedTransferProtocolId(targetKind) ??
        library.resolveInteractionId(
          preferredId: transferProtocolIdFor(targetKind),
          purposes: purposesFor(targetKind),
          fallbackName: defaultProtocolNameFor(targetKind),
        );
    if (protocolId == null) {
      final label = switch (targetKind) {
        ProtocolTaskKind.fileSend => AppL10n.isZh ? '发送文件' : 'File Send',
        ProtocolTaskKind.fileReceive => AppL10n.isZh ? '接收文件' : 'File Receive',
        ProtocolTaskKind.interaction =>
          AppL10n.isZh ? '交互协议' : 'Interaction Protocol',
      };
      return SessionSendOutcome.failed(
        AppL10n.isZh
            ? '协议库中暂无可用的「$label」协议'
            : 'No "$label" protocol available in library',
        isWarning: true,
      );
    }
    final sendPath = (filePath ?? _transferFilePath).trim();
    final receivePath = (directoryPath ?? _transferDirectory).trim();
    if (targetKind == ProtocolTaskKind.fileSend && sendPath.isEmpty) {
      return SessionSendOutcome.failed(
        AppL10n.isZh ? '请先选择待发送文件' : 'Select a file to send first',
        isWarning: true,
      );
    }
    if (targetKind == ProtocolTaskKind.fileReceive && receivePath.isEmpty) {
      return SessionSendOutcome.failed(
        AppL10n.isZh ? '请先选择接收文件保存目录' : 'Select a receive folder first',
        isWarning: true,
      );
    }
    try {
      await _runTransferTask(
        library: library,
        protocolId: protocolId,
        targetKind: targetKind,
        sendPath: sendPath,
        receivePath: receivePath,
      );
      return const SessionSendOutcome.ok();
    } catch (error) {
      return SessionSendOutcome.failed('$error');
    }
  }

  /// 经由协议库租约启动本会话的扩展区交互协议任务。
  Future<ProtocolTaskSnapshot?> startTransferTask({
    required String protocolId,
    ProtocolTaskKind? kind,
    String? filePath,
    String? directoryPath,
  }) async {
    if (_disposed || session.closed) return null;
    final library = protocolLibrary;
    if (library == null) {
      throw StateError(
        AppL10n.isZh ? '协议库尚未就绪' : 'Protocol library is not ready',
      );
    }
    final targetKind = kind ?? _transferKind;
    return _runTransferTask(
      library: library,
      protocolId: protocolId,
      targetKind: targetKind,
      sendPath: (filePath ?? _transferFilePath).trim(),
      receivePath: (directoryPath ?? _transferDirectory).trim(),
    );
  }

  Future<ProtocolTaskSnapshot?> _runTransferTask({
    required ProtocolLibrary library,
    required String protocolId,
    required ProtocolTaskKind targetKind,
    required String sendPath,
    required String receivePath,
  }) {
    switch (targetKind) {
      case ProtocolTaskKind.fileSend:
        final file = File(sendPath);
        final name = sendPath.split(RegExp(r'[/\\]')).last;
        return session.runtime.protocolTasks.run(
          connectionId: session.id,
          kind: ProtocolTaskKind.fileSend,
          library: library,
          protocolId: protocolId,
          loadInput: file.readAsBytes,
          inputName: name.isEmpty ? 'data.bin' : name,
        );
      case ProtocolTaskKind.fileReceive:
        return session.runtime.protocolTasks.run(
          connectionId: session.id,
          kind: ProtocolTaskKind.fileReceive,
          library: library,
          protocolId: protocolId,
          outputDirectory: Directory(receivePath),
        );
      case ProtocolTaskKind.interaction:
        final name = sendPath.isEmpty
            ? 'data.bin'
            : sendPath.split(RegExp(r'[/\\]')).last;
        return session.runtime.protocolTasks.run(
          connectionId: session.id,
          kind: ProtocolTaskKind.interaction,
          library: library,
          protocolId: protocolId,
          loadInput: sendPath.isEmpty ? null : File(sendPath).readAsBytes,
          inputName: name.isEmpty ? 'data.bin' : name,
          outputDirectory: receivePath.isEmpty ? null : Directory(receivePath),
        );
    }
  }

  void setSendMode(SessionSendMode mode) {
    if (_disposed || display.sendMode == mode) return;
    display.sendMode = mode;
    notifyListeners();
  }

  void setTransferKind(ProtocolTaskKind kind) {
    if (_disposed || _transferKind == kind) return;
    _transferKind = kind;
    notifyListeners();
  }

  void setTransferFilePath(String path) {
    if (_disposed || _transferFilePath == path) return;
    _transferFilePath = path;
    notifyListeners();
  }

  void setTransferDirectory(String path) {
    if (_disposed || _transferDirectory == path) return;
    _transferDirectory = path;
    notifyListeners();
  }

  void setTransferProtocolId(ProtocolTaskKind kind, String? protocolId) {
    if (_disposed) return;
    if (protocolId == null) {
      if (session.transferProtocolIds.remove(kind) == null) return;
    } else {
      if (session.transferProtocolIds[kind] == protocolId) return;
      session.transferProtocolIds[kind] = protocolId;
    }
    notifyListeners();
  }

  bool canSend(ConnectionSnapshot connection) =>
      !session.closed &&
      connection.writable &&
      session.runtime.taskFor(session.id) == null;

  void syncLoopSubscription() {
    _observeLoop();
    _observeProtocolTask();
    _observeProtocolCatalog();
  }

  void _observeLoop() {
    if (_disposed) return;
    final changes = session.runtime.loopChangesFor(session.id);
    if (!identical(changes, _loopChanges)) {
      _loopChanges?.removeListener(_onLoopChanged);
      _loopChanges = changes;
      changes?.addListener(_onLoopChanged);
    }
    _loopActive = loopActive;
  }

  void _observeProtocolTask() {
    if (_disposed) return;
    final changes = session.runtime.taskChangesFor(session.id);
    if (!identical(changes, _taskChanges)) {
      _taskChanges?.removeListener(_onExternalChanged);
      _taskChanges = changes;
      changes.addListener(_onExternalChanged);
    }
  }

  void _observeProtocolCatalog() {
    if (_disposed) return;
    final changes = session.protocolLibrary?.catalogChanges;
    if (!identical(changes, _catalogChanges)) {
      _catalogChanges?.removeListener(_onExternalChanged);
      _catalogChanges = changes;
      changes?.addListener(_onExternalChanged);
    }
  }

  void _onExternalChanged() {
    if (!_disposed) notifyListeners();
  }

  void _onLoopChanged() {
    if (_disposed) return;
    final active = loopActive;
    if (active != _loopActive) {
      _loopActive = active;
      notifyListeners();
    }
  }

  String? _cachedDraft;
  bool? _cachedHex;
  bool? _cachedCr;
  bool? _cachedLf;
  SessionSendChecksum? _cachedChecksum;
  Uint8List? _cachedWireBytes;
  String? _cachedWireError;

  void _ensureWireCache() {
    final draft = session.draft;
    final hex = display.sendHex;
    final cr = display.appendCR;
    final lf = display.appendLF;
    final checksum = display.sendChecksum;
    if (_cachedDraft == draft &&
        _cachedHex == hex &&
        _cachedCr == cr &&
        _cachedLf == lf &&
        _cachedChecksum == checksum) {
      return;
    }
    _cachedDraft = draft;
    _cachedHex = hex;
    _cachedCr = cr;
    _cachedLf = lf;
    _cachedChecksum = checksum;
    if (draft.isEmpty && !cr && !lf) {
      _cachedWireBytes = Uint8List(0);
      _cachedWireError = null;
      return;
    }
    try {
      _cachedWireBytes = buildSendWireBytes(
        draft: draft,
        hex: hex,
        appendCR: cr,
        appendLF: lf,
        checksum: checksum,
      );
      _cachedWireError = null;
    } on FormatException catch (e) {
      _cachedWireBytes = null;
      _cachedWireError = e.message;
    }
  }

  Uint8List encodeWireBytes() {
    _ensureWireCache();
    final err = _cachedWireError;
    if (err != null) throw FormatException(err);
    return _cachedWireBytes ?? Uint8List(0);
  }

  ({int? bytes, String? error}) previewWire() {
    _ensureWireCache();
    final err = _cachedWireError;
    if (err != null) return (bytes: null, error: err);
    return (bytes: _cachedWireBytes?.length ?? 0, error: null);
  }

  void setDraft(String text) {
    if (_disposed) return;
    session.draft = text;
    _refreshLoopDraft();
    notifyListeners();
  }

  void clearDraft() => setDraft('');

  void setLineEnding({required bool cr, required bool lf}) {
    if (_disposed) return;
    display.appendCR = cr;
    display.appendLF = lf;
    _refreshLoopDraft();
    notifyListeners();
  }

  void setChecksum(SessionSendChecksum checksum) {
    if (_disposed || display.sendChecksum == checksum) return;
    display.sendChecksum = checksum;
    _refreshLoopDraft();
    notifyListeners();
  }

  /// 更新循环发送间隔（毫秒），非法输入返回错误文案，成功返回 `null`。
  String? setLoopMs(int value) {
    if (value < 1 || value > 3600000) {
      return AppL10n.isZh
          ? '请输入 1 到 3600000 毫秒'
          : 'Enter 1 to 3600000 ms';
    }
    display.loopMs = value;
    notifyListeners();
    return null;
  }

  /// 在 HEX 与文本模式间切换并尽可能无损转换草稿，返回转换后的草稿文本。
  String toggleSendFormat() {
    String? converted;
    if (display.sendHex) {
      final bytes = tryParseHexBytes(session.draft);
      if (bytes != null) {
        converted = utf8.decode(bytes, allowMalformed: true);
      }
    } else {
      converted = utf8
          .encode(session.draft)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
    }
    if (converted != null) {
      session.draft = converted;
    }
    display.sendHex = !display.sendHex;
    _refreshLoopDraft();
    notifyListeners();
    return session.draft;
  }

  /// 规范化 HEX 草稿；若有变化返回规范化后的文本，否则返回 `null`。
  String? formatHexDraft() {
    if (!display.sendHex) return null;
    final normalized = normalizeHexInput(session.draft);
    if (normalized == session.draft) return null;
    session.draft = normalized;
    _refreshLoopDraft();
    notifyListeners();
    return normalized;
  }

  void applyHistory(SendHistoryEntry entry) {
    if (_disposed) return;
    display.sendHex = entry.hex;
    display.appendCR = entry.appendCR;
    display.appendLF = entry.appendLF;
    display.sendChecksum = entry.checksum;
    session.draft = entry.draft;
    _refreshLoopDraft();
    notifyListeners();
  }

  /// 将按解析协议编码得到的字节帧填入 HEX 草稿。
  String applyProtocolFrame(Uint8List bytes) {
    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    display.sendHex = true;
    session.draft = hex;
    _refreshLoopDraft();
    notifyListeners();
    return hex;
  }

  Future<SessionSendOutcome> send(ConnectionSnapshot connection) async {
    if (_disposed || _sending || !canSend(connection)) {
      return const SessionSendOutcome.ok();
    }
    late final Uint8List bytes;
    try {
      bytes = encodeWireBytes();
    } on FormatException catch (error) {
      return SessionSendOutcome.failed(error.message);
    }
    _sending = true;
    notifyListeners();
    try {
      final result = await session.write(bytes);
      if (result.succeeded) {
        _recordHistory();
        return const SessionSendOutcome.ok();
      }
      final count = result.acceptedBytes;
      return SessionSendOutcome.failed(
        AppL10n.isZh
            ? '${result.reason ?? '发送失败'} · ${count == null ? '写入量未知' : '已写入 $count B'}'
            : '${result.reason ?? 'Send failed'} · ${count == null ? 'Unknown written bytes' : 'Wrote $count B'}',
      );
    } finally {
      _sending = false;
      if (!_disposed) notifyListeners();
    }
  }

  SessionSendOutcome toggleLoop(ConnectionSnapshot connection) {
    if (_disposed || session.closed) return const SessionSendOutcome.ok();
    try {
      if (loopActive) {
        session.stopLoop();
      } else if (canSend(connection)) {
        session.startLoop(encodeWireBytes());
      }
      _loopActive = loopActive;
      notifyListeners();
      return const SessionSendOutcome.ok();
    } on FormatException catch (error) {
      return SessionSendOutcome.failed(error.message);
    } catch (error) {
      return SessionSendOutcome.failed('$error');
    }
  }

  void _recordHistory() {
    if (session.draft.isEmpty) return;
    final entry = SendHistoryEntry(
      draft: session.draft,
      hex: display.sendHex,
      appendCR: display.appendCR,
      appendLF: display.appendLF,
      checksum: display.sendChecksum,
    );
    _history.removeWhere(
      (item) => item.draft == entry.draft && item.hex == entry.hex,
    );
    _history.insert(0, entry);
    if (_history.length > maxHistory) {
      _history.removeLast();
    }
  }

  void _refreshLoopDraft() {
    if (!loopActive) return;
    try {
      session.updateLoop(encodeWireBytes());
    } on FormatException {
      session.updateLoop(Uint8List(0));
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _loopChanges?.removeListener(_onLoopChanged);
    _loopChanges = null;
    _taskChanges?.removeListener(_onExternalChanged);
    _taskChanges = null;
    _catalogChanges?.removeListener(_onExternalChanged);
    _catalogChanges = null;
    super.dispose();
  }
}
