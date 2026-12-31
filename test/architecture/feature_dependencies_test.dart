import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('功能入口和分层依赖遵守目录约定（lib 与 clovecom_core）', () {
    final directives = RegExp(
      r'^\s*(?:import|export|part\b(?!\s+of\b))\s+[^;]+;',
      multiLine: true,
    );
    final dartUris = RegExp(r'''['"]([^'"]+\.dart)['"]''');
    final failures = <String>[];

    final roots = <(String, Directory)>[
      ('clovecom', Directory('lib')),
      ('clovecom_core', Directory('packages/clovecom_core/lib')),
    ];

    for (final (packageName, dir) in roots) {
      if (!dir.existsSync()) continue;
      final lib = dir.absolute.uri;
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final fileUri = file.absolute.uri;
        final source = fileUri.pathSegments
            .skip(lib.pathSegments.length - 1)
            .toList();
        for (final directive in directives.allMatches(file.readAsStringSync())) {
          for (final match in dartUris.allMatches(directive.group(0)!)) {
            final reference = Uri.parse(match.group(1)!);
            final target = _projectPath(packageName, lib, fileUri, reference);
            if (target == null || _dependencyAllowed(source, target)) continue;
            failures.add(
              '$packageName:${source.join('/')} 引用了 ${target.join('/')}',
            );
          }
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('Pub Workspace 纯 Dart 核心包与 CLI 包零 Flutter 依赖', () {
    final forbidden = <String>[
      'package:flutter/',
      'package:material_ui/',
      'package:window_manager/',
      'package:file_selector/',
      'package:path_provider/',
      'package:provider/',
      'package:clovecom/',
    ];
    final directives = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final violations = <String>[];

    for (final dirPath in const [
      'packages/clovecom_core/lib',
      'packages/clovecom_cli/lib',
      'packages/clovecom_cli/bin',
    ]) {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) continue;
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final content = file.readAsStringSync();
        for (final match in directives.allMatches(content)) {
          final uri = match.group(1)!;
          if (forbidden.any(uri.startsWith)) {
            violations.add('${file.path} 禁止引用 $uri');
          }
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('lib/ 禁止残留指向 clovecom_core 的单行转发垫片（功能入口除外）', () {
    final exportCore = RegExp(
      r'''^export\s+['"]package:clovecom_core/[^'"]+\.dart['"][^;]*;$''',
    );
    final violations = <String>[];
    final libDir = Directory('lib');
    final libUri = libDir.absolute.uri;

    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final segments = file.absolute.uri.pathSegments
          .skip(libUri.pathSegments.length - 1)
          .toList();
      // 允许 lib/features/<f>/<f>.dart 或 <f>_page.dart 作为合法功能入口。
      final isFeatureEntry =
          segments.length == 3 &&
          segments[0] == 'features' &&
          (segments[2] == '${segments[1]}.dart' ||
              segments[2] == '${segments[1]}_page.dart');
      if (isFeatureEntry) continue;

      final lines = file
          .readAsLinesSync()
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.length == 1 && exportCore.hasMatch(lines.first)) {
        violations.add(segments.join('/'));
      }
    }
    expect(violations, isEmpty, reason: '发现单行转发垫片：\n${violations.join('\n')}');
  });

  test('CLI 与 Daemon 禁止绕过 ProtocolTaskController 直接调用 runtime.start', () {
    final directStart = RegExp(r'\.runtime\.start\s*\(');
    final violations = <String>[];
    final cliDir = Directory('packages/clovecom_cli/lib');
    if (cliDir.existsSync()) {
      for (final file in cliDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final content = file.readAsStringSync();
        if (directStart.hasMatch(content)) {
          violations.add(file.path);
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: '交互协议必须经 ProtocolTaskController 执行，禁止直接调用 runtime.start：${violations.join(', ')}',
    );
  });

  test('lib/ 全面零 Material 依赖（禁止 material_ui / flutter/material / design_system）', () {
    final forbidden = <String>[
      'package:material_ui/',
      'package:flutter/material.dart',
      'shared/design_system/',
    ];
    final directives = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final violations = <String>[];
    final libDir = Directory('lib');
    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final content = file.readAsStringSync();
      for (final match in directives.allMatches(content)) {
        final uri = match.group(1)!;
        if (forbidden.any(uri.contains)) {
          violations.add('${file.path} 禁止引用 $uri');
        }
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('lib/features/ 禁止硬编码字体族字面量（统一经 AppTypography 获取）', () {
    final fontLiteral = RegExp(r'''['"](?:MapleMonoCN|MiSans)['"]''');
    final violations = <String>[];
    final featuresDir = Directory('lib/features');
    if (featuresDir.existsSync()) {
      for (final file
          in featuresDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//')) continue;
          if (fontLiteral.hasMatch(line)) {
            violations.add('${file.path}:${i + 1}: $line');
          }
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: '业务模块禁止硬编码字体名，请改用 AppTypography：\n${violations.join('\n')}',
    );
  });

  test('OverlayEntry 背景全屏关闭层禁止使用 HitTestBehavior.translucent', () {
    final translucentBackdrop = RegExp(
      r'Positioned\.fill\s*\(\s*child:\s*(?:GestureDetector|Listener)\s*\([^)]*HitTestBehavior\.translucent',
      dotAll: true,
    );
    final violations = <String>[];
    final libDir = Directory('lib');
    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final content = file.readAsStringSync();
      if (!content.contains('OverlayEntry')) continue;
      if (translucentBackdrop.hasMatch(content)) {
        violations.add(file.path);
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'OverlayEntry 全屏关闭层须使用 HitTestBehavior.opaque 防止二次点击穿透重开：\n${violations.join('\n')}',
    );
  });

  test('声明式打包清单 payload-manifest.json 结构与 profile 完整有效', () {
    final file = File('scripts/packaging/payload-manifest.json');
    expect(file.existsSync(), isTrue, reason: '缺少声明式打包清单');
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final components = decoded['components'] as Map<String, dynamic>;
    final profiles = decoded['profiles'] as Map<String, dynamic>;

    expect(profiles.containsKey('full'), isTrue);
    expect(profiles.containsKey('portable-exe'), isTrue);

    for (final entry in profiles.entries) {
      final list = (entry.value as List).cast<String>();
      expect(list, isNotEmpty, reason: 'profile ${entry.key} 不能为空');
      for (final comp in list) {
        expect(
          components.containsKey(comp),
          isTrue,
          reason: 'profile ${entry.key} 引用了未定义组件 $comp',
        );
      }
    }
    expect(
      (profiles['portable-exe'] as List).contains('cli'),
      isFalse,
      reason: 'portable-exe 单 EXE 启动器不应包含不可达的 cli 组件',
    );
  });

  test('lib/features/**/presentation/ 禁止直接调用无类型 read/writeConnectionRuntime', () {
    final untypedRuntime = RegExp(
      r'\b(?:read|write)ConnectionRuntime\s*\(',
    );
    final violations = <String>[];
    final featuresDir = Directory('lib/features');
    if (featuresDir.existsSync()) {
      for (final file
          in featuresDir.listSync(recursive: true).whereType<File>()) {
        final norm = file.path.replaceAll('\\', '/');
        if (!norm.endsWith('.dart') || !norm.contains('/presentation/')) {
          continue;
        }
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//')) continue;
          if (untypedRuntime.hasMatch(line)) {
            violations.add('$norm:${i + 1}: $line');
          }
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          '展示层须通过强类型运行态接口（如 readRttRuntime / writeRttRuntime）交互：\n${violations.join('\n')}',
    );
  });

  test('lib/ 禁止使用 BackdropFilter 与 Opacity(opacity: 0) 隐式 saveLayer', () {
    final forbiddenBackdrop = RegExp(r'\bBackdropFilter\s*\(');
    final zeroOpacity = RegExp(
      r'\bOpacity\s*\(\s*opacity\s*:\s*0(?:\.0)?\s*,',
    );
    final violations = <String>[];
    final libDir = Directory('lib');
    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final content = file.readAsStringSync();
      if (forbiddenBackdrop.hasMatch(content)) {
        violations.add('${file.path}: 禁止使用 BackdropFilter');
      }
      if (zeroOpacity.hasMatch(content)) {
        violations.add('${file.path}: 占位请改用 Visibility(maintainSize: true)');
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Impeller 纯 CPU/WARP 场景禁止隐式离屏 saveLayer：\n${violations.join('\n')}',
    );
  });
}

List<String>? _projectPath(
  String currentPackage,
  Uri lib,
  Uri source,
  Uri reference,
) {
  if (reference.scheme == 'package') {
    final pkg = reference.pathSegments.firstOrNull;
    if (pkg == 'clovecom' || pkg == 'clovecom_core') {
      return reference.pathSegments.skip(1).toList();
    }
    return null;
  }
  if (reference.hasScheme) return null;
  final target = source.resolveUri(reference);
  if (!target.path.startsWith(lib.path)) return null;
  return target.pathSegments.skip(lib.pathSegments.length - 1).toList();
}

bool _dependencyAllowed(List<String> source, List<String> target) {
  if (target.length < 3 || target.first != 'features') return true;
  if (source.first == 'shared') return false;

  final sameFeature =
      source.length >= 3 &&
      source.first == 'features' &&
      source[1] == target[1];
  if (!sameFeature) {
    if (target.length != 3) return false;
    if (target[2] == '${target[1]}.dart') return true;
    return target[2] == '${target[1]}_page.dart' &&
        (source.first != 'features' || source[2] == 'presentation');
  }
  if (source[2] == 'domain') return target[2] == 'domain';
  if (source[2] == 'application') {
    return target[2] == 'application' || target[2] == 'domain';
  }
  return true;
}
