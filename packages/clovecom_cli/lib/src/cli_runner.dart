import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:stack_trace/stack_trace.dart';

import 'cli_context.dart';
import 'commands/bin_command.dart';
import 'commands/comm_command.dart';
import 'commands/lua_command.dart';
import 'commands/protocol_command.dart';
import 'daemon/daemon_server.dart';
import 'exit_codes.dart';
import 'output.dart';
import 'signal_guard.dart';

const String clovecomCliVersion = '1.0.0+8';

/// CloveCOM 无头 CLI 顶层命令路由。
class ClovecomCommandRunner extends CommandRunner<int> {
  ClovecomCommandRunner({
    StringSink? out,
    StringSink? err,
    String? luaExecutableOverride,
    String? luaSdkOverride,
    bool installSignalHandlers = true,
  }) : _out = out,
       _err = err,
       _luaExecutableOverride = luaExecutableOverride,
       _luaSdkOverride = luaSdkOverride,
       _installSignalHandlers = installSignalHandlers,
       super(
         'clovecom',
         'CloveCOM 无头命令行工具：接口扫描、通信收发、协议编解码/执行、通用脚本与二进制处理。',
       ) {
    argParser
      ..addOption(
        'data-dir',
        help: '覆盖应用数据目录（默认读取 CLOVECOM_DATA_DIR，否则 %APPDATA%\\com.example\\clovecom）。',
      )
      ..addFlag(
        'attach',
        negatable: false,
        help: '附着到运行中的 CloveCOM GUI 实例，复用已打开的通信连接并实时同步收发与传输状态。',
      )
      ..addFlag('json', negatable: false, help: '以结构化 JSON / NDJSON 格式输出到 stdout。')
      ..addFlag('quiet', abbr: 'q', negatable: false, help: '静默非必要 stderr 日志。')
      ..addFlag('verbose', abbr: 'v', negatable: false, help: '输出调试日志与精简错误堆栈到 stderr。')
      ..addFlag('version', negatable: false, help: '显示 CloveCOM CLI 版本号。');

    addCommand(CommCommand(_requireContext));
    addCommand(ProtocolCommand(_requireContext));
    addCommand(LuaCommand(_requireContext));
    addCommand(BinCommand(_requireContext));
    addCommand(_DaemonCommand(_requireContext));
  }

  final StringSink? _out;
  final StringSink? _err;
  final String? _luaExecutableOverride;
  final String? _luaSdkOverride;
  final bool _installSignalHandlers;

  CliContext? _context;
  CliOutput? _output;

  CliContext _requireContext() => _context!;

  @override
  void printUsage() {
    (_out ?? stdout).writeln(usage);
  }

  @override
  Future<int?> runCommand(ArgResults topLevelResults) async {
    final jsonMode = topLevelResults.flag('json');
    final quiet = topLevelResults.flag('quiet');
    final verbose = topLevelResults.flag('verbose');
    final output = CliOutput(
      out: _out,
      err: _err,
      jsonMode: jsonMode,
      quiet: quiet,
      verbose: verbose,
    );
    _output = output;

    if (topLevelResults.flag('version')) {
      if (jsonMode) {
        output.writeJson({'ok': true, 'version': clovecomCliVersion});
      } else {
        output.writeln('clovecom $clovecomCliVersion');
      }
      return CliExitCodes.success;
    }

    final signals = SignalGuard();
    if (_installSignalHandlers) {
      signals.install();
    }
    final context = CliContext(
      output: output,
      signals: signals,
      dataDirOverride: topLevelResults.option('data-dir'),
      attachGui: topLevelResults.flag('attach'),
      luaExecutableOverride: _luaExecutableOverride,
      luaSdkOverride: _luaSdkOverride,
    );
    _context = context;

    try {
      final result = await super.runCommand(topLevelResults);
      return signals.isCancelled ? CliExitCodes.sigint : result;
    } catch (_) {
      // 中断关闭 RPC 流时，底层请求可能以异常结束。
      if (signals.isCancelled) return CliExitCodes.sigint;
      rethrow;
    } finally {
      await context.dispose();
      await signals.dispose();
      _context = null;
    }
  }
}

/// CLI 主执行函数：统一接管异常、错误流输出与 POSIX 退出码，绝不调用 `exit()`。
Future<int> runClovecomCli(
  List<String> args, {
  StringSink? out,
  StringSink? err,
  String? luaExecutableOverride,
  String? luaSdkOverride,
  bool installSignalHandlers = true,
}) async {
  final runner = ClovecomCommandRunner(
    out: out,
    err: err,
    luaExecutableOverride: luaExecutableOverride,
    luaSdkOverride: luaSdkOverride,
    installSignalHandlers: installSignalHandlers,
  );
  final errSink = err ?? stderr;
  final jsonRequested = args.contains('--json');
  final verboseRequested = args.contains('-v') || args.contains('--verbose');

  try {
    final code = await runner.run(args);
    return code ?? CliExitCodes.success;
  } on UsageException catch (e) {
    if (jsonRequested) {
      CliOutput(out: out, err: err, jsonMode: true)
          .error(e.message, code: 'usage');
    } else {
      errSink
        ..writeln(e.message)
        ..writeln(e.usage);
    }
    return CliExitCodes.usage;
  } on CliException catch (e) {
    final output =
        runner._output ??
        CliOutput(out: out, err: err, jsonMode: jsonRequested);
    output.error(e.message, code: e.code, details: e.details);
    return e.exitCode;
  } on FormatException catch (e) {
    final output =
        runner._output ??
        CliOutput(out: out, err: err, jsonMode: jsonRequested);
    output.error('数据格式错误：${e.message}', code: 'format_error');
    return CliExitCodes.dataErr;
  } on ArgumentError catch (e) {
    final output =
        runner._output ??
        CliOutput(out: out, err: err, jsonMode: jsonRequested);
    output.error('参数无效：${e.message}', code: 'invalid_argument');
    return CliExitCodes.usage;
  } on LuaHostError catch (e) {
    final code = e.code == 'RuntimeUnavailable'
        ? CliExitCodes.config
        : CliExitCodes.software;
    final output =
        runner._output ??
        CliOutput(out: out, err: err, jsonMode: jsonRequested);
    output.error(e.message, code: e.code, details: e.details);
    return code;
  } catch (e, st) {
    final output =
        runner._output ??
        CliOutput(out: out, err: err, jsonMode: jsonRequested);
    output.error('$e', code: 'internal_error');
    if (verboseRequested) {
      errSink.writeln(Trace.from(st).terse);
    }
    return CliExitCodes.software;
  }
}

/// 隐藏内部子命令：作为无头后台守护进程运行，持久化持有通信连接。
class _DaemonCommand extends Command<int> {
  _DaemonCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => '_daemon';

  @override
  String get description => '内部命令：运行 CloveCOM 无头通信守护进程。';

  @override
  bool get hidden => true;

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final dataDir = await ctx.resolveDataDir();
    final server = ClovecomDaemonServer(dataDir: dataDir);
    await server.start();
    ctx.signals.registerCleanup(server.shutdown);
    await server.done;
    return CliExitCodes.success;
  }
}
