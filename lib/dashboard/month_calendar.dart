import 'package:flutter/material.dart';

import '../app/platform.dart';
import '../common/busy_dot.dart';
import '../common/dash_card.dart';
import '../common/fade_in.dart';
import '../common/live.dart';
import '../common/swipe_nav.dart';
import '../common/tap_target.dart';
import '../data/app_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 미니 달력. 일정 있는 날은 점(일정이 많을수록 진하게), D-day는 강조색 점.
/// 날짜를 누르면 일정 카드가 그날로 넘어간다.
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({super.key});

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
  late DateTime _month = _firstOf(AppData.instance.selectedDay);

  static DateTime _firstOf(DateTime d) => DateTime(d.year, d.month);

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  DateTime? _lastSelected;

  @override
  Widget build(BuildContext context) =>
      live(_build, on: const {DataPart.schedule});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final today = data.today;
    // 다른 곳(검색, 일정 페이저)에서 날짜를 바꾸면 그 달로 따라간다.
    if (_lastSelected != data.selectedDay) {
      _lastSelected = data.selectedDay;
      _month = _firstOf(data.selectedDay);
    }
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = _month.weekday % 7; // 일요일 시작
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= daysInMonth; d++)
        DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    return DashCard(
      header: Row(
        children: [
          Expanded(
            child: FadeIn(
              key: ValueKey(_month),
              child: Text(
                '${_month.year}년 ${_month.month}월',
                style: JbText.cardTitle,
              ),
            ),
          ),
          _arrow(Icons.chevron_left, () => _shift(-1)),
          _arrow(Icons.chevron_right, () => _shift(1)),
        ],
      ),
      // 옆으로 밀거나 트랙패드로 밀면 이전 · 다음 달
      child: SwipeNav(
        onPrev: () => _shift(-1),
        onNext: () => _shift(1),
        child: Column(
          children: [
            Row(
              children: [
                for (final w in ['일', '월', '화', '수', '목', '금', '토'])
                  Expanded(
                    child: Text(
                      w,
                      textAlign: TextAlign.center,
                      style: JbText.caption.copyWith(
                        fontSize: 10.5,
                        color: c.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: JbSpace.xs),
            // 달을 넘기면 옆으로 밀려나고, 5주↔6주 높이도 부드럽게 바뀐다
            FadeIn(
              key: ValueKey(_month),
              child: Column(
                children: [
                  // GridView는 IntrinsicHeight 안에서 깨져서 Row로 직접 그린다.
                  for (var r = 0; r < cells.length; r += 7)
                    SizedBox(
                      // 폰은 날짜 칸을 손가락으로 누르니 더 높게
                      height: isDesktop ? 30 : 40,
                      child: Row(
                        children: [
                          for (final day in cells.sublist(r, r + 7))
                            Expanded(
                              child: day == null
                                  ? const SizedBox.shrink()
                                  : _DayCell(
                                      day: day,
                                      isToday: day == today,
                                      isSelected: day == data.selectedDay,
                                    ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _arrow(IconData icon, VoidCallback onTap) => TapTarget(
    onTap: onTap,
    child: Icon(
      icon,
      size: isDesktop ? 18 : 22,
      color: context.colors.textMuted,
    ),
  );
}

class _DayCell extends StatefulWidget {
  const _DayCell({
    required this.day,
    required this.isToday,
    required this.isSelected,
  });

  final DateTime day;
  final bool isToday;
  final bool isSelected;

  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final day = widget.day;
    final isToday = widget.isToday;
    final eventCount = data.eventsOn(day).length;
    final isDDay = data.isDDay(day);
    final motion = JbMotion.of(context, JbMotion.dot);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => data.selectDay(day),
        child: AnimatedContainer(
          duration: motion,
          curve: JbMotion.curve,
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            color: isToday
                ? c.accent.withValues(alpha: 0.3)
                : _hover
                ? c.text.withValues(alpha: 0.06)
                : c.text.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(6),
            // 선택 테두리는 색만 바꿔서 자리가 흔들리지 않게
            border: Border.all(
              color: widget.isSelected
                  ? c.accent
                  : c.accent.withValues(alpha: 0),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: JbText.caption.copyWith(
                  fontSize: 11,
                  color: c.text,
                  fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(height: 2),
              AnimatedContainer(
                duration: motion,
                width: isDDay ? 5 : 3,
                height: isDDay ? 5 : 3,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDDay ? c.accent : busyDotColor(c, eventCount),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
