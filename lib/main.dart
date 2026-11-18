import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'app/platform.dart';
import 'app/tray.dart';
import 'app/updater.dart';
import 'app/window_mode.dart';
import 'data/remote.dart';
import 'data/sample_data.dart';
import 'mobile/home_widget_sync.dart';
import 'theme/theme_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 폰에는 창과 트레이가 없다
  if (isDesktop) {
    await windowManager.ensureInitialized();
    await WindowModeController.instance.loadLook();
    await WindowModeController.instance.applyInitial();
    await AppTray().init();
    // 이미 켜져 있는데 또 실행하면 새 창 대신 여기로 신호가 온다 (windows/runner)
    const MethodChannel('just_board/instance').setMethodCallHandler((
      call,
    ) async {
      if (call.method == 'activate') {
        await WindowModeController.instance.bringToFront();
      }
    });
  }
  // 저장된 로그인 상태만 읽고(네트워크 없음) 데이터는 뜬 다음에 받는다
  await Remote.init();
  // 첫 화면부터 고른 테마로 (안 읽히면 시스템 설정)
  await ThemeModeController.instance.load();
  SampleData.instance.startClock();
  runApp(const JustBoardApp());
  // 폰 홈 화면 위젯에 오늘 일정 · 할 일을 넘긴다 (안드로이드만).
  // 데이터를 다 받은 다음에 켜야 위젯에서 체크한 할 일을 찾을 수 있다
  unawaited(SampleData.instance.start().whenComplete(HomeWidgetSync.start));
  // 새 버전이 있으면 받아서 바꾼다 (release.ps1로 만든 앱만)
  unawaited(Updater.checkOnLaunch());
}
