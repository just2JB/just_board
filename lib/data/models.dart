/// 화면에 보여 줄 데이터 모양.
/// 지금은 예시 데이터로 채우고, 나중에 구글 캘린더와 Supabase로 바꾼다.
class CalendarEvent {
  const CalendarEvent({required this.start, required this.title});
  final DateTime start;
  final String title;
}

class TaskItem {
  TaskItem({required this.title, required this.tag, this.done = false});
  final String title;
  final String tag; // 학교, 만취, UMC, 개인
  bool done;
}

class Memo {
  const Memo({required this.text, this.pinned = false});
  final String text;
  final bool pinned;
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

class Briefing {
  const Briefing({required this.summary});
  final String summary;
}
