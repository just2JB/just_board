import 'models.dart';

/// 일정 입력 칸에 들어가는 값.
/// 시각은 그날 0시부터 몇 분인지로 들고, 시작 시각이 없으면 종일 일정이다.
class EventDraft {
  const EventDraft({
    required this.title,
    required this.date,
    this.endDate,
    this.start,
    this.end,
    this.location,
  });

  final String title;

  /// 시작 날짜 (0시)
  final DateTime date;

  /// 종일 일정이 여러 날이면 마지막 날
  final DateTime? endDate;
  final int? start;
  final int? end;
  final String? location;

  bool get allDay => start == null;

  /// 캘린더에 넣을 모양. 끝 시각이 없으면 1시간, 끝이 시작보다 이르면 다음 날로 본다.
  CalendarEvent toEvent() {
    final loc = location?.trim();
    final place = loc == null || loc.isEmpty ? null : loc;
    final s = start;
    if (s == null) {
      final last = endDate != null && !endDate!.isBefore(date)
          ? endDate!
          : date;
      return CalendarEvent(
        title: title.trim(),
        start: date,
        end: DateTime(last.year, last.month, last.day + 1),
        allDay: true,
        location: place,
      );
    }
    final from = _at(date, s);
    var to = end == null ? from.add(const Duration(hours: 1)) : _at(date, end!);
    if (!to.isAfter(from)) to = to.add(const Duration(days: 1));
    return CalendarEvent(
      title: title.trim(),
      start: from,
      end: to,
      location: place,
    );
  }

  static DateTime _at(DateTime d, int min) =>
      DateTime(d.year, d.month, d.day, min ~/ 60, min % 60);
}

/// 일정 하나를 보고 입력 칸을 채운다 (일정 고치기 창)
EventDraft draftFromEvent(CalendarEvent e) {
  DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);
  if (e.allDay) {
    final last = day(e.end.subtract(const Duration(days: 1)));
    return EventDraft(
      title: e.title,
      date: day(e.start),
      endDate: last.isAfter(day(e.start)) ? last : null,
      location: e.location,
    );
  }
  return EventDraft(
    title: e.title,
    date: day(e.start),
    start: e.start.hour * 60 + e.start.minute,
    end: e.end.hour * 60 + e.end.minute,
    location: e.location,
  );
}

// ── 날짜 · 시각 글자 읽기 (칸, 말로 추가) ──────────────

const _weekdays = '월화수목금토일';

final _fullDate = RegExp(
  r'(\d{4})\s*[-./년]\s*(\d{1,2})\s*[-./월]\s*(\d{1,2})\s*일?',
);
final _monthDay = RegExp(r'(\d{1,2})\s*월\s*(\d{1,2})\s*일');
final _slashDate = RegExp(r'(?<![\d:])(\d{1,2})\s*[/.]\s*(\d{1,2})(?![\d:])');
final _relDay = RegExp(r'오늘|내일|낼|모레|글피');
final _weekday = RegExp(r'(이번\s*주|다음\s*주|담주|다다음\s*주)?\s*([월화수목금토일])요일');
final _dayOnly = RegExp(r'(?<!\d)(\d{1,2})\s*일(?!\s*(?:간|동안|정도))');
final _time = RegExp(
  r'(오전|오후|아침|낮|저녁|밤|새벽)?\s*(\d{1,2})\s*'
  r'(?::\s*(\d{2})|시(?!간)(?:\s*(\d{1,2})\s*분|\s*(반))?)',
);
final _place = RegExp(r'(?:@\s*(\S+))|(\S+?)\s*에서(?=\s|$)');

/// 남은 글자에서 제목으로 쓰지 않을 토씨, 기호
const _filler = {'에', '부터', '까지', '~', '-', '–', '쯤', '정도', '에서', '은', '는'};

/// 말로 받아 적으면 "세 시", "열한시 반"처럼 숫자가 한글로 올 때가 있다
const _nativeHours = {
  '열두': 12,
  '열한': 11,
  '열': 10,
  '아홉': 9,
  '여덟': 8,
  '일곱': 7,
  '여섯': 6,
  '다섯': 5,
  '네': 4,
  '세': 3,
  '두': 2,
  '한': 1,
};
final _nativeHour = RegExp(
  '(?<![가-힣])(${_nativeHours.keys.join('|')})\\s*시(?!간)',
);

/// "세 시" → "3시", "다음 주" → "다음주"
String _spoken(String text) => text
    .replaceAllMapped(_nativeHour, (m) => '${_nativeHours[m[1]]}시')
    .replaceAllMapped(RegExp(r'(다음|이번|담|다다음)\s+주'), (m) => '${m[1]}주');

/// "다음주 금요일 오후 2시에 강남역에서 팀플" → 날짜, 시각, 장소, 제목.
/// 말로 받아 적은 문장도 이걸로 읽는다. 못 찾은 칸은 비우거나 [fallbackDay](없으면 오늘)로 둔다.
/// 확인은 사람이 한다.
EventDraft guessEvent(String text, DateTime now, {DateTime? fallbackDay}) {
  final today = DateTime(now.year, now.month, now.day);
  text = _spoken(text.trim());
  var rest = ' $text ';
  String cut(Match m) {
    rest = rest.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
    return m[0]!;
  }

  DateTime? date = _findDate(rest, today, cut);

  final times = <int>[];
  final periods = <String?>[];
  for (final m in _time.allMatches(rest).take(2).toList()) {
    final h = int.parse(m[2]!);
    final min = m[5] != null ? 30 : int.tryParse(m[3] ?? m[4] ?? '') ?? 0;
    if (h > 24 || min > 59) continue;
    periods.add(m[1]);
    times.add(_hour(h, m[1]) * 60 + min);
    cut(m);
  }
  int? start = times.isNotEmpty ? times[0] : null;
  int? end = times.length > 1 ? times[1] : null;
  // "오후 3시~5시": 끝에 오전/오후가 없고 시작보다 이르면 오후로 본다
  if (start != null && end != null && periods[1] == null && end <= start) {
    if (end < 12 * 60 && end + 12 * 60 > start) end += 12 * 60;
  }

  String? location;
  final p = _place.firstMatch(rest);
  if (p != null) {
    location = (p[1] ?? p[2])!.trim();
    cut(p);
  }

  final words = rest
      .split(RegExp(r'\s+'))
      .map((w) => w.replaceAll(RegExp(r'^[,.~\-–]+|[,.~\-–]+$'), ''))
      .where((w) => w.isNotEmpty && !_filler.contains(w))
      .toList();
  var title = words.join(' ');
  if (title.isEmpty) title = text;

  return EventDraft(
    title: title,
    date: date ?? fallbackDay ?? today,
    start: start,
    end: start == null ? null : end,
    location: location == null || location.isEmpty ? null : location,
  );
}

DateTime? _findDate(String s, DateTime today, String Function(Match) cut) {
  // 지난 날짜면 다음 해/달로 넘긴다
  DateTime md(int month, int day) {
    final d = DateTime(today.year, month, day);
    return d.isBefore(today) ? DateTime(today.year + 1, month, day) : d;
  }

  bool valid(int month, int day) =>
      month >= 1 && month <= 12 && day >= 1 && day <= 31;

  var m = _fullDate.firstMatch(s);
  if (m != null) {
    cut(m);
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  m = _monthDay.firstMatch(s) ?? _slashDate.firstMatch(s);
  if (m != null && valid(int.parse(m[1]!), int.parse(m[2]!))) {
    cut(m);
    return md(int.parse(m[1]!), int.parse(m[2]!));
  }
  m = _relDay.firstMatch(s);
  if (m != null) {
    cut(m);
    final add = switch (m[0]) {
      '내일' || '낼' => 1,
      '모레' => 2,
      '글피' => 3,
      _ => 0,
    };
    return today.add(Duration(days: add));
  }
  m = _weekday.firstMatch(s);
  if (m != null) {
    cut(m);
    final want = _weekdays.indexOf(m[2]!) + 1; // DateTime.monday == 1
    final week = (m[1] ?? '').replaceAll(RegExp(r'\s'), '');
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final weeks = switch (week) {
      '이번주' => 0,
      '다음주' || '담주' => 1,
      '다다음주' => 2,
      _ => -1,
    };
    if (weeks >= 0) return monday.add(Duration(days: weeks * 7 + want - 1));
    // 그냥 "금요일"이면 오늘부터 가장 가까운 금요일
    return today.add(Duration(days: (want - today.weekday + 7) % 7));
  }
  m = _dayOnly.firstMatch(s);
  if (m != null) {
    final day = int.parse(m[1]!);
    if (day >= 1 && day <= 31) {
      cut(m);
      final d = DateTime(today.year, today.month, day);
      return d.isBefore(today) ? DateTime(today.year, today.month + 1, day) : d;
    }
  }
  return null;
}

/// 오전/오후가 없으면 1~7시는 오후로 본다 (새벽 3시 약속은 드무니까)
int _hour(int h, String? period) {
  switch (period) {
    case '오후' || '저녁' || '밤':
      return h < 12 ? h + 12 : h;
    case '오전' || '아침' || '새벽':
      return h == 12 ? 0 : h;
    case '낮':
      return h <= 6 ? h + 12 : h;
  }
  if (h == 24) return 0;
  return h >= 1 && h <= 7 ? h + 12 : h;
}

// ── 직접 입력 칸 글자 ↔ 값 ───────────────────────────

String draftDateText(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String draftTimeText(int? min) =>
    min == null ? '' : '${_two(min ~/ 60)}:${_two(min % 60)}';

String _two(int n) => n.toString().padLeft(2, '0');

/// 날짜 칸: 2026-10-28, 10/28, 10월 28일, 내일, 금요일 … 못 읽으면 null
DateTime? readDateText(String s, DateTime now) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final today = DateTime(now.year, now.month, now.day);
  final d = _findDate(' $t ', today, (m) => m[0]!);
  if (d == null) return null;
  // 2월 30일처럼 넘친 날짜는 받지 않는다
  final full = _fullDate.firstMatch(t);
  if (full != null && (d.month != int.parse(full[2]!))) return null;
  return d;
}

/// 시각 칸: 15:00, 3시, 오후 3시 반, 1530 … 비면 null, 못 읽으면 -1
int? readTimeText(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final digits = RegExp(r'^(\d{1,2})(\d{2})$').firstMatch(t);
  if (digits != null) {
    final h = int.parse(digits[1]!), m = int.parse(digits[2]!);
    return h < 24 && m < 60 ? h * 60 + m : -1;
  }
  final m = _time.firstMatch(t);
  if (m == null) {
    final bare = int.tryParse(t);
    return bare != null && bare < 24 ? bare * 60 : -1;
  }
  final h = int.parse(m[2]!);
  final min = m[5] != null ? 30 : int.tryParse(m[3] ?? m[4] ?? '') ?? 0;
  if (h > 24 || min > 59) return -1;
  // 칸에 직접 "03:00"처럼 쓴 건 그대로 둔다
  if (m[3] != null && m[1] == null) return (h % 24) * 60 + min;
  return _hour(h, m[1]) * 60 + min;
}
