import 'package:clovecom_core/shared/platform/runtime_artifact_locator.dart';
import 'package:test/test.dart';

void main() {
  group('RuntimeArtifactLocator', () {
    test('CLI 位于 <root>/bin/clovecom.exe 时共享定位上级目录的 lua 与 rtt_probe 侧车', () {
      const existing = <String>{
        r'C:\CloveCOM\lua\clovecom_lua_runner.exe',
        r'C:\CloveCOM\lua\host_sdk.lua',
        r'C:\CloveCOM\clovecom_rtt_probe.exe',
      };
      bool exists(String path) => existing.contains(path);

      final lua = RuntimeArtifactLocator.locateLuaRunner(
        resolvedExecutable: r'C:\CloveCOM\bin\clovecom.exe',
        fileExists: exists,
        includeDevCandidates: false,
      );
      expect(lua, isNotNull);
      expect(lua!.executable, endsWith(r'lua\clovecom_lua_runner.exe'));
      expect(lua.sdk, endsWith(r'lua\host_sdk.lua'));

      final rtt = RuntimeArtifactLocator.locateRttProbe(
        resolvedExecutable: r'C:\CloveCOM\bin\clovecom.exe',
        fileExists: exists,
        isWindows: true,
        envOverride: '',
      );
      expect(rtt, r'C:\CloveCOM\clovecom_rtt_probe.exe');
    });

    test('CLOVECOM_RTT_PROBE_EXE 环境变量优先于安装目录', () {
      const custom = r'D:\tools\custom_rtt_probe.exe';
      final rtt = RuntimeArtifactLocator.locateRttProbe(
        envOverride: custom,
        resolvedExecutable: r'C:\CloveCOM\clovecom.exe',
        fileExists: (p) => p == custom,
        isWindows: true,
      );
      expect(rtt, custom);
    });
  });
}
