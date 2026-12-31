import 'dart:math';
import 'dart:typed_data';

import 'byte_source.dart';
import 'hex_text_parser.dart';

/// 填充选区单轮覆写方式。
enum BinFillPassKind { hexPattern, randomBytes }

/// 填充选区单轮覆写配置。
class BinFillPass {
  const BinFillPass({
    required this.kind,
    this.hexPattern = '00',
    this.minByte = 0,
    this.maxByte = 255,
  });

  const BinFillPass.hex(String pattern)
    : kind = BinFillPassKind.hexPattern,
      hexPattern = pattern,
      minByte = 0,
      maxByte = 255;

  const BinFillPass.random({this.minByte = 0, this.maxByte = 255})
    : kind = BinFillPassKind.randomBytes,
      hexPattern = '';

  final BinFillPassKind kind;
  final String hexPattern;
  final int minByte;
  final int maxByte;

  BinFillPass copyWith({
    BinFillPassKind? kind,
    String? hexPattern,
    int? minByte,
    int? maxByte,
  }) => BinFillPass(
    kind: kind ?? this.kind,
    hexPattern: hexPattern ?? this.hexPattern,
    minByte: minByte ?? this.minByte,
    maxByte: maxByte ?? this.maxByte,
  );
}

/// 填充选区预置覆写方案与字节生成器。
class BinFillPattern {
  BinFillPattern._();

  /// 预置：写入零字节（1 轮 `00`）。
  static List<BinFillPass> zeroPreset() => const [BinFillPass.hex('00')];

  /// 预置：国防部标准（DoD 5220.22-M：第 1 次 `00`，第 2 次 `FF`，第 3 次随机字节 `0-255`）。
  static List<BinFillPass> dodPreset() => const [
    BinFillPass.hex('00'),
    BinFillPass.hex('FF'),
    BinFillPass.random(minByte: 0, maxByte: 255),
  ];

  /// 稀疏文档的固定模式只保存一个周期，随机结果仍逐字节生成。
  static List<int> forSelection({
    required int length,
    required List<BinFillPass> passes,
    required bool sparse,
  }) {
    if (!sparse || length <= 0 || passes.isEmpty) {
      return generate(length: length, passes: passes);
    }
    // 复用所有轮次的校验与错误文案，前面各轮不影响最后一轮的内容。
    generate(length: 1, passes: passes);
    final last = passes.last;
    if (last.kind == BinFillPassKind.hexPattern) {
      return SparseBytes.repeated(
        length,
        HexTextParser.parseBytes(last.hexPattern),
      );
    }
    if (last.minByte == last.maxByte) {
      return SparseBytes.repeated(length, [last.minByte]);
    }
    return generate(length: length, passes: [last]);
  }

  /// 校验全部轮次并按顺序生成指定长度的最终覆写字节序列。
  static Uint8List generate({
    required int length,
    required List<BinFillPass> passes,
    Random? random,
  }) {
    if (length <= 0) throw const FormatException('填充长度必须大于 0');
    if (passes.isEmpty) throw const FormatException('至少需要 1 次覆写配置');

    final rng = random ?? Random.secure();
    Uint8List? output;
    for (var passIdx = 0; passIdx < passes.length; passIdx++) {
      final pass = passes[passIdx];
      final buffer = Uint8List(length);
      switch (pass.kind) {
        case BinFillPassKind.hexPattern:
          final pattern = HexTextParser.parseBytes(pass.hexPattern);
          if (pattern.isEmpty) {
            throw FormatException('第 ${passIdx + 1} 次十六进制值不能为空');
          }
          for (var i = 0; i < length; i++) {
            buffer[i] = pattern[i % pattern.length] & 0xFF;
          }
        case BinFillPassKind.randomBytes:
          if (pass.minByte < 0 ||
              pass.maxByte > 255 ||
              pass.minByte > pass.maxByte) {
            throw FormatException('第 ${passIdx + 1} 次随机字节范围无效（须在 0 - 255 之间）');
          }
          final span = pass.maxByte - pass.minByte + 1;
          for (var i = 0; i < length; i++) {
            buffer[i] = pass.minByte + rng.nextInt(span);
          }
      }
      output = buffer;
    }
    return output!;
  }
}
