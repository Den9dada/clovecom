import 'dart:convert';
import 'dart:io';

/// CLI 输出抽象：严格分离数据输出（stdout）与诊断/错误输出（stderr）。
class CliOutput {
  CliOutput({
    StringSink? out,
    StringSink? err,
    this.jsonMode = false,
    this.quiet = false,
    this.verbose = false,
  }) : out = out ?? stdout,
       err = err ?? stderr;

  final StringSink out;
  final StringSink err;
  final bool jsonMode;
  final bool quiet;
  final bool verbose;

  bool get useAnsi {
    if (jsonMode) return false;
    if (Platform.environment.containsKey('NO_COLOR')) return false;
    if (identical(out, stdout)) {
      return stdout.hasTerminal && stdout.supportsAnsiEscapes;
    }
    return false;
  }

  /// 输出一行普通业务文本到 stdout。
  void writeln(String line) => out.writeln(line);

  /// 输出单个合法 JSON 对象到 stdout（用于一次性命令的 `--json` 模式）。
  void writeJson(Object? payload) {
    out.writeln(const JsonEncoder.withIndent('  ').convert(payload));
  }

  /// 输出一条 NDJSON 事件到 stdout（用于流式命令的 `--json` 模式）。
  void writeNdjson(String event, Map<String, Object?> data) {
    out.writeln(
      jsonEncode({
        'event': event,
        'timestamp': DateTime.now().toIso8601String(),
        ...data,
      }),
    );
  }

  /// 输出非必要运行日志到 stderr（`--quiet` 时抑制）。
  void log(String message) {
    if (!quiet) err.writeln(message);
  }

  /// 输出调试日志到 stderr（仅 `--verbose` 开启）。
  void debug(String message) {
    if (verbose) err.writeln('[debug] $message');
  }

  /// 输出错误信息到 stderr；在 `--json` 模式下同时按需输出结构化错误对象。
  void error(String message, {String? code, Object? details}) {
    if (jsonMode) {
      out.writeln(
        jsonEncode({
          'ok': false,
          'error': {
            'code': code ?? 'error',
            'message': message,
            if (details != null) 'details': details,
          },
        }),
      );
    }
    err.writeln('错误：$message');
  }
}
