import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_board/app/window_mode.dart';
import 'package:just_board/widget_view/mini_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/common/swipe_nav.dart';
import 'package:just_board/dashboard/dashboard_page.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  Future<void> pumpSwipe(WidgetTester tester, List<int> log) =>
      tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Center(
              child: SizedBox(
                width: 300,
                height: 200,
                child: SwipeNav(
                  onPrev: () => log.add(-1),
                  onNext: () => log.add(1),
                  child: const Text('내용'),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('왼쪽으로 밀면 다음, 오른쪽으로 밀면 이전, 짧게 밀면 제자리', (tester) async {
    final log = <int>[];
    await pumpSwipe(tester, log);

    await tester.drag(find.text('내용'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.text('내용'), const Offset(120, 0));
    await tester.pumpAndSettle();
    // 천천히 조금만: 넘어가지 않는다
    await tester.timedDrag(
      find.text('내용'),
      const Offset(-20, 0),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(log, [1, -1]);
  });

  testWidgets('마우스로 끌어도, 트랙패드로 밀어도 넘어간다', (tester) async {
    final log = <int>[];
    await pumpSwipe(tester, log);
    final at = tester.getCenter(find.text('내용'));

    await tester.dragFrom(
      at,
      const Offset(-120, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(at));
    for (var i = 1; i <= 6; i++) {
      await tester.sendEventToBinding(
        pad.panZoomUpdate(at, pan: Offset(20.0 * i, 0)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pumpAndSettle();
    expect(log, [1, -1]);
  });

  testWidgets('가로 휠은 한 번 모이면 한 번만 넘긴다', (tester) async {
    final log = <int>[];
    await pumpSwipe(tester, log);
    final at = tester.getCenter(find.text('내용'));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(at));

    for (var i = 0; i < 6; i++) {
      await tester.sendEventToBinding(mouse.scroll(const Offset(30, 0)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // 세로 휠은 무시
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 200)));
    await tester.pumpAndSettle();
    expect(log, [1]);
  });

  testWidgets('대시보드 달력과 일정 카드를 밀어서 넘긴다', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = SampleData.instance;
    data.selectDay(DateTime(2026, 11, 7));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    expect(find.text('2026년 11월'), findsOneWidget);

    // 달력: 날짜 칸(15일)을 잡고 왼쪽으로 → 12월
    await tester.drag(find.text('15').first, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(data.selectedDay, DateTime(2026, 11, 7)); // 달만 넘기고 날은 그대로

    // 일정 카드: 오른쪽으로 밀면 하루 전
    final before = data.selectedDay;
    await tester.drag(
      find.byType(SwipeNav).last,
      const Offset(150, 0),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(data.selectedDay, before.subtract(const Duration(days: 1)));
    expect(tester.takeException(), isNull);
    data.selectDay(data.today);
  });

  testWidgets('위젯 위에서 Ctrl+휠로 배경 투명도를 바꾼다 (목록은 안 굴러감)', (tester) async {
    final window = WindowModeController.instance;
    window.transparency.value = 0;
    addTearDown(() => window.transparency.value = 0);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(
          child: Center(
            // 내용이 넘쳐서 안에서 스크롤이 되는 크기
            child: SizedBox(
              width: 320,
              height: 300,
              child: MiniWidget(mode: ViewMode.widgetL),
            ),
          ),
        ),
      ),
    );
    final at = tester.getCenter(find.byType(MiniWidget));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(at));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      await tester.pump();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(window.transparency.value, 20);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.pixels, 0);
    expect(find.text('배경 투명도 20%'), findsOneWidget);

    // Ctrl 없이 굴리면 그냥 스크롤
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    await tester.pump();
    expect(window.transparency.value, 20);
    expect(scroll.position.pixels, greaterThan(0));
    await tester.pump(const Duration(seconds: 2));
  });
}
