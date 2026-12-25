import 'crc_params.dart';

/// CRC 计算深模块：对外只暴露 calculate(data, params) 一个小接口。
///
/// width>=8 走缓存查表实现（每字节一次查表，约 8x 于逐位循环），
/// width<8 退回逐位循环。两条路径在反射/非反射、空数据、refout/xorout
/// 后处理上完全等价，由 21 个预设已知向量与查表/逐位对拍测试验证。
/// 查表按 (width, poly, refin) 缓存，重复计算同一预设只建表一次。
class CrcCalculator {
  CrcCalculator._();

  // 查表缓存：键为 (width, poly, refin)，值为 256 项表。
  static final Map<({int width, int poly, bool refin}), List<int>> _tables = {};

  static final _crc16ModbusParams = CrcPresets.byName('CRC-16/MODBUS').params;

  /// 8 位累加和校验。
  static int sum8(List<int> data) {
    var sum = 0;
    for (final byte in data) {
      sum = (sum + byte) & 0xFF;
    }
    return sum;
  }

  /// 8 位异或校验。
  static int xor8(List<int> data) {
    var xor = 0;
    for (final byte in data) {
      xor = (xor ^ byte) & 0xFF;
    }
    return xor;
  }

  /// CRC-16/MODBUS 校验（复用查表内核）。
  static int crc16Modbus(List<int> data) =>
      calculate(data, _crc16ModbusParams);

  static int calculate(List<int> data, CrcParams params) {
    final acc = start(params);
    acc.add(data);
    return acc.finish();
  }

  /// 创建增量 CRC 累加器，支持多文件/分块流式 feed 而无需在内存中拼接整块字节。
  static CrcAccumulator start(CrcParams params) => CrcAccumulator._(params);

  static int _reflect(int value, int bitWidth) {
    var result = 0;
    for (int i = 0; i < bitWidth; i++) {
      if ((value & (1 << i)) != 0) {
        result |= (1 << (bitWidth - 1 - i));
      }
    }
    return result;
  }

  static List<int> _tableFor(CrcParams params, int mask) {
    final key = (width: params.width, poly: params.poly, refin: params.refin);
    return _tables.putIfAbsent(key, () => _buildTable(params, mask));
  }

  static List<int> _buildTable(CrcParams params, int mask) {
    final table = List<int>.filled(256, 0);
    if (params.refin) {
      final reflectedPoly = _reflect(params.poly, params.width);
      for (var i = 0; i < 256; i++) {
        var c = i;
        for (var k = 0; k < 8; k++) {
          c = (c & 1) != 0 ? (c >> 1) ^ reflectedPoly : c >> 1;
        }
        table[i] = c & mask;
      }
    } else {
      final poly = params.poly | (1 << params.width);
      final topBit = 1 << (params.width - 1);
      final shift = params.width - 8;
      for (var i = 0; i < 256; i++) {
        var c = (i << shift) & mask;
        for (var k = 0; k < 8; k++) {
          c = (c & topBit) != 0 ? ((c << 1) ^ poly) & mask : (c << 1) & mask;
        }
        table[i] = c;
      }
    }
    return table;
  }
}

/// 增量 CRC 累加器，结果与一次性 `CrcCalculator.calculate` 逐位等价。
final class CrcAccumulator {
  CrcAccumulator._(this._params)
    : _mask = (1 << _params.width) - 1,
      _table = _params.width >= 8
          ? CrcCalculator._tableFor(_params, (1 << _params.width) - 1)
          : null,
      _reflectedPoly = _params.width < 8 && _params.refin
          ? CrcCalculator._reflect(_params.poly, _params.width)
          : 0,
      _crc = _params.init & ((1 << _params.width) - 1);

  final CrcParams _params;
  final int _mask;
  final List<int>? _table;
  final int _reflectedPoly;
  int _crc;
  bool _hasData = false;

  void add(List<int> data) {
    if (data.isEmpty) return;
    _hasData = true;
    final table = _table;
    if (table != null) {
      if (_params.refin) {
        for (final byte in data) {
          _crc = ((_crc >> 8) ^ table[(_crc ^ byte) & 0xFF]) & _mask;
        }
      } else {
        final shift = _params.width - 8;
        for (final byte in data) {
          final index = ((_crc >> shift) ^ byte) & 0xFF;
          _crc = ((_crc << 8) ^ table[index]) & _mask;
        }
      }
      return;
    }

    if (_params.refin) {
      for (final byte in data) {
        _crc ^= (byte & 0xFF);
        for (int i = 0; i < 8; i++) {
          if ((_crc & 1) != 0) {
            _crc = (_crc >> 1) ^ _reflectedPoly;
          } else {
            _crc = _crc >> 1;
          }
        }
      }
      _crc &= _mask;
    } else {
      final poly = _params.poly | (1 << _params.width);
      final topBit = 1 << (_params.width - 1);
      for (final byte in data) {
        if (_params.width > 8) {
          _crc ^= ((byte & 0xFF) << (_params.width - 8));
        } else {
          _crc ^= (byte & 0xFF);
        }
        for (int i = 0; i < 8; i++) {
          if ((_crc & topBit) != 0) {
            _crc = ((_crc << 1) ^ poly) & _mask;
          } else {
            _crc = (_crc << 1) & _mask;
          }
        }
      }
    }
  }

  int finish() {
    var result = _crc;
    if (!_hasData) {
      if (_params.refout) {
        result = CrcCalculator._reflect(result, _params.width);
      }
      return (result ^ _params.xorout) & _mask;
    }
    if (_params.refout != _params.refin) {
      result = CrcCalculator._reflect(result, _params.width);
    }
    return (result ^ _params.xorout) & _mask;
  }
}