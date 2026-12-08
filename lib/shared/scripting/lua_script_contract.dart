import 'dart:async';

/// Lua 脚本分类：在创建或导入时确定，两类契约不同、不互相转换。
enum LuaScriptCategory {
  /// 交互协议脚本：须包含 `protocol-config` 头并返回 `{run = run}`，由协议库托管并供通信会话执行。
  interaction('interaction', '交互协议'),

  /// 通用脚本：标准 Lua 5.4 顶层脚本，在 Lua 页内独立运行并输出控制台日志。
  general('general', '通用');

  const LuaScriptCategory(this.wireName, this.label);

  final String wireName;
  final String label;

  static LuaScriptCategory parse(String raw) => values.firstWhere(
    (value) => value.wireName == raw || value.name == raw,
    orElse: () => throw FormatException('未知的 Lua 脚本分类：$raw'),
  );
}

/// 统一脚本存储中的单条持久化脚本记录。
class LuaScriptRecord {
  const LuaScriptRecord({
    required this.id,
    required this.name,
    required this.category,
    required this.source,
    this.validatedDigest,
  });

  final String id;
  final String name;
  final LuaScriptCategory category;
  final String source;
  final String? validatedDigest;

  LuaScriptRecord copyWith({
    String? name,
    String? source,
    String? validatedDigest,
    bool clearValidatedDigest = false,
  }) => LuaScriptRecord(
    id: id,
    name: name ?? this.name,
    category: category,
    source: source ?? this.source,
    validatedDigest: clearValidatedDigest
        ? null
        : (validatedDigest ?? this.validatedDigest),
  );
}

/// 通用脚本运行过程中的输出与终态事件。
enum LuaGeneralRunTerminal { done, failed, cancelled }

class LuaGeneralRunEvent {
  const LuaGeneralRunEvent._({
    required this.timestamp,
    this.output,
    this.isError = false,
    this.terminal,
    this.error,
  });

  factory LuaGeneralRunEvent.stdout(String message) => LuaGeneralRunEvent._(
    timestamp: DateTime.now(),
    output: message,
  );

  factory LuaGeneralRunEvent.stderr(String message) => LuaGeneralRunEvent._(
    timestamp: DateTime.now(),
    output: message,
    isError: true,
  );

  factory LuaGeneralRunEvent.finished(
    LuaGeneralRunTerminal terminal, {
    String? error,
  }) => LuaGeneralRunEvent._(
    timestamp: DateTime.now(),
    terminal: terminal,
    error: error,
    isError: terminal == LuaGeneralRunTerminal.failed,
  );

  final DateTime timestamp;
  final String? output;
  final bool isError;
  final LuaGeneralRunTerminal? terminal;
  final String? error;
}

/// 一次通用 Lua 脚本的运行句柄，支持订阅控制台输出与随时取消终止子进程。
abstract interface class LuaGeneralRun {
  Stream<LuaGeneralRunEvent> get events;
  Future<void> get completed;
  Future<void> cancel();
}

/// 统一 Lua 脚本存储契约：屏蔽磁盘 `.lua` 文件与清单细节，供协议库与 Lua 页共享。
abstract interface class LuaScriptStoreContract {
  bool get initialized;
  String? get scriptsDirectoryPath;
  List<LuaScriptRecord> listByCategory(LuaScriptCategory category);
  LuaScriptRecord? findById(String id);

  Future<void> upsert(LuaScriptRecord record);
  Future<void> updateValidatedDigest(String id, String? digest);
  Future<void> remove(String id);
}
