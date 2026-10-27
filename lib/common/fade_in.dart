import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// 처음 그려질 때 살짝 떠오르며 나타난다. 이전 내용은 겹치지 않고 바로 사라진다.
/// key를 바꾸면(예: 다른 달, 다른 날) 새로 나타난다.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: JbMotion.of(context, JbMotion.memo),
    curve: JbMotion.curve,
    child: child,
    builder: (context, t, child) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, (1 - t) * 4), child: child),
    ),
  );
}
