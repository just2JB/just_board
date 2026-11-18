import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/common/note_row.dart';
import 'package:just_board/dashboard/availability_view.dart';
import 'package:just_board/dashboard/month_calendar.dart';
import 'package:just_board/dashboard/note_detail.dart';
import 'package:just_board/data/sample_data.dart';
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
      MaterialApp(theme: buildTheme(Brightness.dark), home: const MobileHome()),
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
    final note = SampleData.instance.openNotes.first;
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

  testWidgets('폰: 추가 버튼으로 새 메모를 넣는다', (tester) async {
    await pumpPhone(tester);
    await tester.tap(find.byTooltip('추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('add-note')), '우유 사기');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(
      SampleData.instance.openNotes.any((n) => n.title == '우유 사기'),
      isTrue,
    );
    expect(find.byKey(const ValueKey('add-note')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰: 메모를 왼쪽으로 밀면 지워지고 되돌릴 수 있다', (tester) async {
    final data = SampleData.instance;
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
    final data = SampleData.instance;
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
}
