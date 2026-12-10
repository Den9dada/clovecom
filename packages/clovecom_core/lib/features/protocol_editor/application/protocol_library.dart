import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../lua/lua.dart';
import '../domain/protocol.dart';
import 'drafts.dart';
import 'project_defaults.dart';
import '../../../shared/platform/configuration_file.dart';
import '../../../shared/platform/observable.dart';

/// 协议被删除时广播给全应用消费方，用于同步清理静态引用。
class ProtocolDeletedEvent {
  const ProtocolDeletedEvent({
    required this.id,
    required this.name,
    required this.isInteraction,
  });
  final String id;
  final String name;
  final bool isInteraction;
}

/// 运行中协议任务持有的具名租约：固定已保存快照，存续期间阻止删除对应协议。
class ProtocolLease {
  ProtocolLease._(this.protocol, this.holder, this._release);

  final InteractionProtocol protocol;
  final String holder;
  final void Function() _release;
  bool _released = false;

  bool get released => _released;

  void release() {
    if (_released) return;
    _released = true;
    _release();
  }
}

/// 仅用于内部发射无载荷信号的细粒度通知器。
class _SignalNotifier extends CoreChangeNotifier {
  void emit() => notifyListeners();
}

/// 构帧表单中的单个可编辑字段描述（屏蔽 FieldRole / FieldType 内部规则）。
class ProtocolFrameFieldDescriptor {
  const ProtocolFrameFieldDescriptor({
    required this.name,
    required this.label,
    required this.hintText,
    required this.defaultValue,
    required this.isBytes,
  });

  final String name;
  final String label;
  final String hintText;
  final String defaultValue;
  final bool isBytes;
}

/// 构帧表单中的消息类型选项。
class ProtocolFrameMessageOption {
  const ProtocolFrameMessageOption({required this.id, required this.name});

  final String id;
  final String name;
}

/// 已保存解析协议的构帧表单描述，供通信会话按描述符渲染表单。
class ProtocolFrameFormDescriptor {
  const ProtocolFrameFormDescriptor({
    required this.protocolId,
    required this.protocolName,
    required this.messageTypeId,
    required this.messageTypeName,
    required this.messageTypes,
    required this.fields,
  });

  final String protocolId;
  final String protocolName;
  final String messageTypeId;
  final String messageTypeName;
  final List<ProtocolFrameMessageOption> messageTypes;
  final List<ProtocolFrameFieldDescriptor> fields;
}

/// 构帧编码预览结果。
class ProtocolFrameBuildResult {
  const ProtocolFrameBuildResult({
    required this.bytes,
    required this.hexPreview,
    required this.error,
  });

  final Uint8List? bytes;
  final String? hexPreview;
  final String? error;
}

/// 应用级协议库深模块：全应用所有解析协议与交互协议的唯一来源。
///
/// 编辑草稿与持久化快照隔离；对外拆离「已保存目录」「编辑草稿」「协议租约」三条通知通道，
/// 通信会话等外部消费方仅订阅 [catalogChanges]，避免草稿编辑与租约变动触发跨页重建。
class ProtocolLibrary extends CoreChangeNotifier {
  ProtocolLibrary({
    LuaRuntime? runtime,
    LuaScriptStore? scriptStore,
    this.persist,
  }) : runtime = runtime ?? LuaRuntime(),
       scriptStore = scriptStore ?? LuaScriptStore(),
       _ownsScriptStore = scriptStore == null {
    this.scriptStore.addListener(_onScriptStoreChanged);
  }

  final LuaRuntime runtime;
  final LuaScriptStore scriptStore;
  final bool _ownsScriptStore;
  final Future<void> Function(Map<String, dynamic>)? persist;
  final Map<String, ProtocolDraft> _protocols = {};
  Map<String, ProtocolDefinition> _savedProtocols = {};
  Map<String, InteractionProtocol> _savedInteractions = {};
  List<ProtocolDefinition> _savedProtocolsList = const [];
  List<InteractionProtocol> _savedInteractionsList = const [];
  Map<InteractionPurpose, List<InteractionProtocol>> _interactionsByPurpose =
      const {};
  Map<String, String> _validatedDigests = {};
  final Map<String, List<String>> _activeLeases = {};
  final List<bool Function(String protocolId)> _referenceCheckers = [];
  final _deletedController = StreamController<ProtocolDeletedEvent>.broadcast();
  final _catalogNotifier = _SignalNotifier();
  final _draftNotifier = _SignalNotifier();
  final _leaseNotifier = _SignalNotifier();

  File? _file;
  bool _disposed = false;
  bool _initialized = false;
  int _sequence = 0;
  int _catalogVersion = 0;
  String? operation;

  bool get initialized => _initialized;

  /// 已保存协议目录版本号：仅在初始化、保存或删除已保存协议时递增。
  int get catalogVersion => _catalogVersion;

  /// 已保存协议目录变更通知（通信会话、快捷指令等外部消费方应只订阅此通道）。
  CoreListenable get catalogChanges => _catalogNotifier;

  /// 编辑草稿与保存状态变更通知（仅协议编辑页订阅）。
  CoreListenable get draftChanges => _draftNotifier;

  /// 协议租约变更通知（仅协议编辑页等需要感知占用状态的视图订阅）。
  CoreListenable get leaseChanges => _leaseNotifier;

  /// 创建与当前协议库共享脚本存储、运行时、租约与校验缓存的 Lua 工作区模块。
  LuaWorkspaceService createLuaWorkspace() => LuaWorkspaceService(
    scriptStore: scriptStore,
    runtime: runtime,
    activeInteractionLeaseHolders: activeLeaseHolders,
    isInteractionReferenced: isReferenced,
    interactionLeaseChanges: leaseChanges,
    validateInteractionProtocol: ensureInteractionValidated,
  );

  List<ProtocolDraft> get protocolDrafts =>
      List.unmodifiable(_protocols.values);

  /// 已保存的解析协议目录（供通信会话实时断帧与构帧使用）。
  List<ProtocolDefinition> get savedProtocols => _savedProtocolsList;
  ProtocolDefinition? savedProtocol(String id) => _savedProtocols[id];

  /// 已保存的交互协议目录（供通信会话与快捷指令使用）。
  List<InteractionProtocol> get savedInteractions => _savedInteractionsList;
  InteractionProtocol? savedInteraction(String id) => _savedInteractions[id];

  /// 协议删除事件流：供快捷指令、通信会话等消费方同步解绑。
  Stream<ProtocolDeletedEvent> get onProtocolDeleted =>
      _deletedController.stream;

  /// 按用途筛选已保存的交互协议（走目录缓存，不重复解析元数据）；元数据损坏的脚本自动跳过。
  List<InteractionProtocol> interactionsFor({
    Set<InteractionPurpose>? purposes,
  }) {
    if (purposes == null) {
      return List.unmodifiable([
        for (final item in _savedInteractionsList)
          if (item.tryMetadata != null) item,
      ]);
    }
    if (purposes.length == 1) {
      return _interactionsByPurpose[purposes.first] ?? const [];
    }
    return List.unmodifiable([
      for (final item in _savedInteractionsList)
        if (item.tryMetadata != null &&
            purposes.contains(item.tryMetadata!.purpose))
          item,
    ]);
  }

  /// 在指定用途集合内解析有效的交互协议 ID：优先保留 [preferredId]，其次按 [fallbackName] 匹配，最后取首项。
  String? resolveInteractionId({
    String? preferredId,
    required Set<InteractionPurpose> purposes,
    String? fallbackName,
  }) {
    final candidates = interactionsFor(purposes: purposes);
    if (candidates.isEmpty) return null;
    if (preferredId != null && candidates.any((p) => p.id == preferredId)) {
      return preferredId;
    }
    if (fallbackName != null) {
      for (final item in candidates) {
        if (item.name == fallbackName) return item.id;
      }
    }
    return candidates.first.id;
  }

  /// 按文件路径、脚本目录文件名、已保存名称或 ID 解析交互协议。
  /// 若命中已保存协议，返回 [savedId] 以便调用方通过协议库租约执行。
  Future<({String? savedId, InteractionProtocol protocol})>
  resolveInteractionSpec(String spec, {Directory? scriptsDirectory}) async {
    final trimmed = spec.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('缺少协议 Lua 脚本文件名或路径');
    }

    // 1. 直接按本地文件路径加载（支持绝对路径、相对路径及含空格文件名）。
    final directFile = File(trimmed);
    if (await directFile.exists()) {
      return (
        savedId: null,
        protocol: InteractionProtocol(
          id: 'adhoc-file',
          name: p.basename(directFile.path),
          source: await directFile.readAsString(),
        ),
      );
    }

    final candidateNames = <String>[
      trimmed,
      if (!trimmed.toLowerCase().endsWith('.lua')) '$trimmed.lua',
    ];
    final lowerSet = candidateNames.map((e) => e.toLowerCase()).toSet();

    // 2. 优先匹配协议库中已保存的交互协议（走协议租约与校验缓存）。
    for (final item in savedInteractions) {
      final idLower = item.id.toLowerCase();
      final nameLower = item.name.toLowerCase();
      if (lowerSet.contains(nameLower) ||
          lowerSet.contains(idLower) ||
          lowerSet.contains('$idLower.lua')) {
        return (savedId: item.id, protocol: item);
      }
    }

    // 3. 在脚本目录中按文件名兜底查找（兼容未纳入 manifest 的脚本文件）。
    if (scriptsDirectory != null) {
      for (final fileName in candidateNames) {
        final candidate = File(p.join(scriptsDirectory.path, fileName));
        if (await candidate.exists()) {
          return (
            savedId: null,
            protocol: InteractionProtocol(
              id: p.basenameWithoutExtension(candidate.path),
              name: p.basename(candidate.path),
              source: await candidate.readAsString(),
            ),
          );
        }
      }
    }

    final available = [for (final item in savedInteractions) item.name].join(', ');
    throw ArgumentError(
      '未找到协议脚本 "$trimmed"（请传入已保存交互协议名称/ID 或 .lua 脚本路径'
      '${available.isEmpty ? '' : '；当前可用：$available'}）',
    );
  }

  /// 为指定已保存解析协议创建独立的流式解码器。
  FrameDecoder createDecoder(String protocolId) {
    final definition =
        _savedProtocols[protocolId] ?? (throw ArgumentError('解析协议不存在或尚未保存'));
    return FrameDecoder(definition);
  }

  /// 描述已保存解析协议的构帧表单结构，屏蔽字段角色过滤与提示规则。
  ProtocolFrameFormDescriptor describeFrameForm(
    String protocolId, {
    String? messageTypeId,
  }) {
    final definition =
        _savedProtocols[protocolId] ?? (throw ArgumentError('解析协议不存在或尚未保存'));
    final target = messageTypeId == null
        ? definition.messageTypes.first
        : definition.messageTypes.firstWhere(
            (m) => m.id == messageTypeId,
            orElse: () => definition.messageTypes.first,
          );
    final fields = <ProtocolFrameFieldDescriptor>[
      for (final field in target.fields)
        if (field.fixed == null &&
            field.role != FieldRole.checksum &&
            field.role != FieldRole.skip &&
            field.role != FieldRole.length)
          ProtocolFrameFieldDescriptor(
            name: field.name,
            label: '${field.name} (${field.type.name}, ${field.size}B)',
            hintText: field.type == FieldType.bytes
                ? 'HEX 字节（如 01 02）'
                : '数值（留空默认 0）',
            defaultValue: field.sampleValue,
            isBytes: field.type == FieldType.bytes,
          ),
    ];
    return ProtocolFrameFormDescriptor(
      protocolId: definition.id,
      protocolName: definition.name,
      messageTypeId: target.id,
      messageTypeName: target.name,
      messageTypes: List.unmodifiable([
        for (final m in definition.messageTypes)
          ProtocolFrameMessageOption(id: m.id, name: m.name),
      ]),
      fields: List.unmodifiable(fields),
    );
  }

  /// 按已保存解析协议（及可选消息类型）构造线缆帧字节。
  Uint8List encodeFrame(
    String protocolId, {
    String? messageTypeId,
    Map<String, String> fieldValues = const {},
    int? frameLength,
  }) {
    final definition =
        _savedProtocols[protocolId] ?? (throw ArgumentError('解析协议不存在或尚未保存'));
    final target = messageTypeId == null
        ? definition.messageTypes.first
        : definition.messageTypes.firstWhere(
            (m) => m.id == messageTypeId,
            orElse: () => throw ArgumentError('消息类型不存在：$messageTypeId'),
          );
    return target.encodeFrame(
      fieldValues: fieldValues,
      frameLength: frameLength,
    );
  }

  /// 尝试按已保存解析协议构帧并返回字节与 HEX 预览，失败时返回错误文本。
  ProtocolFrameBuildResult tryEncodeFrame(
    String protocolId, {
    String? messageTypeId,
    Map<String, String> fieldValues = const {},
    int? frameLength,
  }) {
    try {
      final bytes = encodeFrame(
        protocolId,
        messageTypeId: messageTypeId,
        fieldValues: fieldValues,
        frameLength: frameLength,
      );
      final hex = bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
      return ProtocolFrameBuildResult(
        bytes: bytes,
        hexPreview: hex,
        error: null,
      );
    } catch (e) {
      return ProtocolFrameBuildResult(
        bytes: null,
        hexPreview: null,
        error: '$e',
      );
    }
  }

  /// 按 ID 或名称解析已保存的解析协议（与 [resolveInteractionSpec] 对称）。
  ProtocolDefinition resolveParserSpec(String spec) {
    final trimmed = spec.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('解析协议标识不能为空');
    }
    for (final item in _savedProtocolsList) {
      if (item.id == trimmed || item.name == trimmed) return item;
    }
    throw ArgumentError('未找到已保存的解析协议：$trimmed');
  }

  /// 判断已保存交互协议当前内容是否已通过校验且未发生改动。
  bool isInteractionValidated(String id) {
    final saved = _savedInteractions[id];
    return saved != null && _validatedDigests[id] == saved.digest;
  }

  /// 仅当脚本尚未在当前内容摘要下校验通过时才调用 Lua 校验进程。
  Future<List<ScriptDiagnostic>> ensureInteractionValidated(
    InteractionProtocol protocol,
  ) async {
    if (_validatedDigests[protocol.id] == protocol.digest) {
      return const [];
    }
    final diagnostics = await runtime.validate(protocol);
    if (diagnostics.isEmpty &&
        _savedInteractions[protocol.id]?.digest == protocol.digest) {
      _validatedDigests = {..._validatedDigests, protocol.id: protocol.digest};
      if (_initialized && operation == null) {
        try {
          await scriptStore.updateValidatedDigest(protocol.id, protocol.digest);
        } catch (_) {
          // 缓存落盘失败不阻断本次执行，内存态仍有效。
        }
      }
      _notifyDraft();
    }
    return diagnostics;
  }

  /// 为即将执行的交互协议任务获取快照租约：
  /// 按摘要复用/执行 Lua 校验 + 登记具名活跃租约。
  Future<ProtocolLease> acquireInteractionLease(
    String id, {
    required String holder,
  }) async {
    if (operation != null) throw StateError('请等待协议库保存完成');
    final protocol =
        _savedInteractions[id] ?? (throw StateError('请先在协议编辑页保存该交互协议'));
    protocol.metadata;
    final diagnostics = await ensureInteractionValidated(protocol);
    if (diagnostics.isNotEmpty) {
      throw StateError(diagnostics.join('\n'));
    }
    if (operation != null ||
        _savedInteractions[id]?.digest != protocol.digest) {
      throw StateError('协议库状态已变化，请重试');
    }
    final holders = _activeLeases.putIfAbsent(id, () => <String>[]);
    holders.add(holder);
    _notifyLease();
    return ProtocolLease._(protocol, holder, () {
      final list = _activeLeases[id];
      if (list != null) {
        list.remove(holder);
        if (list.isEmpty) _activeLeases.remove(id);
      }
      _notifyLease();
    });
  }

  /// 活跃运行租约查询。
  bool isLeased(String id) => (_activeLeases[id]?.isNotEmpty ?? false);
  List<String> activeLeaseHolders(String id) =>
      List.unmodifiable(_activeLeases[id] ?? const <String>[]);

  /// 消费方注册静态引用检查器（如快捷指令、通信会话当前解析协议与扩展区选中协议）。
  CoreVoidCallback registerReferenceCheck(bool Function(String protocolId) check) {
    _referenceCheckers.add(check);
    return () => _referenceCheckers.remove(check);
  }

  /// 该协议是否正被活跃任务租用或被应用其他模块静态引用。
  bool isReferenced(String id) =>
      isLeased(id) || _referenceCheckers.any((check) => check(id));

  void _rebuildCatalogCache() {
    _savedProtocolsList = List.unmodifiable(_savedProtocols.values);
    _savedInteractionsList = List.unmodifiable(_savedInteractions.values);
    final grouped = <InteractionPurpose, List<InteractionProtocol>>{
      for (final purpose in InteractionPurpose.values)
        purpose: <InteractionProtocol>[],
    };
    for (final item in _savedInteractionsList) {
      final meta = item.tryMetadata;
      if (meta != null) {
        grouped[meta.purpose]!.add(item);
      }
    }
    _interactionsByPurpose = {
      for (final entry in grouped.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }

  void _notifyCatalog() {
    if (_disposed) return;
    _catalogVersion++;
    _catalogNotifier.emit();
    notifyListeners();
  }

  void _notifyDraft() {
    if (_disposed) return;
    _draftNotifier.emit();
    notifyListeners();
  }

  void _notifyLease() {
    if (_disposed) return;
    _leaseNotifier.emit();
    notifyListeners();
  }

  String _id(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  Future<void> initialize({File? file, Directory? scriptsDirectory}) async {
    if (_initialized) return;
    _file = file;
    Map<String, dynamic>? json;
    if (file != null && await file.exists()) {
      json = readConfigurationObject(
        jsonDecode(await file.readAsString()),
        name: '协议库',
        currentVersion: 7,
      );
    }
    final protocols = <String, ProtocolDefinition>{};
    if (json != null && json['protocols'] is! List) {
      throw const FormatException('协议库缺少解析协议列表');
    }
    for (final item in json?['protocols'] as List? ?? const []) {
      final value = ProtocolDefinition.fromJson(
        Map<String, dynamic>.from(item as Map),
      );
      if (protocols.containsKey(value.id)) {
        throw const FormatException('解析协议标识重复');
      }
      protocols[value.id] = value;
    }

    if (!scriptStore.initialized) {
      final resolvedScriptsDir =
          scriptsDirectory ??
          (file != null ? Directory('${file.parent.path}/scripts') : null);
      await scriptStore.initialize(directory: resolvedScriptsDir);
    }

    final interactions = <String, InteractionProtocol>{};
    final validated = <String, String>{};
    for (final record in scriptStore.listByCategory(
      LuaScriptCategory.interaction,
    )) {
      final value = InteractionProtocol(
        id: record.id,
        name: record.name,
        source: record.source,
      );
      interactions[value.id] = value;
      if (record.validatedDigest == value.digest) {
        validated[value.id] = value.digest;
      }
    }

    if (json == null && file != null) {
      await _writeProtocols(protocols);
    }
    _savedProtocols = protocols;
    _savedInteractions = interactions;
    _validatedDigests = validated;
    _rebuildCatalogCache();
    for (final p in protocols.values) {
      _protocols[p.id] = ProtocolDraft(p, onChanged: _notifyDraft);
    }
    _initialized = true;
    _notifyCatalog();
  }

  void _onScriptStoreChanged() {
    if (_disposed || !_initialized || operation != null) return;
    syncInteractionsFromStore();
  }

  /// 从 [scriptStore] 同步已保存交互协议快照，并向引用方广播已移除的协议删除事件。
  void syncInteractionsFromStore() {
    if (_disposed) return;
    final previous = _savedInteractions;
    final next = <String, InteractionProtocol>{};
    final validated = <String, String>{};
    for (final record in scriptStore.listByCategory(
      LuaScriptCategory.interaction,
    )) {
      final value = InteractionProtocol(
        id: record.id,
        name: record.name,
        source: record.source,
      );
      next[value.id] = value;
      if (record.validatedDigest == value.digest) {
        validated[value.id] = value.digest;
      }
    }
    var catalogChanged = previous.length != next.length;
    if (!catalogChanged) {
      for (final entry in next.entries) {
        final prev = previous[entry.key];
        if (prev == null ||
            prev.name != entry.value.name ||
            prev.source != entry.value.source) {
          catalogChanged = true;
          break;
        }
      }
    }
    _savedInteractions = next;
    _validatedDigests = validated;
    _rebuildCatalogCache();
    for (final entry in previous.entries) {
      if (!next.containsKey(entry.key) && !_disposed) {
        _deletedController.add(
          ProtocolDeletedEvent(
            id: entry.key,
            name: entry.value.name,
            isInteraction: true,
          ),
        );
      }
    }
    if (catalogChanged) {
      _notifyCatalog();
    }
  }

  Future<void> _writeProtocols(
    Map<String, ProtocolDefinition> protocols,
  ) async {
    final json = <String, dynamic>{
      'version': 7,
      'protocols': protocols.values.map((p) => p.toJson()).toList(),
    };
    if (persist != null) {
      await persist!(json);
      return;
    }
    final file = _file;
    if (file == null) return;
    await replaceConfigurationFile(
      file,
      const JsonEncoder.withIndent('  ').convert(json),
    );
  }

  Future<void> _command(
    String name,
    Future<void> Function() action, {
    bool notifyCatalogOnSuccess = false,
  }) async {
    if (operation != null) throw StateError('请等待当前保存操作完成');
    operation = name;
    _notifyDraft();
    var succeeded = false;
    try {
      await action();
      succeeded = true;
    } finally {
      operation = null;
      if (succeeded && notifyCatalogOnSuccess) {
        _notifyCatalog();
      } else {
        _notifyDraft();
      }
    }
  }

  void _ensureEditable() {
    if (!_initialized) throw StateError('协议库尚未载入');
    if (operation != null) throw StateError('请等待当前保存操作完成');
  }

  ProtocolDraft protocol(String id) =>
      _protocols[id] ?? (throw ArgumentError('协议不存在'));

  ProtocolDraft createProtocol(String name) {
    _ensureEditable();
    if (name.trim().isEmpty) throw const FormatException('协议名称不能为空');
    final draft = ProtocolDraft.create(
      id: _id('protocol'),
      name: name.trim(),
      onChanged: _notifyDraft,
    );
    _protocols[draft.id] = draft;
    _notifyDraft();
    return draft;
  }

  ProtocolDraft duplicateProtocol(String id, String name) {
    _ensureEditable();
    final draft = ProtocolDraft.copyOf(
      protocol(id),
      id: _id('protocol'),
      name: name,
      onChanged: _notifyDraft,
    );
    _protocols[draft.id] = draft;
    _notifyDraft();
    return draft;
  }

  String exportProtocol(String id) =>
      const JsonEncoder.withIndent('  ').convert(protocol(id).build().toJson());

  ProtocolDraft importProtocol(String source) {
    _ensureEditable();
    final value = jsonDecode(source.replaceFirst(RegExp(r'^\uFEFF'), ''));
    if (value is! Map<String, dynamic>) {
      throw const FormatException('协议文件必须是 JSON 对象');
    }
    final definition = ProtocolDefinition.fromJson(value);
    final names = protocolDrafts.map((d) => d.values['name'] as String).toSet();
    final draft = ProtocolDraft.copyOf(
      ProtocolDraft(definition),
      id: _id('protocol'),
      name: names.contains(definition.name)
          ? nextDraftName(definition.name, names)
          : definition.name,
      onChanged: _notifyDraft,
    );
    _protocols[draft.id] = draft;
    _notifyDraft();
    return draft;
  }

  Future<void> saveProtocol(String id) => _command(
    '保存协议',
    () async {
      final draft = protocol(id), revision = protocol(id).revision;
      final value = draft.build();
      final saved = {..._savedProtocols, id: value};
      await _writeProtocols(saved);
      _savedProtocols = saved;
      _rebuildCatalogCache();
      draft.acceptSaved(value, savedRevision: revision);
    },
    notifyCatalogOnSuccess: true,
  );

  Future<void> deleteProtocol(String id) => _command(
    '删除协议',
    () async {
      final removedName =
          _savedProtocols[id]?.name ??
          (_protocols[id]?.values['name'] as String?) ??
          id;
      final wasSaved = _savedProtocols.containsKey(id);
      final saved = {..._savedProtocols}..remove(id);
      await _writeProtocols(saved);
      _savedProtocols = saved;
      _rebuildCatalogCache();
      _protocols.remove(id);
      if (wasSaved && !_disposed) {
        _deletedController.add(
          ProtocolDeletedEvent(id: id, name: removedName, isInteraction: false),
        );
      }
    },
    notifyCatalogOnSuccess: true,
  );

  @override
  void dispose() {
    _disposed = true;
    scriptStore.removeListener(_onScriptStoreChanged);
    unawaited(_deletedController.close());
    _catalogNotifier.dispose();
    _draftNotifier.dispose();
    _leaseNotifier.dispose();
    if (_ownsScriptStore) scriptStore.dispose();
    super.dispose();
  }
}
