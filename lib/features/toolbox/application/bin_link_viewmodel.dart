import 'dart:io';
import 'dart:isolate';

import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/foundation.dart';

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';

class BinLinkViewModel extends ChangeNotifier {
  static const _backgroundThreshold = 256 * 1024;
  final List<BinLinkSegment> _segments = [];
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
  String get conflictStatus => hasConflicts ? '检测到重叠' : '无冲突';

  List<({int i, int j})> get overlappingPairs => _preview.overlappingPairs;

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
        errorMessage = '读取 BIN 片段失败: $error';
      }
    }
    if (_disposed) return;
    for (final data in imported) {
      _segments.add(
        BinLinkSegment(
          name: data.name,
          address: _nextAddress(),
          bytes: data.bytes,
          crc: data.crc,
        ),
      );
    }
    _refreshPreview(error: errorMessage);
  }

  static Future<({Uint8List bytes, int crc})> _readSegment(String path) =>
      Isolate.run(() async {
        final bytes = await File(path).readAsBytes();
        return _segmentData(bytes);
      });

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
        throw const FormatException('手动 HEX 数据不能为空');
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
              name: '手动HEX ${_segments.length + 1}',
              address: address,
              bytes: data.bytes,
              isManual: true,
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
        throw const FormatException('填充值必须是单字节');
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
    // 从地址 0 开始，按顺序延顺放置，消除所有重叠
    var nextAddress = 0;
    for (var i = 0; i < _segments.length; i++) {
      final alignedAddr = BinLinkService.alignAddress(
        nextAddress,
        _segments[i].alignment,
      );
      _segments[i] = _segments[i].copyWith(address: alignedAddr);
      nextAddress = alignedAddr + _segments[i].bytes.length;
    }
    _lastError = null;
    _refreshPreview();
  }

  String checkConflicts() {
    _refreshPreview();
    return _preview.error ?? '未检测到冲突';
  }

  Future<void> exportLinked() async {
    _refreshPreview();
    if (!canExport) {
      _lastError ??= '没有可导出的拼接结果';
      notifyListeners();
      return;
    }
    final image = _preview.image;
    final path = await FileDialogs.savePath(
      confirmButtonText: '导出拼接BIN文件',
      suggestedName: 'linked.bin',
      filter: const FileDialogFilter('BIN 文件', ['bin']),
    );
    if (path == null) {
      return;
    }
    final sink = File(path).openWrite();
    try {
      await image.writeToSink(sink);
      await sink.flush();
    } finally {
      await sink.close();
    }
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
