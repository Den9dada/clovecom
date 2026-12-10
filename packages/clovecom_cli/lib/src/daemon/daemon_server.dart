import 'package:clovecom_core/clovecom_core.dart';

export 'package:clovecom_core/clovecom_core.dart'
    show CommRpcHostMode, CommRpcServer;

/// 无头后台通信守护进程（复用 `clovecom_core` 中的共享 [CommRpcServer]）。
typedef ClovecomDaemonServer = CommRpcServer;
