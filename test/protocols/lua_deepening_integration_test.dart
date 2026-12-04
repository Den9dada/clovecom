import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/serial/serial_byte_transport.dart';
import 'package:clovecom/features/communication/application/serial/serial_native_driver.dart';
import 'package:clovecom/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/protocol_editor/application/ymodem_lua_source.dart';
import 'package:clovecom/features/protocol_editor/application/ymodem_receive_lua_source.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/shared/transport/connections.dart';
import 'package:clovecom/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

String _script(
  String body, {
  List<String> capabilities = const ['link.raw'],
  InteractionPurpose purpose = InteractionPurpose.control,
}) {
  final caps = capabilities.map((c) => '"$c"').join(', ');
  return '''--[[protocol-config
{
  "display_name": "集成测试脚本",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "${purpose.name}",
  "required_capabilities": [$caps]
}
]]
return {
  run = function(ctx)
$body
  end
}
''';
}

RawPacket _packet(Uint8List bytes, int seq) => RawPacket(
  connectionId: 'loop',
  epoch: 1,
  sequence: seq,
  receivedAt: DateTime.now(),
  bytes: bytes,
  datagram: false,
);

void main() {
  tearDownAll(() async {
    await LuaRuntime.disposeValidators();
  });

  test('原生 C 查表校验、Bytes 编解码与零 IPC 本地单调时钟', () async {
    final run = LuaRuntime().start(
      InteractionProtocol(
        id: 'native-primitives',
        name: '原生能力',
        source: _script('''
    local payload = bytes.from_utf8("123456789")
    assert(payload:to_hex() == "313233343536373839")
    assert(bytes.from_hex("31 32 33 34 35 36 37 38 39"):equals(payload))
    assert(payload:to_base64() == "MTIzNDU2Nzg5")
    assert(bytes.from_base64("MTIzNDU2Nzg5"):equals(payload))
    assert(payload:slice(2, 3):to_utf8() == "345")
    assert(bytes.concat({payload:slice(0, 4), payload:slice(4, 5)}):equals(payload))
    assert(checksum.compute("crc16_modbus", payload) == 0x4B37)
    assert(checksum.verify("crc16_modbus", payload, 0x4B37))
    assert(checksum.compute("crc16_xmodem", payload) == 0x31C3)
    assert(checksum.verify("crc16_xmodem", payload, 0x31C3))
    assert(checksum.compute("crc32", payload) == 0xCBF43926)
    assert(checksum.verify("crc32", payload, 0xCBF43926))
    assert(checksum.compute("sum8", payload) == 0xDD)
    assert(checksum.compute("xor8", payload) == 0x31)

    local t0 = ctx.time:now().milliseconds
    local d = ctx.time:after(5000)
    for i = 1, 2000 do
      local _ = ctx.time:now().milliseconds
    end
    local elapsed = ctx.time:now().milliseconds - t0
    assert(ctx.time:remaining_ms(d) <= 5000)
    return {status = "success", elapsed_ms = elapsed}
'''),
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 'c1',
          kind: TransportKind.serial,
          serialPort: 'COM1',
        ),
        inbound: StreamController<RawPacket>().stream,
        send: (_) async {},
      ),
    );
    await run.released;
    expect(run.resultData, isNotNull);
    expect(run.resultData!['status'], 'success');
    // 2000 次本地时钟调用应在几十毫秒内完成（旧版跨进程 IPC 需数秒）。
    expect(run.resultData!['elapsed_ms'], lessThan(500));
  });

  test('双真实子进程闭环：内置标准 YMODEM 发送与接收 128 KiB 字节一致', () async {
    final tempDir = await Directory.systemTemp.createTemp('clovecom_ymodem_');
    addTearDown(() => tempDir.delete(recursive: true));

    final payload = Uint8List.fromList(
      List<int>.generate(128 * 1024 + 37, (i) => (i * 31 + 7) & 0xFF),
    );
    final senderIn = StreamController<RawPacket>();
    final receiverIn = StreamController<RawPacket>();
    addTearDown(() async {
      await senderIn.close();
      await receiverIn.close();
    });
    var seqA = 0, seqB = 0;

    final runtime = LuaRuntime();
    final sender = runtime.start(
      InteractionProtocol(
        id: 'ymodem-send',
        name: ymodemSendProtocolName,
        source: ymodemLuaSource,
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 'tx',
          kind: TransportKind.serial,
          serialPort: 'COM1',
        ),
        inbound: senderIn.stream,
        inputFile: payload,
        inputFileOwned: true,
        inputFileName: 'firmware.bin',
        send: (bytes) async {
          if (!receiverIn.isClosed) {
            receiverIn.add(_packet(Uint8List.fromList(bytes), ++seqB));
          }
        },
      ),
    );
    final receiver = runtime.start(
      InteractionProtocol(
        id: 'ymodem-recv',
        name: ymodemReceiveProtocolName,
        source: ymodemReceiveLuaSource,
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 'rx',
          kind: TransportKind.serial,
          serialPort: 'COM2',
        ),
        inbound: receiverIn.stream,
        outputDirectory: tempDir,
        send: (bytes) async {
          if (!senderIn.isClosed) {
            senderIn.add(_packet(Uint8List.fromList(bytes), ++seqA));
          }
        },
      ),
    );

    await Future.wait([sender.released, receiver.released]);
    expect(sender.resultData?['status'], 'success');
    expect(receiver.resultData?['status'], 'success');
    expect(receiver.resultData?['bytes_received'], payload.length);
    final savedPath = receiver.resultData!['saved_path'] as String;
    final savedBytes = await File(savedPath).readAsBytes();
    expect(savedBytes, equals(payload));
  });

  test('channel length_prefix + crc16_xmodem + exchange 重试与乱序暂存', () async {
    final inbound = StreamController<RawPacket>();
    addTearDown(inbound.close);
    var sendCount = 0;
    var seq = 0;

    final run = LuaRuntime().start(
      InteractionProtocol(
        id: 'channel-exchange',
        name: '成帧通道重试',
        source: _script('''
    local ch = ctx.link:channel({
      framer = {kind = "length_prefix", width = 2, endian = "be"},
      checksum = {profile = "crc16_xmodem", wire_endian = "be"},
    })
    local reply = ch:exchange(bytes.from_hex("01 02"), {
      deadline = ctx.time:after(5000),
      attempt_timeout_ms = 200,
      retry = {max_attempts = 3, safety = "idempotent", backoff_ms = 20},
      match = function(frame) return frame.data:u8(0) == 0x81 end,
    })
    local unsolicited = ch:next({deadline = ctx.time:after(1000)})
    return {
      status = "success",
      reply = reply.data:to_hex(),
      unsolicited = unsolicited.data:to_hex(),
    }
''', capabilities: const ['link.channel']),
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 'ch',
          kind: TransportKind.serial,
          serialPort: 'COM1',
        ),
        inbound: inbound.stream,
        send: (wire) async {
          sendCount++;
          if (sendCount == 2) {
            // 先回一帧不匹配的事件帧，再回匹配帧（拆成两段测试流式重组）。
            Uint8List frame(List<int> body) {
              var crc = 0;
              for (final b in body) {
                crc ^= (b << 8);
                for (var i = 0; i < 8; i++) {
                  crc = ((crc << 1) ^ ((crc & 0x8000) != 0 ? 0x1021 : 0)) & 0xFFFF;
                }
              }
              final total = body.length + 2;
              return Uint8List.fromList([
                (total >> 8) & 0xFF,
                total & 0xFF,
                ...body,
                (crc >> 8) & 0xFF,
                crc & 0xFF,
              ]);
            }

            final evt = frame([0x99, 0xAA]);
            final ack = frame([0x81, 0x55]);
            final combined = Uint8List.fromList([...evt, ...ack]);
            inbound.add(_packet(combined.sublist(0, 5), ++seq));
            inbound.add(_packet(combined.sublist(5), ++seq));
          }
        },
      ),
    );

    await run.released;
    expect(sendCount, 2);
    expect(run.resultData?['status'], 'success');
    expect(run.resultData?['reply'], '8155');
    expect(run.resultData?['unsolicited'], '99AA');
  });

  test('高速操作后输出日志不触发误杀，且 sendWithTimeout 透传脚本 deadline', () async {
    final recordedTimeouts = <int>[];
    final run = LuaRuntime().start(
      InteractionProtocol(
        id: 'rate-and-deadline',
        name: '速率与超时透传',
        source: _script('''
    ctx.link:reader()
    local payload = bytes.from_hex("01 02 03 04")
    for i = 1, 600 do
      ctx.link:send(payload, {deadline = ctx.time:after(8500)})
    end
    ctx:log("warning", "高频传输后的单条日志不应误杀")
    return {status = "success"}
'''),
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 'fast',
          kind: TransportKind.serial,
          serialPort: 'COM1',
        ),
        inbound: StreamController<RawPacket>().stream,
        send: (_) async {},
        sendWithTimeout: (_, timeoutMs) async {
          recordedTimeouts.add(timeoutMs);
        },
      ),
    );
    await run.released;
    expect(run.resultData?['status'], 'success');
    expect(recordedTimeouts.length, 600);
    // 透传的剩余超时应接近 8500ms（大于旧硬编码 5000ms）。
    expect(recordedTimeouts.first, greaterThan(7000));
  });

  test('常驻语法校验服务连续校验 20 次准确返回结果', () async {
    final runtime = LuaRuntime();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      final ok = await runtime.validate(
        InteractionProtocol(
          id: 'v-ok-$i',
          name: '有效脚本',
          source: _script('return {status = "success"}'),
        ),
      );
      expect(ok, isEmpty);
      final bad = await runtime.validate(
        InteractionProtocol(
          id: 'v-bad-$i',
          name: '语法错误',
          source: _script('return {status = '),
        ),
      );
      expect(bad, isNotEmpty);
      expect(bad.first.line, isNotNull);
    }
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });

  test('串口运行时控制线（RTS/DTR）经 Win32SerialTransport 接线且结束后自动恢复基线', () async {
    final transport = await Win32SerialTransport.open(
      SerialPortConfig(
        portName: 'COM99',
        baudRate: 115200,
        dataBits: 8,
        stopBits: 1,
        parity: 'None',
        flowControl: 'None',
      ),
      driverFactory: _FakeModemSerialDriver.new,
    );
    addTearDown(transport.close);

    final run = LuaRuntime().start(
      InteractionProtocol(
        id: 'serial-lines',
        name: '串口控制线',
        source: _script('''
    ctx:require_capability("data_source.runtime.serial.lines")
    local before = ctx.data_source:get_runtime()
    assert(before.values.serial.cts == true)
    assert(before.values.serial.rts == false)
    assert(before.values.serial.dtr == false)
    local applied = ctx.data_source:set_runtime({serial = {rts = true, dtr = true}})
    assert(applied.applied.serial.rts == true)
    assert(applied.applied.serial.dtr == true)
    local after = ctx.data_source:get_runtime()
    assert(after.values.serial.rts == true)
    assert(after.values.serial.dtr == true)
    return {status = "success"}
''', capabilities: const ['data_source.runtime.serial.lines']),
      ),
      LuaRunContext(
        config: ConnectionConfig(
          id: 's1',
          kind: TransportKind.serial,
          serialPort: 'COM99',
        ),
        inbound: StreamController<RawPacket>().stream,
        send: (_) async {},
        runtimeSchema: transport.runtimeSchema,
        readRuntime: transport.readRuntime,
        writeRuntime: transport.writeRuntime,
      ),
    );
    await run.released;
    expect(run.resultData?['status'], 'success');

    // 任务结束后宿主应自动将 RTS/DTR 恢复为运行前基线（false/false）。
    final restored = await transport.readRuntime();
    final serial = restored['serial'] as Map;
    expect(serial['rts'], isFalse);
    expect(serial['dtr'], isFalse);
  });
}

class _FakeModemSerialDriver
    implements SerialNativeDriver, SerialModemLineDriver {
  bool _rts = false;
  bool _dtr = false;

  @override
  void open(SerialPortConfig config) {}

  @override
  int get availableBytes => 0;

  @override
  void startWrite(Uint8List bytes) {}

  @override
  SerialNativeCompletion pollWrite() => const SerialNativeCompletion.completed(0);

  @override
  void startRead(int maxBytes) {}

  @override
  SerialNativeCompletion pollRead() => const SerialNativeCompletion.pending();

  @override
  Uint8List takeReadBytes(int count) => Uint8List(0);

  @override
  void cancelWrite() {}

  @override
  void cancelRead() {}

  @override
  void purge() {}

  @override
  void close() {}

  @override
  Map<String, bool> readModemLines() => {
    'cts': true,
    'dsr': false,
    'ri': false,
    'cd': false,
    'rts': _rts,
    'dtr': _dtr,
  };

  @override
  Map<String, bool> writeModemLines({bool? rts, bool? dtr}) {
    final applied = <String, bool>{};
    if (rts != null) {
      _rts = rts;
      applied['rts'] = rts;
    }
    if (dtr != null) {
      _dtr = dtr;
      applied['dtr'] = dtr;
    }
    return applied;
  }
}
