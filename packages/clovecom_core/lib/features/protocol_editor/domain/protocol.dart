import 'dart:typed_data';

import '../../../shared/binary/hex_lookup_tables.dart';
import '../../../shared/checksum/crc_calculator.dart';

part 'length_coverage.dart';

bool _sameProtocolValue(Object? left, Object? right) {
  if (left is Map && right is Map) {
    return left.length == right.length &&
        left.keys.every(
          (key) =>
              right.containsKey(key) &&
              _sameProtocolValue(left[key], right[key]),
        );
  }
  if (left is List && right is List) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (!_sameProtocolValue(left[i], right[i])) return false;
    }
    return true;
  }
  return left == right;
}

enum FieldRole { header, frameId, length, data, checksum, tail, skip }

enum FieldType { uint, sint, float, bytes }

enum ChecksumKind { sum8, xor8, crc16Modbus }

class ProtocolField {
  ProtocolField({
    required this.name,
    required this.size,
    this.role = FieldRole.data,
    this.type = FieldType.uint,
    this.littleEndian = true,
    this.scale = 1,
    this.bias = 0,
    this.fromEnd = false,
    this.description = '',
    this.sampleValue = '',
    List<int>? fixed,
  }) : fixed = fixed == null ? null : List.unmodifiable(fixed);

  final String name;
  final int size;
  final FieldRole role;
  final FieldType type;
  final bool littleEndian;
  final double scale;
  final double bias;

  /// 可变长度帧的后缀字段，从帧末尾定位。
  final bool fromEnd;
  final List<int>? fixed;
  final String description;

  /// 仅供编辑器生成测试报文，不约束接收数据。
  final String sampleValue;

  Map<String, dynamic> toJson() => {
    'name': name,
    'size': size,
    'role': role.name,
    'type': type.name,
    'littleEndian': littleEndian,
    'scale': scale,
    'bias': bias,
    'fromEnd': fromEnd,
    'fixed': fixed,
    'description': description,
    'sampleValue': sampleValue,
  };
  factory ProtocolField.fromJson(Map<String, dynamic> json) => ProtocolField(
    name: json['name'] as String,
    size: json['size'] as int,
    role: FieldRole.values.byName(json['role'] as String),
    type: FieldType.values.byName(json['type'] as String),
    littleEndian: json['littleEndian'] as bool,
    scale: (json['scale'] as num).toDouble(),
    bias: (json['bias'] as num).toDouble(),
    fromEnd: json['fromEnd'] as bool,
    fixed: (json['fixed'] as List<dynamic>?)?.cast<int>(),
    description: json['description'] as String? ?? '',
    sampleValue: json['sampleValue'] as String? ?? '',
  );
}

/// 一个长度字段声明一个连续范围，其中只有一个字段按剩余长度解析。
class LengthCoverage {
  const LengthCoverage({
    required this.lengthField,
    required this.startField,
    required this.endField,
    this.derivedField = '',
  });
  final String lengthField;
  final String startField;
  final String endField;
  final String derivedField;
  Map<String, dynamic> toJson() => {
    'lengthField': lengthField,
    'startField': startField,
    'endField': endField,
    'derivedField': derivedField,
  };
  factory LengthCoverage.fromJson(Map<String, dynamic> json) => LengthCoverage(
    lengthField: json['lengthField'] as String,
    startField: json['startField'] as String,
    endField: json['endField'] as String,
    derivedField: json['derivedField'] as String? ?? '',
  );
}

class FrameLayout {
  FrameLayout(
    Map<String, int> offsets,
    Map<String, int> sizes,
    Map<String, int> lengthValues,
    this.frameLength,
  ) : offsets = Map.unmodifiable(offsets),
      sizes = Map.unmodifiable(sizes),
      lengthValues = Map.unmodifiable(lengthValues);
  final Map<String, int> offsets;
  final Map<String, int> sizes;
  final Map<String, int> lengthValues;
  final int frameLength;
}

class ProtocolDefinition {
  ProtocolDefinition({
    required this.id,
    String? name,
    required List<ProtocolField> fields,
    this.fixedLength,
    this.lengthField,
    this.lengthMultiplier = 1,
    this.lengthAdjustment = 0,
    this.maxFrameLength = 65536,
    this.checksum,
    this.checksumStart = 0,
    this.lengthCoverageMode = false,
    List<LengthCoverage> lengthCoverages = const [],
    List<ProtocolDefinition>? messageTypes,
  }) : name = name ?? id,
       _messageTypes = messageTypes == null
           ? null
           : List.unmodifiable(messageTypes),
       fields = List.unmodifiable(fields),
       lengthCoverages = List.unmodifiable(lengthCoverages) {
    _validate();
    if (_messageTypes != null) _validateMessageTypes();
  }

  /// 集合中的成员只描述一种消息；旧定义自然作为唯一默认消息使用。
  final List<ProtocolDefinition>? _messageTypes;
  bool get isMessageCollection => _messageTypes != null;
  List<ProtocolDefinition> get messageTypes => _messageTypes ?? [this];

  factory ProtocolDefinition.collection({
    required String id,
    required String name,
    required List<ProtocolDefinition> messageTypes,
  }) {
    if (messageTypes.isEmpty) throw const FormatException('协议至少需要一个消息类型');
    final first = messageTypes.first;
    return ProtocolDefinition(
      id: id,
      name: name,
      fields: first.fields,
      fixedLength: first.fixedLength,
      lengthField: first.lengthField,
      lengthMultiplier: first.lengthMultiplier,
      lengthAdjustment: first.lengthAdjustment,
      maxFrameLength: messageTypes
          .map((m) => m.maxFrameLength)
          .reduce((a, b) => a > b ? a : b),
      checksum: first.checksum,
      checksumStart: first.checksumStart,
      lengthCoverageMode: first.lengthCoverageMode,
      lengthCoverages: first.lengthCoverages,
      messageTypes: messageTypes,
    );
  }

  /// 只用位置已确定的前缀固定字段识别，载荷、帧尾和校验不参与分派。
  Map<int, int> get recognitionBytes {
    final result = <int, int>{};
    var offset = 0;
    for (final field in fields) {
      if (field.fromEnd || isDerived(field.name)) break;
      if (field.fixed != null &&
          field.role != FieldRole.tail &&
          field.role != FieldRole.checksum) {
        for (var i = 0; i < field.size; i++) {
          result[offset + i] = field.fixed![i];
        }
      }
      offset += field.size;
    }
    return result;
  }

  void _validateMessageTypes() {
    final ids = <String>{};
    final names = <String>{};
    for (final message in messageTypes) {
      if (message.isMessageCollection ||
          !ids.add(message.id) ||
          !names.add(message.name)) {
        throw FormatException('消息类型嵌套或标识/名称重复：${message.name}');
      }
      var variable = false;
      for (final field in message.fields) {
        variable = variable || field.fromEnd || message.isDerived(field.name);
        if (variable &&
            field.fixed != null &&
            field.role != FieldRole.tail &&
            field.role != FieldRole.checksum) {
          throw FormatException('消息类型 ${message.name}：用于识别的固定字段必须位于可变载荷之前');
        }
      }
    }
    for (var i = 0; i < messageTypes.length; i++) {
      for (var j = i + 1; j < messageTypes.length; j++) {
        final a = messageTypes[i];
        final b = messageTypes[j];
        final left = a.recognitionBytes;
        final right = b.recognitionBytes;
        if (!left.entries.any(
          (e) => right.containsKey(e.key) && right[e.key] != e.value,
        )) {
          throw FormatException(
            '消息类型识别冲突：${a.name} / ${b.name}，请配置可区分的帧头或固定类型字段',
          );
        }
      }
    }
  }

  final String id;
  final String name;
  final List<ProtocolField> fields;
  final int? fixedLength;
  final String? lengthField;
  final int lengthMultiplier;
  final int lengthAdjustment;
  final int maxFrameLength;
  final bool lengthCoverageMode;
  final List<LengthCoverage> lengthCoverages;
  final ChecksumKind? checksum;

  /// 校验覆盖 [checksumStart, 校验字段起始位置)，不包含校验字段。
  final int checksumStart;

  /// 编辑信息不参与接收行为；消息身份和结构仍必须能安全对应。
  bool hasSameRuntimeSemantics(ProtocolDefinition other) {
    Map<String, dynamic> runtime(ProtocolDefinition definition) {
      final json = definition.toJson()..remove('name');
      if (definition.isMessageCollection) {
        json['messageTypes'] = definition.messageTypes.map(runtime).toList();
      } else {
        json['fields'] = definition.fields
            .map(
              (field) => field.toJson()
                ..remove('description')
                ..remove('sampleValue'),
            )
            .toList();
      }
      return json;
    }

    return _sameProtocolValue(runtime(this), runtime(other));
  }

  bool isDerived(String name) =>
      lengthCoverageMode &&
      lengthCoverages.any((rule) => rule.derivedField == name);
  int get minimumLength => fields.fold(
    0,
    (sum, field) => sum + (isDerived(field.name) ? 0 : field.size),
  );
  List<int> get header =>
      fields.first.role == FieldRole.header ? fields.first.fixed! : const [];
  bool get usesTail =>
      !lengthCoverageMode && fixedLength == null && lengthField == null;

  /// 只读取长度字段；尚未到达下一个长度字段时返回 null，等待后续输入。
  FrameLayout? resolveLayout(List<int> bytes, {int start = 0}) {
    final offsets = <String, int>{};
    final sizes = <String, int>{};
    final lengthValues = <String, int>{};
    var offset = 0;
    for (final field in fields) {
      offsets[field.name] = offset;
      var size = field.size;
      final derived = lengthCoverages
          .where((r) => r.derivedField == field.name)
          .firstOrNull;
      if (derived != null) {
        final first = fields.indexWhere((f) => f.name == derived.startField);
        final last = fields.indexWhere((f) => f.name == derived.endField);
        final fixed = fields
            .sublist(first, last + 1)
            .fold<int>(
              0,
              (sum, f) => sum + (f.name == field.name ? 0 : f.size),
            );
        size = lengthValues[derived.lengthField]! - fixed;
        if (size < 0) {
          throw FormatException(
            '长度规则 ${derived.lengthField}（${derived.startField} → ${derived.endField}）：${field.name} = ${lengthValues[derived.lengthField]} - $fixed = $size，自动长度不能为负数',
          );
        }
      }
      sizes[field.name] = size;
      offset += size;
      if (offset > maxFrameLength) {
        throw FormatException(
          '长度规则导致帧长 $offset 超过最大帧长 $maxFrameLength：${field.name}',
        );
      }
      if (lengthCoverages.any((r) => r.lengthField == field.name)) {
        if (start + offset > bytes.length) return null;
        final raw = _read(
          Uint8List.fromList(
            bytes.sublist(start + offsets[field.name]!, start + offset),
          ),
          field,
          transform: false,
        ) as int;
        lengthValues[field.name] = raw;
        final rule = lengthCoverages.firstWhere(
          (r) => r.lengthField == field.name,
        );
        if (raw > maxFrameLength) {
          throw FormatException(
            '长度规则 ${rule.lengthField}（${rule.startField} → ${rule.endField}）：$raw 超过最大帧长 $maxFrameLength',
          );
        }
      }
    }
    for (final rule in lengthCoverages.where((r) => r.derivedField.isEmpty)) {
      final first = fields.indexWhere((f) => f.name == rule.startField);
      final last = fields.indexWhere((f) => f.name == rule.endField);
      final expected = fields
          .sublist(first, last + 1)
          .fold<int>(0, (sum, field) => sum + sizes[field.name]!);
      if (lengthValues[rule.lengthField] != expected) {
        throw FormatException(
          '长度规则 ${rule.lengthField}（${rule.startField} → ${rule.endField}）：长度值 ${lengthValues[rule.lengthField]} 与固定字段总长度 $expected 不一致',
        );
      }
    }
    return FrameLayout(offsets, sizes, lengthValues, offset);
  }

  int offsetOf(ProtocolField field, int frameLength) {
    final index = fields.indexOf(field);
    if (lengthCoverageMode) {
      return fields
          .take(index)
          .fold(0, (sum, f) => sum + (isDerived(f.name) ? 0 : f.size));
    }
    if (field.fromEnd) {
      return frameLength - fields.skip(index).fold(0, (sum, f) => sum + f.size);
    }
    return fields.take(index).fold(0, (sum, f) => sum + f.size);
  }

  void _validate() {
    void require(bool condition, String message) {
      if (!condition) throw FormatException(message);
    }

    require(id.trim().isNotEmpty && fields.isNotEmpty, '协议标识和字段不能为空');
    require(name.trim().isNotEmpty, '协议名称不能为空');
    require(
      maxFrameLength > 0 && maxFrameLength <= 1048576,
      '最大帧长必须为 1..1048576',
    );
    require(fixedLength == null || lengthField == null, '固定帧长和长度字段不能同时配置');
    if (lengthCoverageMode) {
      require(fixedLength == null && lengthField == null, '覆盖范围模式不能同时配置旧帧长规则');
      require(lengthCoverages.isNotEmpty, '请为长度字段配置覆盖范围');
      final analysis = LengthCoverageAnalysis(
        fields: fields.map(CoverageFieldFacts.fromField).toList(),
        rules: lengthCoverages,
        enabled: true,
      );
      if (analysis.issues.isNotEmpty) {
        throw FormatException(analysis.issues.first.message);
      }
    }
    if (usesTail) {
      require(
        fields.first.role == FieldRole.header &&
            fields.last.role == FieldRole.tail &&
            fields.last.fromEnd,
        '帧尾定界需要首位帧头和末位从末尾定位的帧尾',
      );
    }
    require(lengthMultiplier > 0, '长度乘数必须为正整数');
    final names = <String>{};
    var suffix = false;
    for (final field in fields) {
      require(
        field.role != FieldRole.header || identical(field, fields.first),
        '帧头必须位于字段结构首位',
      );
      require(
        field.role != FieldRole.tail || identical(field, fields.last),
        '帧尾必须位于字段结构末位',
      );
      require(
        field.name.trim().isNotEmpty && names.add(field.name),
        '字段名为空或重复：${field.name}',
      );
      require(
        field.size > 0 && field.size <= maxFrameLength,
        '字段字节数无效：${field.name}',
      );
      require(
        field.type == FieldType.bytes ||
            (field.type == FieldType.float ? [4, 8] : [1, 2, 4, 8]).contains(
              field.size,
            ),
        '字段类型与字节数不匹配：${field.name}',
      );
      require(field.scale.isFinite && field.bias.isFinite, '字段缩放或偏移无效');
      require(
        lengthCoverageMode || !suffix || field.fromEnd,
        '从末尾定位的字段必须构成连续后缀',
      );
      suffix = field.fromEnd;
      if (field.fixed != null) {
        require(
          field.fixed!.length == field.size &&
              field.fixed!.every((b) => b >= 0 && b <= 255),
          '固定字节无效：${field.name}',
        );
      }
      if (field.role == FieldRole.header || field.role == FieldRole.tail) {
        require(field.fixed != null, '帧头/帧尾需要固定字节');
      }
    }
    require(minimumLength <= maxFrameLength, '字段总长度超过最大帧长');
    if (fixedLength != null) {
      require(
        fixedLength! >= minimumLength && fixedLength! <= maxFrameLength,
        '固定帧长超出有效范围',
      );
    } else if (lengthField != null) {
      final candidates = fields.where((f) => f.name == lengthField).toList();
      require(candidates.length == 1, '长度字段不存在');
      final field = candidates.single;
      require(
        field.role == FieldRole.length &&
            field.type == FieldType.uint &&
            !field.fromEnd &&
            field.size <= 4,
        '长度字段必须为前缀中的无符号整数，最多 4 字节',
      );
    }
    final checks = fields.where((f) => f.role == FieldRole.checksum).toList();
    require(
      checksum == null ? checks.isEmpty : checks.length == 1,
      '校验算法与校验字段必须同时配置',
    );
    if (checksum != null) {
      final f = checks.single;
      require(
        f.type == FieldType.uint &&
            f.size == (checksum == ChecksumKind.crc16Modbus ? 2 : 1),
        '校验字段类型或长度错误',
      );
      require(
        checksumStart >= 0 && checksumStart < offsetOf(f, minimumLength),
        '校验覆盖范围无效',
      );
    }
  }

  /// 按协议结构构造线缆帧：fieldValues 覆盖字段默认值（未提供时回退 sampleValue），
  /// 固定字段、长度字段与校验字段由定义自动填充。
  Uint8List encodeFrame({
    Map<String, String> fieldValues = const {},
    int? frameLength,
  }) {
    final sizes = <String, int>{
      for (final field in fields)
        field.name: isDerived(field.name)
            ? _parseHexBytes(
                (fieldValues[field.name] ?? field.sampleValue).trim(),
              ).length
            : field.size,
    };
    final offsets = <String, int>{};
    var computedLength = 0;
    for (final field in fields) {
      offsets[field.name] = computedLength;
      computedLength += sizes[field.name]!;
    }
    final length =
        frameLength ??
        fixedLength ??
        (lengthCoverageMode ? computedLength : minimumLength);
    if (lengthCoverageMode && length != computedLength) {
      throw const FormatException('覆盖范围模式的帧长由字段值确定');
    }
    if (length < minimumLength ||
        length > maxFrameLength ||
        (fixedLength != null && length != fixedLength)) {
      throw const FormatException('帧长无效');
    }
    final bytes = Uint8List(length);
    for (final field in fields) {
      final offset = lengthCoverageMode
          ? offsets[field.name]!
          : offsetOf(field, length);
      final size = sizes[field.name]!;
      if (field.fixed != null) {
        bytes.setAll(offset, field.fixed!);
        continue;
      }
      if (field.role == FieldRole.checksum || field.role == FieldRole.skip) {
        continue;
      }
      var rawText = (fieldValues[field.name] ?? field.sampleValue).trim();
      if (lengthCoverageMode) {
        final rule = lengthCoverages
            .where((r) => r.lengthField == field.name)
            .firstOrNull;
        if (rule != null) {
          final first = fields.indexWhere((f) => f.name == rule.startField);
          final last = fields.indexWhere((f) => f.name == rule.endField);
          rawText =
              '${fields.sublist(first, last + 1).fold<int>(0, (sum, f) => sum + sizes[f.name]!)}';
        }
      }
      if (field.name == lengthField) {
        final numerator = length - lengthAdjustment;
        if (numerator < 0 || numerator % lengthMultiplier != 0) {
          throw const FormatException('总帧长无法由长度字段规则表达');
        }
        rawText = '${numerator ~/ lengthMultiplier}';
      }
      if (field.type == FieldType.bytes) {
        final data = rawText.isEmpty
            ? List<int>.filled(size, 0)
            : _parseHexBytes(rawText);
        if (data.length != size) {
          throw FormatException('${field.name} 字节数不匹配');
        }
        bytes.setAll(offset, data);
      } else if (field.type == FieldType.float) {
        final value = double.tryParse(rawText.isEmpty ? '0' : rawText);
        if (value == null || !value.isFinite) {
          throw FormatException('${field.name} 必须为有限数值');
        }
        final data = ByteData.sublistView(bytes);
        final endian = field.littleEndian ? Endian.little : Endian.big;
        if (field.size == 4) {
          data.setFloat32(offset, value, endian);
          if (!data.getFloat32(offset, endian).isFinite) {
            throw FormatException('${field.name} 超出 float32 范围');
          }
        } else {
          data.setFloat64(offset, value, endian);
        }
      } else {
        var value = BigInt.tryParse(rawText.isEmpty ? '0' : rawText);
        if (value == null) throw FormatException('${field.name} 必须为整数');
        final bits = field.size * 8;
        final signed = field.type == FieldType.sint;
        final min = signed ? -(BigInt.one << (bits - 1)) : BigInt.zero;
        final max = (BigInt.one << (signed ? bits - 1 : bits)) - BigInt.one;
        if (value < min || value > max) {
          throw FormatException('${field.name} 超出字段范围');
        }
        if (value.isNegative) value += BigInt.one << bits;
        for (var i = 0; i < field.size; i++) {
          bytes[offset + (field.littleEndian ? i : field.size - i - 1)] =
              ((value >> (8 * i)) & BigInt.from(255)).toInt();
        }
      }
    }
    if (checksum != null) {
      final field = fields.firstWhere((f) => f.role == FieldRole.checksum);
      final offset = lengthCoverageMode
          ? offsets[field.name]!
          : offsetOf(field, length);
      final check = computeChecksum(
        checksum!,
        bytes.sublist(checksumStart, offset),
      );
      for (var i = 0; i < field.size; i++) {
        bytes[offset + (field.littleEndian ? i : field.size - i - 1)] =
            (check >> (i * 8)) & 255;
      }
    }
    return bytes;
  }

  static const formatVersion = 4;

  Map<String, dynamic> toJson() => isMessageCollection
      ? {
          'version': formatVersion,
          'id': id,
          'name': name,
          'messageTypes': messageTypes.map((m) => m.toJson()).toList(),
        }
      : {
          'version': formatVersion,
          'id': id,
          'name': name,
          'fields': fields.map((f) => f.toJson()).toList(),
          'fixedLength': fixedLength,
          'lengthField': lengthField,
          'lengthMultiplier': lengthMultiplier,
          'lengthAdjustment': lengthAdjustment,
          'maxFrameLength': maxFrameLength,
          'checksum': checksum?.name,
          'checksumStart': checksumStart,
          'lengthCoverageMode': lengthCoverageMode,
          'lengthCoverages': lengthCoverages.map((r) => r.toJson()).toList(),
        };
  factory ProtocolDefinition.fromJson(Map<String, dynamic> json) {
    if (json['version'] != formatVersion) {
      throw const FormatException('不支持的协议版本');
    }
    if (json.containsKey('messageTypes')) {
      final messages = <ProtocolDefinition>[];
      for (final raw in json['messageTypes'] as List<dynamic>) {
        final data = raw as Map<String, dynamic>;
        try {
          messages.add(ProtocolDefinition.fromJson(data));
        } on FormatException catch (error) {
          throw FormatException('消息类型 ${data['name']}：${error.message}');
        }
      }
      return ProtocolDefinition.collection(
        id: json['id'] as String,
        name: json['name'] as String,
        messageTypes: messages,
      );
    }
    return ProtocolDefinition(
      id: json['id'] as String,
      name: json['name'] as String?,
      fields: (json['fields'] as List<dynamic>)
          .map((f) => ProtocolField.fromJson(f as Map<String, dynamic>))
          .toList(),
      fixedLength: json['fixedLength'] as int?,
      lengthField: json['lengthField'] as String?,
      lengthMultiplier: json['lengthMultiplier'] as int,
      lengthAdjustment: json['lengthAdjustment'] as int,
      maxFrameLength: json['maxFrameLength'] as int,
      checksum: json['checksum'] == null
          ? null
          : ChecksumKind.values.byName(json['checksum'] as String),
      checksumStart: json['checksumStart'] as int,
      lengthCoverageMode: json['lengthCoverageMode'] as bool,
      lengthCoverages: (json['lengthCoverages'] as List<dynamic>)
          .map((r) => LengthCoverage.fromJson(r as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ParsedFrame {
  ParsedFrame(
    this.bytes,
    Map<String, Object> values, {
    this.layout,
    this.messageType,
  }) : values = Map.unmodifiable(values);
  final Uint8List bytes;
  final Map<String, Object> values;
  final FrameLayout? layout;
  final ProtocolDefinition? messageType;
  String get messageTypeName => messageType?.name ?? '默认消息';
}

class DecodeBatch {
  DecodeBatch(this.frames, this.errors, this.errorCount);
  final List<ParsedFrame> frames;
  final List<String> errors;
  final int errorCount;
}

class _CompiledCoverageField {
  const _CompiledCoverageField({
    required this.field,
    required this.derivedRule,
    required this.derivedLengthFieldIndex,
    required this.derivedFixedSum,
    required this.lengthRule,
  });

  final ProtocolField field;
  final LengthCoverage? derivedRule;
  final int derivedLengthFieldIndex;
  final int derivedFixedSum;
  final LengthCoverage? lengthRule;
}

class _CompiledFixedCoverageCheck {
  const _CompiledFixedCoverageCheck({
    required this.rule,
    required this.lengthFieldIndex,
    required this.startIndex,
    required this.endIndex,
  });

  final LengthCoverage rule;
  final int lengthFieldIndex;
  final int startIndex;
  final int endIndex;
}

/// 预编译解帧执行计划：在构造或刷新元数据时一次性计算字段偏移、识别字节与覆盖索引，
/// 避免热路径上的 O(F²) 扫描、反复 HashMap 分配与正则/列表查找。
class _CompiledProtocolPlan {
  _CompiledProtocolPlan(this.protocol)
    : header = protocol.header,
      fixedLength = protocol.fixedLength,
      usesTail = protocol.usesTail,
      tail = protocol.usesTail ? protocol.fields.last.fixed! : null,
      lengthCoverageMode = protocol.lengthCoverageMode,
      minimumLength = protocol.minimumLength,
      maxFrameLength = protocol.maxFrameLength,
      lengthMultiplier = protocol.lengthMultiplier,
      lengthAdjustment = protocol.lengthAdjustment,
      recognitionEntries = [
        for (final e in protocol.recognitionBytes.entries)
          (offset: e.key, value: e.value),
      ],
      fieldBaseOffsets = _computeFieldOffsets(protocol),
      lengthField = _findLengthField(protocol),
      lengthFieldOffset = _computeLengthFieldOffset(protocol),
      coverageFields = protocol.lengthCoverageMode
          ? _compileCoverageFields(protocol)
          : null,
      fixedCoverageChecks = protocol.lengthCoverageMode
          ? _compileFixedCoverageChecks(protocol)
          : const [];

  final ProtocolDefinition protocol;
  final List<int> header;
  final int? fixedLength;
  final bool usesTail;
  final List<int>? tail;
  final bool lengthCoverageMode;
  final int minimumLength;
  final int maxFrameLength;
  final int lengthMultiplier;
  final int lengthAdjustment;
  final List<({int offset, int value})> recognitionEntries;
  final List<int> fieldBaseOffsets;
  final ProtocolField? lengthField;
  final int lengthFieldOffset;
  final List<_CompiledCoverageField>? coverageFields;
  final List<_CompiledFixedCoverageCheck> fixedCoverageChecks;

  static List<int> _computeFieldOffsets(ProtocolDefinition protocol) {
    final fields = protocol.fields;
    final offsets = List<int>.filled(fields.length, 0, growable: false);
    if (protocol.lengthCoverageMode) {
      var sum = 0;
      for (var i = 0; i < fields.length; i++) {
        offsets[i] = sum;
        if (!protocol.isDerived(fields[i].name)) {
          sum += fields[i].size;
        }
      }
      return offsets;
    }
    var prefix = 0;
    for (var i = 0; i < fields.length; i++) {
      if (!fields[i].fromEnd) {
        offsets[i] = prefix;
        prefix += fields[i].size;
      }
    }
    var suffix = 0;
    for (var i = fields.length - 1; i >= 0; i--) {
      if (fields[i].fromEnd) {
        suffix += fields[i].size;
        offsets[i] = suffix;
      }
    }
    return offsets;
  }

  static ProtocolField? _findLengthField(ProtocolDefinition protocol) {
    if (protocol.lengthCoverageMode ||
        protocol.fixedLength != null ||
        protocol.usesTail ||
        protocol.lengthField == null) {
      return null;
    }
    for (final field in protocol.fields) {
      if (field.name == protocol.lengthField) return field;
    }
    return null;
  }

  static int _computeLengthFieldOffset(ProtocolDefinition protocol) {
    final field = _findLengthField(protocol);
    if (field == null) return 0;
    return protocol.offsetOf(field, protocol.minimumLength);
  }

  static List<_CompiledCoverageField> _compileCoverageFields(
    ProtocolDefinition protocol,
  ) {
    final fields = protocol.fields;
    final indexByName = <String, int>{
      for (var i = 0; i < fields.length; i++) fields[i].name: i,
    };
    final result = <_CompiledCoverageField>[];
    for (final field in fields) {
      LengthCoverage? derivedRule;
      LengthCoverage? lengthRule;
      for (final rule in protocol.lengthCoverages) {
        if (derivedRule == null && rule.derivedField == field.name) {
          derivedRule = rule;
        }
        if (lengthRule == null && rule.lengthField == field.name) {
          lengthRule = rule;
        }
      }
      var derivedLengthIdx = -1;
      var derivedFixedSum = 0;
      if (derivedRule != null) {
        derivedLengthIdx = indexByName[derivedRule.lengthField]!;
        final first = indexByName[derivedRule.startField]!;
        final last = indexByName[derivedRule.endField]!;
        for (var i = first; i <= last; i++) {
          if (fields[i].name != field.name) {
            derivedFixedSum += fields[i].size;
          }
        }
      }
      result.add(
        _CompiledCoverageField(
          field: field,
          derivedRule: derivedRule,
          derivedLengthFieldIndex: derivedLengthIdx,
          derivedFixedSum: derivedFixedSum,
          lengthRule: lengthRule,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  static List<_CompiledFixedCoverageCheck> _compileFixedCoverageChecks(
    ProtocolDefinition protocol,
  ) {
    final fields = protocol.fields;
    final indexByName = <String, int>{
      for (var i = 0; i < fields.length; i++) fields[i].name: i,
    };
    final checks = <_CompiledFixedCoverageCheck>[];
    for (final rule in protocol.lengthCoverages) {
      if (rule.derivedField.isNotEmpty) continue;
      checks.add(
        _CompiledFixedCoverageCheck(
          rule: rule,
          lengthFieldIndex: indexByName[rule.lengthField]!,
          startIndex: indexByName[rule.startField]!,
          endIndex: indexByName[rule.endField]!,
        ),
      );
    }
    return List.unmodifiable(checks);
  }

  int offsetAt(int fieldIndex, int frameLength) {
    final field = protocol.fields[fieldIndex];
    if (field.fromEnd) {
      return frameLength - fieldBaseOffsets[fieldIndex];
    }
    return fieldBaseOffsets[fieldIndex];
  }

  FrameLayout? resolveLayoutInBuffer(Uint8List buffer, int start, int tail) {
    final compiled = coverageFields!;
    final count = compiled.length;
    final offsets = Int32List(count);
    final sizes = Int32List(count);
    final lengthValues = Int32List(count);
    var offset = 0;
    for (var i = 0; i < count; i++) {
      final entry = compiled[i];
      final field = entry.field;
      offsets[i] = offset;
      var size = field.size;
      final derived = entry.derivedRule;
      if (derived != null) {
        final lenVal = lengthValues[entry.derivedLengthFieldIndex];
        size = lenVal - entry.derivedFixedSum;
        if (size < 0) {
          throw FormatException(
            '长度规则 ${derived.lengthField}（${derived.startField} → ${derived.endField}）：${field.name} = $lenVal - ${entry.derivedFixedSum} = $size，自动长度不能为负数',
          );
        }
      }
      sizes[i] = size;
      offset += size;
      if (offset > maxFrameLength) {
        throw FormatException(
          '长度规则导致帧长 $offset 超过最大帧长 $maxFrameLength：${field.name}',
        );
      }
      final rule = entry.lengthRule;
      if (rule != null) {
        if (start + offset > tail) return null;
        final raw =
            _read(
                  Uint8List.sublistView(
                    buffer,
                    start + offsets[i],
                    start + offset,
                  ),
                  field,
                  transform: false,
                )
                as int;
        lengthValues[i] = raw;
        if (raw > maxFrameLength) {
          throw FormatException(
            '长度规则 ${rule.lengthField}（${rule.startField} → ${rule.endField}）：$raw 超过最大帧长 $maxFrameLength',
          );
        }
      }
    }
    for (final check in fixedCoverageChecks) {
      var expected = 0;
      for (var i = check.startIndex; i <= check.endIndex; i++) {
        expected += sizes[i];
      }
      final actual = lengthValues[check.lengthFieldIndex];
      if (actual != expected) {
        throw FormatException(
          '长度规则 ${check.rule.lengthField}（${check.rule.startField} → ${check.rule.endField}）：长度值 $actual 与固定字段总长度 $expected 不一致',
        );
      }
    }
    final offsetMap = <String, int>{};
    final sizeMap = <String, int>{};
    final lengthMap = <String, int>{};
    for (var i = 0; i < count; i++) {
      final entry = compiled[i];
      final name = entry.field.name;
      offsetMap[name] = offsets[i];
      sizeMap[name] = sizes[i];
      if (entry.lengthRule != null) {
        lengthMap[name] = lengthValues[i];
      }
    }
    return FrameLayout(offsetMap, sizeMap, lengthMap, offset);
  }
}

/// 字节流解码器只保留一条连接的未完成帧，UDP 应每个数据报新建实例。
class FrameDecoder {
  FrameDecoder(ProtocolDefinition protocol) : _protocol = protocol {
    _compilePlans();
  }

  ProtocolDefinition _protocol;
  ProtocolDefinition get protocol => _protocol;
  late _CompiledProtocolPlan _rootPlan;
  late List<_CompiledProtocolPlan> _messagePlans;

  Uint8List _buffer = Uint8List(0);
  int _head = 0;
  int _tail = 0;
  int _tailScanCursor = -1;
  int _tailScanEnd = 0;

  int get bufferedBytes => _tail - _head;

  void _compilePlans() {
    if (_protocol.isMessageCollection) {
      _messagePlans = List<_CompiledProtocolPlan>.unmodifiable([
        for (final message in _protocol.messageTypes)
          _CompiledProtocolPlan(message),
      ]);
    } else {
      _rootPlan = _CompiledProtocolPlan(_protocol);
      _messagePlans = const [];
    }
  }

  void reset() {
    _head = 0;
    _tail = 0;
    _tailScanCursor = -1;
    _tailScanEnd = 0;
  }

  void _appendRange(List<int> bytes, int start, int end) {
    final count = end - start;
    if (count <= 0) return;
    final remaining = _tail - _head;
    final needed = remaining + count;
    if (_buffer.length - _tail < count) {
      if (_buffer.length >= needed) {
        if (remaining > 0 && _head > 0) {
          _buffer.setRange(0, remaining, _buffer, _head);
        }
        _head = 0;
        _tail = remaining;
        _tailScanCursor = -1;
      } else {
        var nextCap = _buffer.isEmpty ? 256 : _buffer.length * 2;
        while (nextCap < needed) {
          nextCap *= 2;
        }
        final grown = Uint8List(nextCap);
        if (remaining > 0) {
          grown.setRange(0, remaining, _buffer, _head);
        }
        _buffer = grown;
        _head = 0;
        _tail = remaining;
        _tailScanCursor = -1;
      }
    }
    _buffer.setRange(_tail, _tail + count, bytes, start);
    _tail += count;
  }

  void _compactIfNeeded() {
    if (_head == 0) return;
    if (_head >= _tail) {
      _head = 0;
      _tail = 0;
      _tailScanCursor = -1;
      _tailScanEnd = 0;
    } else if (_head >= 4096 && _head * 2 >= _tail) {
      final remaining = _tail - _head;
      _buffer.setRange(0, remaining, _buffer, _head);
      _head = 0;
      _tail = remaining;
      _tailScanCursor = -1;
    }
  }

  /// 同步替换等价定义，半帧保持原样；已输出帧仍持有原来的不可变定义。
  void refreshMetadata(ProtocolDefinition next) {
    if (!protocol.hasSameRuntimeSemantics(next)) {
      throw StateError('接收规则变化不能作为编辑信息更新');
    }
    _protocol = next;
    _compilePlans();
    _tailScanCursor = -1;
  }

  DecodeBatch add(List<int> bytes, {bool endOfDatagram = false}) {
    final frames = <ParsedFrame>[];
    final errors = <String>[];
    var errorCount = 0;
    void report(String message) {
      errorCount++;
      if (errors.length < 32) errors.add(message);
    }

    // 分块摄入，避免单次输入或噪声导致无界缓存。
    for (var start = 0; start < bytes.length;) {
      final room = protocol.maxFrameLength - bufferedBytes;
      final end = (start + room).clamp(0, bytes.length);
      _appendRange(bytes, start, end);
      start = end;
      _drain(frames, report);
      if (bufferedBytes >= protocol.maxFrameLength) {
        report('接收缓存达到帧长上限，丢弃无法解析的数据');
        _head++;
        _tailScanCursor = -1;
        _compactIfNeeded();
      }
    }
    if (endOfDatagram && protocol.isMessageCollection && bufferedBytes > 0) {
      _drain(frames, report, finalInput: true);
    }
    if (endOfDatagram && bufferedBytes > 0) {
      report('数据报结束时存在不完整帧');
      reset();
    }
    return DecodeBatch(frames, errors, errorCount);
  }

  void _drain(
    List<ParsedFrame> frames,
    void Function(String) report, {
    bool finalInput = false,
  }) {
    var skipped = 0;
    var cursor = _head;
    final isCollection = _protocol.isMessageCollection;
    while (cursor < _tail) {
      final available = _tail - cursor;
      late _CompiledProtocolPlan plan;
      if (isCollection) {
        _CompiledProtocolPlan? singleMatch;
        List<String>? ambiguousNames;
        var pending = false;
        for (var i = 0; i < _messagePlans.length; i++) {
          final candidate = _messagePlans[i];
          final entries = candidate.recognitionEntries;
          var mismatch = false;
          var incomplete = false;
          for (var j = 0; j < entries.length; j++) {
            final entry = entries[j];
            if (entry.offset >= available) {
              incomplete = true;
            } else if (_buffer[cursor + entry.offset] != entry.value) {
              mismatch = true;
              break;
            }
          }
          if (!mismatch) {
            if (incomplete) {
              pending = true;
            } else if (singleMatch == null) {
              singleMatch = candidate;
            } else {
              ambiguousNames ??= [singleMatch.protocol.name];
              ambiguousNames.add(candidate.protocol.name);
            }
          }
        }
        if (pending) {
          if (!finalInput) break;
          report('数据报结束时存在不完整消息识别字段');
          cursor++;
          continue;
        }
        if (singleMatch == null || ambiguousNames != null) {
          if (ambiguousNames != null) {
            report('消息类型匹配存在歧义：${ambiguousNames.join(' / ')}');
          }
          cursor++;
          skipped++;
          continue;
        }
        plan = singleMatch;
      } else {
        plan = _rootPlan;
      }

      final protocol = plan.protocol;
      final header = plan.header;
      if (header.isNotEmpty) {
        if (available < header.length) {
          if (!finalInput) break;
          report('数据报结束时存在不完整帧头');
          cursor++;
          continue;
        }
        if (!_matches(_buffer, cursor, header)) {
          cursor++;
          skipped++;
          continue;
        }
      }

      var length = plan.fixedLength;
      FrameLayout? layout;
      if (plan.lengthCoverageMode) {
        try {
          layout = plan.resolveLayoutInBuffer(_buffer, cursor, _tail);
          if (layout == null) {
            if (!finalInput) break;
            report('消息类型 ${protocol.name}：数据报结束时长度字段不完整');
            cursor++;
            continue;
          }
          length = layout.frameLength;
        } on FormatException catch (error) {
          report(
            isCollection
                ? '消息类型 ${protocol.name}：${error.message}'
                : error.message,
          );
          cursor++;
          continue;
        }
      } else if (plan.usesTail) {
        final tailBytes = plan.tail!;
        final scanLimit = available < plan.maxFrameLength
            ? available
            : plan.maxFrameLength;
        final scanStart = _tailScanCursor == cursor &&
                _tailScanEnd > plan.minimumLength
            ? _tailScanEnd
            : plan.minimumLength;
        for (var end = scanStart; end <= scanLimit; end++) {
          if (_matches(_buffer, cursor + end - tailBytes.length, tailBytes)) {
            length = end;
            break;
          }
        }
        if (length == null) {
          if (available >= plan.maxFrameLength) {
            report('最大帧长内未找到帧尾');
            _tailScanCursor = -1;
            cursor++;
            continue;
          }
          if (!finalInput) {
            _tailScanCursor = cursor;
            _tailScanEnd = scanLimit + 1;
            break;
          }
          report('消息类型 ${protocol.name}：数据报结束时未找到帧尾');
          _tailScanCursor = -1;
          cursor++;
          continue;
        }
        _tailScanCursor = -1;
      } else if (length == null) {
        final field = plan.lengthField!;
        final offset = plan.lengthFieldOffset;
        if (available < offset + field.size) {
          if (!finalInput) break;
          report('消息类型 ${protocol.name}：数据报结束时长度字段不完整');
          cursor++;
          continue;
        }
        final lengthBytes = Uint8List.sublistView(
          _buffer,
          cursor + offset,
          cursor + offset + field.size,
        );
        length =
            (_read(lengthBytes, field, transform: false) as int) *
                plan.lengthMultiplier +
            plan.lengthAdjustment;
      }

      if (length < plan.minimumLength || length > plan.maxFrameLength) {
        report(
          isCollection
              ? '消息类型 ${protocol.name}：帧长超出允许范围：$length'
              : '帧长超出允许范围：$length',
        );
        cursor++;
        continue;
      }
      if (available < length) {
        if (!finalInput) break;
        report('消息类型 ${protocol.name}：数据报结束时存在不完整帧');
        cursor++;
        continue;
      }

      final frame = Uint8List(length)..setRange(0, length, _buffer, cursor);
      try {
        final values = <String, Object>{};
        final fields = protocol.fields;
        for (var i = 0; i < fields.length; i++) {
          final field = fields[i];
          final offset =
              layout?.offsets[field.name] ?? plan.offsetAt(i, length);
          final size = layout?.sizes[field.name] ?? field.size;
          if (field.fixed != null && !_matches(frame, offset, field.fixed!)) {
            throw FormatException('固定字节不匹配：${field.name}');
          }
          if (field.role == FieldRole.checksum) {
            final actual = _read(
              Uint8List.sublistView(frame, offset, offset + size),
              field,
              transform: false,
            );
            final expected = computeChecksum(
              protocol.checksum!,
              Uint8List.sublistView(frame, protocol.checksumStart, offset),
            );
            if (actual != expected) throw FormatException('校验失败：${field.name}');
          }
          if (field.role != FieldRole.skip) {
            values[field.name] = _read(
              Uint8List.sublistView(frame, offset, offset + size),
              field,
            );
          }
        }
        frames.add(
          ParsedFrame(frame, values, layout: layout, messageType: protocol),
        );
        cursor += length;
      } on FormatException catch (error) {
        report(
          isCollection
              ? '消息类型 ${protocol.name}：${error.message}'
              : error.message,
        );
        // 从下一个字节重新同步，避免错误帧长吞掉后续合法帧。
        cursor++;
      }
    }
    _head = cursor;
    _compactIfNeeded();
    if (skipped > 0) {
      report(
        isCollection
            ? '未知消息或非帧头数据：已跳过 $skipped 字节'
            : '已跳过 $skipped 个非帧头字节',
      );
    }
  }
}

bool _matches(List<int> bytes, int offset, List<int> fixed) {
  for (var i = 0; i < fixed.length; i++) {
    if (bytes[offset + i] != fixed[i]) return false;
  }
  return true;
}

Object _read(Uint8List bytes, ProtocolField field, {bool transform = true}) {
  if (field.type == FieldType.bytes) {
    return HexLookupTables.hexCompact(bytes);
  }
  final data = ByteData.sublistView(bytes);
  final endian = field.littleEndian ? Endian.little : Endian.big;
  // Dart 原生 int 为有符号 64 位；超出范围的无符号标识保留精确十进制字符串。
  if (field.type == FieldType.uint &&
      field.size == 8 &&
      data.getUint64(0, endian) < 0) {
    var exact = BigInt.zero;
    for (final byte in field.littleEndian ? bytes.reversed : bytes) {
      exact = (exact << 8) | BigInt.from(byte);
    }
    if (!transform || (field.scale == 1 && field.bias == 0)) {
      return exact.toString();
    }
    final transformed = exact.toDouble() * field.scale + field.bias;
    if (!transformed.isFinite) throw FormatException('数值不是有限值：${field.name}');
    return transformed;
  }
  final num value = switch (field.type) {
    FieldType.float =>
      field.size == 4 ? data.getFloat32(0, endian) : data.getFloat64(0, endian),
    FieldType.uint => switch (field.size) {
      1 => data.getUint8(0),
      2 => data.getUint16(0, endian),
      4 => data.getUint32(0, endian),
      _ => data.getUint64(0, endian),
    },
    FieldType.sint => switch (field.size) {
      1 => data.getInt8(0),
      2 => data.getInt16(0, endian),
      4 => data.getInt32(0, endian),
      _ => data.getInt64(0, endian),
    },
    FieldType.bytes => throw StateError('不可达的字段类型'),
  };
  final result = transform && (field.scale != 1 || field.bias != 0)
      ? value * field.scale + field.bias
      : value;
  if (!result.isFinite) throw FormatException('数值不是有限值：${field.name}');
  return result;
}

int computeChecksum(ChecksumKind kind, List<int> bytes) => switch (kind) {
  ChecksumKind.sum8 => CrcCalculator.sum8(bytes),
  ChecksumKind.xor8 => CrcCalculator.xor8(bytes),
  ChecksumKind.crc16Modbus => CrcCalculator.crc16Modbus(bytes),
};

List<int> _parseHexBytes(String text) {
  final compact = text
      .replaceAll(RegExp(r'0[xX]'), '')
      .replaceAll(RegExp(r'\s+'), '');
  if (compact.length.isOdd || !RegExp(r'^[0-9a-fA-F]*$').hasMatch(compact)) {
    throw const FormatException('请输入完整的十六进制字节');
  }
  return [
    for (var i = 0; i < compact.length; i += 2)
      int.parse(compact.substring(i, i + 2), radix: 16),
  ];
}

DecodeBatch previewHex(ProtocolDefinition protocol, String hex) {
  final compact = hex.replaceAll(RegExp(r'\s+'), '');
  if (compact.length.isOdd || !RegExp(r'^[0-9a-fA-F]*$').hasMatch(compact)) {
    throw const FormatException('请输入完整的十六进制字节');
  }
  return FrameDecoder(protocol).add([
    for (var i = 0; i < compact.length; i += 2)
      int.parse(compact.substring(i, i + 2), radix: 16),
  ], endOfDatagram: true);
}
