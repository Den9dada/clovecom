#ifndef RUNNER_GPU_SELECTION_H_
#define RUNNER_GPU_SELECTION_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_engine.h>

#include <sstream>

// 在创建正式窗口之前探测，避免重复启动 Dart、注册插件或打开通信连接。
class GpuSelection {
 public:
  void Configure(flutter::DartProject& project, bool windows10, DWORD build);
  bool CheckActualDevice(flutter::FlutterEngine* engine);

 private:
  std::ostringstream report_;
  bool diagnose_ = false;
};

#endif  // RUNNER_GPU_SELECTION_H_
