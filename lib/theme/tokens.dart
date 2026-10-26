import 'package:flutter/material.dart';

/// 톤앤매너 문서의 색을 그대로 옮긴 값.
/// 화면에서는 `context.colors.accent`처럼 꺼내 쓴다.
@immutable
class JbColors extends ThemeExtension<JbColors> {
  const JbColors({
    required this.background,
    required this.card,
    required this.divider,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.warning,
  });

  final Color background;
  final Color card;
  final Color divider;
  final Color text;
  final Color textMuted;
  final Color accent;
  final Color warning;

  static const dark = JbColors(
    background: Color(0xFF0B0B0C),
    card: Color(0xFF151517),
    divider: Color(0xFF26262A),
    text: Color(0xFFF2F2F2),
    textMuted: Color(0xFF8A8A90),
    accent: Color(0xFFA78BFA), // 메타몽 퍼플
    warning: Color(0xFFFF5A1F),
  );

  // 밝은 배경에서는 같은 퍼플이 흐려 보여서 한 톤 진하게
  static const light = JbColors(
    background: Color(0xFFFAFAFA),
    card: Color(0xFFFFFFFF),
    divider: Color(0xFFE6E6E8),
    text: Color(0xFF111113),
    textMuted: Color(0xFF6B6B72),
    accent: Color(0xFF7C5CE0),
    warning: Color(0xFFE04A12),
  );

  @override
  JbColors copyWith({
    Color? background,
    Color? card,
    Color? divider,
    Color? text,
    Color? textMuted,
    Color? accent,
    Color? warning,
  }) {
    return JbColors(
      background: background ?? this.background,
      card: card ?? this.card,
      divider: divider ?? this.divider,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      warning: warning ?? this.warning,
    );
  }

  @override
  JbColors lerp(JbColors? other, double t) {
    if (other == null) return this;
    return JbColors(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

/// 간격은 4의 배수만 쓴다.
abstract final class JbSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
}

abstract final class JbRadius {
  static const double card = 12;
  static const double button = 8;
}

/// 모션은 300ms를 넘지 않고, 곡선은 ease-out 하나만 쓴다.
abstract final class JbMotion {
  static const Duration check = Duration(milliseconds: 200);
  static const Duration resize = Duration(milliseconds: 220);
  static const Duration open = Duration(milliseconds: 250);
  static const Duration dot = Duration(milliseconds: 150);
  static const Duration memo = Duration(milliseconds: 180);
  static const Curve curve = Curves.easeOutCubic;

  /// 윈도우에서 애니메이션 효과를 끄면 앱도 따라 끈다.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;
}

extension JbThemeX on BuildContext {
  JbColors get colors => Theme.of(this).extension<JbColors>()!;
}
