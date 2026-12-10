import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/application/session_send_codec.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:clovecom/features/communication/application/windows_text_encoding.dart';
import 'package:clovecom/features/communication/application/communication_session_framing.dart';
import 'package:clovecom/features/communication/application/communication_session_rows.dart';
import 'package:flutter_test/flutter_test.dart';

SessionRecord _rxRecord(
  List<int> bytes, {
  required int seq,
  required int ms,
  bool sent = false,
}) {
  final pkt = RawPacket.fromInput(
    TransportInput.takeOwned(Uint8List.fromList(bytes)),
    connectionId: 'c1',
    receivedAt: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    epoch: 1,
    sequence: seq,
  );
  return SessionRecord(pkt, sent: sent, sequence: seq);
}

void main() {
  group('Win32 多编码懒解码', () {
    test('GBK 与 GB18030 正确解码中文，ASCII 替换不可打印字节', () {
      // "你好" 的 GBK/GB18030 编码为 C4 E3 BA C3
      final gbkBytes = [0xC4, 0xE3, 0xBA, 0xC3];
      expect(
        decodeSessionBytes(gbkBytes, encoding: SessionTextEncoding.gbk),
        '你好',
      );
      expect(
        decodeSessionBytes(gbkBytes, encoding: SessionTextEncoding.gb18030),
        '你好',
      );
      expect(
        decodeSessionBytes([
          0x41,
          0x00,
          0xFF,
          0x42,
        ], encoding: SessionTextEncoding.ascii),
        'A..B',
      );
    });
  });

  group('视图投影层非破坏性分包', () {
    test('超时断帧合并间隔内的相邻 RX，跨越阈值或遇 TX 则切分', () {
      final records = [
        _rxRecord(utf8.encode('hel'), seq: 1, ms: 1000),
        _rxRecord(utf8.encode('lo'), seq: 2, ms: 1010), // +10ms <= 20ms -> 合并
        _rxRecord(utf8.encode('world'), seq: 3, ms: 1050), // +40ms > 20ms -> 新帧
        _rxRecord(utf8.encode('TX'), seq: 4, ms: 1055, sent: true), // TX 独立
      ];

      final framed = projectSessionRecords(
        records,
        mode: SessionFramingMode.timeout,
        frameGapMs: 20,
      );

      expect(framed.length, 3);
      expect(utf8.decode(framed[0].packet!.bytes), 'hello');
      expect(utf8.decode(framed[1].packet!.bytes), 'world');
      expect(framed[2].sent, isTrue);
      // 底层原始记录保持不变
      expect(records.length, 4);
    });

    test('按换行断行聚合跨包行并拆分同包多行', () {
      final records = [
        _rxRecord(utf8.encode('line1-a'), seq: 1, ms: 1000),
        _rxRecord(utf8.encode('-b\nline2\npart'), seq: 2, ms: 1005),
        _rxRecord(utf8.encode('3'), seq: 3, ms: 1010),
      ];

      final framed = projectSessionRecords(
        records,
        mode: SessionFramingMode.newline,
      );

      expect(framed.length, 3);
      expect(utf8.decode(framed[0].packet!.bytes), 'line1-a-b\n');
      expect(utf8.decode(framed[1].packet!.bytes), 'line2\n');
      expect(utf8.decode(framed[2].packet!.bytes), 'part3');
    });
  });

  group('发送编码、HEX 归一化与自动附加校验', () {
    test('normalizeHexInput 兼容 0x 前缀、逗号、连字符并对不足两位的字节自动补零', () {
      expect(normalizeHexInput('0x01, 0x03-00 0a'), '01 03 00 0A');
      expect(normalizeHexInput('aabbcc'), 'AA BB CC');
      expect(normalizeHexInput('12 9'), '12 09');
      expect(normalizeHexInput('1 2 a'), '01 02 0A');
      expect(normalizeHexInput('0x1, 0x9'), '01 09');
      expect(normalizeHexInput('aabb9'), 'AA BB 09');
      expect(normalizeHexInput('9'), '09');
    });

    test('tryParseHexBytes 与 buildSendWireBytes 对不足两位的 HEX 自动补零并拦截非法字符', () {
      expect(tryParseHexBytes('12 9'), [0x12, 0x09]);
      expect(tryParseHexBytes('1 2 a'), [0x01, 0x02, 0x0A]);
      expect(tryParseHexBytes('aabb9'), [0xAA, 0xBB, 0x09]);
      expect(tryParseHexBytes('9'), [0x09]);
      expect(tryParseHexBytes('12 9g'), isNull);

      final wire = buildSendWireBytes(
        draft: '12 9',
        hex: true,
        appendCR: false,
        appendLF: false,
      );
      expect(wire, Uint8List.fromList([0x12, 0x09]));

      expect(
        () => buildSendWireBytes(
          draft: '12 9g',
          hex: true,
          appendCR: false,
          appendLF: false,
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('CRC-16/Modbus 自动附加（低字节在前）校验向量准确', () {
      // 标准 Modbus 读保持寄存器请求：01 03 00 00 00 0A -> CRC-16/Modbus = 0xCDC5 -> 小端 C5 CD
      final wire = buildSendWireBytes(
        draft: '01 03 00 00 00 0A',
        hex: true,
        appendCR: false,
        appendLF: false,
        checksum: SessionSendChecksum.crc16Modbus,
      );
      expect(
        wire,
        Uint8List.fromList([0x01, 0x03, 0x00, 0x00, 0x00, 0x0A, 0xC5, 0xCD]),
      );
    });

    test('Checksum8 与 XOR8 自动附加准确', () {
      final sumWire = buildSendWireBytes(
        draft: '01 02 03',
        hex: true,
        appendCR: false,
        appendLF: false,
        checksum: SessionSendChecksum.checksum8,
      );
      expect(sumWire.last, 0x06);

      final xorWire = buildSendWireBytes(
        draft: '0F F0',
        hex: true,
        appendCR: false,
        appendLF: false,
        checksum: SessionSendChecksum.xor8,
      );
      expect(xorWire.last, 0xFF);
    });
  });

  group('SessionDisplay M2 调试配置持久化', () {
    test('序列化与恢复编码、分包、发送区折叠与校验', () {
      final src = SessionDisplay(DisplayConfig())
        ..encoding = SessionTextEncoding.gbk
        ..framing = SessionFramingMode.timeout
        ..frameGapMs = 35
        ..sendBarCollapsed = true
        ..sendBarHeight = 140
        ..sendChecksum = SessionSendChecksum.crc16Modbus;

      final restored = SessionDisplay(DisplayConfig())
        ..restore(Map<String, dynamic>.from(src.toJson()));

      expect(restored.encoding, SessionTextEncoding.gbk);
      expect(restored.framing, SessionFramingMode.timeout);
      expect(restored.frameGapMs, 35);
      expect(restored.sendBarCollapsed, isTrue);
      expect(restored.sendBarHeight, 140);
      expect(restored.sendChecksum, SessionSendChecksum.crc16Modbus);
      expect(restored.toJson(), isNot(contains('quickCommands')));
    });
  });

  group('M3 16B/行 Hex+ASCII 并排对照视图', () {
    test('按 16 字节固定拆行并严格对齐偏移、HEX 与 ASCII 列', () {
      // 18 字节：前 16 字节为 '0'..'?'，后 2 字节为 0x00, 0x41 ('A')
      final payload = [for (var i = 0; i < 16; i++) 0x30 + i, 0x00, 0x41];
      final rows = SessionDisplayRows()
        ..replace(
          [_rxRecord(payload, seq: 1, ms: 1000)],
          hideReceive: false,
          hexAscii: true,
        );

      expect(rows.length, 2);
      final line0 = rows.textFor(rows[0], hex: false, hexAscii: true);
      final line1 = rows.textFor(rows[1], hex: false, hexAscii: true);

      expect(
        line0.startsWith(
          '0000  30 31 32 33 34 35 36 37  38 39 3A 3B 3C 3D 3E 3F',
        ),
        isTrue,
      );
      expect(line0.endsWith('|0123456789:;<=>?|'), isTrue);
      expect(line1.startsWith('0010  00 41'), isTrue);
      expect(line1.endsWith('|.A              |'), isTrue);
      // 两行长度严格相等，保证等高对齐
      expect(line0.length, line1.length);
    });

    test('SessionDisplay.hexAscii 正常持久化与恢复', () {
      final src = SessionDisplay(DisplayConfig())..hexAscii = true;
      final restored = SessionDisplay(DisplayConfig())
        ..restore(Map<String, dynamic>.from(src.toJson()));
      expect(restored.hexAscii, isTrue);
    });
  });
}
