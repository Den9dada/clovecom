import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../domain/crc_file_entry.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:clovecom_core/shared/checksum/crc_calculator.dart';

typedef _CrcSource = ({String? hex, String? ascii, List<List<int>> files});
typedef _CrcCalculation = ({List<int>? decoded, int? result});

class CrcViewModel extends ChangeNotifier {
  static const _backgroundThreshold = 256 * 1024;
  static const _debounceDelay = Duration(milliseconds: 150);
  DataInputMode _inputMode = DataInputMode.hex;
  String _hexText = '';
  String _asciiText = '';
  final List<CrcFileEntry> _files = [];

  String? _selectedPreset = 'CRC-16/MODBUS';
  CrcParams _customParams = const CrcParams(
    width: 16,
    poly: 0x8005,
    init: 0xFFFF,
    xorout: 0x0000,
    refin: true,
    refout: true,
  );

  bool _isAboutPinned = false;
  int _aboutHoverCount = 0;

  int? _result;
  List<int>? _currentBytes;
  Timer? _debounce;
  int _calculationRevision = 0;
  bool _calculating = false;
  bool _workerRunning = false;
  bool _disposed = false;
  String? _calculationError;

  DataInputMode get inputMode => _inputMode;
  String get hexText => _hexText;
  String get asciiText => _asciiText;
  List<CrcFileEntry> get files => List.unmodifiable(_files);
  bool get hasFiles => _files.isNotEmpty;
  String? get selectedPreset => _selectedPreset;
  CrcParams get customParams => _customParams;
  bool get isAboutPinned => _isAboutPinned;
  bool get showAboutPopup => _aboutHoverCount > 0 || _isAboutPinned;
  int? get result => _result;
  bool get calculating => _calculating;
  String? get calculationError => _calculationError;
  bool get isCustomMode => _selectedPreset == null;

  CrcParams get effectiveParams {
    if (_selectedPreset != null) {
      return CrcPresets.byName(_selectedPreset!).params;
    }
    return _customParams;
  }

  List<CrcFileEntry> get selectedFiles =>
      _files.where((f) => f.selected).toList();

  List<int>? get currentBytes => _currentBytes;

  int get selectedFileSize {
    var total = 0;
    for (final f in selectedFiles) {
      total += f.size;
    }
    return total;
  }

  void setInputMode(DataInputMode mode) {
    _inputMode = mode;
    _recalculate(inputChanged: true);
  }

  void setHexText(String text) {
    _hexText = text;
    if (_inputMode == DataInputMode.hex) {
      _recalculate(inputChanged: true);
    } else {
      notifyListeners();
    }
  }

  void setAsciiText(String text) {
    _asciiText = text;
    if (_inputMode == DataInputMode.ascii) {
      _recalculate(inputChanged: true);
    } else {
      notifyListeners();
    }
  }

  Future<void> importFiles(List<String> paths) async {
    final imported = <CrcFileEntry>[];
    for (final path in paths) {
      if (_disposed) return;
      try {
        final name = path.split(RegExp(r'[\\/]')).last;
        final bytes = await File(path).readAsBytes();
        imported.add(
          CrcFileEntry(
            name: name,
            path: path,
            bytes: bytes.asUnmodifiableView(),
            size: bytes.length,
          ),
        );
      } catch (_) {
        // 跳过无法读取的文件
      }
    }
    if (_disposed) return;
    _files.addAll(imported);
    _filesChanged();
  }

  void removeFile(int index) {
    if (index < 0 || index >= _files.length) return;
    _files.removeAt(index);
    _filesChanged();
  }

  void toggleFileSelection(int index) {
    if (index < 0 || index >= _files.length) return;
    _files[index].selected = !_files[index].selected;
    _filesChanged();
  }

  void _filesChanged() {
    if (_inputMode == DataInputMode.file) {
      _recalculate(inputChanged: true);
    } else {
      notifyListeners();
    }
  }

  void selectPreset(String? name) {
    _selectedPreset = name;
    _recalculate();
  }

  void setCustomWidth(int width) {
    _customParams = _customParams.copyWith(width: width);
    _recalculate();
  }

  void setCustomPoly(String hexStr) {
    final v = _tryParseHex(hexStr);
    if (v != null) {
      _customParams = _customParams.copyWith(poly: v);
      _recalculate();
    }
  }

  void setCustomInit(String hexStr) {
    final v = _tryParseHex(hexStr);
    if (v != null) {
      _customParams = _customParams.copyWith(init: v);
      _recalculate();
    }
  }

  void setCustomXorout(String hexStr) {
    final v = _tryParseHex(hexStr);
    if (v != null) {
      _customParams = _customParams.copyWith(xorout: v);
      _recalculate();
    }
  }

  void setCustomRefin(bool value) {
    _customParams = _customParams.copyWith(refin: value);
    _recalculate();
  }

  void setCustomRefout(bool value) {
    _customParams = _customParams.copyWith(refout: value);
    _recalculate();
  }

  void enterAboutHover() {
    _aboutHoverCount++;
    notifyListeners();
  }

  void exitAboutHover() {
    if (_aboutHoverCount > 0) _aboutHoverCount--;
    notifyListeners();
  }

  void toggleAboutPinned() {
    _isAboutPinned = !_isAboutPinned;
    notifyListeners();
  }

  void dismissAbout() {
    _isAboutPinned = false;
    _aboutHoverCount = 0;
    notifyListeners();
  }

  String formatHex(int value) {
    final hexLen = (effectiveParams.width + 3) ~/ 4;
    return '0x${value.toRadixString(16).toUpperCase().padLeft(hexLen, '0')}';
  }

  String formatBin(int value) {
    final bin = value.toRadixString(2).padLeft(effectiveParams.width, '0');
    final parts = <String>[];
    for (int i = 0; i < bin.length; i += 4) {
      final end = i + 4 > bin.length ? bin.length : i + 4;
      parts.add(bin.substring(i, end));
    }
    return parts.join(' ');
  }

  String formatDec(int value) {
    return value.toString();
  }

  _CrcSource _source() => (
    hex: _inputMode == DataInputMode.hex ? _hexText : null,
    ascii: _inputMode == DataInputMode.ascii ? _asciiText : null,
    files: _inputMode == DataInputMode.file
        ? [for (final file in selectedFiles) file.bytes]
        : const [],
  );

  void _recalculate({bool inputChanged = false}) {
    _calculationRevision++;
    _debounce?.cancel();
    _debounce = null;
    _calculationError = null;
    if (inputChanged) _currentBytes = null;

    final source = _source();
    final size =
        source.hex?.length ??
        source.ascii?.length ??
        source.files.fold<int>(0, (total, file) => total + file.length);
    _calculating = size > _backgroundThreshold;
    if (_calculating) {
      _result = null;
      _debounce = Timer(_debounceDelay, () {
        _debounce = null;
        unawaited(_calculateInBackground());
      });
    } else {
      final calculation = _calculate(source, _currentBytes, effectiveParams);
      _currentBytes ??= calculation.decoded;
      _result = calculation.result;
    }
    notifyListeners();
  }

  Future<void> _calculateInBackground() async {
    if (_disposed || _workerRunning || !_calculating) return;
    _workerRunning = true;
    final revision = _calculationRevision;
    try {
      final cached = _currentBytes;
      final calculation = await _runCalculation(
        cached == null ? _source() : null,
        cached,
        effectiveParams,
      );
      if (_disposed || revision != _calculationRevision) return;
      _currentBytes ??= calculation.decoded;
      _result = calculation.result;
    } catch (error) {
      if (!_disposed && revision == _calculationRevision) {
        _calculationError = 'CRC 计算失败：$error';
      }
    } finally {
      _workerRunning = false;
      if (!_disposed) {
        if (revision == _calculationRevision) {
          _calculating = false;
          notifyListeners();
        } else if (_debounce == null) {
          unawaited(_calculateInBackground());
        }
      }
    }
  }

  static Future<_CrcCalculation> _runCalculation(
    _CrcSource? source,
    List<int>? cached,
    CrcParams params,
  ) {
    if (cached == null && source != null && source.files.isNotEmpty) {
      final view = source.files.length == 1
          ? source.files.single
          : ConcatByteSource(source.files).asListView();
      final transfers = <TransferableTypedData>[
        for (final file in source.files)
          TransferableTypedData.fromList([
            file is Uint8List ? file : Uint8List.fromList(file),
          ]),
      ];
      return Isolate.run(() {
        final acc = CrcCalculator.start(params);
        var hasBytes = false;
        for (final t in transfers) {
          final bytes = t.materialize().asUint8List();
          if (bytes.isNotEmpty) {
            hasBytes = true;
            acc.add(bytes);
          }
        }
        return (decoded: null, result: hasBytes ? acc.finish() : null);
      }).then((res) => (decoded: view, result: res.result));
    }
    return Isolate.run(() => _calculate(source, cached, params));
  }

  static _CrcCalculation _calculate(
    _CrcSource? source,
    List<int>? cached,
    CrcParams params,
  ) {
    if (cached == null && source != null && source.files.isNotEmpty) {
      final view = source.files.length == 1
          ? source.files.single
          : ConcatByteSource(source.files).asListView();
      final acc = CrcCalculator.start(params);
      var hasBytes = false;
      for (final file in source.files) {
        if (file.isNotEmpty) {
          hasBytes = true;
          acc.add(file);
        }
      }
      return (decoded: view, result: hasBytes ? acc.finish() : null);
    }
    final bytes = cached ?? (source == null ? null : _decode(source));
    return (
      decoded: cached == null ? bytes : null,
      result: bytes == null || bytes.isEmpty
          ? null
          : CrcCalculator.calculate(bytes, params),
    );
  }

  static List<int>? _decode(_CrcSource source) {
    if (source.hex case final text?) return _parseHex(text);
    if (source.ascii case final text?)
      return text.isEmpty ? null : text.codeUnits;
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }

  static List<int>? _parseHex(String text) {
    final cleaned = text
        .replaceAll(RegExp(r'[\s\r\n,]+'), '')
        .replaceAll('0x', '')
        .replaceAll('0X', '');
    if (cleaned.isEmpty) return null;
    if (RegExp(r'[^0-9a-fA-F]').hasMatch(cleaned)) return null;
    if (cleaned.length % 2 != 0) return null;
    final bytes = Uint8List(cleaned.length ~/ 2);
    for (int i = 0; i < cleaned.length; i += 2) {
      bytes[i ~/ 2] = int.parse(cleaned.substring(i, i + 2), radix: 16);
    }
    return bytes.asUnmodifiableView();
  }

  static int? _tryParseHex(String hexStr) {
    final cleaned = hexStr.replaceAll('0x', '').replaceAll('0X', '').trim();
    if (cleaned.isEmpty) return 0;
    if (RegExp(r'[^0-9a-fA-F]').hasMatch(cleaned)) return null;
    return int.tryParse(cleaned, radix: 16);
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
