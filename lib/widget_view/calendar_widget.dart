import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/window_mode.dart';
import '../common/fade_in.dart';
import '../common/format.dart';
import '../common/note_row.dart';
import '../common/swipe_nav.dart';
import '../common/widget_palette.dart';
import '../dashboard/dashboard_page.dart' show EventRow;
import '../dashboard/quick_add.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'mini_widget.dart';

/// 바탕화면 달력 위젯.
/// 왼쪽: 한 달 달력, 날마다 일정이 색 칩으로 보인다 (폰 달력 위젯처럼).
/// 오른쪽: 고른 날 일정 → 할 일 · 메모.
/// 달은 화살표, 트랙패드 두 손가락, 가로 휠로 넘기고, 마우스로 끌면 창이 움직인다
class CalendarWidget extends StatefulWidget {
  const CalendarWidget({super.key});

  /// 오른쪽 칸 폭. 창이 많이 좁으면 오른쪽 칸을 접는다
  static const sideWidth = 260.0;

  @override
  State<CalendarWidget> createState() => _CalendarWidgetState();
}

class _CalendarWidgetState extends State<CalendarWidget> {
  final _data = SampleData.instance;
  late DateTime _month = _firstOf(_data.selectedDay);
  DateTime? _lastSelected;

  static DateTime _firstOf(DateTime d) => DateTime(d.year, d.month);

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) => WidgetSurface(
    doubleTapToDashboard: false,
    child: ListenableBuilder(listenable: _data, builder: _build),
  );

  Widget _build(BuildContext context, Widget? _) {
    final c = context.colors;
    // 대시보드나 다른 곳에서 날짜를 바꾸면 그 달로 따라간다
    if (_lastSelected != _data.selectedDay) {
      _lastSelected = _data.selectedDay;
      _month = _firstOf(_data.selectedDay);
    }
    return LayoutBuilder(
      builder: (context, box) {
        final showSide = box.maxWidth >= 560;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _calendar(context)),
            if (showSide) ...[
              const SizedBox(width: JbSpace.m),
              VerticalDivider(width: 1, color: c.divider),
              const SizedBox(width: JbSpace.m),
              SizedBox(
                width: CalendarWidget.sideWidth,
                child: _SidePane(data: _data),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _calendar(BuildContext context) {
    final c = context.colors;
    final today = _data.today;
    final isThisMonth = _month == _firstOf(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              // 제목을 두 번 누르면 대시보드 (다른 위젯은 아무 데나)
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: WindowModeController.instance.toggleDashboard,
                child: FadeIn(
                  key: ValueKey(_month),
                  child: Text(
                    _month.year == today.year
                        ? '${_month.month}월'
                        : '${_month.year}년 ${_month.month}월',
                    style: JbText.cardTitle.copyWith(
                      color: c.text,
                      fontSize: 20,
                    ),
                  ),
                ),
              ),
            ),
            if (!isThisMonth)
              _TextButton(
                label: '오늘',
                onTap: () {
                  _data.selectDay(today);
                  setState(() => _month = _firstOf(today));
                },
              ),
            _Arrow(icon: Icons.chevron_left, onTap: () => _shift(-1)),
            const SizedBox(width: JbSpace.s),
            _Arrow(icon: Icons.chevron_right, onTap: () => _shift(1)),
          ],
        ),
        const SizedBox(height: JbSpace.s),
        Expanded(
          child: SwipeNav(
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
            // 마우스로 끌면 창이 움직인다
            dragDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.trackpad,
            },
            child: FadeIn(
              key: ValueKey(_month),
              child: _MonthGrid(month: _month, data: _data),
            ),
          ),
        ),
      ],
    );
  }
}

/// 요일 줄 + 주마다 한 줄. 앞뒤 달 날짜도 옅게 채운다 (폰 달력처럼)
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.data});

  final DateTime month;
  final SampleData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lead = month.weekday % 7; // 일요일 시작
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final weeks = (lead + daysInMonth + 6) ~/ 7;
    final line = BorderSide(color: c.divider.withValues(alpha: 0.7));
    // 날만 더해서 만든다 (서머타임이 있어도 하루씩)
    DateTime dayAt(int i) => DateTime(month.year, month.month, 1 - lead + i);

    return Column(
      children: [
        Row(
          children: [
            for (final (i, w) in ['일', '월', '화', '수', '목', '금', '토'].indexed)
              Expanded(
                child: Text(
                  w,
                  textAlign: TextAlign.center,
                  style: JbText.caption.copyWith(
                    color: i == 0 ? c.warning : c.textMuted,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: JbSpace.xs),
        for (var w = 0; w < weeks; w++)
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(top: line)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var d = 0; d < 7; d++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: d == 0 ? null : Border(left: line),
                        ),
                        child: _Cell(
                          day: dayAt(w * 7 + d),
                          inMonth: dayAt(w * 7 + d).month == month.month,
                          data: data,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Cell extends StatefulWidget {
  const _Cell({required this.day, required this.inMonth, required this.data});

  final DateTime day;
  final bool inMonth;
  final SampleData data;

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _hover = false;

  static const numberH = 20.0;
  static const chipH = 15.0;
  static const chipGap = 2.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = widget.data;
    final day = widget.day;
    final isToday = day == data.today;
    final isSelected = day == data.selectedDay;
    final events = data.eventsOn(day);
    final isDDay = data.isDDay(day);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => data.selectDay(day),
        child: AnimatedContainer(
          duration: JbMotion.of(context, JbMotion.dot),
          curve: JbMotion.curve,
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 1),
          decoration: BoxDecoration(
            color: isSelected
                ? c.accent.withValues(alpha: 0.14)
                : _hover
                ? c.text.withValues(alpha: 0.05)
                : c.text.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Opacity(
            opacity: widget.inMonth ? 1 : 0.45,
            child: LayoutBuilder(
              builder: (context, box) {
                // 칸 높이에 들어가는 만큼 칩을 그리고, 넘치면 마지막 줄을 "+n"으로
                final fit =
                    ((box.maxHeight - numberH + chipGap) / (chipH + chipGap))
                        .floor()
                        .clamp(0, 99);
                final shown = events.length > fit
                    ? events.take((fit - 1).clamp(0, 99)).toList()
                    : events;
                final more = events.length - shown.length;
                // 창을 아주 작게 줄이면 칸이 숫자보다 작아진다: 숫자만 줄여서
                if (box.maxHeight < numberH || box.maxWidth < 26) {
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${day.day}',
                      style: JbText.caption.copyWith(color: c.text),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: numberH,
                      child: _DayNumber(
                        day: day,
                        isToday: isToday,
                        isDDay: isDDay,
                      ),
                    ),
                    for (final e in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: chipGap),
                        child: _EventChip(event: e),
                      ),
                    if (more > 0)
                      SizedBox(
                        height: chipH,
                        child: Text(
                          '+$more',
                          textAlign: TextAlign.center,
                          style: JbText.caption.copyWith(
                            fontSize: 10,
                            height: 1.2,
                            color: c.textMuted,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DayNumber extends StatelessWidget {
  const _DayNumber({
    required this.day,
    required this.isToday,
    required this.isDDay,
  });

  final DateTime day;
  final bool isToday;
  final bool isDDay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(color: c.accent, shape: BoxShape.circle)
              : null,
          child: Text(
            '${day.day}',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: JbText.caption.copyWith(
              fontSize: 11.5,
              height: 1,
              color: isToday
                  ? WidgetPalette.onColor(c.accent)
                  : day.weekday == DateTime.sunday
                  ? c.warning
                  : c.text,
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        if (isDDay)
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(left: 2),
            decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
          ),
      ],
    );
  }
}

/// 칸 안의 일정 칩: 옅은 색 바탕 + 왼쪽 색 줄 + 제목 (넘치면 잘림).
/// 글자는 고른 포인트 색과 상관없이 늘 위젯 글자색(밝은색)이다
class _EventChip extends StatelessWidget {
  const _EventChip({required this.event});

  final CalendarEvent event;

  /// 종일 일정(기념일, 공휴일)은 청록, 수업은 파랑, 나머지는 고른 포인트 색
  static Color colorOf(JbColors c, CalendarEvent e) => e.allDay
      ? const Color(0xFF3F9E8F)
      : e.isClass
      ? const Color(0xFF4F8FCF)
      : c.accent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = colorOf(c, event);
    return Container(
      height: _CellState.chipH,
      padding: const EdgeInsets.only(left: 3, right: 3),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(3),
        border: Border(left: BorderSide(color: color, width: 2)),
      ),
      child: Text(
        event.title,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        style: JbText.caption.copyWith(
          fontSize: 10,
          height: 1.2,
          color: c.text,
        ),
      ),
    );
  }
}

/// 오른쪽 칸: 고른 날 일정 (누르면 고치기) → 할 일 · 메모 (체크, 새 메모)
class _SidePane extends StatelessWidget {
  const _SidePane({required this.data});

  final SampleData data;

  static const _maxNotes = 8;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final day = data.selectedDay;
    final events = data.eventsOn(day);
    final muted = JbText.caption.copyWith(color: c.textMuted);
    final heading = JbText.caption.copyWith(
      color: c.textMuted,
      fontWeight: FontWeight.w600,
    );
    final open = data.openNotes;
    final next = data.isViewingToday ? data.nextEvent : null;

    return SingleChildScrollView(
      physics: const NoCtrlScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeIn(
            key: ValueKey(day),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.isViewingToday
                      ? '오늘 · ${shortDate(day)}'
                      : shortDate(day),
                  style: JbText.cardTitle.copyWith(color: c.text),
                ),
                const SizedBox(height: JbSpace.s),
                if (events.isEmpty) Text('일정 없음', style: muted),
                for (final e in events)
                  EventRow(event: e, isNext: next != null && e.sameAs(next)),
              ],
            ),
          ),
          // 고른 날에 일정 넣기 (대시보드와 같은 칸, 말로 추가도 된다)
          if (data.canAddEvent)
            const Padding(
              padding: EdgeInsets.only(top: JbSpace.s),
              child: QuickAdd(key: ValueKey('widget-quick-add')),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: JbSpace.m),
            child: Divider(height: 1, color: c.divider),
          ),
          Text('할 일 · 메모', style: heading),
          const SizedBox(height: JbSpace.xs),
          if (data.needsLogin)
            Text('대시보드(Ctrl+D)에서 로그인해줘', style: muted)
          else ...[
            if (open.isEmpty) Text('남은 할 일 없음', style: muted),
            for (final n in open.take(_maxNotes))
              NoteRow(
                note: n,
                rank: data.rankOf(n),
                onToggle: () => data.toggle(n),
              ),
            if (open.length > _maxNotes)
              Padding(
                padding: const EdgeInsets.only(top: JbSpace.xs),
                child: Text('+${open.length - _maxNotes}개 더', style: muted),
              ),
            const SizedBox(height: JbSpace.s),
            QuickMemo(onSubmit: data.addNote),
          ],
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(icon, size: 22, color: context.colors.textMuted),
      ),
    ),
  );
}

class _TextButton extends StatelessWidget {
  const _TextButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: JbSpace.s),
        child: Text(
          label,
          style: JbText.caption.copyWith(color: context.colors.accent),
        ),
      ),
    ),
  );
}
