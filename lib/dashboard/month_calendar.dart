import 'package:flutter/material.dart';

import '../common/dash_card.dart';
import '../common/live.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 미니 달력. 일정 있는 날은 점, D-day는 보라 점.
/// 날짜를 누르면 일정 카드가 그날로 넘어간다.
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({super.key});

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
  late DateTime _month = _firstOf(SampleData.instance.selectedDay);

  static DateTime _firstOf(DateTime d) => DateTime(d.year, d.month);

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  DateTime? _lastSelected;
  // 달이 바뀐 방향으로 미끄러지게 지난번에 그린 달을 기억한다
  DateTime? _drawnMonth;
  int _dir = 1;

  @override
  Widget build(BuildContext context) => live(_build);

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final today = data.today;
    // 다른 곳(검색, 일정 페이저)에서 날짜를 바꾸면 그 달로 따라간다.
    if (_lastSelected != data.selectedDay) {
      _lastSelected = data.selectedDay;
      _month = _firstOf(data.selectedDay);
    }
    if (_drawnMonth case final drawn? when drawn != _month) {
      _dir = _month.isAfter(drawn) ? 1 : -1;
    }
    _drawnMonth = _month;
    final motion = JbMotion.of(context, JbMotion.open);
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
            child: AnimatedSwitcher(
              duration: motion,
              switchInCurve: JbMotion.curve,
              switchOutCurve: JbMotion.curve,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                '${_month.year}년 ${_month.month}월',
                key: ValueKey(_month),
                style: JbText.cardTitle,
              ),
            ),
          ),
          _arrow(Icons.chevron_left, () => _shift(-1)),
          _arrow(Icons.chevron_right, () => _shift(1)),
        ],
      ),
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
          AnimatedSize(
            duration: motion,
            curve: JbMotion.curve,
            alignment: Alignment.topCenter,
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: motion,
                switchInCurve: JbMotion.curve,
                switchOutCurve: JbMotion.curve,
                transitionBuilder: (child, anim) {
                  final incoming = child.key == ValueKey(_month);
                  final from = Offset(incoming ? 0.25 * _dir : -0.25 * _dir, 0);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(
                        begin: from,
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: Column(
                  key: ValueKey(_month),
                  children: [
                    // GridView는 IntrinsicHeight 안에서 깨져서 Row로 직접 그린다.
                    for (var r = 0; r < cells.length; r += 7)
                      SizedBox(
                        height: 30,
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
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, VoidCallback onTap) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Icon(icon, size: 18, color: context.colors.textMuted),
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
    final data = SampleData.instance;
    final day = widget.day;
    final isToday = widget.isToday;
    final hasEvents = data.eventsOn(day).isNotEmpty;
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
                  color: isDDay
                      ? c.accent
                      : hasEvents
                      ? c.textMuted
                      : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
