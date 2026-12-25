import 'dart:async';

import '../../../shared/logging/bounded_log_buffer.dart';
import '../../../shared/platform/observable.dart';
import '../../../shared/scripting/lua_script_contract.dart';
import '../domain/interaction_protocol.dart';
import 'general_sample_lua_source.dart';
import 'interaction_draft.dart';
import 'lua_general_draft.dart';
import 'lua_runtime.dart';
import 'lua_script_store.dart';

/// 通用脚本单条控制台输出记录。
class LuaConsoleEntry {
  const LuaConsoleEntry({
    required this.timestamp,
    required this.message,
    this.isError = false,
  });

  final DateTime timestamp;
  final String message;
  final bool isError;
}

/// 纯 Dart 无 UI 依赖的 Lua 工作区深模块：
/// 统一托管通用脚本与交互协议草稿的创建、校验、保存、删除与通用脚本运行生命周期，
/// 并封装交互协议的租约与静态引用查询，使展示层仅依赖单一工作区接口。
class LuaWorkspaceService extends CoreChangeNotifier {
  LuaWorkspaceService({
    required this.scriptStore,
    required this.runtime,
    this.activeInteractionLeaseHolders,
    bool Function(String id)? isInteractionReferenced,
    CoreListenable? interactionLeaseChanges,
    Future<List<ScriptDiagnostic>> Function(InteractionProtocol protocol)?
    validateInteractionProtocol,
  }) : _isInteractionReferenced = isInteractionReferenced,
       _interactionLeaseChanges = interactionLeaseChanges,
       _validateInteractionProtocol =
           validateInteractionProtocol ?? runtime.validate {
    _interactionLeaseChanges?.addListener(_notify);
    scriptStore.addListener(_syncFromStore);
    if (scriptStore.initialized) {
      _syncFromStore();
    }
  }

  final LuaScriptStore scriptStore;
  final LuaRuntime runtime;
  final List<String> Function(String id)? activeInteractionLeaseHolders;
  final bool Function(String id)? _isInteractionReferenced;
  final CoreListenable? _interactionLeaseChanges;
  final Future<List<ScriptDiagnostic>> Function(InteractionProtocol protocol)
  _validateInteractionProtocol;

  static const int maxConsoleEntries = 2000;
  static const int maxConsoleBytes = 4 * 1024 * 1024;
  static const Duration _consoleFlushInterval = Duration(milliseconds: 33);

  /// 独立控制台日志通知通道：高频 `print` 仅局部刷新输出面板，不广播整页工作区。
  final CoreChangeNotifier consoleChanges = CoreChangeNotifier();

  final Map<String, LuaGeneralDraft> _drafts = {};
  final Map<String, InteractionDraft> _interactionDrafts = {};
  final BoundedLogBuffer<LuaConsoleEntry> _console =
      BoundedLogBuffer<LuaConsoleEntry>(
        maxEntries: maxConsoleEntries,
        maxBytes: maxConsoleBytes,
        byteEstimator: (e) => e.message.length * 2 + 64,
      );
  List<LuaConsoleEntry>? _consoleSnapshot;
  Timer? _consoleFlushTimer;
  LuaGeneralRun? _activeRun;
  StreamSubscription<LuaGeneralRunEvent>? _runSub;
  String? _runningScriptId;
  bool _initialized = false;
  bool _disposed = false;
  int _sequence = 0;

  bool get initialized => _initialized;
  List<LuaGeneralDraft> get generalDrafts => List.unmodifiable(_drafts.values);
  List<InteractionDraft> get interactionDrafts =>
      List.unmodifiable(_interactionDrafts.values);
  List<LuaConsoleEntry> get consoleEntries =>
      _consoleSnapshot ??= _console.toUnmodifiableList();
  bool get isRunning => _activeRun != null;
  String? get runningScriptId => _runningScriptId;

  bool isInteractionLeased(String id) =>
      (activeInteractionLeaseHolders?.call(id) ?? const <String>[]).isNotEmpty;

  bool isInteractionReferenced(String id) =>
      _isInteractionReferenced?.call(id) ?? false;

  LuaGeneralDraft? draftById(String id) => _drafts[id];
  InteractionDraft interaction(String id) =>
      _interactionDrafts[id] ?? (throw ArgumentError('交互协议不存在：$id'));

  void _syncFromStore() {
    final storedGeneral = scriptStore.listByCategory(LuaScriptCategory.general);
    final generalIds = <String>{};
    for (final record in storedGeneral) {
      generalIds.add(record.id);
      if (!_drafts.containsKey(record.id)) {
        _drafts[record.id] = LuaGeneralDraft(record, onChanged: _notify);
      }
    }
    _drafts.removeWhere((id, draft) => !draft.isNew && !generalIds.contains(id));

    final storedInteractions = scriptStore.listByCategory(
      LuaScriptCategory.interaction,
    );
    final interactionIds = <String>{};
    for (final record in storedInteractions) {
      interactionIds.add(record.id);
      final existing = _interactionDrafts[record.id];
      if (existing == null) {
        final protocol = InteractionProtocol(
          id: record.id,
          name: record.name,
          source: record.source,
        );
        _interactionDrafts[record.id] = InteractionDraft(
          protocol,
          validated: record.validatedDigest == protocol.digest,
          onChanged: _notify,
        );
      } else if (!existing.isDirty &&
          record.validatedDigest != null &&
          record.source == existing.source) {
        final protocol = InteractionProtocol(
          id: record.id,
          name: record.name,
          source: record.source,
        );
        if (record.validatedDigest == protocol.digest) {
          existing.syncExternalValidated(record.source);
        }
      }
    }
    _interactionDrafts.removeWhere((id, draft) {
      if (draft.isNew || interactionIds.contains(id)) return false;
      draft.invalidateValidation();
      return true;
    });

    _initialized = scriptStore.initialized;
    _notify();
  }

  InteractionDraft createInteraction(
    String name,
    InteractionPurpose purpose, {
    String? source,
  }) {
    if (!scriptStore.initialized) {
      throw StateError('脚本库尚未初始化');
    }
    final names = _interactionDrafts.values.map((d) => d.name).toSet();
    final unique = _uniqueDraftName(name, names);
    final id =
        'interaction-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    final draft = InteractionDraft(
      InteractionProtocol(
        id: id,
        name: unique,
        source: source ?? newInteractionSource(unique, purpose),
      ),
      isNew: true,
      onChanged: _notify,
    );
    _interactionDrafts[draft.id] = draft;
    _notify();
    return draft;
  }

  Future<InteractionValidationResult> validateInteraction(String id) {
    final draft = interaction(id);
    return draft.validate(_validateInteractionProtocol);
  }

  Future<void> saveInteraction(String id) async {
    final draft = interaction(id);
    final revision = draft.revision;
    final wasRunnable = draft.runnable;
    final value = draft.build();
    final existingDigest = scriptStore.findById(id)?.validatedDigest;
    final validatedDigest = wasRunnable
        ? value.digest
        : (existingDigest == value.digest ? existingDigest : null);
    await scriptStore.upsert(
      LuaScriptRecord(
        id: value.id,
        name: value.name,
        category: LuaScriptCategory.interaction,
        source: value.source,
        validatedDigest: validatedDigest,
      ),
    );
    draft.acceptSaved(value, revision);
    _notify();
  }

  Future<void> deleteInteraction(String id) async {
    final holders = activeInteractionLeaseHolders?.call(id) ?? const <String>[];
    if (holders.isNotEmpty) {
      throw StateError('交互协议正在被执行（${holders.join('、')}），请先停止对应任务');
    }
    await scriptStore.remove(id);
    _interactionDrafts.remove(id)?.invalidateValidation();
    _notify();
  }

  static String _uniqueDraftName(String base, Set<String> existing) {
    if (!existing.contains(base)) return base;
    var index = 2;
    while (existing.contains('$base $index')) {
      index++;
    }
    return '$base $index';
  }

  LuaGeneralDraft createGeneralScript(String name, {String? source}) {
    final trimmed = name.trim().isEmpty ? '新建通用脚本' : name.trim();
    final id = scriptStore.nextId(LuaScriptCategory.general);
    final record = LuaScriptRecord(
      id: id,
      name: trimmed,
      category: LuaScriptCategory.general,
      source: source ?? newGeneralScriptSource(trimmed),
    );
    final draft = LuaGeneralDraft(
      record.copyWith(name: '', source: ''),
      isNew: true,
      onChanged: _notify,
    );
    draft.rename(record.name);
    draft.setSource(record.source);
    _drafts[id] = draft;
    _notify();
    return draft;
  }

  Future<void> saveGeneralScript(String id) async {
    final draft = _drafts[id] ?? (throw ArgumentError('通用脚本不存在：$id'));
    final record = draft.toRecord();
    await scriptStore.upsert(record);
    draft.markSaved(record);
    _notify();
  }

  Future<void> deleteGeneralScript(String id) async {
    if (_runningScriptId == id) {
      await stopRun();
    }
    _drafts.remove(id);
    await scriptStore.remove(id);
    _notify();
  }

  Future<List<ScriptDiagnostic>> validateGeneralScript(String id) async {
    final draft = _drafts[id];
    if (draft == null) return const [];
    final serial = draft.beginValidation();
    final diagnostics = await runtime.validateSyntaxOnly(draft.source);
    draft.finishValidation(serial, diagnostics);
    return diagnostics;
  }

  /// 直接运行当前草稿内容（无需先保存），便于在 Lua 页内快速调试。
  Future<void> runDraft(String id) async {
    final draft = _drafts[id] ?? (throw ArgumentError('通用脚本不存在：$id'));
    if (_activeRun != null) {
      await stopRun();
    }
    _appendConsole(
      LuaConsoleEntry(
        timestamp: DateTime.now(),
        message: '▶ 开始运行「${draft.name}」',
      ),
    );
    _runningScriptId = id;
    final run = runtime.startGeneral(
      draft.source,
      workingDirectory: scriptStore.scriptsDirectoryPath,
    );
    _activeRun = run;
    _notify();

    _runSub = run.events.listen((event) {
      if (event.output != null) {
        _appendConsole(
          LuaConsoleEntry(
            timestamp: event.timestamp,
            message: event.output!,
            isError: event.isError,
          ),
        );
      }
      if (event.terminal != null) {
        final summary = switch (event.terminal!) {
          LuaGeneralRunTerminal.done => '■ 运行完成',
          LuaGeneralRunTerminal.cancelled => '■ 已停止运行',
          LuaGeneralRunTerminal.failed =>
            '✖ 运行失败：${event.error ?? "未知错误"}',
        };
        _appendConsole(
          LuaConsoleEntry(
            timestamp: event.timestamp,
            message: summary,
            isError: event.terminal == LuaGeneralRunTerminal.failed,
          ),
          flushImmediately: true,
        );
        if (identical(_activeRun, run)) {
          _activeRun = null;
          _runningScriptId = null;
          _runSub = null;
        }
        _notify();
      }
    });
  }

  Future<void> stopRun() async {
    final run = _activeRun;
    if (run == null) return;
    await run.cancel();
    await run.completed;
  }

  void clearConsole() {
    _consoleFlushTimer?.cancel();
    _consoleFlushTimer = null;
    _console.clear();
    _consoleSnapshot = const [];
    if (!_disposed) consoleChanges.notifyListeners();
  }

  void _appendConsole(
    LuaConsoleEntry entry, {
    bool flushImmediately = false,
  }) {
    _console.add(entry);
    _consoleSnapshot = null;
    if (_disposed) return;
    if (flushImmediately) {
      _consoleFlushTimer?.cancel();
      _consoleFlushTimer = null;
      consoleChanges.notifyListeners();
      return;
    }
    _consoleFlushTimer ??= Timer(_consoleFlushInterval, () {
      _consoleFlushTimer = null;
      if (!_disposed) consoleChanges.notifyListeners();
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _consoleFlushTimer?.cancel();
    _consoleFlushTimer = null;
    consoleChanges.dispose();
    scriptStore.removeListener(_syncFromStore);
    _interactionLeaseChanges?.removeListener(_notify);
    for (final draft in _interactionDrafts.values) {
      draft.invalidateValidation();
    }
    unawaited(_runSub?.cancel());
    unawaited(_activeRun?.cancel());
    super.dispose();
  }
}
