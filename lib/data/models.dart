/// 화면에 보여 줄 데이터 모양.
/// 지금은 예시 데이터로 채우고, 나중에 구글 캘린더와 Supabase로 바꾼다.
class CalendarEvent {
  const CalendarEvent({
    required this.start,
    required this.end,
    required this.title,
    this.location,
    this.isClass = false,
    this.allDay = false,
  });

  final DateTime start;

  /// 하루 종일 일정이면 다음 날 0시 (구글 캘린더 방식)
  final DateTime end;
  final String title;
  final String? location;

  /// 시간표에서 자동으로 들어온 수업
  final bool isClass;

  /// 하루 종일 일정 (시간 없이 날짜만)
  final bool allDay;

  /// 시간표 일정은 부를 때마다 새로 만들어져서, 같은 일정인지는 내용으로 비교한다
  bool sameAs(CalendarEvent other) =>
      start == other.start && title == other.title;
}

/// 할 일과 메모를 합친 것. 제목이 곧 할 일이고, 내용은 있어도 되고 없어도 된다.
class Note {
  Note({
    required this.id,
    required this.title,
    this.body = '',
    this.tag = '개인',
    this.done = false,
    this.pinned = false,
  });

  final String id;
  String title;
  String body;
  String tag; // 학교, 만취, UMC, 개인
  bool done;
  bool pinned;

  bool get hasBody => body.trim().isNotEmpty;
}

class DDay {
  const DDay({required this.name, required this.date});
  final String name;
  final DateTime date;

  int daysLeft(DateTime today) {
    final a = DateTime(today.year, today.month, today.day);
    final b = DateTime(date.year, date.month, date.day);
    return b.difference(a).inDays;
  }
}

/// 에이전트가 정한 오늘의 처리 순서 한 칸
class Priority {
  const Priority({required this.noteId, required this.reason});
  final String noteId;
  final String reason;
}

class Briefing {
  const Briefing({required this.summary, this.priorities = const []});

  /// 아직 오늘 브리핑이 없을 때 (에이전트는 매일 7시에 쓴다)
  static const empty = Briefing(summary: '');
  bool get isEmpty => summary.isEmpty;

  final String summary;
  final List<Priority> priorities;
}
