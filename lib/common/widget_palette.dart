import 'package:flutter/material.dart';

/// 위젯 배경색 · 포인트 색 목록. 폰 홈 화면 위젯과 노트북 위젯이 같은 색을 쓴다.
/// 배경은 어두운 색만 둔다 (위젯 글자가 밝은색이라)
abstract final class WidgetPalette {
  static const backgrounds = [
    '#151515', // 기본 (앱 카드색)
    '#000000',
    '#1E1B2E',
    '#10202A',
    '#13241C',
    '#2A1A1A',
  ];

  static const accents = [
    '#F2F2F2', // 기본 (흑백 테마의 흰색): 위에 얹는 글자는 어둡게
    '#A78BFA', // 예전 기본 (메타몽 퍼플)
    '#60A5FA',
    '#34D399',
    '#F87171',
    '#2B8FC4', // 어두운 하늘색
    '#6D4FC2', // 진보라
    '#1F7A6B', // 진청록
    '#1E4FA8', // 진한 청색
    '#CFE8F7', // 하얀색에 가까운 하늘색
  ];

  static Color parse(String hex) =>
      Color(int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000);

  static String hexOf(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// 이 색 위에 얹을 글자색: 밝은 포인트 색이면 어둡게
  static Color onColor(Color c) =>
      c.computeLuminance() > 0.5 ? const Color(0xFF111113) : Colors.white;
}
