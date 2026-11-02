import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// 그날 일정이 몇 개냐에 따라 달력 점을 진하게.
/// 1개면 옅게, [busyFull]개 이상이면 글자색만큼 진하다. 없으면 투명.
const busyFull = 5;

double busyLevel(int count) {
  if (count <= 0) return 0;
  final t = (count.clamp(1, busyFull) - 1) / (busyFull - 1);
  return 0.3 + 0.7 * t;
}

Color busyDotColor(JbColors c, int count) => count <= 0
    ? Colors.transparent
    : c.text.withValues(alpha: busyLevel(count));
