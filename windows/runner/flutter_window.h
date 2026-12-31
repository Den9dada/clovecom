#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <cstdint>
#include <memory>
#include <optional>

#include "win32_window.h"
#include "serial_ports.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void ApplyWin11Backdrop();
  void ApplyWin11ThemeAttributes(bool is_dark,
                                 std::optional<uint32_t> border_color_bgr);

  std::unique_ptr<SerialPorts> serial_ports_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      app_update_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_backdrop_channel_;
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  bool is_win10_ = false;
  bool is_win11_ = false;
  bool is_win11_22h2_ = false;
  bool software_rendering_ = false;
  bool dark_mode_ = false;
  bool theme_controlled_by_flutter_ = false;
  std::optional<uint32_t> border_color_bgr_;
  HWND child_view_hwnd_ = nullptr;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
