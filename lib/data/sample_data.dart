import 'package:flutter/foundation.dart';

import 'models.dart';

/// 2단계용 예시 데이터. 3단계에서 실제 데이터로 바꾼다.
class SampleData extends ChangeNotifier {
  SampleData._();
  static final instance = SampleData._();

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  List<CalendarEvent> get todayEvents => [
    CalendarEvent(start: _today.add(const Duration(hours: 9)), title: '모바일앱개발'),
    CalendarEvent(
      start: _today.add(const Duration(hours: 21)),
      title: 'UMC 회장단 회의',
    ),
  ];

  final List<TaskItem> tasks = [
    TaskItem(title: 'UMC 공지 쓰기', tag: 'UMC'),
    TaskItem(title: '알고리즘 복습', tag: '학교'),
    TaskItem(title: '만취 회의 안건', tag: '만취'),
    TaskItem(title: '구독 요금 정리', tag: '개인'),
    TaskItem(title: '데이터베이스 시험', tag: '학교', done: true),
  ];

  final List<Memo> memos = [
    const Memo(text: 'PM데이 준비물', pinned: true),
    const Memo(text: 'Perplexity 12/29 해지', pinned: true),
  ];

  final List<DDay> ddays = [
    DDay(name: '3주년', date: DateTime(2026, 10, 30)),
    DDay(name: '1100일', date: DateTime(2026, 11, 2)),
    DDay(name: 'PM데이', date: DateTime(2026, 11, 28)),
  ];

  Briefing get briefing =>
      const Briefing(summary: '오후가 비어 있어. 회의 안건 정리 추천 · 1100일 D-7');

  /// 지금 이후의 첫 일정. 없으면 null.
  CalendarEvent? get nextEvent {
    final now = DateTime.now();
    for (final e in todayEvents) {
      if (e.start.isAfter(now)) return e;
    }
    return null;
  }

  List<TaskItem> get openTasks => tasks.where((t) => !t.done).toList();

  void toggle(TaskItem task) {
    task.done = !task.done;
    notifyListeners();
  }
}
