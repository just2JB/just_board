import 'package:flutter/material.dart';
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
}
