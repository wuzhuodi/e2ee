#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>
#include <string>

#include "win32_window.h"

inline constexpr wchar_t kSingleInstanceMutexName[] =
    L"Local\\com.example.e2ee_app.SingleInstanceMutex";
inline constexpr wchar_t kShowExistingInstanceMsgName[] =
    L"com.example.e2ee_app.ShowExistingInstance";
inline constexpr wchar_t kAppWindowClassName[] =
    L"FLUTTER_RUNNER_WIN32_WINDOW";
inline constexpr wchar_t kAppWindowTitle[] = L"Qivern";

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
  void InitTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayMenu(HWND hwnd);
  void RestoreFromTray(HWND hwnd);
  bool ApplyScreenCaptureProtection(HWND hwnd, bool block);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Channel allowing Dart (e.g. notification click) to restore the hidden window.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      screen_security_channel_;

  NOTIFYICONDATAW tray_icon_{};
  bool tray_icon_added_ = false;
  bool allow_exit_ = false;
  // true: close button hides to tray (keeps receiving notifications);
  // false: close button exits the application.
  bool close_to_tray_ = true;
  // true: prevent screenshots & screen recording via SetWindowDisplayAffinity.
  bool block_screen_capture_ = true;
  UINT taskbar_created_msg_ = 0;
  UINT show_existing_msg_ = 0;
  std::wstring tray_show_label_ = L"\u663e\u793a\u4e3b\u7a97\u53e3";
  std::wstring tray_exit_label_ = L"\u9000\u51fa\u7a0b\u5e8f";
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
