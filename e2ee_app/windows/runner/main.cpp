#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

struct ScopedHandle {
  explicit ScopedHandle(HANDLE handle) : handle_(handle) {}
  ~ScopedHandle() {
    if (handle_ != nullptr) {
      ::CloseHandle(handle_);
    }
  }
  ScopedHandle(const ScopedHandle&) = delete;
  ScopedHandle& operator=(const ScopedHandle&) = delete;

  HANDLE handle_ = nullptr;
};

void ActivateExistingInstance() {
  UINT show_msg = ::RegisterWindowMessageW(kShowExistingInstanceMsgName);
  HWND existing_hwnd = nullptr;
  // Retry briefly in case the first instance is still creating its window.
  for (int attempt = 0; attempt < 20; ++attempt) {
    existing_hwnd = ::FindWindowW(kAppWindowClassName, kAppWindowTitle);
    if (existing_hwnd != nullptr) {
      break;
    }
    ::Sleep(50);
  }
  if (existing_hwnd == nullptr) {
    return;
  }
  DWORD existing_pid = 0;
  ::GetWindowThreadProcessId(existing_hwnd, &existing_pid);
  if (existing_pid != 0) {
    ::AllowSetForegroundWindow(existing_pid);
  }
  if (show_msg != 0) {
    ::PostMessageW(existing_hwnd, show_msg, 0, 0);
  } else {
    if (::IsIconic(existing_hwnd)) {
      ::ShowWindow(existing_hwnd, SW_RESTORE);
    }
    ::ShowWindow(existing_hwnd, SW_SHOW);
    ::SetForegroundWindow(existing_hwnd);
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Enforce a single running instance per Windows login session.
  ScopedHandle single_instance_mutex(
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutexName));
  if (single_instance_mutex.handle_ != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    ActivateExistingInstance();
    return EXIT_SUCCESS;
  }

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
  if (!window.Create(kAppWindowTitle, origin, size)) {
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
