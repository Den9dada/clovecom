part of 'session_history.dart';

/// 应用级共享历史读盘 Isolate 池（带闲置自动回收），替换原每会话独占常驻 Isolate。
///
/// - 小页读取（≤ 64 KiB）通过单一共享后台 Isolate 串行执行，避免 N 个打开标签 = N 个常驻 Dart Isolate 堆；
/// - 所有底层 Isolate / Timer 资源绑定在 `Zone.root` 中管理，避免跨异步 Zone 悬挂；
/// - 全部会话关闭（引用计数归零）或闲置超过 [idleTimeout]（30 秒）自动销毁后台 Isolate 释放内存；
/// - 大页读取（> 64 KiB）由一次性 `Isolate.run` 处理，完成后立即移交结果并释放。
class _SharedHistoryReaderPool {
  static const int _maxSharedBytes = 64 * 1024;
  static const Duration idleTimeout = Duration(seconds: 30);

  static final _SharedHistoryReaderPool instance = _SharedHistoryReaderPool._();

  _SharedHistoryReaderPool._();

  ReceivePort? _replies;
  StreamIterator<Object?>? _messages;
  Isolate? _worker;
  SendPort? _commands;
  Timer? _idleTimer;
  int _activeReaders = 0;
  bool _pumping = false;
  final Queue<({List<_PageRead> reads, Completer<List<SessionRecord>> done})>
  _queue = Queue();

  void attachReader() {
    _activeReaders++;
  }

  void detachReader() {
    if (_activeReaders > 0) _activeReaders--;
    if (_activeReaders == 0 && !_pumping && _queue.isEmpty) {
      _stopWorker();
    }
  }

  static Future<List<SessionRecord>> _readInOneShotIsolate(
    List<_PageRead> reads,
  ) => Isolate.run(() => _readPageFromFiles(reads));

  Future<List<SessionRecord>> read(List<_PageRead> reads) {
    final totalBytes = reads.fold<int>(0, (sum, read) => sum + read.length);
    if (totalBytes > _maxSharedBytes) {
      return _readInOneShotIsolate(reads);
    }

    final completer = Completer<List<SessionRecord>>();
    _queue.addLast((reads: reads, done: completer));
    if (!_pumping) {
      Zone.root.run(_pumpQueue);
    }
    return completer.future;
  }

  Future<void> _pumpQueue() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_queue.isNotEmpty) {
        final item = _queue.removeFirst();
        try {
          final result = await _readInSharedWorker(item.reads);
          if (!item.done.isCompleted) item.done.complete(result);
        } catch (error, stack) {
          if (!item.done.isCompleted) item.done.completeError(error, stack);
        }
      }
    } finally {
      _pumping = false;
      if (_queue.isNotEmpty) {
        Zone.root.run(_pumpQueue);
      } else if (_activeReaders <= 0) {
        _stopWorker();
      } else {
        _scheduleIdleShutdown();
      }
    }
  }

  Future<List<SessionRecord>> _readInSharedWorker(List<_PageRead> reads) async {
    _idleTimer?.cancel();
    _idleTimer = null;
    Object? response;
    try {
      if (_commands == null) {
        final replies = _replies = ReceivePort();
        final messages = _messages = StreamIterator<Object?>(replies);
        _worker = await Isolate.spawn(
          _runHistoryReader,
          replies.sendPort,
          onExit: replies.sendPort,
          debugName: '共享会话历史读取池',
        );
        if (await messages.moveNext() && messages.current is SendPort) {
          _commands = messages.current as SendPort;
        }
      }
      if (_commands case final commands?) {
        commands.send(reads);
        if (await _messages!.moveNext()) response = _messages!.current;
      }
    } catch (_) {
      _stopWorker();
      rethrow;
    }
    if (response == null) {
      _stopWorker();
      return _readInOneShotIsolate(reads);
    }
    if (response case (final Object error, final String stack)) {
      Error.throwWithStackTrace(error, StackTrace.fromString(stack));
    }
    if (response is List<SessionRecord>) return response;
    return _readInOneShotIsolate(reads);
  }

  void _scheduleIdleShutdown() {
    _idleTimer?.cancel();
    if (_activeReaders <= 0) {
      _stopWorker();
      return;
    }
    _idleTimer = Zone.root.createTimer(idleTimeout, () {
      if (!_pumping && _queue.isEmpty) {
        _stopWorker();
      }
    });
  }

  void _stopWorker() {
    _idleTimer?.cancel();
    _idleTimer = null;
    _commands = null;
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    if (_messages case final messages?) unawaited(messages.cancel());
    _replies?.close();
    _replies = null;
    _messages = null;
  }
}

/// 保持既有会话内调用点签名不变，内部透明委托至共享读盘池。
class _HistoryPageReader {
  _HistoryPageReader() {
    _SharedHistoryReaderPool.instance.attachReader();
  }

  bool _closed = false;

  Future<List<SessionRecord>> read(List<_PageRead> reads) {
    if (_closed) {
      return _SharedHistoryReaderPool._readInOneShotIsolate(reads);
    }
    return _SharedHistoryReaderPool.instance.read(reads);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _SharedHistoryReaderPool.instance.detachReader();
  }
}

void _runHistoryReader(SendPort replies) {
  final commands = ReceivePort();
  replies.send(commands.sendPort);
  commands.listen((request) {
    try {
      replies.send(_readPageFromFiles(request as List<_PageRead>));
    } catch (error, stack) {
      replies.send((error, stack.toString()));
    }
  });
}
