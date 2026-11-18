import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 다크 · 라이트 · 시스템 따라가기. 고른 값은 기기에 저장한다.
/// 처음에는 윈도우/안드로이드 설정을 따라간다.
class ThemeModeController extends ValueNotifier<ThemeMode> {
  ThemeModeController._() : super(ThemeMode.system);

  static final instance = ThemeModeController._();
  static const _key = 'theme_mode';

  /// 앱이 뜨기 전에 한 번 읽는다. 실패하면 시스템 설정 그대로
  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      value = _parse(p.getString(_key));
    } catch (_) {}
  }

  /// 시스템 → 라이트 → 다크 → 시스템 순서로 돈다
  Future<void> cycle() => set(next(value));

  Future<void> set(ThemeMode mode) async {
    value = mode;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, mode.name);
    } catch (_) {}
  }

  static ThemeMode next(ThemeMode m) => switch (m) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  };

  static ThemeMode _parse(String? s) => ThemeMode.values.firstWhere(
    (m) => m.name == s,
    orElse: () => ThemeMode.system,
  );

  static IconData iconOf(ThemeMode m) => switch (m) {
    ThemeMode.system => Icons.brightness_auto_outlined,
    ThemeMode.light => Icons.light_mode_outlined,
    ThemeMode.dark => Icons.dark_mode_outlined,
  };

  /// 버튼에 마우스를 올리면 지금 상태와 누르면 바뀔 상태를 보여 준다
  static String labelOf(ThemeMode m) {
    String name(ThemeMode m) => switch (m) {
      ThemeMode.system => '시스템 설정 따라가기',
      ThemeMode.light => '라이트 모드',
      ThemeMode.dark => '다크 모드',
    };
    return '${name(m)} (누르면 ${name(next(m))})';
  }
}
