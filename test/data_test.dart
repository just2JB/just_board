import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/app_data.dart';
import 'package:just_board/data/timetable.dart';

void main() {
  final data = AppData.instance;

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

  test('D-day 넣기 · 고치기 · 지우기, 날짜 순으로', () {
    final data = AppData.instance;
    final before = data.ddays.length;
    final a = data.addDDay('  나중  ', DateTime(2099, 5, 1, 13))!;
    final b = data.addDDay('먼저', DateTime(2099, 1, 1))!;
    expect(data.addDDay('  ', DateTime(2099)), isNull);
    expect(a.name, '나중');
    expect(a.date, DateTime(2099, 5, 1)); // 시각은 떼고 날짜만
    expect(data.ddays.indexOf(b), lessThan(data.ddays.indexOf(a)));

    data.updateDDay(b, name: '맨 뒤', date: DateTime(2099, 12, 31));
    final moved = data.ddays.firstWhere((d) => d.name == '맨 뒤');
    expect(moved.id, b.id);
    expect(data.ddays.indexOf(moved), greaterThan(data.ddays.indexOf(a)));

    data
      ..deleteDDay(a)
      ..deleteDDay(moved);
    expect(data.ddays.length, before);
  });

  test('태그 바꾸기, 새 메모 태그', () {
    final data = AppData.instance;
    final n = data.addNote('태그 테스트', tag: '만취')!;
    expect(n.tag, '만취');
    expect(data.addNote('기본 태그')!.tag, '개인');
    data.setTag(n, '학교');
    expect(n.tag, '학교');
    data
      ..deleteNote(n)
      ..deleteNote(data.notes.firstWhere((x) => x.title == '기본 태그'));
  });

  test('바뀐 부분에만 알린다', () {
    final data = AppData.instance;
    var notes = 0, schedule = 0;
    void onNotes() => notes++;
    void onSchedule() => schedule++;
    data.part(DataPart.notes).addListener(onNotes);
    data.part(DataPart.schedule).addListener(onSchedule);
    addTearDown(() {
      data.part(DataPart.notes).removeListener(onNotes);
      data.part(DataPart.schedule).removeListener(onSchedule);
    });
    // 처음 한 번은 지문을 맞추느라 울릴 수 있어서 한 번 맞춰 둔다
    data.notifyListeners();
    notes = schedule = 0;

    final n = data.addNote('알림 테스트')!;
    expect(notes, 1);
    expect(schedule, 0);

    data.shiftDay(1);
    expect(schedule, 1);
    expect(notes, 1);
    data.shiftDay(-1);

    // 아무것도 안 바뀌었으면 아무도 안 울린다
    final n2 = notes, s2 = schedule;
    data.notifyListeners();
    expect(notes, n2);
    expect(schedule, s2);
    data.deleteNote(n);
  });
}
