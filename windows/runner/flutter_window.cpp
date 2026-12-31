#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <windowsx.h>

#include <algorithm>
#include <optional>

#include <flutter/standard_method_codec.h>

#include "app_update.h"
#include "flutter/generated_plugin_registrant.h"
#include "gpu_selection.h"

namespace {

constexpr UINT_PTR kWin10ChildSubclassId = 1;
constexpr int kWin10ResizeBorderDp = 3;
constexpr DWORD kDwmwaUseImmersiveDarkMode = 20;
constexpr DWORD kDwmwaWindowCornerPreference = 33;
constexpr DWORD kDwmwaBorderColor = 34;
constexpr DWORD kDwmwaSystemBackdropType = 38;
constexpr DWORD kDwmwcpRound = 2;
constexpr DWORD kDwmsbtMainWindow = 2;

std::optional<OSVERSIONINFOW> QueryWindowsVersion() {
  using RtlGetVersionFn = LONG(WINAPI*)(OSVERSIONINFOW*);
  HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
  if (!ntdll) return std::nullopt;
  auto* fn = reinterpret_cast<RtlGetVersionFn>(
      GetProcAddress(ntdll, "RtlGetVersion"));
  if (!fn) return std::nullopt;
  OSVERSIONINFOW info{};
  info.dwOSVersionInfoSize = sizeof(info);
  if (fn(&info) != 0) return std::nullopt;
  return info;
}

bool IsWindows11OrLater() {
  const auto info = QueryWindowsVersion();
  if (!info.has_value()) return false;
  return info->dwMajorVersion > 10 ||
         (info->dwMajorVersion == 10 && info->dwBuildNumber >= 22000);
}

bool IsWindows11_22H2OrLater() {
  const auto info = QueryWindowsVersion();
  if (!info.has_value()) return false;
  return info->dwMajorVersion > 10 ||
         (info->dwMajorVersion == 10 && info->dwBuildNumber >= 22621);
}

uint32_t RgbToColorRef(int64_t rgb) {
  const uint32_t r = static_cast<uint32_t>((rgb >> 16) & 0xFF);
  const uint32_t g = static_cast<uint32_t>((rgb >> 8) & 0xFF);
  const uint32_t b = static_cast<uint32_t>(rgb & 0xFF);
  return (b << 16) | (g << 8) | r;
}

UINT GetWindowDpiSafe(HWND hwnd) {
  using GetDpiForWindowFn = UINT(WINAPI*)(HWND);
  static const GetDpiForWindowFn get_dpi_for_window = []() -> GetDpiForWindowFn {
    HMODULE user32 = GetModuleHandleW(L"user32.dll");
    return user32 ? reinterpret_cast<GetDpiForWindowFn>(
                        GetProcAddress(user32, "GetDpiForWindow"))
                  : nullptr;
  }();
  if (get_dpi_for_window) {
    UINT dpi = get_dpi_for_window(hwnd);
    if (dpi > 0) return dpi;
  }
  HDC hdc = GetDC(hwnd);
  UINT dpi = hdc ? static_cast<UINT>(GetDeviceCaps(hdc, LOGPIXELSX)) : 96;
  if (hdc) ReleaseDC(hwnd, hdc);
  return dpi > 0 ? dpi : 96;
}

void ApplyWin10DwmFrame(HWND hwnd) {
  // 维持 1px 顶部扩展边距以保留 Win10 原生四向 DWM 阴影。
  const MARGINS margins = {0, 0, 1, 0};
  DwmExtendFrameIntoClientArea(hwnd, &margins);
}

void AdjustForAutoHideTaskbar(HMONITOR monitor, const MONITORINFO& mi,
                              RECT* rect) {
  if (!EqualRect(&mi.rcWork, &mi.rcMonitor)) return;
  APPBARDATA abd{};
  abd.cbSize = sizeof(abd);
  if ((SHAppBarMessage(ABM_GETSTATE, &abd) & ABS_AUTOHIDE) == 0) return;
  if (!SHAppBarMessage(ABM_GETTASKBARPOS, &abd)) return;
  if (MonitorFromRect(&abd.rc, MONITOR_DEFAULTTONEAREST) != monitor) return;
  switch (abd.uEdge) {
    case ABE_BOTTOM:
      rect->bottom -= 1;
      break;
    case ABE_TOP:
      rect->top += 1;
      break;
    case ABE_LEFT:
      rect->left += 1;
      break;
    case ABE_RIGHT:
      rect->right -= 1;
      break;
  }
}

LRESULT ResizeHitTest(HWND hwnd, LPARAM lparam) {
  if (IsZoomed(hwnd) ||
      (GetWindowLong(hwnd, GWL_STYLE) & WS_THICKFRAME) == 0) {
    return HTNOWHERE;
  }
  RECT rc{};
  if (!GetWindowRect(hwnd, &rc)) return HTNOWHERE;
  const UINT dpi = GetWindowDpiSafe(hwnd);
  const int border = std::clamp(MulDiv(kWin10ResizeBorderDp, dpi, 96), 3, 5);
  const int x = GET_X_LPARAM(lparam);
  const int y = GET_Y_LPARAM(lparam);
  const bool left = x >= rc.left && x < rc.left + border;
  const bool right = x < rc.right && x >= rc.right - border;
  const bool top = y >= rc.top && y < rc.top + border;
  const bool bottom = y < rc.bottom && y >= rc.bottom - border;
  if (top && left) return HTTOPLEFT;
  if (top && right) return HTTOPRIGHT;
  if (bottom && left) return HTBOTTOMLEFT;
  if (bottom && right) return HTBOTTOMRIGHT;
  if (left) return HTLEFT;
  if (right) return HTRIGHT;
  if (top) return HTTOP;
  if (bottom) return HTBOTTOM;
  return HTNOWHERE;
}

LRESULT CALLBACK Win10ChildViewSubclassProc(HWND hwnd, UINT message,
                                            WPARAM wparam, LPARAM lparam,
                                            UINT_PTR subclass_id,
                                            DWORD_PTR ref_data) {
  if (message == WM_NCHITTEST) {
    HWND parent = reinterpret_cast<HWND>(ref_data);
    if (parent && ResizeHitTest(parent, lparam) != HTNOWHERE) {
      return HTTRANSPARENT;
    }
  } else if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, Win10ChildViewSubclassProc, subclass_id);
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  const auto version = QueryWindowsVersion();
  is_win10_ = version && version->dwMajorVersion == 10 &&
              version->dwBuildNumber < 22000;
  GpuSelection gpu;
  gpu.Configure(project_, is_win10_, version ? version->dwBuildNumber : 0);

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    gpu.CheckActualDevice(nullptr);
    return false;
  }
  software_rendering_ =
      gpu.CheckActualDevice(flutter_controller_->engine());
  RegisterPlugins(flutter_controller_->engine());
  serial_ports_ = std::make_unique<SerialPorts>(
      GetHandle(), flutter_controller_->engine()->messenger());
  app_update_channel_ = CreateAppUpdateChannel(
      flutter_controller_->engine()->messenger(), GetHandle());
  is_win11_ = IsWindows11OrLater();
  is_win11_22h2_ = IsWindows11_22H2OrLater();
  child_view_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(child_view_hwnd_);
  if (is_win10_ && child_view_hwnd_) {
    SetWindowSubclass(child_view_hwnd_, Win10ChildViewSubclassProc,
                      kWin10ChildSubclassId,
                      reinterpret_cast<DWORD_PTR>(GetHandle()));
    ApplyWin10DwmFrame(GetHandle());
  } else if (is_win11_) {
    ApplyWin11ThemeAttributes(dark_mode_, border_color_bgr_);
    if (is_win11_22h2_ && !software_rendering_) {
      ApplyWin11Backdrop();
    }
  }

  window_backdrop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "clovecom/window_backdrop",
          &flutter::StandardMethodCodec::GetInstance());
  window_backdrop_channel_->SetMethodCallHandler(
      [this](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
              result) {
        const std::string& method = call.method_name();
        if (method == "queryCapabilities") {
          flutter::EncodableMap payload;
          payload[flutter::EncodableValue("softwareRendering")] =
              flutter::EncodableValue(software_rendering_);
          payload[flutter::EncodableValue("isWindows11")] =
              flutter::EncodableValue(is_win11_);
          payload[flutter::EncodableValue("micaSupported")] =
              flutter::EncodableValue(is_win11_22h2_ && !software_rendering_);
          result->Success(flutter::EncodableValue(payload));
          return;
        }
        if (method == "syncTheme") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (!args) {
            result->Error("invalid_args", "Expected map arguments");
            return;
          }
          bool is_dark = dark_mode_;
          if (auto it = args->find(flutter::EncodableValue("isDark"));
              it != args->end()) {
            if (const auto* val = std::get_if<bool>(&it->second)) {
              is_dark = *val;
            }
          }
          std::optional<uint32_t> border_bgr;
          if (auto it = args->find(flutter::EncodableValue("borderColorRgb"));
              it != args->end()) {
            if (const auto* val = std::get_if<int32_t>(&it->second)) {
              border_bgr = RgbToColorRef(*val);
            } else if (const auto* val64 = std::get_if<int64_t>(&it->second)) {
              border_bgr = RgbToColorRef(*val64);
            }
          }
          dark_mode_ = is_dark;
          border_color_bgr_ = border_bgr;
          theme_controlled_by_flutter_ = true;
          if (is_win11_) {
            ApplyWin11ThemeAttributes(dark_mode_, border_color_bgr_);
            if (is_win11_22h2_ && !software_rendering_) {
              ApplyWin11Backdrop();
            }
          } else if (HWND hwnd = GetHandle()) {
            const BOOL dark = dark_mode_ ? TRUE : FALSE;
            if (FAILED(DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkMode,
                                             &dark, sizeof(dark)))) {
              constexpr DWORD kDwmwaUseImmersiveDarkModeBefore20H1 = 19;
              DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkModeBefore20H1,
                                    &dark, sizeof(dark));
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    // 窗口由 window_manager 完成无边框配置后显示，避免原生标题栏闪现。
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::ApplyWin11Backdrop() {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_win11_22h2_ || software_rendering_) return;
  const MARGINS margins = {-1, -1, -1, -1};
  DwmExtendFrameIntoClientArea(hwnd, &margins);
  const DWORD backdrop = kDwmsbtMainWindow;
  DwmSetWindowAttribute(hwnd, kDwmwaSystemBackdropType, &backdrop,
                        sizeof(backdrop));
}

void FlutterWindow::ApplyWin11ThemeAttributes(
    bool is_dark, std::optional<uint32_t> border_color_bgr) {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_win11_) return;
  const BOOL dark = is_dark ? TRUE : FALSE;
  DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkMode, &dark, sizeof(dark));
  const DWORD corner = kDwmwcpRound;
  DwmSetWindowAttribute(hwnd, kDwmwaWindowCornerPreference, &corner,
                        sizeof(corner));
  if (border_color_bgr.has_value()) {
    const COLORREF color = *border_color_bgr;
    DwmSetWindowAttribute(hwnd, kDwmwaBorderColor, &color, sizeof(color));
  }
}

void FlutterWindow::OnDestroy() {
  if (is_win10_ && child_view_hwnd_) {
    RemoveWindowSubclass(child_view_hwnd_, Win10ChildViewSubclassProc,
                         kWin10ChildSubclassId);
    child_view_hwnd_ = nullptr;
  }
  window_backdrop_channel_.reset();
  app_update_channel_.reset();
  serial_ports_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (serial_ports_) serial_ports_->HandleMessage(message, wparam, lparam);
  // 应用内主题控制器接管后，阻止 Win32Window::UpdateTheme 用系统注册表覆写用户手动明暗模式。
  if (message == WM_DWMCOLORIZATIONCOLORCHANGED &&
      theme_controlled_by_flutter_) {
    if (is_win11_) {
      ApplyWin11ThemeAttributes(dark_mode_, border_color_bgr_);
    }
    return 0;
  }
  // Windows 10 下绕过 window_manager 的 8px 非客户区灰边，保留原生 DWM 阴影与边缘缩放。
  if (is_win10_) {
    if ((message == WM_SHOWWINDOW && wparam == TRUE) ||
        message == WM_DWMCOMPOSITIONCHANGED) {
      ApplyWin10DwmFrame(hwnd);
    } else if (message == WM_NCCALCSIZE && wparam == TRUE) {
      auto* sz = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
      if (IsZoomed(hwnd)) {
        HMONITOR monitor =
            MonitorFromRect(&sz->rgrc[0], MONITOR_DEFAULTTONEAREST);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (monitor && GetMonitorInfo(monitor, &mi)) {
          sz->rgrc[0] = mi.rcWork;
          AdjustForAutoHideTaskbar(monitor, mi, &sz->rgrc[0]);
        }
      }
      return 0;
    } else if (message == WM_NCHITTEST) {
      const LRESULT hit = ResizeHitTest(hwnd, lparam);
      if (hit != HTNOWHERE) {
        return hit;
      }
    }
  }
  if (is_win11_22h2_ && !software_rendering_) {
    if ((message == WM_SHOWWINDOW && wparam == TRUE) ||
        message == WM_DWMCOMPOSITIONCHANGED) {
      ApplyWin11Backdrop();
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
