import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/google_calendar.dart';
import 'package:just_board/data/models.dart';

void main() {
  test('키 없이 빌드하면 캘린더 연결 버튼이 안 뜬다', () {
    expect(GoogleCalendar.configured, isFalse);
    expect(GoogleCalendar.connected, isFalse);
  });

  test('구글 일정 → 모델: 시간 일정, 하루 종일, 취소', () {
    final timed = eventFromJson({
      'summary': '팀플 회의',
      'location': '융합관 306',
      'start': {'dateTime': '2026-11-27T15:00:00+09:00'},
      'end': {'dateTime': '2026-11-27T16:00:00+09:00'},
    })!;
    expect(timed.allDay, isFalse);
    expect(timed.start.toUtc(), DateTime.utc(2026, 11, 27, 6));
    expect(timed.location, '융합관 306');

    final allDay = eventFromJson({
      'summary': '축제',
      'start': {'date': '2026-11-03'},
      'end': {'date': '2026-11-05'},
    })!;
    expect(allDay.allDay, isTrue);
    expect(allDay.start, DateTime(2026, 11, 3));

    expect(eventFromJson({'status': 'cancelled'}), isNull);
    expect(eventFromJson({'summary': '시간 없음'}), isNull);
  });

  test('모델 → 구글 일정: 한국 시간으로 보낸다', () {
    final j = eventToJson(
      CalendarEvent(
        start: DateTime.utc(2026, 11, 27, 6),
        end: DateTime.utc(2026, 11, 27, 7),
        title: '팀플 회의',
        location: '',
      ),
    );
    expect(j['start'], {
      'dateTime': '2026-11-27T15:00:00+09:00',
      'timeZone': 'Asia/Seoul',
    });
    expect(j.containsKey('location'), isFalse, reason: '빈 장소는 안 보냄');

    final day = eventToJson(
      CalendarEvent(
        start: DateTime(2026, 11, 3),
        end: DateTime(2026, 11, 4),
        title: '축제',
        allDay: true,
      ),
    );
    expect(day['start'], {'date': '2026-11-03'});
    expect(day['end'], {'date': '2026-11-04'});
  });
  test('구글 id를 읽고, 앱 id는 구글이 받는 글자만 쓴다', () {
    final e = eventFromJson({
      'id': 'abc123',
      'summary': '회의',
      'start': {'date': '2026-11-03'},
      'end': {'date': '2026-11-04'},
    })!;
    expect(e.id, 'abc123');
    final id = newEventId();
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('고칠 때는 종일↔시각 칸과 지운 장소를 분명히 비운다', () {
    final timed = eventPatchJson(
      CalendarEvent(
        id: 'x',
        start: DateTime.utc(2026, 11, 27, 6),
        end: DateTime.utc(2026, 11, 27, 7),
        title: '팀플',
      ),
    );
    expect(timed['location'], '');
    expect(timed['start'], {
      'date': null,
      'dateTime': '2026-11-27T15:00:00+09:00',
      'timeZone': 'Asia/Seoul',
    });

    final day = eventPatchJson(
      CalendarEvent(
        id: 'x',
        start: DateTime(2026, 11, 3),
        end: DateTime(2026, 11, 4),
        title: '축제',
        location: '운동장',
        allDay: true,
      ),
    );
    expect(day['location'], '운동장');
    expect(day['end'], {
      'date': '2026-11-04',
      'dateTime': null,
      'timeZone': null,
    });
  });
}
