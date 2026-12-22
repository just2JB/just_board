const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String two(int n) => n.toString().padLeft(2, '0');

String hhmm(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

/// 10월 26일 월요일
String koreanDate(DateTime d) =>
    '${d.month}월 ${d.day}일 ${_weekdays[d.weekday - 1]}요일';

/// 10.26 월
String shortDate(DateTime d) =>
    '${d.month}.${two(d.day)} ${_weekdays[d.weekday - 1]}';

/// 월, 화, 수 …
String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

/// 25분 뒤, 3시간 뒤
String timeUntil(DateTime target, DateTime now) {
  final m = target.difference(now).inMinutes;
  if (m < 1) return '곧 시작';
  if (m < 60) return '$m분 뒤';
  return '${m ~/ 60}시간 뒤';
}

/// D-4, D-day, D+2
String dLabel(int daysLeft) {
  if (daysLeft == 0) return 'D-day';
  return daysLeft > 0 ? 'D-$daysLeft' : 'D+${-daysLeft}';
}

/// 오늘 기준 내일, 모레, 그 뒤는 12.24 목
String relativeDay(DateTime d, DateTime today) {
  final a = DateTime.utc(d.year, d.month, d.day);
  final b = DateTime.utc(today.year, today.month, today.day);
  return switch (a.difference(b).inDays) {
    0 => '오늘',
    1 => '내일',
    2 => '모레',
    _ => shortDate(d),
  };
}
