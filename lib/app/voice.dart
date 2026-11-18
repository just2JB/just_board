import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 말로 일정 추가에 쓰는 받아 적기. 돈 드는 API 없이 기기에 있는 걸 쓴다.
///
/// 폰: 구글 받아 적기 창을 띄우고, 다 들으면 문장을 돌려준다.
/// 윈도우: 윈도우 음성 입력(Win+H)을 켠다. 커서가 있는 칸에 바로 받아 적어서
///   돌려주는 문장은 없다. 처음이면 윈도우 설정 > 시간 및 언어 > 음성에서 한국어를 받아야 한다.
class Voice {
  static const _channel = MethodChannel('just_board/voice');

  /// 테스트에서 바꿔 끼운다
  @visibleForTesting
  static Future<String?> Function()? debugListen;

  /// 폰처럼 문장을 돌려받는 방식인지 (아니면 칸에 직접 받아 적는다)
  static bool get returnsText =>
      debugListen != null || (!kIsWeb && Platform.isAndroid);

  static bool get available =>
      debugListen != null ||
      (!kIsWeb && (Platform.isAndroid || Platform.isWindows));

  /// 폰: 들은 문장 (취소하면 null). 윈도우: 음성 입력을 켜고 null.
  /// 못 쓰면 [VoiceUnavailable].
  static Future<String?> listen() async {
    final fake = debugListen;
    if (fake != null) return fake();
    try {
      if (Platform.isAndroid) {
        final text = await _channel.invokeMethod<String>('listen', {
          'prompt': '일정을 말해줘 · 내일 3시 동아리 회의',
        });
        final t = text?.trim();
        return t == null || t.isEmpty ? null : t;
      }
      if (Platform.isWindows) {
        await _channel.invokeMethod<void>('dictate');
        return null;
      }
    } on PlatformException catch (e) {
      throw VoiceUnavailable(e.message ?? '받아 적기를 못 켰어');
    } on MissingPluginException {
      throw const VoiceUnavailable('이 버전에서는 받아 적기를 못 써. 앱을 새로 받아줘');
    }
    throw const VoiceUnavailable('이 기기에서는 말로 추가를 못 써');
  }
}

class VoiceUnavailable implements Exception {
  const VoiceUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}
