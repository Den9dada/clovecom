import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('links segments by address and fills gaps', () {
    final result = BinLinkService.link([
      BinLinkSegment(name: 'a.bin', address: 0x01, bytes: [0x01, 0x02]),
      BinLinkSegment(name: 'manual', address: 0x05, bytes: [0xAA]),
    ], fillByte: 0xFF);

    expect(result.baseAddress, 0);
    // 从0开始: [0xFF, 0x01, 0x02, 0xFF, 0xFF, 0xAA]
    expect(result.image.materialize(), [0xFF, 0x01, 0x02, 0xFF, 0xFF, 0xAA]);
  });

  test('rejects overlapping segments', () {
    expect(
      () => BinLinkService.link([
        BinLinkSegment(name: 'a.bin', address: 0, bytes: [0x01, 0x02]),
        BinLinkSegment(name: 'b.bin', address: 1, bytes: [0xAA]),
      ], fillByte: 0xFF),
      throwsA(isA<StateError>()),
    );
  });
}
