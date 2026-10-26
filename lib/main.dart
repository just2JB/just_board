import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'app/tray.dart';
import 'app/window_mode.dart';
import 'data/sample_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await WindowModeController.instance.applyInitial();
  await AppTray().init();
  SampleData.instance.startClock();
  runApp(const JustBoardApp());
}
