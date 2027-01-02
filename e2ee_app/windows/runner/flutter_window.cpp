#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayIconId = 1;
constexpr UINT kWmTrayIcon = WM_APP + 1;
constexpr UINT kIdmTrayShow = 1001;
constexpr UINT kIdmTrayExit = 1002;

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int len = MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), len);
  return out;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::InitTrayIcon() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  tray_icon_ = {};
  tray_icon_.cbSize = sizeof(NOTIFYICONDATAW);
  tray_icon_.hWnd = hwnd;
  tray_icon_.uID = kTrayIconId;
  tray_icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_icon_.uCallbackMessage = kWmTrayIcon;
  tray_icon_.hIcon =
      LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  // Tooltip: application display name.
  wcsncpy_s(tray_icon_.szTip, L"Qivern", _TRUNCATE);
  tray_icon_added_ = Shell_NotifyIconW(NIM_ADD, &tray_icon_) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (tray_icon_added_) {
    Shell_NotifyIconW(NIM_DELETE, &tray_icon_);
    tray_icon_added_ = false;
  }
}

void FlutterWindow::RestoreFromTray(HWND hwnd) {
  if (!hwnd) return;
  if (IsIconic(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  }
  ShowWindow(hwnd, SW_SHOW);
  SetForegroundWindow(hwnd);
  // Re-assert display affinity after restoring from tray to prevent capture leak.
  ApplyScreenCaptureProtection(hwnd, block_screen_capture_);
}

bool FlutterWindow::ApplyScreenCaptureProtection(HWND hwnd, bool block) {
  if (!hwnd) return false;
  if (!block) {
    return SetWindowDisplayAffinity(hwnd, WDA_NONE) == TRUE;
  }
  // WDA_EXCLUDEFROMCAPTURE (0x00000011) requires Windows 10 2004+; fall back to WDA_MONITOR.
  constexpr DWORD kWdaExcludeFromCapture = 0x00000011;
  if (SetWindowDisplayAffinity(hwnd, kWdaExcludeFromCapture) == TRUE) {
    return true;
  }
  return SetWindowDisplayAffinity(hwnd, WDA_MONITOR) == TRUE;
}

void FlutterWindow::ShowTrayMenu(HWND hwnd) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kIdmTrayShow, tray_show_label_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kIdmTrayExit, tray_exit_label_.c_str());
  SetMenuDefaultItem(menu, kIdmTrayShow, FALSE);

  POINT pt;
  GetCursorPos(&pt);
  SetForegroundWindow(hwnd);
  UINT cmd = TrackPopupMenu(menu,
                            TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                            pt.x, pt.y, 0, hwnd, nullptr);
  PostMessage(hwnd, WM_NULL, 0, 0);
  DestroyMenu(menu);

  if (cmd == kIdmTrayShow) {
    RestoreFromTray(hwnd);
  } else if (cmd == kIdmTrayExit) {
    allow_exit_ = true;
    RemoveTrayIcon();
    DestroyWindow(hwnd);
  }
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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.example.e2ee_app/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "showWindow") {
          RestoreFromTray(GetHandle());
          result->Success();
        } else if (call.method_name() == "setCloseToTray") {
          const auto* args = call.arguments();
          if (args) {
            if (const auto* value = std::get_if<bool>(args)) {
              close_to_tray_ = *value;
            }
          }
          result->Success();
        } else if (call.method_name() == "setTrayLabels") {
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it_show = map->find(flutter::EncodableValue("show"));
            if (it_show != map->end()) {
              if (const auto* s = std::get_if<std::string>(&it_show->second)) {
                auto wide = Utf8ToWide(*s);
                if (!wide.empty()) tray_show_label_ = std::move(wide);
              }
            }
            auto it_exit = map->find(flutter::EncodableValue("exit"));
            if (it_exit != map->end()) {
              if (const auto* s = std::get_if<std::string>(&it_exit->second)) {
                auto wide = Utf8ToWide(*s);
                if (!wide.empty()) tray_exit_label_ = std::move(wide);
              }
            }
          }
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  screen_security_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "io.github.wuzhuodi.e2ee/screen_security",
          &flutter::StandardMethodCodec::GetInstance());
  screen_security_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "applyScreenSecurity") {
          bool prevent_ss = true;
          bool prevent_sr = true;
          if (const auto* map =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it_ss = map->find(flutter::EncodableValue("preventScreenshot"));
            if (it_ss != map->end()) {
              if (const auto* v = std::get_if<bool>(&it_ss->second)) {
                prevent_ss = *v;
              }
            }
            auto it_sr =
                map->find(flutter::EncodableValue("preventScreenRecording"));
            if (it_sr != map->end()) {
              if (const auto* v = std::get_if<bool>(&it_sr->second)) {
                prevent_sr = *v;
              }
            }
          }
          block_screen_capture_ = prevent_ss || prevent_sr;
          bool ok = ApplyScreenCaptureProtection(GetHandle(),
                                                 block_screen_capture_);
          result->Success(flutter::EncodableValue(ok));
        } else {
          result->NotImplemented();
        }
      });

  // Apply default capture protection immediately on window creation.
  ApplyScreenCaptureProtection(GetHandle(), block_screen_capture_);

  taskbar_created_msg_ = RegisterWindowMessageW(L"TaskbarCreated");
  show_existing_msg_ = RegisterWindowMessageW(kShowExistingInstanceMsgName);
  InitTrayIcon();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  window_channel_ = nullptr;
  screen_security_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Handle TaskbarCreated (e.g. after explorer.exe restarts).
  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    InitTrayIcon();
    return 0;
  }

  // Handle activation request from a second launched instance.
  if (show_existing_msg_ != 0 && message == show_existing_msg_) {
    RestoreFromTray(hwnd);
    return 0;
  }

  // Intercept window close button: minimize to system tray (default) or exit
  // the application according to the user's preference.
  if (message == WM_CLOSE && !allow_exit_) {
    if (close_to_tray_) {
      ShowWindow(hwnd, SW_HIDE);
      return 0;
    }
    allow_exit_ = true;
    RemoveTrayIcon();
  }

  // Allow Windows logoff/shutdown to exit cleanly only when the session is actually ending.
  if (message == WM_ENDSESSION && wparam == TRUE) {
    allow_exit_ = true;
    RemoveTrayIcon();
  }

  if (message == kWmTrayIcon) {
    switch (LOWORD(lparam)) {
      case WM_LBUTTONUP:
      case WM_LBUTTONDBLCLK:
        RestoreFromTray(hwnd);
        return 0;
      case WM_RBUTTONUP:
      case WM_CONTEXTMENU:
        ShowTrayMenu(hwnd);
        return 0;
    }
    return 0;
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
      if (flutter_controller_) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
    case WM_DISPLAYCHANGE:
    case WM_DWMCOMPOSITIONCHANGED:
      ApplyScreenCaptureProtection(hwnd, block_screen_capture_);
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
