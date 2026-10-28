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

  testWidgets('제미나이가 실패하면 찾은 내용으로 칸을 채운다', (tester) async {
    await pump(tester);
    // 테스트에는 서버가 없어서 해석이 항상 실패한다
    await tester.enterText(find.byType(TextField), '내일 오후 3시 강남역에서 동아리 회의');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.textContaining('칸을 채워 놨어'), findsOneWidget);
    String text(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    expect(text('manual-title'), '동아리 회의');
    expect(text('manual-start'), '15:00');
    expect(text('manual-place'), '강남역');
    expect(tester.takeException(), isNull);
  });

  testWidgets('직접 입력: 빈 칸 확인 후 종일 전환', (tester) async {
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
    expect(tester.takeException(), isNull);
  });
}
