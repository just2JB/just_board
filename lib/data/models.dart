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
    this.id,
  });

  /// 구글 캘린더 일정 id. 앱에서 만든 일정은 넣기 전에 앱이 정한다.
  /// 시간표에서만 온 수업처럼 구글에 없는 일정은 null (고칠 수 없음).
  final String? id;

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

  CalendarEvent withId(String id) => CalendarEvent(
    start: start,
    end: end,
    title: title,
    location: location,
    isClass: isClass,
    allDay: allDay,
    id: id,
  );
}

/// 할 일과 메모를 합친 것. 제목이 곧 할 일이고, 내용은 있어도 되고 없어도 된다.
class Note {
  Note({
    required this.id,
    required this.title,
    this.body = '',
    this.tag = defaultTag,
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

  /// 고를 수 있는 태그. 서버에는 글자 그대로 들어간다
  static const tags = ['학교', '만취', 'UMC', '개인'];
  static const defaultTag = '개인';
}

class DDay {
  const DDay({
    required this.name,
    required this.date,
    this.id,
    this.repeat = DDay.once,
  });

  /// 서버(reminders) 행 id. 예시 데이터는 null
  final String? id;
  final String name;

  /// 처음 날짜. 반복이면 이 날의 월 · 일(매년) 또는 일(매월)로 돌아온다
  final DateTime date;

  /// none(한 번), yearly(매년), monthly(매월). 서버 reminders.repeat과 같은 글자
  final String repeat;

  static const once = 'none';
  static const yearly = 'yearly';
  static const monthly = 'monthly';
  static const repeats = [once, yearly, monthly];

  bool get repeating => repeat == yearly || repeat == monthly;

  DDay copyWith({String? name, DateTime? date, String? repeat}) => DDay(
    id: id,
    name: name ?? this.name,
    date: date ?? this.date,
    repeat: repeat ?? this.repeat,
  );

  /// [today] 이후(오늘 포함) 첫 날. 반복이 아니면 처음 날짜 그대로.
  /// 없는 날(2월 29일, 31일)은 그달 마지막 날로 (서버 MCP 계산과 같다)
  DateTime nextDate(DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    final first = DateTime(date.year, date.month, date.day);
    if (!repeating || !first.isBefore(t)) return first;
    DateTime clamped(int y, int m) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, date.day < last ? date.day : last);
    }

    if (repeat == yearly) {
      final c = clamped(t.year, date.month);
      return c.isBefore(t) ? clamped(t.year + 1, date.month) : c;
    }
    final c = clamped(t.year, t.month);
    return c.isBefore(t) ? clamped(t.year, t.month + 1) : c;
  }

  /// 그날이 이 D-day인지 (반복 포함)
  bool occursOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return nextDate(d) == d;
  }

  int daysLeft(DateTime today) {
    final a = DateTime(today.year, today.month, today.day);
    final n = nextDate(a);
    // 서머타임이 있는 곳에서 23시간짜리 날 때문에 하루 모자라지 않게 UTC로 센다
    return DateTime.utc(
      n.year,
      n.month,
      n.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  }
}

/// AI가 정한 처리 순서 한 칸
class Priority {
  const Priority({required this.noteId, required this.reason});
  final String noteId;
  final String reason;
}

/// 버튼을 눌러 돌리는 AI 일정 분석 결과 (앞으로 7일 일정 + 남은 메모)
class Analysis {
  const Analysis({
    required this.summary,
    this.busy = const [],
    this.free = const [],
    this.priorities = const [],
    this.at,
  });

  /// 아직 한 번도 안 돌렸을 때
  static const empty = Analysis(summary: '');
  bool get isEmpty => summary.isEmpty;

  final String summary;

  /// 바쁜 날, 비는 시간: AI가 쓴 짧은 한 줄씩
  final List<String> busy;
  final List<String> free;
  final List<Priority> priorities;

  /// 분석한 시각
  final DateTime? at;
}
