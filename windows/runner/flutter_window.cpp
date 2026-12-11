#include "flutter_window.h"

#include <optional>
#include <strsafe.h>

#include "flutter/generated_plugin_registrant.h"

// Temporary diagnostic: log every window message to %APPDATA%\AJPL\Logs\winmsg.log
// so the message right before a crash can be identified.
static void LogWindowMessage(const wchar_t* tag, UINT message, WPARAM wparam,
                             LPARAM lparam) {
  static FILE* file = nullptr;
  if (file == nullptr) {
    wchar_t appdata[MAX_PATH] = {0};
    if (::GetEnvironmentVariableW(L"APPDATA", appdata, MAX_PATH) == 0) return;
    wchar_t path[MAX_PATH] = {0};
    if (FAILED(StringCchPrintf(
            path, MAX_PATH, L"%s\\AJPL\\Logs\\winmsg_%lu.log", appdata,
            ::GetCurrentProcessId())))
      return;
    _wfopen_s(&file, path, L"a");
    if (file == nullptr) return;
  }
  SYSTEMTIME st;
  ::GetLocalTime(&st);
  fprintf(file, "%02u:%02u:%02u.%03u [%ls] msg=0x%04X w=%llu l=%lld\n",
          st.wHour, st.wMinute, st.wSecond, st.wMilliseconds, tag, message,
          (unsigned long long)wparam, (long long)lparam);
  fflush(file);
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

// Crash root cause found via dump + PDB symbols: once the engine answers
// WM_GETOBJECT it turns on the accessibility bridge, then aborts inside
// AccessibilityBridge::CreateRemoveReparentedNodesUpdate (+0x3c16a,
// 0xc0000005) or in the pointer-packet path via dart::Assert::Fail
// (0xc0000409, flutter_windows.dll+0xfb4909).
// Swallow WM_GETOBJECT on the FlutterView child window so the accessibility
// bridge is never enabled; every other message is forwarded unchanged.
[[maybe_unused]] static WNDPROC g_view_proc = nullptr;

[[maybe_unused]] static LRESULT CALLBACK GuardedViewProc(HWND hwnd, UINT message,
                                         WPARAM wparam, LPARAM lparam) {
  if (message == WM_GETOBJECT) {
    return 0;
  }
  if (g_view_proc == nullptr) {
    return ::DefWindowProc(hwnd, message, wparam, lparam);
  }
  return ::CallWindowProc(g_view_proc, hwnd, message, wparam, lparam);
}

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
  HWND view = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(view);
  if (view != nullptr) {
    // Diag: do not subclass the child view for now (A/B test)
    // g_view_proc = reinterpret_cast<WNDPROC>(
    //     ::SetWindowLongPtr(view, GWLP_WNDPROC,
    //                        reinterpret_cast<LONG_PTR>(GuardedViewProc)));
  }

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  LogWindowMessage(L"onCreate", 0, 0, 0);

  return true;
}

void FlutterWindow::OnDestroy() {
  LogWindowMessage(L"onDestroy", 0, 0, 0);
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Log only a few interesting messages; logging every message flushed to disk
  // synchronously stalls the UI thread.
  if (message == WM_ACTIVATEAPP || message == WM_GETOBJECT) {
    LogWindowMessage(L"in", message, wparam, lparam);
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
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
