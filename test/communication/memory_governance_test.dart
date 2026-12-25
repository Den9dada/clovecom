import 'package:clovecom_core/shared/logging/bounded_log_buffer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BoundedLogBuffer 双维度预算', () {
    test('遵守条数上限与字节上限，单条超大日志仍保留最新一条不丢空', () {
      final buf = BoundedLogBuffer<String>(
        maxEntries: 4,
        maxBytes: 20,
        byteEstimator: (s) => s.length,
      );

      buf.add('12345678'); // 8B
      buf.add('abcdefgh'); // 16B
      expect(buf.length, 2);
      expect(buf.totalBytes, 16);

      // 再加 8B -> 24B > 20B，淘汰第一条，剩余 16B
      buf.add('ijklmnop');
      expect(buf.toUnmodifiableList(), ['abcdefgh', 'ijklmnop']);
      expect(buf.totalBytes, 16);

      // 单条超大（30B > 20B）时淘汰全部旧记录，仅保留该最新一条
      final big = 'X' * 30;
      buf.add(big);
      expect(buf.toUnmodifiableList(), [big]);
      expect(buf.totalBytes, 30);

      // 条数上限生效
      buf.clear();
      for (var i = 0; i < 6; i++) {
        buf.add('$i');
      }
      expect(buf.toUnmodifiableList(), ['2', '3', '4', '5']);
    });
  });
}
