#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <windowsx.h>

#include <algorithm>
#include <optional>

#include "app_update.h"
#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr UINT_PTR kWin10ChildSubclassId = 1;
constexpr int kWin10ResizeBorderDp = 3;

bool IsWindows10Desktop() {
  using RtlGetVersionFn = LONG(WINAPI*)(OSVERSIONINFOW*);
  HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
  if (!ntdll) return false;
  auto* fn = reinterpret_cast<RtlGetVersionFn>(
      GetProcAddress(ntdll, "RtlGetVersion"));
  if (!fn) return false;
  OSVERSIONINFOW info{};
  info.dwOSVersionInfoSize = sizeof(info);
  if (fn(&info) != 0) return false;
  return info.dwMajorVersion == 10 && info.dwBuildNumber < 22000;
}

UINT GetWindowDpiSafe(HWND hwnd) {
  using GetDpiForWindowFn = UINT(WINAPI*)(HWND);
  HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32) {
    auto* fn = reinterpret_cast<GetDpiForWindowFn>(
        GetProcAddress(user32, "GetDpiForWindow"));
    if (fn) {
      UINT dpi = fn(hwnd);
      if (dpi > 0) return dpi;
    }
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

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  serial_ports_ = std::make_unique<SerialPorts>(
      GetHandle(), flutter_controller_->engine()->messenger());
  app_update_channel_ = CreateAppUpdateChannel(
      flutter_controller_->engine()->messenger(), GetHandle());
  is_win10_ = IsWindows10Desktop();
  child_view_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(child_view_hwnd_);
  if (is_win10_ && child_view_hwnd_) {
    SetWindowSubclass(child_view_hwnd_, Win10ChildViewSubclassProc,
                      kWin10ChildSubclassId,
                      reinterpret_cast<DWORD_PTR>(GetHandle()));
    ApplyWin10DwmFrame(GetHandle());
  }

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    // 窗口由 window_manager 完成无边框配置后显示，避免原生标题栏闪现。
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (is_win10_ && child_view_hwnd_) {
    RemoveWindowSubclass(child_view_hwnd_, Win10ChildViewSubclassProc,
                         kWin10ChildSubclassId);
    child_view_hwnd_ = nullptr;
  }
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
