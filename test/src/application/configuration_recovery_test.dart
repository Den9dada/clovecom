import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/protocol_editor/application/protocol_library.dart';
import 'package:clovecom/app/application/app_update.dart';
import 'package:clovecom_core/features/communication/application/communication_configuration_store.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/quick_command_catalog.dart';
import 'package:clovecom/features/communication/application/quick_command_catalog.dart';
import 'package:clovecom/app/platform/app_update_preferences.dart';
import 'package:clovecom_core/shared/platform/configuration_file.dart';
import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_store.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('clovecom-config-test-');
  });
  tearDown(() => directory.delete(recursive: true));

  File file(String name) => File.fromUri(directory.uri.resolve(name));

  test('晚到的载入不覆盖编辑，启动和刷盘请求可重复等待', () async {
    final read = Completer<String?>();
    final store = ControlledStore(readGate: read.future);
    final runtime = CommunicationRuntime(configurationStore: store);
    addTearDown(runtime.dispose);
    final initialized = runtime.initialize();
    expect(runtime.initialize(), same(initialized));
    final local = serialDefinition('local');
    runtime.addConnection(local);
    final flush = runtime.flushConfiguration();
    read.complete(
      jsonEncode({
        'version': 3,
        'connections': [InterfaceRegistry.standard.encode(serialDefinition('stale'))],
      }),
    );
    await initialized;
    await flush;
    expect(runtime.snapshot.connections.map((item) => item.id), ['local']);
    expect(jsonDecode(store.contents!), {
      'version': 3,
      'connections': [InterfaceRegistry.standard.encode(local)],
    });
    expect(store.writes, 1);
  });

  test('并发刷盘共用写入屏障，完成时包含写盘期间的最新编辑', () async {
    final gate = Completer<void>();
    final store = ControlledStore(writeGate: gate.future);
    final runtime = CommunicationRuntime(configurationStore: store);
    addTearDown(runtime.dispose);
    await runtime.initialize();
    final first = serialDefinition('first');
    final second = serialDefinition('second');
    runtime.addConnection(first);
    final firstFlush = runtime.flushConfiguration();
    expect(store.active, 1);
    runtime.addConnection(second);
    final secondFlush = runtime.flushConfiguration();
    expect(store.writes, 1);
    gate.complete();
    await Future.wait([firstFlush, secondFlush]);
    expect(store.peak, 1);
    expect(store.writes, 2);
    expect(jsonDecode(store.contents!), {
      'version': 3,
      'connections': [
        InterfaceRegistry.standard.encode(first),
        InterfaceRegistry.standard.encode(second),
      ],
    });
  });

  test('升级后的默认配置文件独立使用，旧通信配置不参与恢复', () async {
    final old = await file('communication_connections.json')
        .writeAsString('{"version":2,"connections":[]}');
    final runtime = CommunicationRuntime(
      configurationStore: FileCommunicationConfigurationStore(
        directoryProvider: () async => directory,
      ),
    );
    addTearDown(runtime.dispose);
    await runtime.initialize();
    expect(runtime.configurationError, isNull);
    runtime.addConnection(serialDefinition('current'));
    await runtime.flushConfiguration();
    expect(await old.readAsString(), '{"version":2,"connections":[]}');
    final current = await file('communication_connections-v3.json')
        .readAsString();
    expect(jsonDecode(current)['version'], 3);
  });

  test('有效连接可恢复，损坏条目及未知版本的原文件保持完整', () async {
    final goodConnection = InterfaceRegistry.standard.encode(serialDefinition('good'));
    final values = [
      jsonEncode({
        'version': 3,
        'connections': [
          goodConnection,
          {'id': 'broken'},
        ],
      }),
      jsonEncode({
        'version': 1,
        'connections': [goodConnection],
      }),
      jsonEncode({
        'version': 2,
        'connections': [goodConnection],
      }),
      '{"version":4,"connections":[]}',
      '{incomplete',
    ];
    for (final (index, contents) in values.indexed) {
      final target = await file('connections-$index.json')
          .writeAsString(contents);
      final runtime = CommunicationRuntime(
        configurationStore: FileCommunicationConfigurationStore(file: target),
      );
      try {
        if (index == 1) runtime.addConnection(serialDefinition('early'));
        await runtime.initialize();
        if (index == 0) {
          expect(runtime.connection('good').completelyClosed, isTrue);
        } else {
          expect(
            runtime.snapshot.connections.map((item) => item.id),
            index == 1 ? ['early'] : isEmpty,
          );
        }
        expect(runtime.configurationError, contains('已保留原配置文件'));
        runtime.addConnection(serialDefinition('new'));
        await runtime.flushConfiguration();
        expect(await target.readAsString(), contents);
      } finally {
        await runtime.dispose();
      }
    }
  });

  test('会话布局只读取当前版本，未版本化或未来版本保留原文件', () async {
    final runtime = CommunicationRuntime();
    try {
      for (final contents in [
        '{"version":1,"layout":{"tabs":[]},"display":{}}',
        '{"layout":{"tabs":[]}}',
        '{"version":2,"layout":{"tabs":[]}}',
        '{"version":1,"layout":{"first":{"tabs":[]}}}',
      ]) {
        final target = await file('layout.json').writeAsString(contents);
        final sessions = CommunicationSessions(
          runtime: runtime,
          defaults: DisplayConfig.new,
          store: FileCommunicationConfigurationStore(file: target),
          historyRoot: () async => directory,
        );
        try {
          await sessions.ready;
          sessions.saveSidebarLayout(width: 320, expanded: false);
          await sessions.flushLayout();
          final saved = await target.readAsString();
          if (contents.contains('display')) {
            expect(jsonDecode(saved), containsPair('version', 1));
            expect(jsonDecode(saved)['workspace']['sidebarWidth'], 320);
          } else {
            expect(sessions.outputError, contains('已保留原布局文件'));
            expect(saved, contents);
          }
        } finally {
          sessions.dispose();
        }
      }
    } finally {
      await runtime.dispose();
    }
  });

  test('快捷指令仅接受当前版本的对象与明确指令类型', () async {
    final target = file('commands.json');
    final store = FileCommunicationConfigurationStore(file: target);
    await target.writeAsString(
      '{"version":1,"commands":[{"name":"指令","payload":"01","kind":"hex"}]}',
    );
    final catalog = QuickCommandCatalog(store: store);
    addTearDown(catalog.dispose);
    await catalog.ready;
    expect(catalog.commands.single.kind, QuickCommandKind.hex);
    await catalog.saveNow();
    expect(jsonDecode(await target.readAsString()), containsPair('version', 1));
    for (final unreadable in [
      '[{"name":"旧指令","payload":"01","hex":true}]',
      '{"version":1,"commands":[{"name":"旧指令","payload":"01","hex":true}]}',
      '{"version":2,"commands":[]}',
      '{"version":1,"commands":[{}]}',
    ]) {
      await target.writeAsString(unreadable);
      expect(() => decodeQuickCommandsJson(unreadable), throwsFormatException);
      await expectLater(catalog.saveNow(), throwsFormatException);
      expect(await target.readAsString(), unreadable);
    }
  });

  test('快捷指令只从独立文件读取，会话布局不再保存内嵌指令', () async {
    const command = {'name': '旧指令', 'payload': '01'};
    const unreadable = '{"version":2,"commands":[]}';
    final layout = await file('layout.json').writeAsString(
      jsonEncode({
        'version': 1,
        'layout': {'tabs': []},
        'quickCommands': [command],
      }),
    );
    final commands = await file('commands.json').writeAsString(unreadable);
    final runtime = CommunicationRuntime();
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      store: FileCommunicationConfigurationStore(file: layout),
      historyRoot: () async => directory,
    );
    final catalog = QuickCommandCatalog(
      store: FileCommunicationConfigurationStore(file: commands),
    );
    try {
      await sessions.ready;
      await catalog.ready;
      expect(catalog.commands, isEmpty);
      expect(catalog.outputError, contains('快捷指令配置读取失败'));
      await expectLater(catalog.saveNow(), throwsFormatException);
      sessions.saveSidebarLayout(width: 320, expanded: false);
      await sessions.flushLayout();
      expect(
        jsonDecode(await layout.readAsString()),
        isNot(contains('quickCommands')),
      );
      expect(await commands.readAsString(), unreadable);
    } finally {
      catalog.dispose();
      sessions.dispose();
      await runtime.dispose();
    }
  });

  test('协议库遇到旧版或未来版本时保留原文件', () async {
    for (final version in [1, 3]) {
      final contents = '{"version":$version,"protocols":[],"interactions":[]}';
      final target = await file('library.json').writeAsString(contents);
      final library = ProtocolLibrary();
      addTearDown(library.dispose);
      await expectLater(
        library.initialize(file: target),
        throwsFormatException,
      );
      expect(library.initialized, isFalse);
      expect(await target.readAsString(), contents);
    }
  });

  test('主题、更新间隔和接口偏好只读取当前版本', () async {
    final themeFile = await file('theme.json')
        .writeAsString('{"version":1,"scheme":"github-dark"}');
    final theme = AppThemeController(
      file: themeFile,
      themesDirectory: Directory(directory.uri.resolve('themes').toFilePath()),
    );
    addTearDown(theme.dispose);
    await theme.load();
    expect(theme.activeTheme.id, 'winc-night');
    theme.setLightTheme('winc-paper');
    await theme.flush();
    expect(
      jsonDecode(await themeFile.readAsString()),
      containsPair('version', 2),
    );
    const futureTheme =
        '{"version":3,"theme":"dark","lightTheme":"winc-day","darkTheme":"ink"}';
    await themeFile.writeAsString(futureTheme);
    theme.setDarkTheme('ink');
    await theme.flush();
    expect(await themeFile.readAsString(), futureTheme);

    final updateFile = await file('updates.json')
        .writeAsString('{"version":1,"checkInterval":"day"}');
    final updates = AppUpdatePreferences(updateFile);
    expect(await updates.load(), AppUpdateInterval.day);
    await updates.save(AppUpdateInterval.disabled);
    expect(
      jsonDecode(await updateFile.readAsString()),
      containsPair('version', 1),
    );
    const futureUpdate = '{"version":2,"checkInterval":"day"}';
    await updateFile.writeAsString(futureUpdate);
    await expectLater(
      updates.save(AppUpdateInterval.disabled),
      throwsFormatException,
    );
    expect(await updateFile.readAsString(), futureUpdate);
  });

  test('替换失败保留目标，临时目录可清理后重试', () async {
    final target = file('config.json');
    final obstacle = await Directory(target.path).create();
    final sentinel = File.fromUri(obstacle.uri.resolve('keep.txt'));
    await sentinel.writeAsString('keep');
    await expectLater(
      replaceConfigurationFile(target, '{"version":1}'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await sentinel.readAsString(), 'keep');
    expect(await directory.list().length, 1);
    await sentinel.delete();
    await obstacle.delete();
    await replaceConfigurationFile(target, '{"version":1}');
    await replaceConfigurationFile(target, '{"version":2}');
    expect(await target.readAsString(), '{"version":2}');
    expect(await directory.list().length, 1);
  });
}
