import 'dart:io';

import 'package:clovecom_cli/clovecom_cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await runClovecomCli(args);
}
