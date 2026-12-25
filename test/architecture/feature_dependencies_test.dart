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
