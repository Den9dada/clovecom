import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:clovecom_core/clovecom_core.dart';

import '../cli_context.dart';
import '../exit_codes.dart';

/// `clovecom lua`：通用脚本列表、语法校验与无头运行。
class LuaCommand extends Command<int> {
  LuaCommand(this._contextProvider) {
    addSubcommand(_LuaListCommand(_contextProvider));
    addSubcommand(_LuaValidateCommand(_contextProvider));
    addSubcommand(_LuaRunCommand(_contextProvider));
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'lua';

  @override
  String get description => '通用脚本（Lua 5.4）管理、语法校验与独立运行。';
}

class _LuaListCommand extends Command<int> {
  _LuaListCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => 'list';

  @override
  String get description => '列出统一脚本存储中的通用脚本。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final library = await ctx.loadProtocolLibrary();
    final scripts = library.scriptStore.listByCategory(LuaScriptCategory.general);

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': true,
        'scripts': [
          for (final s in scripts)
            {
              'id': s.id,
              'name': s.name,
              'category': s.category.name,
              'validated': s.validatedDigest != null,
            },
        ],
      });
      return CliExitCodes.success;
    }

    if (scripts.isEmpty) {
      ctx.output.writeln('（暂无通用脚本）');
      return CliExitCodes.success;
    }
    for (final s in scripts) {
      ctx.output.writeln('${s.id}\t${s.name}');
    }
    return CliExitCodes.success;
  }
}

class _LuaValidateCommand extends Command<int> {
  _LuaValidateCommand(this._contextProvider);

  final CliContext Function() _contextProvider;

  @override
  String get name => 'validate';

  @override
  String get description => '校验通用脚本（按脚本 ID、名称或本地 .lua 文件路径）语法。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom lua validate <id|name|file.lua>',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final library = await ctx.loadProtocolLibrary();
    final resolved = await _resolveGeneralScript(library, rest.first);
    final diagnostics = await library.runtime.validateSyntaxOnly(resolved.source);
    final valid = diagnostics.isEmpty;

    if (ctx.output.jsonMode) {
      ctx.output.writeJson({
        'ok': valid,
        'target': resolved.name,
        'diagnostics': [
          for (final d in diagnostics)
            {'line': d.line, 'message': d.message},
        ],
      });
    } else if (valid) {
      ctx.output.writeln('语法校验通过：${resolved.name}');
    } else {
      for (final d in diagnostics) {
        final loc = d.line == null ? '' : '第 ${d.line} 行：';
        ctx.output.err.writeln('$loc${d.message}');
      }
    }
    return valid ? CliExitCodes.success : CliExitCodes.dataErr;
  }
}

class _LuaRunCommand extends Command<int> {
  _LuaRunCommand(this._contextProvider) {
    argParser
      ..addOption('timeout', help: '运行超时时间（毫秒），超时自动取消子进程。')
      ..addOption('working-dir', help: '脚本运行工作目录（默认当前目录）。');
  }

  final CliContext Function() _contextProvider;

  @override
  String get name => 'run';

  @override
  String get description => '无头运行通用脚本并实时流式输出控制台日志。';

  @override
  Future<int> run() async {
    final ctx = _contextProvider();
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw CliException(
        '用法：clovecom lua run <id|name|file.lua> [--timeout <ms>]',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final timeoutRaw = argResults!.option('timeout');
    final timeoutMs = timeoutRaw == null ? null : int.tryParse(timeoutRaw);
    if (timeoutRaw != null && (timeoutMs == null || timeoutMs <= 0)) {
      throw CliException(
        '--timeout 必须是正整数毫秒值：$timeoutRaw',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }

    final library = await ctx.loadProtocolLibrary();
    final resolved = await _resolveGeneralScript(library, rest.first);
    final run = library.runtime.startGeneral(
      resolved.source,
      workingDirectory: argResults!.option('working-dir') ?? Directory.current.path,
    );

    ctx.signals.registerCleanup(run.cancel);
    Timer? timer;
    var timedOut = false;
    if (timeoutMs != null) {
      timer = Timer(Duration(milliseconds: timeoutMs), () {
        timedOut = true;
        unawaited(run.cancel());
      });
    }

    LuaGeneralRunTerminal? terminal;
    String? failureError;
    try {
      await for (final event in run.events) {
        if (event.output != null) {
          if (ctx.output.jsonMode) {
            ctx.output.writeNdjson(event.isError ? 'stderr' : 'stdout', {
              'message': event.output,
            });
          } else if (event.isError) {
            ctx.output.err.writeln(event.output);
          } else {
            ctx.output.writeln(event.output!);
          }
        }
        if (event.terminal != null) {
          terminal = event.terminal;
          failureError = event.error;
        }
      }
      await run.completed;
    } finally {
      timer?.cancel();
    }

    if (ctx.signals.isCancelled) {
      if (ctx.output.jsonMode) {
        ctx.output.writeNdjson('result', {'ok': false, 'terminal': 'cancelled'});
      }
      return CliExitCodes.sigint;
    }
    if (timedOut) {
      throw CliException(
        '通用脚本执行超时（${timeoutMs}ms）',
        exitCode: CliExitCodes.ioErr,
        code: 'timeout',
      );
    }
    final ok = terminal == LuaGeneralRunTerminal.done;
    if (ctx.output.jsonMode) {
      ctx.output.writeNdjson('result', {
        'ok': ok,
        'terminal': terminal?.name ?? 'unknown',
        if (failureError != null) 'error': failureError,
      });
    } else if (!ok) {
      ctx.output.err.writeln('脚本执行失败：${failureError ?? terminal?.name}');
    }
    return ok ? CliExitCodes.success : CliExitCodes.software;
  }
}

Future<({String name, String source})> _resolveGeneralScript(
  ProtocolLibrary library,
  String target,
) async {
  try {
    return await library.scriptStore.resolveGeneralScriptSpec(target);
  } on ArgumentError catch (error) {
    throw CliException(
      '${error.message}',
      exitCode: CliExitCodes.usage,
      code: 'script_not_found',
    );
  }
}
