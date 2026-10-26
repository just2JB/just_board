import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 대시보드의 카드 한 칸. [header]가 없으면 [title]을 제목으로 쓴다.
class DashCard extends StatelessWidget {
  const DashCard({super.key, this.title, this.header, required this.child});

  final String? title;
  final Widget? header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(JbSpace.l),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(JbRadius.card),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header ?? Text(title ?? '', style: JbText.cardTitle),
          const SizedBox(height: JbSpace.m),
          child,
        ],
      ),
    );
  }
}
