import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'app/platform.dart';
import 'app/tray.dart';
import 'app/window_mode.dart';
import 'data/remote.dart';
import 'data/sample_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 폰에는 창과 트레이가 없다
  if (isDesktop) {
    await windowManager.ensureInitialized();
    await WindowModeController.instance.applyInitial();
    await AppTray().init();
  }
  // 저장된 로그인 상태만 읽고(네트워크 없음) 데이터는 뜬 다음에 받는다
  await Remote.init();
  SampleData.instance.startClock();
  runApp(const JustBoardApp());
  unawaited(SampleData.instance.start());
}
