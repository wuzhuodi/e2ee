#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "win32_window.h"

inline constexpr wchar_t kSingleInstanceMutexName[] =
    L"Local\\com.example.e2ee_admin.SingleInstanceMutex";
inline constexpr wchar_t kShowExistingInstanceMsgName[] =
    L"com.example.e2ee_admin.ShowExistingInstance";
inline constexpr wchar_t kAppWindowClassName[] =
    L"FLUTTER_RUNNER_WIN32_WINDOW";
inline constexpr wchar_t kAppWindowTitle[] = L"Qivern Server Admin";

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
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  UINT show_existing_msg_ = 0;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
