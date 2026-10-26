import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/dashboard/dashboard_page.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  testWidgets('대시보드가 레이아웃 오류 없이 그려진다', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    expect(tester.takeException(), isNull);

    // 다른 달로 날짜를 옮기면 달력도 따라간다.
    SampleData.instance.selectDay(DateTime(2026, 12, 3));
    await tester.pump();
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('메모 제목은 더블클릭으로, 내용은 펼쳐서 고친다', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = SampleData.instance;
    final note = data.noteById('n3')!; // 알고리즘 복습, 내용 없음

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );

    // 제목 더블클릭 → 고치고 Enter
    final title = find.text('알고리즘 복습').last;
    await tester.tap(title, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(title, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '알고리즘 3장 복습');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(note.title, '알고리즘 3장 복습');

    // 펼치면 "내용 추가" → 누르고 쓰고 Ctrl+Enter
    // 한 번 누르기는 더블클릭인지 300ms 기다린 뒤에 펼쳐진다.
    await tester.tap(find.text('알고리즘 3장 복습').last, warnIfMissed: false);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ 내용 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '정렬, 분할 정복');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(note.body, '정렬, 분할 정복');
    expect(note.hasBody, isTrue);
    expect(tester.takeException(), isNull);
  });
}
