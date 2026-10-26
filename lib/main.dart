import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'app/tray.dart';
import 'app/window_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await WindowModeController.instance.applyInitial();
  await AppTray().init();
  runApp(const JustBoardApp());
}
