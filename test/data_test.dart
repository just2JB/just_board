import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/data/timetable.dart';

void main() {
  final data = SampleData.instance;

  test('시간표가 요일마다 일정에 들어간다', () {
    final mon = data.eventsOn(DateTime(2026, 10, 26));
    expect(mon.map((e) => e.title), ['모바일앱개발', 'UMC 회장단 회의']);
    expect(mon.first.isClass, isTrue);
    expect(mon.last.isClass, isFalse);
    expect(data.eventsOn(DateTime(2026, 10, 29)), isEmpty); // 목요일 공강
  });

  test('구글 캘린더에도 있는 시간표는 한 번만', () {
    final classes = Semester.eventsOn(DateTime(2026, 10, 26));
    final google = [
      // 구글은 UTC로 읽힌다
      CalendarEvent(
        start: DateTime.utc(2026, 10, 26, 0),
        end: DateTime.utc(2026, 10, 26, 3),
        title: '모바일앱개발',
      ),
      CalendarEvent(
        start: DateTime.utc(2026, 10, 26, 12),
        end: DateTime.utc(2026, 10, 26, 13),
        title: 'UMC 회장단 회의',
      ),
      CalendarEvent(
        start: DateTime.utc(2026, 10, 26, 5),
        end: DateTime.utc(2026, 10, 26, 6),
        title: '점심 약속',
      ),
    ];
    final merged = mergeWithClasses(classes, google);
    expect(merged.map((e) => e.title), ['모바일앱개발', 'UMC 회장단 회의', '점심 약속']);
    expect(merged.map((e) => e.isClass), [true, false, false]);
    expect(merged.first.location, isNotNull);

    // 구글 기준: 구글에서 지운 수업(휴강)은 시간표에 있어도 안 보인다
    final cancelled = google.skip(1).toList();
    expect(mergeWithClasses(classes, cancelled).length, 3);
    expect(
      mergeWithClasses(
        classes,
        cancelled,
        keepUnmatched: false,
      ).map((e) => e.title),
      ['UMC 회장단 회의', '점심 약속'],
    );
  });

  test('학기 밖에는 시간표가 없다', () {
    expect(Semester.eventsOn(DateTime(2027, 1, 4)), isEmpty);
  });

  test('한 번만 있는 일정도 시간 순으로 섞인다', () {
    final tue = data.eventsOn(DateTime(2026, 11, 17));
    expect(tue.map((e) => e.title), ['인간공학과실습', '데이터베이스', '만취 정기 회의']);
  });

  test('메모는 추천 순위 → 나머지 → 끝난 것 순서', () {
    final titles = data.sortedNotes.map((n) => n.title).toList();
    expect(titles.take(3), ['UMC 공지 쓰기', '만취 회의 안건', '알고리즘 복습']);
    expect(titles.last, '데이터베이스 시험');
  });

  test('메모 내용 유무', () {
    expect(data.noteById('n2')!.hasBody, isTrue);
    expect(data.noteById('n3')!.hasBody, isFalse);
  });

  test('검색: 메모 내용과 일정 강의실까지 찾는다', () {
    expect(data.searchNotes('회비').map((n) => n.title), ['만취 회의 안건']);
    final rooms = data.searchEvents('409');
    expect(rooms, isNotEmpty);
    expect(rooms.every((e) => e.location!.contains('409')), isTrue);
    expect(data.searchEvents('   '), isEmpty);
  });

  test('메모 고치기, 고정, 삭제 되돌리기', () {
    final n = data.noteById('n4')!;
    data.updateNote(n, title: '   ');
    expect(n.title, '구독 요금 정리', reason: '빈 제목은 무시');
    data.updateNote(n, title: ' 구독 정리 ', body: '넷플릭스 해지\n\n');
    expect((n.title, n.body), ('구독 정리', '넷플릭스 해지'));

    data.togglePin(n);
    expect(n.pinned, isTrue);
    data.togglePin(n);

    final before = data.notes.indexOf(n);
    data.deleteNote(n);
    expect(data.noteById('n4'), isNull);
    expect(data.lastDeleted, same(n));
    data.undoDelete();
    expect(data.notes.indexOf(n), before);
    expect(data.lastDeleted, isNull);
  });
}
