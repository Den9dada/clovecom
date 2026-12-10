// 仅供构建 hook 使用的包保留为开发依赖，不进入运行时依赖声明。
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets ||
        input.config.code.targetOS != OS.windows) {
      return;
    }

    // 1. 系统 Winsock2 DLL（TCP/UDP 传输复用）。
    output.assets.code.add(
      CodeAsset(
        package: 'clovecom_core',
        name: 'src/third_party/windows_winsock.g.dart',
        linkMode: DynamicLoadingSystem(Uri.file('ws2_32.dll')),
      ),
    );

    // 2. 编译 1-20ms 高精度原生串口周期发送循环共享 DLL（供 GUI 与 CLI 共同加载）。
    // 直接通过 vswhere -property installationPath 定位 MSVC，规避中文 Windows 下
    // native_toolchain_c 按系统代码页解析 vswhere UTF-8 JSON 报错的问题。
    final sourceUri = input.packageRoot.resolve(
      'native/serial_loop/native_serial_loop.cpp',
    );
    final headerUri = input.packageRoot.resolve(
      'native/serial_loop/native_serial_loop.h',
    );
    final outDir = Directory.fromUri(input.outputDirectory);
    await outDir.create(recursive: true);
    final dllFile = File.fromUri(
      input.outputDirectory.resolve('clovecom_serial_loop.dll'),
    );
    final objFile = File.fromUri(
      input.outputDirectory.resolve('native_serial_loop.obj'),
    );

    final vcvars = await _findVcVars64();
    final batFile = File.fromUri(
      input.outputDirectory.resolve('build_serial_loop.cmd'),
    );
    await batFile.writeAsString(
      '@echo off\r\n'
      'call "$vcvars" >nul || exit /b 1\r\n'
      'cl.exe /nologo /LD /O2 /MD /std:c++17 /utf-8 '
      '/EHsc /DUNICODE /D_UNICODE /DNOMINMAX /D_HAS_EXCEPTIONS=0 '
      '/I"${File.fromUri(headerUri).parent.path}" '
      '"${File.fromUri(sourceUri).path}" '
      '/Fo"${objFile.path}" /Fe"${dllFile.path}"\r\n',
    );
    final result = await Process.run(
      'cmd.exe',
      ['/d', '/c', batFile.path],
      workingDirectory: outDir.path,
    );
    if (result.exitCode != 0 || !dllFile.existsSync()) {
      throw StateError(
        '编译 clovecom_serial_loop.dll 失败（exit=${result.exitCode}）：\n'
        '${result.stdout}\n${result.stderr}',
      );
    }

    output.assets.code.add(
      CodeAsset(
        package: 'clovecom_core',
        name:
            'features/communication/application/serial/native_serial_loop.g.dart',
        linkMode: DynamicLoadingBundled(),
        file: dllFile.uri,
      ),
    );
    output.dependencies.addAll([sourceUri, headerUri]);
  });
}

Future<String> _findVcVars64() async {
  const vswhere =
      r'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe';
  if (File(vswhere).existsSync()) {
    final res = await Process.run(vswhere, const [
      '-latest',
      '-products',
      '*',
      '-requires',
      'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
      '-property',
      'installationPath',
    ]);
    if (res.exitCode == 0) {
      final root = res.stdout.toString().trim();
      if (root.isNotEmpty) {
        final candidate =
            '$root\\VC\\Auxiliary\\Build\\vcvars64.bat';
        if (File(candidate).existsSync()) return candidate;
      }
    }
  }
  throw StateError(
    '未找到 Visual Studio x64 C++ 工具链（vcvars64.bat），无法编译 clovecom_serial_loop.dll。',
  );
}
