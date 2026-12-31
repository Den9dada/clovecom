#include "gpu_selection.h"

#include <d3d11.h>
#include <dxgi1_6.h>
#include <wrl/client.h>

#include <algorithm>
#include <fstream>
#include <iomanip>
#include <optional>

#include "utils.h"

namespace {

using Microsoft::WRL::ComPtr;
using Preference = flutter::GpuPreference;

enum class DeviceKind { Unknown, Software, Hardware };

struct Candidate {
  Preference preference;
  DeviceKind kind;
};

// 保留同等条件下的首选项。明确可用的硬件始终优先于软件设备。
constexpr Candidate Choose(Candidate best, Candidate next, Preference preferred) {
  if (next.kind != best.kind) return next.kind > best.kind ? next : best;
  return next.preference == preferred ? next : best;
}

constexpr auto kHigh = Preference::HighPerformancePreference;
constexpr auto kDefault = Preference::NoPreference;
constexpr auto kLow = Preference::LowPowerPreference;
static_assert(Choose({kHigh, DeviceKind::Software},
                     {kLow, DeviceKind::Hardware}, kHigh).preference == kLow);
static_assert(Choose({kDefault, DeviceKind::Hardware},
                     {kHigh, DeviceKind::Software}, kHigh).preference == kDefault);
static_assert(Choose({kHigh, DeviceKind::Hardware},
                     {kDefault, DeviceKind::Hardware}, kDefault).preference ==
              kDefault);

// https://learn.microsoft.com/zh-cn/windows/win32/direct3ddxgi/d3d10-graphics-programming-guide-dxgi
// DXGI 的基本渲染驱动有两种形态，接管显示输出的那一种没有软件标志。
constexpr bool IsBasicRenderer(const DXGI_ADAPTER_DESC1& desc) {
  return desc.VendorId == 0x1414 && desc.DeviceId == 0x008C;
}

constexpr bool IsSoftware(const DXGI_ADAPTER_DESC1& desc) {
  return (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0 ||
         IsBasicRenderer(desc);
}

// Windows 10 Build 19044 实例：基本显示驱动接管输出时 Flags 没有软件位。
constexpr DXGI_ADAPTER_DESC1 kBasicDisplay{
    L"Microsoft Basic Render Driver", 0x1414, 0x008C};
static_assert(IsSoftware(kBasicDisplay));
static_assert(!IsSoftware({L"AMD Radeon 780M Graphics", 0x1002, 0x1900}));
static_assert(!IsSoftware({L"Other adapter", 0x1414, 0x008D}));
static_assert(IsSoftware([] {
  DXGI_ADAPTER_DESC1 desc{};
  desc.Flags = DXGI_ADAPTER_FLAG_SOFTWARE;
  return desc;
}()));

std::optional<DXGI_ADAPTER_DESC1> ReadAdapter(flutter::FlutterEngine* engine) {
  ComPtr<IDXGIAdapter> adapter;
  ComPtr<IDXGIAdapter1> adapter1;
  DXGI_ADAPTER_DESC1 desc{};
  if (!engine || !engine->GetGraphicsAdapter(adapter.GetAddressOf()) ||
      !adapter || FAILED(adapter.As(&adapter1)) ||
      FAILED(adapter1->GetDesc1(&desc))) {
    return std::nullopt;
  }
  return desc;
}

void Describe(std::ostream& out, const DXGI_ADAPTER_DESC1& desc) {
  out << Utf8FromUtf16(desc.Description) << " [" << std::hex << std::uppercase
      << std::setfill('0') << std::setw(4) << desc.VendorId << ":"
      << std::setw(4) << desc.DeviceId << "] Flags=0x" << desc.Flags
      << std::dec << " "
      << (IsSoftware(desc) ? "软件设备" : "硬件设备") << "\n";
}

const char* Name(Preference preference) {
  if (preference == Preference::HighPerformancePreference) return "高性能";
  if (preference == Preference::LowPowerPreference) return "节能";
  return "系统默认";
}

enum class D3DStatus { Unknown, NoHardware, Failed, Redirected, Available };

// 试建 D3D11 设备并核对返回的适配器。软件设备同样可以返回 S_OK。
D3DStatus TestD3D(std::ostream& out) {
  ComPtr<IDXGIFactory1> factory;
  HRESULT hr = CreateDXGIFactory1(IID_PPV_ARGS(&factory));
  if (FAILED(hr)) {
    out << "创建 DXGI 工厂失败 HRESULT=0x" << std::hex << hr << std::dec << "\n";
    return D3DStatus::Unknown;
  }
  ComPtr<IDXGIFactory6> factory6;
  out << "支持按 GPU 偏好枚举：" << (SUCCEEDED(factory.As(&factory6)) ? "是" : "否")
      << "\n";
  auto status = D3DStatus::NoHardware;
  for (UINT i = 0;; ++i) {
    ComPtr<IDXGIAdapter1> adapter;
    hr = factory->EnumAdapters1(i, &adapter);
    if (hr == DXGI_ERROR_NOT_FOUND) break;
    if (FAILED(hr)) {
      out << "枚举失败 HRESULT=0x" << std::hex << hr << std::dec << "\n";
      if (status == D3DStatus::NoHardware) status = D3DStatus::Unknown;
      break;
    }
    DXGI_ADAPTER_DESC1 desc{};
    if (FAILED(adapter->GetDesc1(&desc))) {
      if (status == D3DStatus::NoHardware) status = D3DStatus::Unknown;
      continue;
    }
    out << "设备 " << i << "：";
    Describe(out, desc);
    if (IsSoftware(desc)) continue;
    if (status == D3DStatus::NoHardware) status = D3DStatus::Failed;
    ComPtr<ID3D11Device> device;
    D3D_FEATURE_LEVEL level{};
    hr = D3D11CreateDevice(adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr,
                           D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0,
                           D3D11_SDK_VERSION, &device, &level, nullptr);
    out << "  D3D11 HRESULT=0x" << std::hex << hr << std::dec;
    if (FAILED(hr)) {
      out << "\n";
      continue;
    }
    out << " 功能级别=" << (level >> 12) << "." << ((level >> 8) & 15);
    ComPtr<IDXGIDevice> dxgi;
    ComPtr<IDXGIAdapter> actual;
    ComPtr<IDXGIAdapter1> actual1;
    DXGI_ADAPTER_DESC1 result{};
    out << " 实际设备：";
    if (SUCCEEDED(device.As(&dxgi)) && SUCCEEDED(dxgi->GetAdapter(&actual)) &&
        SUCCEEDED(actual.As(&actual1)) && SUCCEEDED(actual1->GetDesc1(&result))) {
      Describe(out, result);
      if (!IsSoftware(result)) {
        status = D3DStatus::Available;
      } else if (status != D3DStatus::Available) {
        status = D3DStatus::Redirected;
      }
    } else {
      out << "未知\n";
      if (status == D3DStatus::Failed) status = D3DStatus::Unknown;
    }
  }
  return status;
}

const char* Conclusion(const std::optional<DXGI_ADAPTER_DESC1>& adapter,
                       D3DStatus status) {
  if (!adapter) return "无法确认窗口实际设备，请检查窗口初始化错误。";
  if (!IsSoftware(*adapter)) return "本窗口已使用 GPU 硬件加速，未启用软件渲染限帧。";
  switch (status) {
    case D3DStatus::NoHardware:
      if (IsBasicRenderer(*adapter) &&
          !(adapter->Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) {
        return "Windows 正使用基本显示驱动，未枚举到 D3D11 硬件适配器。"
               "云桌面请管理员核对 vGPU 或显卡直通及来宾驱动；"
               "实体机请检查显卡是否启用、厂商驱动是否正常。";
      }
      return "当前会话未枚举到硬件设备。请核对显卡驱动、远程会话或软件渲染策略。";
    case D3DStatus::Failed:
      return "硬件 D3D11 设备创建失败。请结合上面的 HRESULT 和驱动版本排查。";
    case D3DStatus::Redirected:
      return "指定显卡后 D3D11 仍返回软件设备。请检查是否强制启用了 WARP。";
    case D3DStatus::Available:
      return "系统可创建 D3D11 硬件设备，但本窗口使用软件设备。需排查 ANGLE 初始化及选卡。";
    default:
      return "本窗口使用软件设备，未能验证 D3D11 硬件支持。";
  }
}

void SaveReport(const std::string& report) {
  wchar_t path[MAX_PATH];
  const DWORD length = GetTempPathW(MAX_PATH, path);
  if (!length || length >= MAX_PATH) return;
  std::ofstream file(std::wstring(path) + L"clovecom_gpu.txt", std::ios::binary);
  if (file) file << "\xEF\xBB\xBF" << report;
}

}  // namespace

void GpuSelection::Configure(flutter::DartProject& project, bool windows10,
                             DWORD build) {
  report_ << "CloveCOM / Impeller / Windows Build " << build
          << "  PID=" << GetCurrentProcessId()
          << "  远程会话：" << (GetSystemMetrics(SM_REMOTESESSION) ? "是" : "否")
          << "\n";
  const auto& args = project.dart_entrypoint_arguments();
  diagnose_ =
      std::find(args.begin(), args.end(), "--gpu-diagnostics") != args.end();
  if (!windows10 && !diagnose_) return;

  // 此版本的 Flutter 在构造引擎时初始化 ANGLE。临时引擎不调用 Run，
  // 每次尝试结束立即释放，避免在选卡阶段启动多份应用。
  const auto initial = windows10 ? kHigh : project.gpu_preference();
  Candidate best{initial, DeviceKind::Unknown};
  for (const auto preference : {kHigh, kDefault, kLow}) {
    project.set_gpu_preference(preference);
    flutter::FlutterEngine probe(project);
    const auto adapter = ReadAdapter(&probe);
    report_ << "Impeller 探测（" << Name(preference) << "）：";
    if (!adapter) {
      report_ << "无法取得设备\n";
      continue;
    }
    Describe(report_, *adapter);
    const auto kind = IsSoftware(*adapter) ? DeviceKind::Software
                                           : DeviceKind::Hardware;
    best = Choose(best, {preference, kind}, initial);
    if (!diagnose_ && best.kind == DeviceKind::Hardware) break;
  }
  project.set_gpu_preference(best.preference);
  report_ << "启动偏好：" << Name(project.gpu_preference()) << "\n";
}

bool GpuSelection::CheckActualDevice(flutter::FlutterEngine* engine) {
  const auto adapter = ReadAdapter(engine);
  const bool software = adapter && IsSoftware(*adapter);
  report_ << "窗口实际设备：";
  if (adapter) {
    Describe(report_, *adapter);
    wchar_t message[128];
    swprintf_s(message, L"Impeller DXGI adapter=%04X:%04X software=%d",
               adapter->VendorId, adapter->DeviceId, software ? 1 : 0);
    LogStartupEvent(message);
  } else {
    report_ << "未知或窗口初始化失败\n";
    LogStartupEvent(L"Impeller DXGI adapter=unknown");
  }
  const auto status = diagnose_ || !adapter || software
                          ? TestD3D(report_)
                          : D3DStatus::Unknown;
  if (software) report_ << "当前由 CPU 绘制，常规帧请求限制为每秒约 30 次。\n";
  report_ << "检测结论：" << Conclusion(adapter, status) << "\n";
  SaveReport(report_.str());
  return software;
}
