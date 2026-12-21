import 'package:flutter/material.dart';

import '../app/platform.dart';
import '../data/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 메모 목록에서 보고 있는 태그. null이면 전체.
/// 폰 메모 탭과 노트북 메모 칸이 같이 쓴다
final noteFilter = ValueNotifier<String?>(null);

/// 태그로 거른 메모. [tag]가 null이면 그대로
List<Note> filterByTag(List<Note> notes, String? tag) =>
    tag == null ? notes : notes.where((n) => n.tag == tag).toList();

/// 태그 고르기 한 줄. 고른 것만 채워진 흑백 알약 모양.
/// [withAll]이면 맨 앞에 "전체"가 붙고, 그걸 고르면 null을 넘긴다.
class TagChips extends StatelessWidget {
  const TagChips({
    super.key,
    required this.selected,
    required this.onPick,
    this.withAll = false,
  });

  final String? selected;
  final ValueChanged<String?> onPick;
  final bool withAll;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: JbSpace.xs,
      runSpacing: JbSpace.xs,
      children: [
        if (withAll)
          _Chip(label: '전체', on: selected == null, onTap: () => onPick(null)),
        for (final t in Note.tags)
          _Chip(
            key: ValueKey('tag-$t'),
            label: t,
            on: selected == t,
            onTap: () => onPick(t),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // 폰은 손가락으로 누르니 더 크게 (높이 36, 누르는 칸 44)
    final touch = !isDesktop;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: touch ? 4 : 0),
          // alignment를 주면 칩이 한 줄을 꽉 채워서, 글자 폭만큼만 차지하게 감싼다
          child: AnimatedContainer(
            duration: JbMotion.of(context, JbMotion.dot),
            curve: JbMotion.curve,
            height: touch ? 36 : 28,
            padding: EdgeInsets.symmetric(horizontal: touch ? 14 : 10),
            decoration: BoxDecoration(
              color: on ? c.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: on ? c.accent : c.divider),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: JbText.body.copyWith(
                  color: on ? c.background : c.textMuted,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
