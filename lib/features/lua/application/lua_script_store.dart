import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../shared/platform/configuration_file.dart';
import '../../../shared/scripting/lua_script_contract.dart';
import 'general_sample_lua_source.dart';
import 'raw_binary_lua_source.dart';
import 'raw_binary_receive_lua_source.dart';
import 'ymodem_lua_source.dart';
import 'ymodem_receive_lua_source.dart';

/// 统一 Lua 脚本磁盘存储深模块：`${supportDir}/scripts/` 下以独立 `<id>.lua` 文件存放源码，
/// 配合 `manifest.json` 维护脚本元数据、分类（交互协议 / 通用）、顺序与校验摘要。
///
/// 当 `directory == null` 时运行在纯内存模式（供单元测试与无盘环境使用）。
class LuaScriptStore extends ChangeNotifier implements LuaScriptStoreContract {
  LuaScriptStore();

  static const int currentManifestVersion = 1;

  Directory? _directory;
  final Map<String, LuaScriptRecord> _records = {};
  bool _initialized = false;
  bool _disposed = false;
  int _sequence = 0;

  @override
  bool get initialized => _initialized;

  @override
  String? get scriptsDirectoryPath => _directory?.path;

  List<LuaScriptRecord> get allRecords => List.unmodifiable(_records.values);

  @override
  List<LuaScriptRecord> listByCategory(LuaScriptCategory category) =>
      List.unmodifiable([
        for (final record in _records.values)
          if (record.category == category) record,
      ]);

  @override
  LuaScriptRecord? findById(String id) => _records[id];

  String nextId(LuaScriptCategory category) {
    final prefix = category == LuaScriptCategory.interaction
        ? 'interaction'
        : 'script';
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  }

  Future<void> initialize({Directory? directory}) async {
    if (_initialized) return;
    _directory = directory;
    _records.clear();

    if (directory != null) {
      final manifestFile = File(p.join(directory.path, 'manifest.json'));
      if (await manifestFile.exists()) {
        final manifest = readConfigurationObject(
          jsonDecode(await manifestFile.readAsString()),
          name: 'Lua 脚本清单',
          currentVersion: currentManifestVersion,
        );
        final items = manifest['scripts'];
        if (items is! List) {
          throw const FormatException('Lua 脚本清单缺少 scripts 列表');
        }
        for (final raw in items) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as String;
          final name = map['name'] as String;
          final category = LuaScriptCategory.parse(map['category'] as String);
          final fileName = map['file'] as String? ?? '$id.lua';
          final scriptFile = File(p.join(directory.path, fileName));
          if (!await scriptFile.exists()) {
            throw FormatException('缺少脚本文件：$fileName');
          }
          final source = await scriptFile.readAsString();
          final digest = sha256.convert(utf8.encode(source)).toString();
          final rawValidated = map['validatedDigest'] as String?;
          _records[id] = LuaScriptRecord(
            id: id,
            name: name,
            category: category,
            source: source,
            validatedDigest: rawValidated == digest ? rawValidated : null,
          );
        }
        _initialized = true;
        _notify();
        return;
      }
    }

    _seedDefaults();
    await _persistAll();
    _initialized = true;
    _notify();
  }

  void _seedDefaults() {
    void seed(String name, LuaScriptCategory category, String source) {
      final id = nextId(category);
      _records[id] = LuaScriptRecord(
        id: id,
        name: name,
        category: category,
        source: source,
      );
    }

    seed(ymodemSendProtocolName, LuaScriptCategory.interaction, ymodemLuaSource);
    seed(
      ymodemReceiveProtocolName,
      LuaScriptCategory.interaction,
      ymodemReceiveLuaSource,
    );
    seed(
      rawBinaryProtocolName,
      LuaScriptCategory.interaction,
      rawBinaryLuaSource,
    );
    seed(
      rawBinaryReceiveProtocolName,
      LuaScriptCategory.interaction,
      rawBinaryReceiveLuaSource,
    );
    seed(
      generalSampleScriptName,
      LuaScriptCategory.general,
      generalSampleLuaSource,
    );
  }

  @override
  Future<void> upsert(LuaScriptRecord record) async {
    _records[record.id] = record;
    await _writeSingleSource(record);
    await _writeManifest();
    _notify();
  }

  @override
  Future<void> updateValidatedDigest(String id, String? digest) async {
    final existing = _records[id];
    if (existing == null) return;
    if (existing.validatedDigest == digest) return;
    _records[id] = digest == null
        ? existing.copyWith(clearValidatedDigest: true)
        : existing.copyWith(validatedDigest: digest);
    await _writeManifest();
    _notify();
  }

  @override
  Future<void> remove(String id) async {
    final removed = _records.remove(id);
    if (removed == null) return;
    final dir = _directory;
    if (dir != null) {
      final file = File(p.join(dir.path, _fileNameFor(id)));
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {
          // 文件删除失败不阻断清单清理。
        }
      }
    }
    await _writeManifest();
    _notify();
  }

  String _fileNameFor(String id) {
    final safe = id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return '$safe.lua';
  }

  Future<void> _persistAll() async {
    final dir = _directory;
    if (dir == null) return;
    await dir.create(recursive: true);
    for (final record in _records.values) {
      await _writeSingleSource(record);
    }
    await _writeManifest();
  }

  Future<void> _writeSingleSource(LuaScriptRecord record) async {
    final dir = _directory;
    if (dir == null) return;
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, _fileNameFor(record.id)));
    await replaceConfigurationFile(file, record.source);
  }

  Future<void> _writeManifest() async {
    final dir = _directory;
    if (dir == null) return;
    await dir.create(recursive: true);
    final manifest = <String, dynamic>{
      'version': currentManifestVersion,
      'scripts': [
        for (final record in _records.values)
          <String, dynamic>{
            'id': record.id,
            'name': record.name,
            'category': record.category.wireName,
            'file': _fileNameFor(record.id),
            if (record.validatedDigest != null)
              'validatedDigest': record.validatedDigest,
          },
      ],
    };
    final file = File(p.join(dir.path, 'manifest.json'));
    await replaceConfigurationFile(
      file,
      const JsonEncoder.withIndent('  ').convert(manifest),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
