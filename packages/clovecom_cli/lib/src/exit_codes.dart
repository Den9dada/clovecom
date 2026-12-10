import 'package:io/io.dart' show ExitCode;

/// CloveCOM CLI 统一 POSIX 退出码约定。
abstract final class CliExitCodes {
  static final int success = ExitCode.success.code; // 0
  static final int usage = ExitCode.usage.code; // 64
  static final int dataErr = ExitCode.data.code; // 65
  static final int software = ExitCode.software.code; // 70
  static final int ioErr = ExitCode.ioError.code; // 74
  static final int config = ExitCode.config.code; // 78
  static const int sigint = 130;
}

/// 携带语义退出码与机器可读错误码的 CLI 异常。
class CliException implements Exception {
  const CliException(
    this.message, {
    required this.exitCode,
    this.code = 'cli_error',
    this.details,
  });

  final String message;
  final int exitCode;
  final String code;
  final Object? details;

  @override
  String toString() => message;
}
