import 'models.dart';

/// 매주 반복되는 일정. 수업이면 [isClass]가 true.
class WeeklySlot {
  const WeeklySlot(
    this.weekday,
    this.start,
    this.end,
    this.title, {
    this.location,
    this.isClass = true,
  });

  final int weekday; // DateTime.monday ~ DateTime.sunday
  final (int, int) start; // (시, 분)
  final (int, int) end;
  final String title;
  final String? location;
  final bool isClass;

  CalendarEvent on(DateTime day) => CalendarEvent(
    start: DateTime(day.year, day.month, day.day, start.$1, start.$2),
    end: DateTime(day.year, day.month, day.day, end.$1, end.$2),
    title: title,
    location: location,
    isClass: isClass,
  );
}

/// 2026-2학기 시간표 (옵시디언 "2026-2학기 일정" 노트 기준).
/// 학기 기간은 확인 전이라 임시값이다.
abstract final class Semester {
  static final start = DateTime(2026, 9, 1);
  static final end = DateTime(2026, 12, 20);

  static const slots = [
    WeeklySlot(
      DateTime.monday,
      (9, 0),
      (12, 0),
      '모바일앱개발',
      location: '융합교육관 303',
    ),
    WeeklySlot(DateTime.monday, (21, 0), (22, 0), 'UMC 회장단 회의', isClass: false),
    WeeklySlot(
      DateTime.tuesday,
      (10, 30),
      (12, 0),
      '인간공학과실습',
      location: '융합 504',
    ),
    WeeklySlot(
      DateTime.tuesday,
      (12, 0),
      (15, 0),
      '데이터베이스',
      location: '융합 409 PC실',
    ),
    WeeklySlot(
      DateTime.wednesday,
      (9, 0),
      (10, 30),
      '인간공학과실습',
      location: '융합 502',
    ),
    WeeklySlot(
      DateTime.wednesday,
      (11, 0),
      (13, 0),
      'AI+X공학융합프로젝트',
      location: '융합 306',
    ),
    WeeklySlot(
      DateTime.wednesday,
      (13, 0),
      (15, 0),
      'UMC 모바일 스터디',
      isClass: false,
    ),
    WeeklySlot(
      DateTime.friday,
      (12, 0),
      (15, 0),
      '컴퓨터알고리즘',
      location: '융합 409 PC실',
    ),
    WeeklySlot(DateTime.friday, (21, 0), (22, 0), '창캡디 회의', isClass: false),
  ];

  static List<CalendarEvent> eventsOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(start) || d.isAfter(end)) return const [];
    return [
      for (final s in slots)
        if (s.weekday == d.weekday) s.on(d),
    ];
  }
}
