#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  LogStartupEvent(L"wWinMain entered");

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  const HRESULT com_initialization =
      ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  SetCurrentDirectoryToExecutablePath();
  LogStartupEvent(L"Working directory set to executable path");
  if (!ValidateFlutterRuntimeFiles()) {
    if (SUCCEEDED(com_initialization)) ::CoUninitialize();
    return EXIT_FAILURE;
  }

  flutter::DartProject project(L"data");
  project.set_impeller_switch(flutter::ImpellerSwitch::Enabled);
  LogStartupEvent(L"Flutter project created");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 860);
  if (!window.Create(L"clovecom", origin, size)) {
    LogStartupEvent(L"Flutter window creation failed");
    window.Destroy();
    ::MessageBoxW(
        nullptr,
        L"CloveCom failed to create the Flutter window (Impeller GPU "
        L"backend).\r\n\r\n"
        L"Please ensure Direct3D 11 hardware acceleration is available and "
        L"your graphics driver is up to date (especially on Windows 10, "
        L"virtual machines, or Remote Desktop).",
        L"CloveCom startup error", MB_OK | MB_ICONERROR);
    if (SUCCEEDED(com_initialization)) ::CoUninitialize();
    return EXIT_FAILURE;
  }
  LogStartupEvent(L"Flutter window created");
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    if (msg.message == WM_SYSKEYDOWN && msg.wParam == VK_SPACE &&
        (HIWORD(msg.lParam) & KF_ALTDOWN) != 0 &&
        ::GetAncestor(msg.hwnd, GA_ROOT) == window.GetHandle()) {
      // Alt+空格交给原生窗口菜单，避免 Flutter 把空格用于激活当前按钮。
      if ((HIWORD(msg.lParam) & KF_REPEAT) == 0) {
        ::DefWindowProcW(window.GetHandle(), WM_SYSCHAR, L' ', msg.lParam);
      }
      continue;
    }
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // 某些插件的析构需要 COM。即使消息循环提前退出，也先释放窗口资源。
  if (window.GetHandle()) window.Destroy();
  if (SUCCEEDED(com_initialization)) ::CoUninitialize();
  return EXIT_SUCCESS;
}
