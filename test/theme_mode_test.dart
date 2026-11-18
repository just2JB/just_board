import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/theme/app_theme.dart';
import 'package:just_board/theme/theme_mode.dart';
import 'package:just_board/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _gray(Color c) => c.r == c.g && c.g == c.b;

void main() {
  test('테마 버튼은 시스템 → 라이트 → 다크 → 시스템 순서로 돈다', () {
    expect(ThemeModeController.next(ThemeMode.system), ThemeMode.light);
    expect(ThemeModeController.next(ThemeMode.light), ThemeMode.dark);
    expect(ThemeModeController.next(ThemeMode.dark), ThemeMode.system);
  });

  test('고른 테마는 저장됐다가 다음에 켤 때 다시 읽힌다', () async {
    SharedPreferences.setMockInitialValues({});
    final t = ThemeModeController.instance;
    await t.load();
    expect(t.value, ThemeMode.system);
    await t.set(ThemeMode.dark);
    t.value = ThemeMode.system;
    await t.load();
    expect(t.value, ThemeMode.dark);
    await t.set(ThemeMode.system);
  });

  test('다크·라이트 모두 경고색 말고는 무채색', () {
    for (final c in [JbColors.dark, JbColors.light]) {
      for (final color in [
        c.background,
        c.card,
        c.divider,
        c.text,
        c.textMuted,
        c.accent,
      ]) {
        expect(_gray(color), isTrue, reason: '$color');
      }
    }
    for (final b in Brightness.values) {
      final s = buildTheme(b).colorScheme;
      expect(_gray(s.primary), isTrue);
      expect(_gray(s.onPrimary), isTrue);
    }
  });
}
