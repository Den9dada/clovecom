/// BIN 片段写入模式：
/// - [insert]：常规插入段，独占地址区间，不允许与其他插入段重叠；
/// - [overwrite]：覆盖补丁段，叠写在指定地址上，允许与已有片段重合。
enum BinLinkWriteMode { insert, overwrite }

class BinLinkSegment {
  const BinLinkSegment({
    required this.name,
    required this.address,
    required this.bytes,
    this.isManual = false,
    this.enabled = true,
    this.alignment = 0,
    this.addressLocked = false,
    this.writeMode = BinLinkWriteMode.insert,
    this.colorIndex = 0,
    this.crc,
  });

  final String name;
  final int address;
  final List<int> bytes;
  final bool isManual;
  final bool enabled;
  final int alignment;

  /// 地址是否锁定：锁定时禁止编辑地址，自动排列/拖拽重排时保持原地址不变。
  final bool addressLocked;

  /// 片段写入模式（仅手动数据段可切换为 [BinLinkWriteMode.overwrite]）。
  final BinLinkWriteMode writeMode;

  /// 绑定于文件/片段本身的稳定颜色槽索引，不随拖拽排序变化。
  final int colorIndex;
  final int? crc;

  bool get isOverwrite => writeMode == BinLinkWriteMode.overwrite;

  int get endAddress => address + bytes.length;

  int get alignedEndAddress {
    if (isOverwrite || alignment <= 0) return endAddress;
    final remainder = endAddress % alignment;
    if (remainder == 0) return endAddress;
    return endAddress + alignment - remainder;
  }

  String get sizeFormatted {
    final len = bytes.length;
    if (len >= 1024) {
      final kb = len / 1024;
      if (kb >= 1024) {
        return '${(kb / 1024).toStringAsFixed(1)} MB';
      }
      return '${kb.toStringAsFixed(kb == kb.roundToDouble() ? 0 : 1)} KB';
    }
    return '$len B';
  }

  String get crcHex => crc != null
      ? '0x${crc!.toRadixString(16).padLeft(8, '0').toUpperCase()}'
      : '--';

  BinLinkSegment copyWith({
    String? name,
    int? address,
    List<int>? bytes,
    bool? isManual,
    bool? enabled,
    int? alignment,
    bool? addressLocked,
    BinLinkWriteMode? writeMode,
    int? colorIndex,
    int? crc,
  }) {
    return BinLinkSegment(
      name: name ?? this.name,
      address: address ?? this.address,
      bytes: bytes ?? this.bytes,
      isManual: isManual ?? this.isManual,
      enabled: enabled ?? this.enabled,
      alignment: alignment ?? this.alignment,
      addressLocked: addressLocked ?? this.addressLocked,
      writeMode: writeMode ?? this.writeMode,
      colorIndex: colorIndex ?? this.colorIndex,
      crc: crc ?? this.crc,
    );
  }
}
