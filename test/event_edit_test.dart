import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/dashboard/event_edit.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  testWidgets('일정 고치기 창: 칸이 채워지고, 삭제는 두 번 눌러야 한다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEventEditDialog(
              context,
              CalendarEvent(
                id: 'abc',
                start: DateTime(2026, 11, 3, 15),
                end: DateTime(2026, 11, 3, 16, 30),
                title: '팀플 회의',
                location: '융합관',
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    String text(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    expect(find.text('일정 고치기'), findsOneWidget);
    expect(text('manual-title'), '팀플 회의');
    expect(text('manual-start'), '15:00');
    expect(text('manual-end'), '16:30');
    expect(text('manual-place'), '융합관');
    expect(find.text('저장'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('event-delete')));
    await tester.pump();
    expect(find.text('정말 삭제'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
