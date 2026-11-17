import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/event_guess.dart';

void main() {
  // 2026-10-28 수요일 오전
  final now = DateTime(2026, 10, 28, 9, 30);

  test('칸 값 → 일정', () {
    final e = EventDraft(
      title: ' 회의 ',
      date: DateTime(2026, 10, 28),
      start: 23 * 60,
      end: 60,
      location: ' ',
    ).toEvent();
    expect(
      (e.title, e.start, e.end, e.location),
      ('회의', DateTime(2026, 10, 28, 23), DateTime(2026, 10, 29, 1), null),
    );
    final one = EventDraft(
      title: 'a',
      date: DateTime(2026, 10, 28),
      start: 600,
    ).toEvent();
    expect(one.end, DateTime(2026, 10, 28, 11));
    final allDay = EventDraft(
      title: '축제',
      date: DateTime(2026, 10, 27),
      endDate: DateTime(2026, 10, 29),
    ).toEvent();
    expect((allDay.allDay, allDay.end), (true, DateTime(2026, 10, 30)));
    expect(draftFromEvent(allDay).endDate, DateTime(2026, 10, 29));
  });

  test('날짜·시각 칸 읽기', () {
    expect(readDateText('2026-11-02', now), DateTime(2026, 11, 2));
    expect(readDateText('내일', now), DateTime(2026, 10, 29));
    expect(readDateText('10/30', now), DateTime(2026, 10, 30));
    expect(readDateText('2026-02-30', now), isNull);
    expect(readDateText('아무거나', now), isNull);
    expect(readTimeText(''), isNull);
    expect(readTimeText('15:00'), 900);
    expect(readTimeText('03:00'), 180);
    expect(readTimeText('오후 3시 반'), 930);
    expect(readTimeText('1530'), 930);
    expect(readTimeText('25:00'), -1);
    expect(readTimeText('몰라'), -1);
  });
}
