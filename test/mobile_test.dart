import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/common/note_row.dart';
import 'package:just_board/common/tag_chips.dart';
import 'package:just_board/dashboard/availability_view.dart';
import 'package:just_board/dashboard/month_calendar.dart';
import 'package:just_board/dashboard/note_detail.dart';
import 'package:just_board/data/app_data.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/mobile/mobile_home.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  Finder rowOf(String title) =>
      find.ancestor(of: find.text(title).last, matching: find.byType(NoteRow));

  Future<void> pumpPhone(WidgetTester tester, {double width = 390}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      // 앱과 같이 폰 글자 배율을 넣어서 좁은 폰에서 넘치는지까지 본다
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: phoneText,
        home: const MobileHome(),
      ),
    );
  }

  testWidgets('폰: 탭 세 개가 오류 없이 그려진다', (tester) async {
    await pumpPhone(tester, width: 360);
    expect(find.text('다음 일정'), findsOneWidget);
    expect(find.text('할 일'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('캘린더'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthCalendar), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('메모'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 메모를 누르면 전체 화면으로 열리고 뒤로 가면 닫힌다', (tester) async {
    final note = AppData.instance.openNotes.first;
    await pumpPhone(tester);
    await tester.tap(find.text('메모'));
    await tester.pumpAndSettle();

    await tester.tap(rowOf(note.title));
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 추가 창에서 메모를 연달아 넣고, 빈 칸에서 완료하면 닫힌다', (tester) async {
    final data = AppData.instance;
    await pumpPhone(tester);
    await tester.tap(find.byTooltip('추가'));
    await tester.pumpAndSettle();

    // 태그를 고르고 두 개를 연달아
    await tester.tap(find.byKey(const ValueKey('tag-학교')));
    await tester.pump();
    final field = find.byKey(const ValueKey('add-note'));
    await tester.enterText(field, '우유 사기');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(field, findsOneWidget); // 창이 그대로 열려 있다
    await tester.enterText(field, '과제 내기');
    await tester.tap(find.byKey(const ValueKey('add-note-send')));
    await tester.pumpAndSettle();
    expect(find.text('2개 넣음'), findsOneWidget);

    final milk = data.openNotes.firstWhere((n) => n.title == '우유 사기');
    final hw = data.openNotes.firstWhere((n) => n.title == '과제 내기');
    expect(milk.tag, '학교');
    expect(hw.tag, '학교');

    // 빈 칸에서 완료하면 닫힌다
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(tester.takeException(), isNull);
    data.notes.removeWhere((n) => n == milk || n == hw);
  });

  testWidgets('폰: 메모 탭에서 태그로 거른다', (tester) async {
    final data = AppData.instance;
    final school = data.addNote('태그 거르기 학교', tag: '학교')!;
    final club = data.addNote('태그 거르기 만취', tag: '만취')!;
    addTearDown(() {
      data
        ..deleteNote(school)
        ..deleteNote(club);
      noteFilter.value = null;
    });
    await pumpPhone(tester);
    await tester.tap(find.text('메모').last);
    await tester.pumpAndSettle();
    // 전체일 때는 줄마다 태그가 보인다
    expect(find.byKey(ValueKey('row-tag-${school.id}')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tag-만취')));
    await tester.pumpAndSettle();
    expect(find.text('태그 거르기 만취'), findsOneWidget);
    expect(find.text('태그 거르기 학교'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 오늘 탭 할 일도 밀어서 끝내고, 지우면 되돌리기가 뜬다', (tester) async {
    final data = AppData.instance;
    final note = data.openNotes.first;
    await pumpPhone(tester);

    await tester.drag(rowOf(note.title), const Offset(500, 0));
    await tester.pump(AppData.checkLinger);
    await tester.pumpAndSettle();
    expect(note.done, isTrue);
    data.toggle(note); // 원래대로
    await tester.pump(AppData.checkLinger);
    await tester.pumpAndSettle();

    await tester.drag(rowOf(note.title), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(data.noteById(note.id), isNull);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(data.noteById(note.id), isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 메모 화면에서 지워도 돌아오면 되돌리기가 있다', (tester) async {
    final data = AppData.instance;
    final note = data.openNotes.first;
    await pumpPhone(tester);
    await tester.tap(rowOf(note.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('삭제'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsNothing);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(data.noteById(note.id), isNotNull);
  });

  testWidgets('폰: 메모 화면에서 태그를 바꾼다', (tester) async {
    final data = AppData.instance;
    final note = data.addNote('태그 바꾸기')!;
    addTearDown(() => data.deleteNote(note));
    await pumpPhone(tester);
    await tester.tap(rowOf(note.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-UMC')));
    await tester.pumpAndSettle();
    expect(note.tag, 'UMC');
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 오늘 탭에서 D-day를 넣고, 고치고, 지운다', (tester) async {
    final data = AppData.instance;
    await pumpPhone(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('dday-add')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('dday-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('dday-name')), '기말고사');
    await tester.tap(find.byKey(const ValueKey('dday-save')));
    await tester.pumpAndSettle();
    final added = data.ddays.firstWhere((d) => d.name == '기말고사');
    expect(added.daysLeft(data.today), 7); // 기본은 일주일 뒤

    await tester.scrollUntilVisible(find.text('기말고사'), 200);
    await tester.tap(find.text('기말고사'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('dday-name')), '기말 끝');
    await tester.tap(find.byKey(const ValueKey('dday-save')));
    await tester.pumpAndSettle();
    expect(data.ddays.any((d) => d.name == '기말 끝'), isTrue);
    expect(data.ddays.any((d) => d.name == '기말고사'), isFalse);

    await tester.tap(find.text('기말 끝'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dday-delete')));
    await tester.pumpAndSettle();
    expect(data.ddays.any((d) => d.name == '기말 끝'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 메모를 왼쪽으로 밀면 지워지고 되돌릴 수 있다', (tester) async {
    final data = AppData.instance;
    final note = data.openNotes.last;
    await pumpPhone(tester);
    await tester.tap(find.text('메모'));
    await tester.pumpAndSettle();

    await tester.drag(rowOf(note.title), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(data.noteById(note.id), isNull);
    expect(find.text('되돌리기'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(data.noteById(note.id), isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 캘린더 탭에서 가능한 시간을 연다', (tester) async {
    await pumpPhone(tester, width: 360);
    await tester.tap(find.text('캘린더'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('가능한 시간'));
    await tester.pumpAndSettle();
    expect(find.byType(AvailabilityGrid), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(AvailabilityGrid), findsNothing);
  });

  testWidgets('폰: 못 보낸 게 있으면 위에 구름이 뜬다', (tester) async {
    final data = AppData.instance;
    data.syncError = '보내기 실패';
    addTearDown(() => data.syncError = null);
    await pumpPhone(tester, width: 360);
    expect(find.byKey(const ValueKey('sync-status')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sync-status')));
    await tester.pump();
    expect(find.text('보내기 실패'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 위젯 버튼으로 투명도 · 색 설정을 연다 (좁은 폰에서도 안 넘침)', (tester) async {
    await pumpPhone(tester, width: 360);
    await tester.tap(find.byTooltip('홈 화면 위젯'));
    await tester.pumpAndSettle();
    expect(find.text('배경 투명도'), findsOneWidget);
    expect(find.byKey(const ValueKey('widget-transparency')), findsOneWidget);
    expect(find.byKey(const ValueKey('widget-color-#1E4FA8')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  /// 서버에서 다시 받은 것처럼: 내용은 같고 객체만 새로
  void reloadSame() {
    final data = AppData.instance;
    final copies = [
      for (final n in data.notes)
        Note(
          id: n.id,
          title: n.title,
          body: n.body,
          tag: n.tag,
          done: n.done,
          pinned: n.pinned,
        ),
    ];
    final days = [
      for (final d in data.ddays) DDay(id: d.id, name: d.name, date: d.date),
    ];
    data.notes
      ..clear()
      ..addAll(copies);
    data.ddays
      ..clear()
      ..addAll(days);
    data.notifyListeners();
  }

  testWidgets('폰: 다시 받은 뒤에도 체크와 밀어서 지우기가 먹는다', (tester) async {
    final data = AppData.instance;
    await pumpPhone(tester);
    final title = data.openNotes.first.title;
    reloadSame();
    await tester.pumpAndSettle();

    await tester.drag(rowOf(title), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(data.notes.any((n) => n.title == title), isFalse);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();

    // 같은 메모를 한 번 더 지워도 되돌리기가 다시 뜬다
    await tester.drag(rowOf(title), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(data.notes.any((n) => n.title == title), isTrue);
  });

  testWidgets('폰: 다시 받은 뒤에도 D-day를 고칠 수 있다', (tester) async {
    final data = AppData.instance;
    data.addDDay('다시받기 시험', data.today.add(const Duration(days: 2)));
    await pumpPhone(tester);
    reloadSame();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('다시받기 시험'), 200);
    // 시트를 연 뒤에 또 다시 받아도
    await tester.tap(find.text('다시받기 시험'));
    await tester.pumpAndSettle();
    reloadSame();
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('dday-name')), '다시받기 끝');
    await tester.tap(find.byKey(const ValueKey('dday-save')));
    await tester.pumpAndSettle();
    expect(data.ddays.map((d) => d.name), contains('다시받기 끝'));
    data.deleteDDay(data.ddays.firstWhere((d) => d.name == '다시받기 끝'));
  });

  testWidgets('폰: 오래된 반복 D-day(생일)도 날짜 고르기가 열린다', (tester) async {
    final data = AppData.instance;
    final bday = data.addDDay(
      '생일 테스트',
      DateTime(1970, 5, 10),
      repeat: DDay.yearly,
    )!;
    addTearDown(() => data.deleteDDay(bday));
    await pumpPhone(tester);
    await tester.scrollUntilVisible(find.text('생일 테스트'), 200);
    await tester.tap(find.text('생일 테스트'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1970.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dday-date')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
