import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/dashboard/quick_add.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  Future<void> pump(WidgetTester tester) async {
    // 폰 폭에서도 칸이 넘치지 않아야 한다
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(
          child: Padding(padding: EdgeInsets.all(16), child: QuickAdd()),
        ),
      ),
    );
  }

  testWidgets('일정 추가: 빈 칸 확인 후 종일 전환', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('quick-add-manual')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('manual-title')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('manual-add')));
    await tester.pump();
    expect(find.text('제목을 써줘.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('manual-title')), '빨래');
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('manual-start')))
          .controller!
          .text,
      matches(RegExp(r'^\d\d:00$')),
      reason: '빈 칸은 다음 정각으로 연다',
    );
    await tester.enterText(find.byKey(const ValueKey('manual-start')), '');
    await tester.tap(find.byKey(const ValueKey('manual-add')));
    await tester.pump();
    expect(find.text('시작 시각을 써주거나 종일로 바꿔줘.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('manual-start')), '오후 3시');
    await tester.pump();
    expect(find.textContaining('15:00–16:00'), findsOneWidget);
    // 테스트에는 캘린더 연결이 없어서 넣기는 실패하고, 칸은 그대로 남는다
    await tester.tap(find.byKey(const ValueKey('manual-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('캘린더에 못 넣었어'), findsOneWidget);
    expect(find.byKey(const ValueKey('manual-title')), findsOneWidget);

    await tester.tap(find.text('종일'));
    await tester.pump();
    expect(find.byKey(const ValueKey('manual-start')), findsNothing);
    expect(find.textContaining('종일'), findsWidgets);

    // Esc 대신 취소 버튼으로 닫기
    await tester.tap(find.text('취소'));
    await tester.pump();
    expect(find.byKey(const ValueKey('manual-title')), findsNothing);
    expect(find.byKey(const ValueKey('quick-add-manual')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰 추가 시트에서는 칸이 열린 채로 뜬다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: QuickAdd(startOpen: true)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('manual-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add-manual')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
