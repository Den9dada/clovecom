import 'dart:async';
import 'dart:convert';

import '../../../shared/platform/configuration_file.dart';
import 'communication_configuration_store.dart';
import 'communication_transport.dart';

/// 负责当前版本连接配置的读取、延迟保存及失败重试。
class ConnectionConfigurationPersister {
  ConnectionConfigurationPersister({
    required this.store,
    required this.interfaces,
    required this.definitions,
    required this.onErrorChanged,
  });

  static const _version = 3;
  final CommunicationConfigurationStore? store;
  final InterfaceRegistry interfaces;
  final Iterable<ConnectionDefinition> Function() definitions;
  final void Function() onErrorChanged;
  bool _ready = false;
  bool get ready => _ready;
  bool _writable = true;
  int _revision = 0;
  String? _error;
  String? get error => _error;
  String? _last, _pending;
  Timer? _timer;
  Future<void>? _writer;

  Future<void> restore(void Function(List<ConnectionDefinition>) apply) async {
    final revision = _revision;
    try {
      final contents = await store?.read();
      if (contents != null) {
        final root = readConfigurationObject(
          jsonDecode(contents),
          name: '通信配置',
          currentVersion: _version,
        );
        final rows = root['connections'];
        if (rows is! List) throw const FormatException('缺少连接列表');
        final restored = <ConnectionDefinition>[];
        final ids = <String>{};
        final warnings = <String>[];
        for (final item in rows) {
          try {
            final definition = interfaces.decode(
              Map<String, dynamic>.from(item as Map),
            );
            if (!ids.add(definition.id)) {
              throw FormatException('连接标识重复：${definition.id}');
            }
            restored.add(definition);
          } catch (error) {
            warnings.add('已跳过无效通信配置：$error');
          }
        }
        if (warnings.isNotEmpty) {
          _writable = false;
          _error = '${warnings.join('；')}。已保留原配置文件，仅在本次运行中应用更改。';
        }
        if (revision > 0 || revision != _revision) {
          _error ??= '配置载入期间已有新操作，保留当前配置';
        } else {
          apply(restored);
        }
      }
    } catch (error) {
      _writable = false;
      _error = '通信配置载入失败：$error。已保留原配置文件，仅在本次运行中应用更改。';
    } finally {
      _ready = true;
      if (store != null && _writable) {
        if (revision > 0 || revision != _revision) {
          changed();
        } else {
          _last = _encode();
        }
      }
    }
  }

  void changed() {
    _revision++;
    if (!ready || !_writable || store == null) return;
    final contents = _encode();
    if (contents == _last) return;
    _last = _pending = contents;
    // 后续编辑不会推迟首个变更的保存期限。
    _timer ??= Timer(const Duration(milliseconds: 200), () {
      _timer = null;
      unawaited(flush().catchError((Object _) {}));
    });
  }

  String _encode() => jsonEncode({
    'version': _version,
    'connections': [
      for (final definition in definitions()) interfaces.encode(definition),
    ],
  });

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    while (_writer != null || _pending != null) {
      await (_writer ??= _write().whenComplete(() => _writer = null));
    }
  }

  Future<void> _write() async {
    while (_pending != null) {
      final contents = _pending!;
      _pending = null;
      try {
        await store!.write(contents);
      } catch (error) {
        // 有新的编辑时保留最新快照，重试不会写回较早的状态。
        _pending ??= contents;
        _error = '通信配置保存失败：$error';
        onErrorChanged();
        rethrow;
      }
      if (_error != null) {
        _error = null;
        onErrorChanged();
      }
    }
  }
}
