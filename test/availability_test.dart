import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/dashboard/availability_view.dart';
import 'package:just_board/dashboard/dashboard_page.dart';
import 'package:just_board/data/availability.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  final tue = DateTime(2026, 11, 17);
  final events = [
    CalendarEvent(
      start: DateTime(2026, 11, 17, 10, 30),
      end: DateTime(2026, 11, 17, 12),
      title: '인간공학과실습',
    ),
    CalendarEvent(
      start: DateTime(2026, 11, 17, 12),
      end: DateTime(2026, 11, 17, 15),
      title: '데이터베이스',
    ),
    CalendarEvent(
      start: DateTime(2026, 11, 17, 18, 10),
      end: DateTime(2026, 11, 17, 18, 40),
      title: '짧은 통화',
    ),
    CalendarEvent(
      start: tue,
      end: DateTime(2026, 11, 18),
      title: '생일',
      allDay: true,
    ),
  ];

  test('일정이 걸친 30분 칸은 모두 막히고, 하루 종일 일정은 막지 않는다', () {
    final d = DayAvailability(day: tue, events: events);
    expect(d.slotCount, 32); // 8시 ~ 24시
    expect(d.isFree(0), isTrue); // 08:00
    expect(d.isFree(4), isTrue); // 10:00–10:30 은 비어 있고
    expect(d.eventsIn(5).single.title, '인간공학과실습'); // 10:30부터 수업
    // 18:10–18:40 → 18:00 칸과 18:30 칸 둘 다
    expect(d.isFree(20), isFalse);
    expect(d.isFree(21), isFalse);
    expect(d.allDay.single.title, '생일');
  });

  test('빈 칸을 이어 붙여 구간으로, 지난 시간은 뺀다', () {
    final d = DayAvailability(day: tue, events: events);
    String fmt(List<(DateTime, DateTime)> r) => r
        .map((e) => '${e.$1.hour}:${e.$1.minute}-${e.$2.hour}:${e.$2.minute}')
        .join(' ');
    expect(fmt(d.freeRanges()), '8:0-10:30 15:0-18:0 19:0-0:0');
    expect(
      fmt(d.freeRanges(after: DateTime(2026, 11, 17, 15, 10))),
      '15:30-18:0 19:0-0:0',
    );
  });

  test('복사용 글: 지난 날은 빼고 24시는 24:00으로', () {
    final mon = mondayOf(tue);
    expect(mon, DateTime(2026, 11, 16));
    final week = [
      DayAvailability(day: mon, events: const []),
      DayAvailability(day: tue, events: events),
    ];
    expect(
      freeTimeText(week, now: DateTime(2026, 11, 17, 7)),
      '11.17 화  08:00–10:30, 15:00–18:00, 19:00–24:00',
    );
    final busy = DayAvailability(
      day: tue,
      events: [
        CalendarEvent(
          start: DateTime(2026, 11, 17, 7),
          end: DateTime(2026, 11, 18),
          title: '여행',
        ),
      ],
    );
    expect(freeTimeText([busy]), '11.17 화  가능한 시간 없음');
  });

  testWidgets('일정 카드 머리의 버튼으로 가능한 시간 창을 연다', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SampleData.instance.selectDay(tue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    await tester.tap(find.byTooltip('가능한 시간'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AvailabilityGrid), findsOneWidget);
    expect(find.text('11.16 월 – 11.22 일'), findsOneWidget);

    await tester.tap(find.byTooltip('다음 주'));
    await tester.pump();
    expect(find.text('11.23 월 – 11.29 일'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('폰 너비에서도 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) => Material(
            child: TextButton(
              onPressed: () => showAvailabilityDialog(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AvailabilityGrid), findsOneWidget);
  });
}
