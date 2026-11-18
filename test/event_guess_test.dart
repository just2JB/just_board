import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/event_guess.dart';

void main() {
  // 2026-10-28 수요일 오전
  final now = DateTime(2026, 10, 28, 9, 30);

  (String, DateTime, String?, String?, String?) g(String text) {
    final d = guessEvent(text, now);
    return (
      d.title,
      d.date,
      d.start == null ? null : draftTimeText(d.start),
      d.end == null ? null : draftTimeText(d.end),
      d.location,
    );
  }

  test('문장에서 날짜·시각·장소·제목 찾기', () {
    expect(g('내일 3시 동아리 회의'), (
      '동아리 회의',
      DateTime(2026, 10, 29),
      '15:00',
      null,
      null,
    ));
    expect(g('다음주 금요일 오후 2시에 강남역에서 팀플'), (
      '팀플',
      DateTime(2026, 11, 6),
      '14:00',
      null,
      '강남역',
    ));
    expect(g('11월 3일 오전 10시 반~12시 치과'), (
      '치과',
      DateTime(2026, 11, 3),
      '10:30',
      '12:00',
      null,
    ));
    expect(g('10/30 19:00-21:00 저녁 약속 @홍대'), (
      '저녁 약속',
      DateTime(2026, 10, 30),
      '19:00',
      '21:00',
      '홍대',
    ));
    expect(g('오후 3시부터 5시까지 스터디'), (
      '스터디',
      DateTime(2026, 10, 28),
      '15:00',
      '17:00',
      null,
    ));
    // 시각이 없으면 종일, 지난 날짜는 내년
    final d = guessEvent('1/5 신년회', now);
    expect((d.allDay, d.date, d.title), (true, DateTime(2027, 1, 5), '신년회'));
    // 그냥 요일이면 가장 가까운 그 요일 (오늘이 수요일이면 오늘)
    expect(guessEvent('수요일 회의', now).date, DateTime(2026, 10, 28));
    expect(guessEvent('월요일 회의', now).date, DateTime(2026, 11, 2));
    // 아무것도 못 찾으면 제목만 채운다
    expect(g('빨래'), ('빨래', DateTime(2026, 10, 28), null, null, null));
    // "2시간"은 시각이 아니다
    expect(guessEvent('2시간 운동', now).start, isNull);
  });

  test('말로 받아 적은 문장', () {
    expect(g('내일 세 시에 동아리 회의'), (
      '동아리 회의',
      DateTime(2026, 10, 29),
      '15:00',
      null,
      null,
    ));
    expect(g('다음 주 화요일 오후 열한시 반 영화'), (
      '영화',
      DateTime(2026, 11, 3),
      '23:30',
      null,
      null,
    ));
    expect(g('모레 아침 아홉 시부터 열두 시까지 도서관에서 공부'), (
      '공부',
      DateTime(2026, 10, 30),
      '09:00',
      '12:00',
      '도서관',
    ));
    // "세 시간"은 시각이 아니다
    expect(guessEvent('세 시간 운동', now).start, isNull);
    // 날짜가 없으면 보고 있던 날로
    expect(
      guessEvent('빨래', now, fallbackDay: DateTime(2026, 11, 1)).date,
      DateTime(2026, 11, 1),
    );
  });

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
