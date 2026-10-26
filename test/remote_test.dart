import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/dashboard/quick_add.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/remote.dart';

void main() {
  test('키 없이 빌드하면 예시 데이터로 돈다', () {
    expect(Remote.configured, isFalse);
    expect(Remote.signedIn, isFalse);
  });

  test('메모 행 ↔ 모델', () {
    final n = noteFromRow({
      'id': 'a',
      'title': 'UMC 공지',
      'body': null,
      'tag': 'UMC',
      'done': true,
      'pinned': false,
      'user_id': 'x',
    });
    expect((n.title, n.body, n.tag, n.done), ('UMC 공지', '', 'UMC', true));
    expect(noteToRow(n).containsKey('user_id'), isFalse, reason: '서버가 채움');
  });

  test('브리핑 행: 이상한 항목은 건너뛴다', () {
    final b = briefingFromRow({
      'summary': '오후가 비어 있어',
      'priorities': [
        {'note_id': 'a', 'reason': '21시 전'},
        {'reason': 'id 없음'},
        'oops',
      ],
    });
    expect(b.priorities.map((p) => p.noteId), ['a']);
    expect(Briefing.empty.isEmpty, isTrue);
  });

  test('말로 추가한 일정 읽기 + 확인 줄', () {
    final e = eventFromParsed({
      'title': '동아리 회의',
      'start': '2026-10-27T15:00:00+09:00',
      'end': '2026-10-27T16:00:00+09:00',
      'allDay': false,
      'location': ' 강남역 ',
    });
    // 노트북 시간대가 서울이라고 본다 (앱도 같은 가정)
    expect(e.start.toUtc(), DateTime.utc(2026, 10, 27, 6));
    expect(e.location, '강남역');

    final allDay = eventFromParsed({
      'title': '축제',
      'start': '2026-10-27',
      'end': '2026-10-30',
      'allDay': true,
      'location': null,
    });
    expect((allDay.allDay, allDay.start, allDay.end), (
      true,
      DateTime(2026, 10, 27),
      DateTime(2026, 10, 30),
    ));
    expect(eventWhen(allDay), '10.27 화 – 10.29 목 종일');
    expect(
      eventWhen(
        CalendarEvent(
          start: DateTime(2026, 10, 27, 15),
          end: DateTime(2026, 10, 27, 16),
          title: 'a',
          location: '강남역',
        ),
      ),
      '10.27 화 15:00–16:00 · 강남역',
    );
  });

  test('uuid v4 모양', () {
    final id = newId();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    expect(newId(), isNot(id));
  });
}
