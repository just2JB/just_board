import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tray_manager/tray_manager.dart';

import '../data/remote.dart';

/// 켤 때 새 버전이 있는지 보고 있으면 바꾼다.
///
/// 새 버전은 노트북에서 release.ps1이 Supabase 저장소 app-updates에 올린다:
///   latest.json  {"build": 123, "windows": "windows-123.zip", "android": "android-123.apk"}
/// 윈도우: 받아서 압축을 풀어 지금 폴더에 덮어쓰고 다시 켠다 (묻지 않음).
/// 폰: 받아서 설치 화면을 띄운다 (안드로이드는 설치를 한 번 눌러줘야 한다).
///
/// release.ps1로 빌드한 앱에만 APP_BUILD가 들어 있다. 그냥 flutter run/build로
/// 만든 앱(0)은 확인하지 않아서, 개발 중에 덮어써지지 않는다.
class Updater {
  static const build = int.fromEnvironment('APP_BUILD');
  static const bucket = 'app-updates';
  static const _android = MethodChannel('just_board/update');

  /// 윈도우에서 같은 버전으로 두 번 바꾸지 않게 (실패해서 켤 때마다 도는 걸 막는다)
  static const _triedKey = 'update.tried';

  static Future<void> checkOnLaunch() async {
    if (build == 0 || !Remote.signedIn) return;
    if (!Platform.isWindows && !Platform.isAndroid) return;
    try {
      final store = Supabase.instance.client.storage.from(bucket);
      final manifest =
          jsonDecode(utf8.decode(await store.download('latest.json')))
              as Map<String, dynamic>;
      final file = updateFile(
        manifest,
        current: build,
        platform: Platform.isWindows ? 'windows' : 'android',
      );
      if (file == null) return;
      final next = manifest['build'] as int;

      final prefs = await SharedPreferences.getInstance();
      if (Platform.isWindows && prefs.getInt(_triedKey) == next) return;

      final bytes = await store.download(file);
      if (Platform.isWindows) {
        await prefs.setInt(_triedKey, next);
        await _applyWindows(bytes);
      } else {
        await _applyAndroid(bytes);
      }
    } catch (e) {
      // 인터넷이 없거나 아직 올린 게 없으면 그냥 지금 버전으로 쓴다
      debugPrint('update check: $e');
    }
  }

  static Future<void> _applyWindows(Uint8List zip) async {
    final exe = Platform.resolvedExecutable;
    final tmp = await Directory.systemTemp.createTemp('just_board_update');
    final zipFile = File('${tmp.path}\\update.zip');
    await zipFile.writeAsBytes(zip, flush: true);
    final script = File('${tmp.path}\\apply.ps1');
    await script.writeAsString(windowsApplyScript, flush: true);
    await Process.start('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      script.path,
      '-ProcId',
      '$pid',
      '-Zip',
      zipFile.path,
      '-Dir',
      File(exe).parent.path,
      '-Exe',
      exe,
    ], mode: ProcessStartMode.detached);
    // 트레이 아이콘을 치우고 나간다. 스크립트가 이 프로세스가 끝나길 기다렸다 덮어쓴다.
    await trayManager.destroy();
    exit(0);
  }

  static Future<void> _applyAndroid(Uint8List apk) async {
    final dir = await _android.invokeMethod<String>('updateDir');
    final file = File('$dir/update.apk');
    await file.writeAsBytes(apk, flush: true);
    await _android.invokeMethod('install', {'path': file.path});
  }
}

/// 받을 파일 이름. 새 버전이 아니거나 이 기기용 파일이 없으면 null.
@visibleForTesting
String? updateFile(
  Map<String, dynamic> manifest, {
  required int current,
  required String platform,
}) {
  final next = manifest['build'];
  final file = manifest[platform];
  if (next is! int || next <= current) return null;
  if (file is! String || file.isEmpty) return null;
  return file;
}

/// 앱이 꺼지길 기다렸다가 새 파일을 덮어쓰고 다시 켠다.
/// 실패해도 마지막에 앱은 다시 켠다 (예전 버전이라도).
const windowsApplyScript = r'''
param([int]$ProcId, [string]$Zip, [string]$Dir, [string]$Exe)
try {
  try { Wait-Process -Id $ProcId -Timeout 30 -ErrorAction Stop } catch {}
  $out = Join-Path (Split-Path $Zip) 'files'
  Expand-Archive -LiteralPath $Zip -DestinationPath $out -Force
  for ($i = 0; $i -lt 10; $i++) {
    try {
      Copy-Item -Path (Join-Path $out '*') -Destination $Dir -Recurse -Force -ErrorAction Stop
      break
    } catch { Start-Sleep -Seconds 1 }
  }
} finally {
  Start-Process -FilePath $Exe
}
''';
