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

  test('달력 위젯 데이터: 이번 달 1일부터 날마다 일정 수와 디데이', () {
    final cal = HomeWidgetSync.calendar(data, DateTime(2026, 11, 17, 12));
    expect(cal['start'], DateTime(2026, 11).millisecondsSinceEpoch);
    final counts = cal['counts'] as List;
    expect(counts.length, 62);
    expect(counts[16], data.eventsOn(DateTime(2026, 11, 17)).length);
    // 12월 1일은 30번째 칸
    expect(counts[30], data.eventsOn(DateTime(2026, 12, 1)).length);
    for (final i in cal['ddays'] as List<int>) {
      expect(data.isDDay(DateTime(2026, 11, 1 + i)), isTrue);
    }
  });
}
