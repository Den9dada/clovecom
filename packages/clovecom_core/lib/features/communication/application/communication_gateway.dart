part of 'communication_runtime.dart';

class _EphemeralCommLinkLease implements CommLinkLease {
  _EphemeralCommLinkLease({
    required this.connectionId,
    required this.holder,
    required CommunicationTransport transport,
    required void Function() onRelease,
  }) : _transport = transport,
       _onRelease = onRelease {
    _sub = _transport.incoming.listen(
      (input) {
        if (!_inbound.isClosed) {
          _inbound.add(
            RawPacket(
              connectionId: connectionId,
              bytes: input.bytes,
              receivedAt: DateTime.now(),
              peer: input.peer,
            ),
          );
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_inbound.isClosed) _inbound.addError(error, stackTrace);
      },
      onDone: () {
        if (!_inbound.isClosed) unawaited(_inbound.close());
      },
    );
  }

  @override
  final String connectionId;

  @override
  final String holder;

  final CommunicationTransport _transport;
  final void Function() _onRelease;
  final _inbound = StreamController<RawPacket>.broadcast();
  late final StreamSubscription<TransportInput> _sub;
  bool _released = false;
  Future<void>? _releasing;

  @override
  Stream<RawPacket> get inbound => _inbound.stream;

  @override
  bool get released => _released;

  @override
  Future<void> send(Uint8List data, {int? timeoutMs}) async {
    if (_released) throw StateError('通信租约已释放');
    final result = await _transport.write(data, timeoutMs ?? 5000);
    if (!result.succeeded) {
      throw StateError(result.reason ?? '写入通信链路失败');
    }
  }

  @override
  Future<void> release() => _releasing ??= _doRelease();

  Future<void> _doRelease() async {
    _released = true;
    try {
      await _sub.cancel();
    } finally {
      try {
        await _transport.close();
      } finally {
        if (!_inbound.isClosed) await _inbound.close();
        _onRelease();
      }
    }
  }
}

extension _CommunicationGatewayImpl on CommunicationRuntime {
  TransportKind _kindOfDefinition(ConnectionDefinition definition) {
    if (definition.isSerial) return TransportKind.serial;
    return switch (definition.protocol) {
      InterfaceProtocol.udp => TransportKind.udp,
      _ => TransportKind.tcp,
    };
  }
}
