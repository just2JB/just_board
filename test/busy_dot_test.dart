import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/busy_dot.dart';
import 'package:just_board/theme/tokens.dart';

void main() {
  test('일정이 많을수록 점이 진해진다', () {
    expect(busyLevel(0), 0);
    expect(busyLevel(1), closeTo(0.3, 1e-9));
    for (var n = 1; n < busyFull; n++) {
      expect(busyLevel(n + 1), greaterThan(busyLevel(n)));
    }
    expect(busyLevel(busyFull), closeTo(1, 1e-9));
    expect(busyLevel(busyFull + 3), closeTo(1, 1e-9));
  });

  test('일정 없는 날은 점이 보이지 않는다', () {
    expect(busyDotColor(JbColors.dark, 0), Colors.transparent);
  });
}
