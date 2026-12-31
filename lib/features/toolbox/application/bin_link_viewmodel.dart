import 'dart:io';
import 'dart:isolate';

import 'package:clovecom/shared/l10n/l10n.dart';
import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/foundation.dart';

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/binary/binary_file.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';

class BinLinkViewModel extends ChangeNotifier {
  static const _backgroundThreshold = 256 * 1024;
  final List<BinLinkSegment> _segments = [];
  int _nextColorIndex = 0;
  int _fillByte = 0xFF;
  BinLinkResult _preview = const BinLinkResult(baseAddress: 0);
  String? _lastError;
  bool _disposed = false;
  // 布局修订号：仅在规划真正变化（_refreshPreview）时自增。
  // painter 用它做 O(1) 重绘判定，取代脆弱的 List 身份比较；
  // 改名/清错误等不影响布局几何的通知不会触发布局重绘。
  int _layoutRevision = 0;

  List<BinLinkSegment> get segments => List.unmodifiable(_segments);
  int get layoutRevision => _layoutRevision;
  int get fillByte => _fillByte;
  String get fillByteHex => HexTextParser.formatHexByte(_fillByte);
  List<int> get previewBytes => _preview.image.asListView();
  int get previewBaseAddress => _preview.baseAddress;
  int get previewEndAddress => _preview.layoutEndAddress;
  String? get lastError => _lastError ?? _preview.error;
  bool get canExport => _preview.canExport && _lastError == null;

  int get enabledCount => _preview.enabledCount;
  int get totalOriginalSize => _preview.originalSize;
  int get totalPaddedSize => _preview.image.length;
  int get paddingBytes => _preview.paddingBytes;
  int? get outputCrc32 => _preview.outputCrc32;

  String get outputCrc32Hex => _preview.outputCrc32 != null
      ? '0x${_preview.outputCrc32!.toRadixString(16).padLeft(8, '0').toUpperCase()}'
      : '--';

  String get totalUsedFormatted => _formatSize(totalOriginalSize);
  String get totalPaddedFormatted => _formatSize(totalPaddedSize);
  String get paddingFormatted => _formatSize(paddingBytes);

  bool get hasConflicts => _preview.overlappingPairs.isNotEmpty;
  String get conflictStatus => hasConflicts
      ? (AppL10n.isZh ? '检测到重叠' : 'Overlap detected')
      : (AppL10n.isZh ? '无冲突' : 'No conflicts');

  List<({int i, int j})> get overlappingPairs => _preview.overlappingPairs;
  List<BinLinkAddressInterval> get fillIntervals => _preview.fillIntervals;
  List<BinLinkSegmentSpan> get segmentSpans => _preview.segmentSpans;

  int getSegmentCrc(int index) {
    if (index < 0 || index >= _segments.length) return 0;
    return _segments[index].crc!;
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  Future<void> importPaths(List<String> paths) async {
    String? errorMessage;
    final imported = <({String name, Uint8List bytes, int crc})>[];
    for (final path in paths) {
      if (_disposed) return;
      try {
        final data = await _readSegment(path);
        imported.add((
          name: _fileNameFromPath(path),
          bytes: data.bytes,
          crc: data.crc,
        ));
      } catch (error) {
        errorMessage = AppL10n.isZh
            ? '读取 BIN 片段失败：$error'
            : 'Failed to read BIN segment: $error';
      }
    }
    if (_disposed) return;
    var nextAddress = _nextAddress();
    for (final data in imported) {
      _segments.add(
        BinLinkSegment(
          name: data.name,
          address: nextAddress,
          bytes: data.bytes,
          colorIndex: _nextColorIndex++,
          crc: data.crc,
        ),
      );
      nextAddress = _segments.last.alignedEndAddress;
    }
    _refreshPreview(error: errorMessage);
  }

  static Future<({Uint8List bytes, int crc})> _readSegment(String path) =>
      Isolate.run(() async {
        final bytes = await File(path).readAsBytes();
        return _segmentData(bytes);
      });

  /// 新增一个空白数据段卡片（供用户在卡片内就地输入 HEX 数据）。
  void addEmptyDataSegment() {
    final manualCount = _segments.where((s) => s.isManual).length + 1;
    _segments.add(
      BinLinkSegment(
        name: AppL10n.isZh ? '数据段 $manualCount' : 'Segment $manualCount',
        address: _nextAddress(),
        bytes: Uint8List(0).asUnmodifiableView(),
        isManual: true,
        colorIndex: _nextColorIndex++,
        crc: 0,
      ),
    );
    _refreshPreview();
  }

  /// 就地更新指定数据段的 HEX 字节内容；解析失败时返回错误提示且保留原字节。
  String? updateSegmentHexData(int index, String hexText) {
    if (index < 0 || index >= _segments.length) return null;
    final trimmed = hexText.trim();
    if (trimmed.isEmpty) {
      if (_segments[index].bytes.isNotEmpty) {
        _segments[index] = _segments[index].copyWith(
          bytes: Uint8List(0).asUnmodifiableView(),
          crc: 0,
        );
        _refreshPreview();
      }
      return null;
    }
    try {
      final parsed = Uint8List.fromList(
        HexTextParser.parseBytesFlexible(trimmed),
      );
      final data = _segmentData(parsed);
      _segments[index] = _segments[index].copyWith(
        bytes: data.bytes,
        crc: data.crc,
      );
      _refreshPreview();
      return null;
    } catch (error) {
      return error is FormatException ? error.message : error.toString();
    }
  }

  Future<void> addManualHex({
    required String addressText,
    required String hexText,
  }) async {
    try {
      final address = HexTextParser.parseNumber(addressText);
      final bytes = hexText.length > _backgroundThreshold
          ? await _parseSegmentHex(hexText)
          : Uint8List.fromList(HexTextParser.parseBytes(hexText));
      if (bytes.isEmpty) {
        throw FormatException(
          AppL10n.isZh ? '手动 HEX 数据不能为空' : 'Manual HEX data cannot be empty',
        );
      }
      while (!_disposed) {
        final index = _findContainingSegment(address, bytes.length);
        final base = index < 0 ? null : _segments[index];
        final offset = base == null ? 0 : address - base.address;
        final data = (base?.bytes.length ?? bytes.length) > _backgroundThreshold
            ? await _calculateSegmentInBackground(base?.bytes, offset, bytes)
            : _calculateSegment(base?.bytes, offset, bytes);
        if (_disposed) return;
        final currentIndex = _findContainingSegment(address, bytes.length);
        final current = currentIndex < 0 ? null : _segments[currentIndex];
        // 等待期间可能出现新的字节编辑或地址调整，按最新片段重新应用覆盖。
        if (!identical(current?.bytes, base?.bytes) ||
            current?.address != base?.address) {
          continue;
        }
        if (current == null) {
          _segments.add(
            BinLinkSegment(
              name: AppL10n.isZh
                  ? '手动 HEX ${_segments.length + 1}'
                  : 'Manual HEX ${_segments.length + 1}',
              address: address,
              bytes: data.bytes,
              isManual: true,
              colorIndex: _nextColorIndex++,
              crc: data.crc,
            ),
          );
        } else {
          _segments[currentIndex] = current.copyWith(
            bytes: data.bytes,
            crc: data.crc,
          );
        }
        _refreshPreview();
        return;
      }
    } catch (error) {
      if (_disposed) return;
      _lastError = error.toString();
      notifyListeners();
    }
  }

  static Future<Uint8List> _parseSegmentHex(String text) =>
      Isolate.run(() => Uint8List.fromList(HexTextParser.parseBytes(text)));

  static Future<({Uint8List bytes, int crc})> _calculateSegmentInBackground(
    List<int>? base,
    int offset,
    Uint8List patch,
  ) => Isolate.run(() => _calculateSegment(base, offset, patch));

  static ({Uint8List bytes, int crc}) _calculateSegment(
    List<int>? base,
    int offset,
    Uint8List patch,
  ) {
    if (base == null) return _segmentData(patch);
    final bytes = Uint8List.fromList(base);
    bytes.setRange(offset, offset + patch.length, patch);
    return _segmentData(bytes);
  }

  static ({Uint8List bytes, int crc}) _segmentData(Uint8List bytes) => (
    bytes: bytes.asUnmodifiableView(),
    crc: BinLinkService.computeSegmentCrc(bytes),
  );

  void updateSegmentAddress(int index, String addressText) {
    if (index < 0 || index >= _segments.length) {
      return;
    }
    if (_segments[index].addressLocked) return;
    try {
      final address = HexTextParser.parseNumber(addressText);
      _segments[index] = _segments[index].copyWith(address: address);
      _lastError = null;
    } catch (error) {
      _lastError = error.toString();
      notifyListeners();
      return;
    }
    _refreshPreview();
  }

  void toggleSegmentAddressLocked(int index) {
    if (index < 0 || index >= _segments.length) return;
    _segments[index] = _segments[index].copyWith(
      addressLocked: !_segments[index].addressLocked,
    );
    notifyListeners();
  }

  void toggleSegmentWriteMode(int index) {
    if (index < 0 || index >= _segments.length) return;
    final seg = _segments[index];
    if (!seg.isManual) return;
    final nextMode = seg.isOverwrite
        ? BinLinkWriteMode.insert
        : BinLinkWriteMode.overwrite;
    _segments[index] = seg.copyWith(writeMode: nextMode);
    _refreshPreview();
  }

  void updateSegmentName(int index, String name) {
    if (index < 0 || index >= _segments.length) return;
    _segments[index] = _segments[index].copyWith(name: name);
    notifyListeners();
  }

  void removeSegment(int index) {
    if (index < 0 || index >= _segments.length) {
      return;
    }
    _segments.removeAt(index);
    _refreshPreview();
  }

  void toggleSegmentEnabled(int index) {
    if (index < 0 || index >= _segments.length) return;
    _segments[index] = _segments[index].copyWith(
      enabled: !_segments[index].enabled,
    );
    _refreshPreview();
  }

  void updateSegmentAlignment(int index, int alignment) {
    if (index < 0 || index >= _segments.length) return;
    _segments[index] = _segments[index].copyWith(alignment: alignment);
    _refreshPreview();
  }

  void setFillByte(String text) {
    try {
      final bytes = HexTextParser.parseBytes(text);
      if (bytes.length != 1) {
        throw FormatException(
          AppL10n.isZh ? '填充值必须是单字节' : 'Fill value must be a single byte',
        );
      }
      _fillByte = bytes.single;
      _lastError = null;
    } catch (error) {
      _lastError = error.toString();
      notifyListeners();
      return;
    }
    _refreshPreview();
  }

  void setFillByteValue(int value) {
    if (value < 0 || value > 0xFF) return;
    _fillByte = value;
    _refreshPreview();
  }

  void autoArrange() {
    if (_segments.isEmpty) return;
    // 先按当前地址稳定升序排列（保持原地址顺序），再顺排未锁定的插入片段，最后按最终地址对齐卡片顺序。
    _stableSortByAddress();
    _arrangeFrom(0, sortByAddressAfter: true);
  }

  void _stableSortByAddress() {
    // 仅对插入段按地址稳定升序重排；覆盖段按列表先后顺序决定覆盖优先级（靠后者覆盖靠前者），
    // 必须保持其原有相对顺序，防止自动排列静默反转覆盖结果。
    final sortedInserts = [
      for (var i = 0; i < _segments.length; i++)
        if (!_segments[i].isOverwrite) (index: i, seg: _segments[i]),
    ]..sort((a, b) {
        final cmp = a.seg.address.compareTo(b.seg.address);
        return cmp != 0 ? cmp : a.index.compareTo(b.index);
      });
    final overwrites = [
      for (final seg in _segments)
        if (seg.isOverwrite) seg,
    ];
    _segments
      ..clear()
      ..addAll(sortedInserts.map((e) => e.seg))
      ..addAll(overwrites);
  }

  /// 拖拽调整片段拼接顺序，并从原最小基地址自动顺排地址与对齐填充。
  void reorderSegment(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _segments.length ||
        newIndex < 0 ||
        newIndex >= _segments.length ||
        oldIndex == newIndex) {
      return;
    }
    var baseAddress = 0;
    final enabledInserts = _segments.where((s) => s.enabled && !s.isOverwrite);
    if (enabledInserts.isNotEmpty) {
      baseAddress = enabledInserts
          .map((s) => s.address)
          .reduce((a, b) => a < b ? a : b);
    }
    final moved = _segments.removeAt(oldIndex);
    _segments.insert(newIndex, moved);
    _arrangeFrom(baseAddress);
  }

  void _arrangeFrom(int baseAddress, {bool sortByAddressAfter = false}) {
    // 收集已启用且地址锁定的插入片段区间，顺排未锁定插入片段时自动避让这些保留区间；
    // 覆盖段保持自身目标覆盖地址不变，且不阻塞插入段顺排。
    final lockedRanges = <({int start, int end})>[
      for (final seg in _segments)
        if (seg.enabled && !seg.isOverwrite && seg.addressLocked)
          (start: seg.address, end: seg.alignedEndAddress),
    ]..sort((a, b) => a.start.compareTo(b.start));

    int placeAvoidingLocked(int candidateStart, int alignment, int byteLength) {
      var addr = BinLinkService.alignAddress(candidateStart, alignment);
      while (true) {
        final end = addr + byteLength;
        final alignedEnd = alignment > 0 && end % alignment != 0
            ? end + alignment - (end % alignment)
            : end;
        var bumped = false;
        for (final locked in lockedRanges) {
          if (locked.end <= addr) continue;
          if (locked.start >= alignedEnd) break;
          addr = BinLinkService.alignAddress(locked.end, alignment);
          bumped = true;
          break;
        }
        if (!bumped) return addr;
      }
    }

    var nextAddress = baseAddress < 0 ? 0 : baseAddress;
    for (var i = 0; i < _segments.length; i++) {
      final seg = _segments[i];
      if (seg.isOverwrite) {
        continue;
      }
      if (seg.addressLocked) {
        if (seg.enabled && seg.alignedEndAddress > nextAddress) {
          nextAddress = seg.alignedEndAddress;
        }
        continue;
      }
      if (!seg.enabled) {
        _segments[i] = seg.copyWith(address: nextAddress);
        continue;
      }
      final placedAddr = placeAvoidingLocked(
        nextAddress,
        seg.alignment,
        seg.bytes.length,
      );
      final updated = seg.copyWith(address: placedAddr);
      _segments[i] = updated;
      nextAddress = updated.alignedEndAddress;
    }
    if (sortByAddressAfter) {
      _stableSortByAddress();
    }
    _lastError = null;
    _refreshPreview();
  }

  String checkConflicts() {
    _refreshPreview();
    return _preview.error != null
        ? localizeCoreText(AppL10n.current, _preview.error!)
        : (AppL10n.isZh ? '未检测到冲突' : 'No conflicts detected');
  }

  Future<void> exportLinked() async {
    _refreshPreview();
    if (!canExport) {
      _lastError ??= AppL10n.isZh
          ? '没有可导出的拼接结果'
          : 'No linked image available to export';
      notifyListeners();
      return;
    }
    final image = _preview.image;
    final path = await FileDialogs.savePath(
      confirmButtonText: AppL10n.isZh ? '导出拼接 BIN 文件' : 'Export Linked BIN',
      suggestedName: 'linked.bin',
      filter: FileDialogFilter(AppL10n.isZh ? 'BIN 文件' : 'BIN Files', const [
        'bin',
      ]),
    );
    if (path == null) {
      return;
    }
    await writeByteSourceFile(File(path), image);
    _lastError = null;
    notifyListeners();
  }

  void _refreshPreview({String? error}) {
    _preview = BinLinkService.plan(
      _segments,
      fillByte: _fillByte,
      segmentCrc: (segment) => segment.crc!,
    );
    _lastError = error;
    _layoutRevision++;
    notifyListeners();
  }

  int _nextAddress() {
    if (_segments.isEmpty) {
      return 0;
    }
    return _segments
        .map((segment) => segment.alignedEndAddress)
        .reduce((previous, current) => previous > current ? previous : current);
  }

  String _fileNameFromPath(String path) => path.split(RegExp(r'[\\/]')).last;

  int _findContainingSegment(int address, int length) => _segments.indexWhere(
    (segment) =>
        address >= segment.address && address + length <= segment.endAddress,
  );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  String _formatSize(int bytes) {
    if (bytes >= 1048576) {
      return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      final kb = bytes / 1024;
      return '${kb.toStringAsFixed(kb == kb.roundToDouble() ? 0 : 1)} KB';
    }
    return '$bytes B';
  }
}
