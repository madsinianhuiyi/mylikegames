#include "flutter_window.h"

#include <optional>
#include <vector>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <Xinput.h>
#include <mmsystem.h>

static int ReadPads() {
  int value = 0, count = 0;
  for (DWORD i = 0; i < XUSER_MAX_COUNT && count < 2; ++i) {
    XINPUT_STATE state{};
    if (XInputGetState(i, &state) != ERROR_SUCCESS) continue;
    const auto& p = state.Gamepad;
    const auto b = p.wButtons;
    int mask = 0;
    if ((b & XINPUT_GAMEPAD_DPAD_UP) || p.sThumbLY > 16000) mask |= 16;
    if ((b & XINPUT_GAMEPAD_DPAD_DOWN) || p.sThumbLY < -16000) mask |= 32;
    if ((b & XINPUT_GAMEPAD_DPAD_LEFT) || p.sThumbLX < -16000) mask |= 64;
    if ((b & XINPUT_GAMEPAD_DPAD_RIGHT) || p.sThumbLX > 16000) mask |= 128;
    if (b & XINPUT_GAMEPAD_A) mask |= 256;
    if (b & XINPUT_GAMEPAD_B) mask |= 1;
    if (b & XINPUT_GAMEPAD_X) mask |= 512;
    if (b & XINPUT_GAMEPAD_Y) mask |= 1024;
    if (b & XINPUT_GAMEPAD_START) mask |= 8;
    if (b & (XINPUT_GAMEPAD_BACK | XINPUT_GAMEPAD_LEFT_SHOULDER)) mask |= 4;
    if (b & XINPUT_GAMEPAD_RIGHT_SHOULDER) mask |= 2048;
    value |= mask << (16 * count++);
  }
  // WinMM exposes many XInput devices again, so use it only as a fallback.
  if (count) return value;
  const UINT devices = joyGetNumDevs();
  for (UINT i = 0; i < devices && count < 2; ++i) {
    JOYINFOEX p{};
    p.dwSize = sizeof(p);
    p.dwFlags = JOY_RETURNALL;
    if (joyGetPosEx(i, &p) != JOYERR_NOERROR) continue;
    int mask = 0;
    if (p.dwYpos < 16000 || p.dwPOV == JOY_POVFORWARD) mask |= 16;
    if (p.dwYpos > 49000 || p.dwPOV == JOY_POVBACKWARD) mask |= 32;
    if (p.dwXpos < 16000 || p.dwPOV == JOY_POVLEFT) mask |= 64;
    if (p.dwXpos > 49000 || p.dwPOV == JOY_POVRIGHT) mask |= 128;
    if (p.dwButtons & 1) mask |= 256;
    if (p.dwButtons & 2) mask |= 1;
    if (p.dwButtons & 4) mask |= 512;
    if (p.dwButtons & 8) mask |= 1024;
    if (p.dwButtons & 32) mask |= 2048;
    if (p.dwButtons & 64) mask |= 4;
    if (p.dwButtons & 128) mask |= 8;
    value |= mask << (16 * count++);
  }
  return value;
}


#include "flutter/generated_plugin_registrant.h"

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
  using Value = flutter::EncodableValue;
  flutter::MethodChannel<Value> channel(flutter_controller_->engine()->messenger(),
      "stararcade/desktop", &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([this](const flutter::MethodCall<Value>& call,
      std::unique_ptr<flutter::MethodResult<Value>> result) {
    if (call.method_name() == "cue" && call.arguments()) {
      // SND_ASYNC keeps this buffer until playback completes.
      static const auto wav = std::get<std::vector<uint8_t>>(*call.arguments());
      PlaySoundA(reinterpret_cast<LPCSTR>(wav.data()), nullptr,
                 SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
      result->Success();
    } else if (call.method_name() == "pads") {
      result->Success(Value(ReadPads()));
    } else if (call.method_name() == "fullscreen") {
      const bool enable = call.arguments() && std::get<bool>(*call.arguments());
      HWND window = GetHandle();
      if (enable && !window_style_) {
        normal_.length = sizeof(normal_);
        MONITORINFO monitor{};
        monitor.cbSize = sizeof(monitor);
        if (GetWindowPlacement(window, &normal_) && GetMonitorInfo(
            MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor)) {
          window_style_ = GetWindowLongPtr(window, GWL_STYLE);
          SetWindowLongPtr(window, GWL_STYLE, window_style_ & ~WS_OVERLAPPEDWINDOW);
          const RECT& r = monitor.rcMonitor;
          SetWindowPos(window, HWND_TOP, r.left, r.top, r.right - r.left,
              r.bottom - r.top, SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
        }
      } else if (!enable && window_style_) {
        SetWindowLongPtr(window, GWL_STYLE, window_style_);
        SetWindowPlacement(window, &normal_);
        SetWindowPos(window, nullptr, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE |
            SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
        window_style_ = 0;
      }
      result->Success(Value(window_style_ != 0));
    } else {
      result->NotImplemented();
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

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

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
