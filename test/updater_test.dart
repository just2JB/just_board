import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/app/updater.dart';

void main() {
  test('그냥 빌드한 앱은 업데이트를 확인하지 않는다', () {
    expect(Updater.build, 0);
  });

  test('새 버전일 때만 이 기기용 파일을 고른다', () {
    final m = {
      'build': 120,
      'windows': 'windows-120.zip',
      'android': 'android-120.apk',
    };
    expect(updateFile(m, current: 118, platform: 'windows'), 'windows-120.zip');
    expect(updateFile(m, current: 118, platform: 'android'), 'android-120.apk');
    expect(updateFile(m, current: 120, platform: 'windows'), isNull);
    expect(updateFile(m, current: 125, platform: 'android'), isNull);
    expect(
      updateFile({'build': 130}, current: 120, platform: 'android'),
      isNull,
      reason: '폰 파일 없이 윈도우만 올린 경우',
    );
    expect(updateFile({}, current: 1, platform: 'windows'), isNull);
  });

  test('윈도우 적용 스크립트는 실패해도 앱을 다시 켠다', () {
    expect(windowsApplyScript, contains('finally'));
    expect(windowsApplyScript, contains(r'Start-Process -FilePath $Exe'));
  });
}
