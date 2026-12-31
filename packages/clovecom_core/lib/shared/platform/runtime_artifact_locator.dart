import 'dart:io';

import 'package:path/path.dart' as p;

/// 随应用分发的运行时侧车（Sidecar）统一路径定位深模块。
///
/// 集中封装以下目录约定，消除 `LuaRuntime` 与 `RttProbeScanner` 各自重复且不兼容的路径探测：
/// - GUI 安装布局：`<root>/clovecom.exe` 与同级 `<root>/lua/`、`<root>/clovecom_rtt_probe.exe`；
/// - CLI 隔离布局（ADR-0013）：`<root>/bin/clovecom.exe` 向上一级共享 `<root>/lua/` 与 `<root>/clovecom_rtt_probe.exe`；
/// - 开发构建期回退：从当前工作目录逐级向上探测 `build/`、`native/`、`packages/clovecom_core/native/`。
abstract final class RuntimeArtifactLocator {
  static ({String executable, String sdk})? locateLuaRunner({
    String? executableOverride,
    String? sdkOverride,
    String? resolvedExecutable,
    String? currentDirectory,
    bool Function(String path)? fileExists,
    bool includeDevCandidates = !const bool.fromEnvironment('dart.vm.product'),
  }) {
    final exists = fileExists ?? (path) => File(path).existsSync();
    final exeDir = p.dirname(resolvedExecutable ?? Platform.resolvedExecutable);
    final parentDir = p.dirname(exeDir);
    final cwd = currentDirectory ?? Directory.current.path;

    final executableCandidates = <String>[
      if (executableOverride != null && executableOverride.isNotEmpty)
        executableOverride,
      p.join(exeDir, 'lua', 'clovecom_lua_runner.exe'),
      // CLI 位于 <安装目录>/bin/clovecom.exe 时向上一级查找共享 lua/ 资源。
      p.join(parentDir, 'lua', 'clovecom_lua_runner.exe'),
      if (includeDevCandidates) ...[
        p.join(cwd, 'build', 'lua_runner', 'Release', 'clovecom_lua_runner.exe'),
        p.join(cwd, 'build', 'lua_runner', 'clovecom_lua_runner'),
      ],
    ];

    final executable = executableCandidates.where(exists).firstOrNull;
    if (executable == null) return null;

    final sdkCandidates = <String>[
      if (sdkOverride != null && sdkOverride.isNotEmpty) sdkOverride,
      p.join(p.dirname(executable), 'host_sdk.lua'),
      if (includeDevCandidates) p.join(cwd, 'native', 'lua_runner', 'host_sdk.lua'),
    ];
    final sdk = sdkCandidates.where(exists).firstOrNull;
    if (sdk == null) return null;

    return (
      executable: File(executable).absolute.path,
      sdk: File(sdk).absolute.path,
    );
  }

  static String? locateRttProbe({
    String? envOverride,
    String? resolvedExecutable,
    String? currentDirectory,
    bool Function(String path)? fileExists,
    bool? isWindows,
  }) {
    final exists = fileExists ?? (path) => File(path).existsSync();
    final win = isWindows ?? Platform.isWindows;
    final exeName = win ? 'clovecom_rtt_probe.exe' : 'clovecom_rtt_probe';

    final env = (envOverride ?? Platform.environment['CLOVECOM_RTT_PROBE_EXE'])
        ?.trim();
    if (env != null && env.isNotEmpty && exists(env)) {
      return env;
    }

    final exeDir = p.dirname(resolvedExecutable ?? Platform.resolvedExecutable);
    final parentDir = p.dirname(exeDir);

    final candidates = <String>[
      p.join(exeDir, exeName),
      p.join(exeDir, 'data', exeName),
      p.join(exeDir, 'bin', exeName),
      // CLI 位于 <安装目录>/bin/clovecom.exe 时共享上级根目录或 data/ 中的 RTT 侧车。
      p.join(parentDir, exeName),
      p.join(parentDir, 'data', exeName),
    ];

    // 开发期分别从当前工作目录与可执行文件所在目录逐级向上查找 Cargo release 产物
    for (final root in <String>[
      currentDirectory ?? Directory.current.path,
      exeDir,
    ]) {
      var dir = root;
      for (var depth = 0; depth < 6; depth++) {
        candidates.add(
          p.join(
            dir,
            'packages',
            'clovecom_core',
            'native',
            'rtt_probe',
            'target',
            'release',
            exeName,
          ),
        );
        candidates.add(
          p.join(dir, 'native', 'rtt_probe', 'target', 'release', exeName),
        );
        final parent = p.dirname(dir);
        if (parent == dir) break;
        dir = parent;
      }
    }

    for (final c in candidates) {
      if (exists(c)) return c;
    }
    return null;
  }
}
