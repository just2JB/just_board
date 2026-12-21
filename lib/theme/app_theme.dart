import 'package:flutter/material.dart';

import 'tokens.dart';

/// 글자 크기: 제목 20 / 카드 제목 14 굵게 / 본문 13 / 보조 11.5.
/// 숫자는 폭을 고정해서 시계나 D-day가 흔들리지 않게 한다.
abstract final class JbText {
  static const _tabular = [FontFeature.tabularFigures()];

  static const title = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
  );
  static const cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    fontFeatures: _tabular,
  );
  static const body = TextStyle(fontSize: 13, fontFeatures: _tabular);
  static const caption = TextStyle(fontSize: 11.5, fontFeatures: _tabular);

  /// D-day 숫자 전용 픽셀 폰트
  static const pixel = TextStyle(fontFamily: 'Galmuri11', fontSize: 12);
}

/// 폰 글자 배율. 노트북 기준(본문 13)으로 맞춘 글자가 폰에서는 작아서
/// 폰 앱 전체를 15% 키운다 (본문 13 → 15). 기기 글자 크기를 더 키워 뒀으면 그걸 따른다
const phoneTextScale = 1.15;

/// 폰에서 MaterialApp.builder로 감싼다. 아래에 뜨는 창(시트, 스낵바)까지 같이 커진다
Widget phoneText(BuildContext context, Widget? child) =>
    MediaQuery.withClampedTextScaling(
      minScaleFactor: phoneTextScale,
      child: child ?? const SizedBox.shrink(),
    );

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? JbColors.dark : JbColors.light;
  // 머티리얼 기본 색은 보라 계열이라, 달력 고르기·스위치·글 선택 같은 기본 위젯도
  // 흑백으로 보이게 무채색 팔레트에서 시작한다
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF808080),
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        primary: c.accent,
        onPrimary: c.background,
        surface: c.card,
        onSurface: c.text,
        onSurfaceVariant: c.textMuted,
        outline: c.divider,
        error: c.warning,
      );
  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Pretendard',
    useMaterial3: true,
  );

  return base.copyWith(
    scaffoldBackgroundColor: c.background,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.text.withValues(alpha: 0.25),
      selectionHandleColor: c.accent,
    ),
    dividerColor: c.divider,
    textTheme: base.textTheme.apply(bodyColor: c.text, displayColor: c.text),
    // 그림자와 물결 효과는 쓰지 않는다
    splashFactory: NoSplash.splashFactory,
    extensions: [c],
  );
}
