// 仅供构建 hook 使用的包保留为开发依赖，不进入应用运行时依赖声明。
// ignore_for_file: depend_on_referenced_packages
// CloveCOM GUI 侧原生资产：仅声明终端图形库 ghostty-vt.dll；
// 共享网络/串口原生资产已归属 packages/clovecom_core/hook/build.dart。
import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets ||
        input.config.code.targetOS != OS.windows) {
      return;
    }
    final ghosttyDll = input.packageRoot.resolve(
      'third_party/ghostty_vt/bin/ghostty-vt.dll',
    );
    output.assets.code.add(
      CodeAsset(
        package: 'clovecom',
        name: 'src/third_party/ghostty_vt.g.dart',
        linkMode: DynamicLoadingBundled(),
        file: ghosttyDll,
      ),
    );
    output.dependencies.add(ghosttyDll);
  });
}
