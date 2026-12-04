import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('功能入口和分层依赖遵守目录约定', () {
    final lib = Directory('lib').absolute.uri;
    final directives = RegExp(
      r'^\s*(?:import|export|part\b(?!\s+of\b))\s+[^;]+;',
      multiLine: true,
    );
    final dartUris = RegExp(r'''['"]([^'"]+\.dart)['"]''');
    final failures = <String>[];

    for (final file in Directory.fromUri(
      lib,
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.uri.pathSegments
          .skip(lib.pathSegments.length - 1)
          .toList();
      for (final directive in directives.allMatches(file.readAsStringSync())) {
        for (final match in dartUris.allMatches(directive.group(0)!)) {
          final reference = Uri.parse(match.group(1)!);
          final target = _projectPath(lib, file.uri, reference);
          if (target == null || _dependencyAllowed(source, target)) continue;
          failures.add('${source.join('/')} 引用了 ${target.join('/')}');
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}

List<String>? _projectPath(Uri lib, Uri source, Uri reference) {
  if (reference.scheme == 'package' &&
      reference.pathSegments.firstOrNull == 'clovecom') {
    return reference.pathSegments.skip(1).toList();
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
