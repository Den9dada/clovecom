import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('应用字号使用主题或字号令牌', () {
    final literalFontSize = RegExp(
      r'(?:\bfontSize\s*:\s*|\btraework(?:Text|Mono)\s*\(\s*size\s*:\s*)'
      r'[+-]?(?:\d|\.\d)',
    );
    final violations = <String>[];
    for (final entry in Directory('lib').listSync(recursive: true)) {
      if (entry is! File || !entry.path.endsWith('.dart')) continue;
      final source = entry.readAsStringSync();
      for (final match in literalFontSize.allMatches(source)) {
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        violations.add('${entry.path}:$line');
      }
    }
    expect(
      violations..sort(),
      isEmpty,
      reason: '请使用 TextTheme 或 TraeWorkFontSizes 中的语义字号。',
    );
  });
}
