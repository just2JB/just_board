import '../common/format.dart';
import 'models.dart';

/// 웬투밋처럼 하루를 같은 길이의 칸으로 잘라, 일정이 있는 칸과 비는 칸을 나눈다.
/// 하루 종일 일정(생일, 기념일 등)은 시간을 막지 않는 것으로 본다.
class DayAvailability {
  DayAvailability({
    required this.day,
    required List<CalendarEvent> events,
    this.startHour = 8,
    this.endHour = 24,
    this.slotMinutes = 30,
  }) : allDay = [
         for (final e in events)
           if (e.allDay) e,
       ],
       _timed = [
         for (final e in events)
           if (!e.allDay) e,
       ];

  final DateTime day;
  final int startHour;
  final int endHour;
  final int slotMinutes;

  /// 하루 종일 일정. 칸은 막지 않고 머리에 이름만 보여 준다
  final List<CalendarEvent> allDay;
  final List<CalendarEvent> _timed;

  int get slotCount => (endHour - startHour) * 60 ~/ slotMinutes;

  DateTime slotStart(int i) =>
      DateTime(day.year, day.month, day.day, startHour, i * slotMinutes);

  DateTime slotEnd(int i) => slotStart(i + 1);

  /// 이 칸과 겹치는 일정들. 비어 있으면 가능한 칸
  List<CalendarEvent> eventsIn(int i) {
    final s = slotStart(i);
    final e = slotEnd(i);
    return [
      for (final ev in _timed)
        if (ev.start.isBefore(e) && ev.end.isAfter(s)) ev,
    ];
  }

  bool isFree(int i) => eventsIn(i).isEmpty;

  /// 이어진 빈 칸을 묶은 구간. [after]보다 먼저 시작하는 칸은 뺀다 (오늘의 지난 시간)
  List<(DateTime, DateTime)> freeRanges({DateTime? after}) {
    final out = <(DateTime, DateTime)>[];
    DateTime? open;
    for (var i = 0; i <= slotCount; i++) {
      final free =
          i < slotCount &&
          isFree(i) &&
          (after == null || !slotStart(i).isBefore(after));
      if (free) {
        open ??= slotStart(i);
      } else if (open != null) {
        out.add((open, slotStart(i)));
        open = null;
      }
    }
    return out;
  }
}

/// [d]가 들어 있는 주의 월요일
DateTime mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// 24:00은 다음 날 0시라서 따로 적는다
String _clock(DateTime t, DateTime day) => t.day != day.day ? '24:00' : hhmm(t);

/// 다른 사람에게 보낼 수 있게 한 주의 빈 시간을 글로 정리한다.
///   11.02 월  08:00–09:00, 12:00–21:00
/// [now]보다 지난 날은 빼고, 오늘은 지금 이후만 적는다.
String freeTimeText(List<DayAvailability> week, {DateTime? now}) {
  final lines = <String>[];
  for (final d in week) {
    DateTime? after;
    if (now != null) {
      final today = DateTime(now.year, now.month, now.day);
      if (d.day.isBefore(today)) continue;
      if (d.day == today) after = now;
    }
    final ranges = d.freeRanges(after: after);
    final text = ranges.isEmpty
        ? '가능한 시간 없음'
        : ranges
              .map((r) => '${_clock(r.$1, d.day)}–${_clock(r.$2, d.day)}')
              .join(', ');
    lines.add('${shortDate(d.day)}  $text');
  }
  return lines.join('\n');
}
