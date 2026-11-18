#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

// 앱을 한 번 더 켜려고 할 때 두 번째 프로세스가 이미 떠 있는 창에 보내는 신호.
// 이름이 같으면 어느 프로세스에서 등록해도 같은 번호가 나온다.
inline UINT ActivateExistingMessage() {
  static const UINT message = ::RegisterWindowMessage(L"JUST_BOARD_ACTIVATE");
  return message;
}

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

  // 두 번째 실행 신호를 Dart 쪽(대시보드 열기)으로 넘기는 통로
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      instance_channel_;

  // 말로 일정 추가: 윈도우 음성 입력(Win+H)을 켜는 통로 (lib/app/voice.dart)
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      voice_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
