#include "flutter_window.h"

#include <optional>
#include <shellapi.h>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;

bool SendUnicodeText(const std::string& utf8, bool append_enter) {
  if (utf8.empty()) {
    return false;
  }

  const int utf16Length = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
      static_cast<int>(utf8.size()), nullptr, 0);
  if (utf16Length <= 0) {
    return false;
  }

  std::vector<wchar_t> utf16(utf16Length);
  if (::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
                            static_cast<int>(utf8.size()), utf16.data(),
                            utf16Length) != utf16Length) {
    return false;
  }

  std::vector<INPUT> inputs;
  inputs.reserve(static_cast<size_t>(utf16Length) * 2 +
                 (append_enter ? 2 : 0));
  for (int i = 0; i < utf16Length; ++i) {
    INPUT down = {};
    down.type = INPUT_KEYBOARD;
    down.ki.wScan = static_cast<WORD>(utf16[i]);
    down.ki.dwFlags = KEYEVENTF_UNICODE;
    inputs.push_back(down);

    INPUT up = down;
    up.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
    inputs.push_back(up);
  }

  if (append_enter) {
    INPUT enter_down = {};
    enter_down.type = INPUT_KEYBOARD;
    enter_down.ki.wVk = VK_RETURN;
    inputs.push_back(enter_down);

    INPUT enter_up = enter_down;
    enter_up.ki.dwFlags = KEYEVENTF_KEYUP;
    inputs.push_back(enter_up);
  }

  const UINT sent = ::SendInput(static_cast<UINT>(inputs.size()),
                                inputs.data(), sizeof(INPUT));
  return sent == inputs.size();
}
}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  native_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "barcode_link/native",
          &flutter::StandardMethodCodec::GetInstance());
  native_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "sendText") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (arguments != nullptr) {
            const auto text_entry =
                arguments->find(flutter::EncodableValue("text"));
            const auto enter_entry =
                arguments->find(flutter::EncodableValue("appendEnter"));
            const auto* text =
                text_entry == arguments->end()
                    ? nullptr
                    : std::get_if<std::string>(&text_entry->second);
            const auto* append_enter =
                enter_entry == arguments->end()
                    ? nullptr
                    : std::get_if<bool>(&enter_entry->second);
            if (text == nullptr || append_enter == nullptr) {
              result->Error("invalid_argument",
                            "Text and appendEnter are required");
            } else if (SendUnicodeText(*text, *append_enter)) {
              result->Success(flutter::EncodableValue(true));
            } else {
              result->Success(flutter::EncodableValue(false));
            }
          } else {
            result->Error("invalid_argument",
                          "Text and appendEnter are required");
          }
        } else if (call.method_name() == "hideWindow") {
          ::ShowWindow(GetHandle(), SW_HIDE);
          result->Success();
        } else if (call.method_name() == "showWindow") {
          ::ShowWindow(GetHandle(), SW_RESTORE);
          ::SetForegroundWindow(GetHandle());
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  NOTIFYICONDATA nid = {};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kTrayMessage;
  nid.hIcon = ::LoadIcon(::GetModuleHandle(nullptr),
                         MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(nid.szTip, L"BarcodeLink Pro");
  ::Shell_NotifyIcon(NIM_ADD, &nid);

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  NOTIFYICONDATA nid = {};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayId;
  ::Shell_NotifyIcon(NIM_DELETE, &nid);
  native_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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

  if (message == kTrayMessage) {
    if (LOWORD(lparam) == WM_LBUTTONUP) {
      ::ShowWindow(GetHandle(), SW_RESTORE);
      ::SetForegroundWindow(GetHandle());
    } else if (LOWORD(lparam) == WM_RBUTTONUP) {
      POINT point;
      ::GetCursorPos(&point);
      HMENU menu = ::CreatePopupMenu();
      ::AppendMenu(menu, MF_STRING, 1,
                   L"\u0641\u062A\u062D \u0627\u0644\u062A\u0637\u0628\u064A\u0642");
      ::AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
      ::AppendMenu(menu, MF_STRING, 2,
                   L"\u0625\u063A\u0644\u0627\u0642 \u0627\u0644\u062A\u0637\u0628\u064A\u0642");
      ::AppendMenu(menu, MF_STRING, 3,
                   L"\u0639\u0646 \u0627\u0644\u062A\u0637\u0628\u064A\u0642");
      ::SetForegroundWindow(GetHandle());
      const UINT selected = ::TrackPopupMenu(
          menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, point.x, point.y, 0,
          GetHandle(), nullptr);
      ::DestroyMenu(menu);
      if (selected == 1) {
        ::ShowWindow(GetHandle(), SW_RESTORE);
        ::SetForegroundWindow(GetHandle());
      } else if (selected == 2) {
        ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
      } else if (selected == 3) {
        ::ShowWindow(GetHandle(), SW_RESTORE);
        ::SetForegroundWindow(GetHandle());
        if (native_channel_ != nullptr) {
          native_channel_->InvokeMethod(
              "showAbout",
              std::make_unique<flutter::EncodableValue>());
        }
      }
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
