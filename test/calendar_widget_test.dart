import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/theme/app_theme.dart';
import 'package:just_board/widget_view/calendar_widget.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  Future<void> pump(WidgetTester tester, Size size) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Material(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(size: size, child: const CalendarWidget()),
        ),
      ),
    ),
  );

  testWidgets('왼쪽 달력에 날마다 일정, 날짜를 누르면 오른쪽이 그날 일정으로', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = SampleData.instance;
    data.selectDay(data.today);

    await pump(tester, const Size(900, 650));
    expect(tester.takeException(), isNull);
    final t = data.today;
    expect(find.text('${t.month}월'), findsOneWidget);
    expect(find.textContaining('오늘 ·'), findsOneWidget);

    // 다른 날을 누르면 오른쪽이 그날로
    final other = DateTime(t.year, t.month, t.day == 1 ? 2 : 1);
    await tester.tap(find.text('${other.day}').first);
    await tester.pumpAndSettle();
    expect(data.selectedDay, other);
    expect(find.textContaining('오늘 ·'), findsNothing);

    // 다음 달 → '오늘'로 돌아오기
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.text('오늘'));
    await tester.pumpAndSettle();
    expect(data.selectedDay, t);
    expect(tester.takeException(), isNull);
  });

  testWidgets('작게 줄여도 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final s in const [
      Size(200, 160),
      Size(320, 650),
      Size(560, 400),
      Size(1000, 800),
    ]) {
      await pump(tester, s);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$s');
    }
  });
}
