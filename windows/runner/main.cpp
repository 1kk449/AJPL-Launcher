#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <stdio.h>
#include <strsafe.h>

#include "flutter_window.h"
#include "utils.h"

// Temporary guard: log the last window message and the faulting address when
// the engine raises a native exception, and keep the process alive instead of
// letting Windows terminate it.
static void LogFault(EXCEPTION_POINTERS* info, const MSG& msg) {
  FILE* file = nullptr;
  wchar_t appdata[MAX_PATH] = {0};
  wchar_t path[MAX_PATH] = {0};
  if (::GetEnvironmentVariableW(L"APPDATA", appdata, MAX_PATH) == 0) return;
  if (FAILED(StringCchPrintf(path, MAX_PATH, L"%s\\AJPL\\Logs\\winmsg_%lu.log",
                             appdata, ::GetCurrentProcessId())))
    return;
  _wfopen_s(&file, path, L"a");
  if (file == nullptr) return;

  const DWORD code = info->ExceptionRecord->ExceptionCode;
  const ULONG_PTR addr = (ULONG_PTR)info->ExceptionRecord->ExceptionAddress;
  const ULONG_PTR arg0 =
      info->ExceptionRecord->NumberParameters > 0
          ? info->ExceptionRecord->ExceptionInformation[0]
          : 0;
  const ULONG_PTR arg1 =
      info->ExceptionRecord->NumberParameters > 1
          ? info->ExceptionRecord->ExceptionInformation[1]
          : 0;
  SYSTEMTIME st;
  ::GetLocalTime(&st);
  fprintf(file,
          "%02u:%02u:%02u.%03u [fault] code=0x%08lX addr=0x%llX kind=%llu "
          "target=0x%llX msg=0x%04X w=%llu l=%lld\n",
          st.wHour, st.wMinute, st.wSecond, st.wMilliseconds, code,
          (unsigned long long)addr, (unsigned long long)arg0,
          (unsigned long long)arg1, msg.message, (unsigned long long)msg.wParam,
          (long long)msg.lParam);
  fflush(file);
  fclose(file);
}

static int FilterFault(EXCEPTION_POINTERS* info, const MSG& msg) {
  LogFault(info, msg);
  return EXCEPTION_EXECUTE_HANDLER;
}

// Kept free of objects that need unwinding so SEH can be used inside.
static void RunMessageLoop() {
  ::MSG msg = {};
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    __try {
      ::DispatchMessage(&msg);
    } __except (FilterFault(GetExceptionInformation(), msg)) {
      // Swallow the engine fault so the launcher window survives.
    }
  }
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"ajpl_launcher", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  RunMessageLoop();

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
