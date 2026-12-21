import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/format.dart';
import '../data/availability.dart';
import '../data/app_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 웬투밋처럼 한 주를 30분 칸으로 펼쳐, 일정이 없는 칸을 강조색으로 칠한다.
/// 시간표 + 구글 캘린더 일정을 그대로 쓰고, 빈 시간은 글로 복사할 수 있다.
Future<void> showAvailabilityDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _AvailabilityDialog(),
  );
}

class _AvailabilityDialog extends StatefulWidget {
  const _AvailabilityDialog();

  @override
  State<_AvailabilityDialog> createState() => _AvailabilityDialogState();
}

class _AvailabilityDialogState extends State<_AvailabilityDialog> {
  late DateTime _monday = mondayOf(AppData.instance.selectedDay);
  bool _copied = false;

  List<DayAvailability> _week() {
    final data = AppData.instance;
    return [
      for (var i = 0; i < 7; i++)
        () {
          final d = DateTime(_monday.year, _monday.month, _monday.day + i);
          return DayAvailability(day: d, events: data.eventsOn(d));
        }(),
    ];
  }

  void _shift(int weeks) => setState(() {
    _monday = DateTime(_monday.year, _monday.month, _monday.day + 7 * weeks);
    _copied = false;
  });

  Future<void> _copy(List<DayAvailability> week) async {
    final text = freeTimeText(week, now: DateTime.now());
    await Clipboard.setData(ClipboardData(text: '가능한 시간\n$text'));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final week = _week();
    final sunday = week.last.day;
    final thisWeek = _monday == mondayOf(DateTime.now());

    return Dialog(
      backgroundColor: c.card,
      insetPadding: const EdgeInsets.all(JbSpace.l),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(JbRadius.card),
        side: BorderSide(color: c.divider),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(JbSpace.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('가능한 시간', style: JbText.cardTitle),
                  ),
                  TextButton.icon(
                    onPressed: () => _copy(week),
                    icon: Icon(
                      _copied ? Icons.check : Icons.copy,
                      size: 14,
                      color: c.accent,
                    ),
                    label: Text(
                      _copied ? '복사됨' : '빈 시간 복사',
                      style: JbText.caption.copyWith(color: c.text),
                    ),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 16, color: c.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: '지난주',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.chevron_left,
                      size: 18,
                      color: c.textMuted,
                    ),
                    onPressed: () => _shift(-1),
                  ),
                  Flexible(
                    child: Text(
                      '${shortDate(_monday)} – ${shortDate(sunday)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JbText.caption.copyWith(color: c.text),
                    ),
                  ),
                  IconButton(
                    tooltip: '다음 주',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: c.textMuted,
                    ),
                    onPressed: () => _shift(1),
                  ),
                  if (!thisWeek)
                    TextButton(
                      onPressed: () => setState(() {
                        _monday = mondayOf(DateTime.now());
                        _copied = false;
                      }),
                      child: Text(
                        '이번 주',
                        style: JbText.caption.copyWith(color: c.accent),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: JbSpace.s),
              Flexible(
                child: SingleChildScrollView(
                  child: AvailabilityGrid(week: week, now: DateTime.now()),
                ),
              ),
              const SizedBox(height: JbSpace.m),
              const _Legend(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 왼쪽은 시각, 위는 날짜. 칸 하나가 30분.
class AvailabilityGrid extends StatelessWidget {
  const AvailabilityGrid({super.key, required this.week, required this.now});

  final List<DayAvailability> week;
  final DateTime now;

  static const double cellHeight = 14;
  static const double _labelWidth = 40;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = week.first;
    final slotsPerHour = 60 ~/ first.slotMinutes;
    final hours = first.endHour - first.startHour;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 시각 줄: 머리 높이만큼 비우고, 정시마다 숫자
        SizedBox(
          width: _labelWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: _DayHeader.height),
              for (var h = 0; h < hours; h++)
                SizedBox(
                  height: cellHeight * slotsPerHour,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Transform.translate(
                      offset: const Offset(0, -6),
                      child: Text(
                        '${first.startHour + h}시',
                        style: JbText.caption.copyWith(
                          color: c.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (final d in week)
          Expanded(
            child: _DayColumn(day: d, now: now, slotsPerHour: slotsPerHour),
          ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.isToday});

  static const double height = 52;

  final DayAvailability day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = isToday ? c.accent : c.text;
    final allDay = day.allDay.map((e) => e.title).join(', ');
    // 폰은 글자가 커서 세 줄이 52에 안 들어갈 수 있다. 칸 높이는 그대로 두고
    // (왼쪽 시간 줄과 맞아야 해서) 넘치면 글자를 줄여 넣는다
    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day.month}.${two(day.day.day)}',
              style: JbText.caption.copyWith(color: c.textMuted),
            ),
            Text(
              weekdayName(day.day),
              style: JbText.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (allDay.isNotEmpty)
              Tooltip(
                message: allDay,
                child: Text(
                  allDay,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: JbText.caption.copyWith(
                    color: c.textMuted,
                    fontSize: 9.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.now,
    required this.slotsPerHour,
  });

  final DayAvailability day;
  final DateTime now;
  final int slotsPerHour;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = DateTime(now.year, now.month, now.day);
    final label = shortDate(day.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DayHeader(day: day, isToday: day.day == today),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(border: Border.all(color: c.divider)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < day.slotCount; i++) _cell(context, i, label),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, int i, String label) {
    final c = context.colors;
    final events = day.eventsIn(i);
    final free = events.isEmpty;
    final past = !day.slotEnd(i).isAfter(now);
    final time = '${hhmm(day.slotStart(i))}–${_end(i)}';

    final Color fill;
    if (free) {
      fill = c.accent.withValues(alpha: past ? 0.12 : 0.55);
    } else {
      fill = c.textMuted.withValues(alpha: past ? 0.08 : 0.18);
    }
    // 정시 줄은 진하게, 30분 줄은 옅게
    final hourLine = (i + 1) % slotsPerHour == 0;
    final line = hourLine ? c.divider : c.divider.withValues(alpha: 0.4);

    return Tooltip(
      message: free
          ? '$label $time · 가능'
          : '$label $time · ${events.map((e) => e.title).join(', ')}',
      waitDuration: const Duration(milliseconds: 300),
      child: Container(
        key: ValueKey('slot-${day.day.month}-${day.day.day}-$i'),
        height: AvailabilityGrid.cellHeight,
        decoration: BoxDecoration(
          color: fill,
          border: i == day.slotCount - 1
              ? null
              : Border(bottom: BorderSide(color: line, width: 0.5)),
        ),
      ),
    );
  }

  String _end(int i) {
    final t = day.slotEnd(i);
    return t.day != day.day.day ? '24:00' : hhmm(t);
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget chip(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: JbSpace.xs),
        Text(text, style: JbText.caption.copyWith(color: c.textMuted)),
      ],
    );
    return Wrap(
      spacing: JbSpace.l,
      runSpacing: JbSpace.xs,
      children: [
        chip(c.accent.withValues(alpha: 0.55), '가능'),
        chip(c.textMuted.withValues(alpha: 0.18), '일정 있음'),
        chip(c.accent.withValues(alpha: 0.12), '지난 시간'),
        Text(
          '시간표 + 캘린더 기준 · 하루 종일 일정은 시간을 막지 않아요',
          style: JbText.caption.copyWith(color: c.textMuted),
        ),
      ],
    );
  }
}
