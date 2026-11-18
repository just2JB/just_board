import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/mobile/home_widget_sync.dart';

void main() {
  final data = SampleData.instance;

  test('위젯 데이터: 2주 일정과 안 끝난 할 일만 넘긴다', () {
    final now = DateTime(2026, 11, 17, 12);
    final snap = HomeWidgetSync.snapshot(data, now);
    final events = (snap['events'] as List).cast<Map<String, dynamic>>();

    var total = 0;
    for (var o = 0; o < HomeWidgetSync.widgetDays; o++) {
      final n = data.eventsOn(DateTime(2026, 11, 17 + o)).length;
      expect(events.where((e) => e['o'] == o).length, n);
      total += n;
    }
    expect(events.length, total);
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

  testWidgets('체크한 할 일은 모션 동안 남았다가 빠지고, 위젯에는 바로 빠진다', (tester) async {
    final note = data.openNotes.first;
    data.toggle(note);
    expect(note.done, isTrue);
    expect(data.openNotes, contains(note));
    expect(data.doneNotes, isNot(contains(note)));
    final todos =
        HomeWidgetSync.snapshot(data, DateTime.now())['todos'] as List;
    expect(todos.map((t) => t['id']), isNot(contains(note.id)));

    await tester.pump(SampleData.checkLinger);
    expect(data.openNotes, isNot(contains(note)));
    expect(data.doneNotes, contains(note));

    data.toggle(note); // 되돌려 놓기
    expect(data.openNotes, contains(note));
  });

  test('달력 위젯 데이터: 지난달부터 석 달 뒤까지 날마다 일정 제목', () {
    final cal = HomeWidgetSync.calendar(data, DateTime(2026, 11, 17, 12));
    expect(cal['start'], DateTime(2026, 10).millisecondsSinceEpoch);
    final days = cal['days'] as Map<String, dynamic>;
    // 11월 17일은 10월 1일에서 47일 뒤
    final day = days['47'] as Map<String, dynamic>;
    final events = data.eventsOn(DateTime(2026, 11, 17));
    expect(day['n'], events.length);
    expect(
      (day['e'] as List).length,
      events.length.clamp(0, HomeWidgetSync.calendarChips),
    );
    expect((day['e'] as List).first[0], events.first.title);
    // 일정 없는 날은 빠진다
    for (final v in days.values) {
      expect((v as Map)['n'], greaterThan(0));
    }
  });
}
