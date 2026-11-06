import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/mobile/home_widget_sync.dart';

void main() {
  final data = SampleData.instance;

  test('위젯 데이터: 오늘 · 내일 일정과 안 끝난 할 일만 넘긴다', () {
    final now = DateTime(2026, 11, 17, 12);
    final snap = HomeWidgetSync.snapshot(data, now);
    final events = (snap['events'] as List).cast<Map<String, dynamic>>();

    final today = data.eventsOn(now).length;
    final tomorrow = data.eventsOn(DateTime(2026, 11, 18)).length;
    expect(events.length, today + tomorrow);
    expect(events.where((e) => e['n'] == true).length, tomorrow);
    expect(events.any((e) => e['t'] == '만취 정기 회의'), isTrue);

    final todos = (snap['todos'] as List).cast<Map<String, dynamic>>();
    expect(todos.map((t) => t['t']), isNot(contains('데이터베이스 시험')));
    expect(snap['todoCount'], data.openNotes.length);
    expect(snap['day'], DateTime(2026, 11, 17).millisecondsSinceEpoch);
  });

  test('다시 그릴 시각: 남은 일정이 끝날 때와 자정', () {
    final now = DateTime(2026, 11, 17, 12);
    final times = HomeWidgetSync.refreshTimes(data, now);
    expect(times.last, DateTime(2026, 11, 18));
    expect(times, contains(DateTime(2026, 11, 17, 19)));
    expect(times.every((t) => t.isAfter(now)), isTrue);
  });
}
