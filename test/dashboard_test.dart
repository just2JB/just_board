import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/app/platform.dart';
import 'package:just_board/common/link_card.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/common/markdown_editing.dart';
import 'package:just_board/common/note_row.dart';
import 'package:just_board/dashboard/dashboard_page.dart';
import 'package:just_board/dashboard/note_detail.dart';
import 'package:just_board/data/app_data.dart';
import 'package:just_board/theme/app_theme.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  testWidgets('폰에서는 창 버튼과 AI 분석 버튼 없이 그려진다', (tester) async {
    debugDesktopOverride = false;
    addTearDown(() => debugDesktopOverride = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('위젯으로'), findsNothing);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
  });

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
    AppData.instance.selectDay(DateTime(2026, 12, 3));
    await tester.pump();
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('완료된 메모는 아래 접힌 칸에 따로', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final done = AppData.instance.noteById('n5')!.title;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    expect(find.text(done), findsNothing);
    await tester.tap(find.text('완료 1개'));
    await tester.pump();
    expect(find.text(done), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('메모를 고르면 오른쪽에서 내용을 쓰고, 제목은 목록에서 더블클릭', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = AppData.instance;
    final note = data.noteById('n3')!; // 알고리즘 복습, 내용 없음

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    expect(find.byType(NoteDetail), findsNothing);

    // 고르면 오른쪽에 열리고, 누를 필요 없이 바로 쓴다. 잠깐 멈추면 저장
    await tester.tap(find.text('알고리즘 복습'), warnIfMissed: false);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    final bodyEditor = find.byKey(const ValueKey('note-body'));
    expect(bodyEditor, findsOneWidget);
    await tester.enterText(bodyEditor, '정렬, 분할 정복');
    await tester.pump(const Duration(seconds: 1));
    expect(note.body, '정렬, 분할 정복');

    // 목록에서 제목 더블클릭 → 고치고 Enter
    final title = find.descendant(
      of: find.byType(NoteRow),
      matching: find.text('알고리즘 복습'),
    );
    await tester.tap(title, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(title, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(NoteRow),
        matching: find.byType(TextField),
      ),
      '알고리즘 3장 복습',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(note.title, '알고리즘 3장 복습');
    expect(tester.takeException(), isNull);

    // 내용에 주소를 넣으면 짧은 링크와 북마크 카드가 붙는다.
    data.updateNote(note, body: '강의 자료 https://www.example.com/algo/ch3');
    await tester.pumpAndSettle();
    expect(find.byType(LinkCard), findsOneWidget);
    expect(find.textContaining('example.com/algo/ch3'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('새 메모를 넣으면 바로 골라서 내용을 쓴다', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    final input = find.widgetWithText(TextField, '+ 새 메모');
    await tester.enterText(input, '장보기');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsOneWidget);
    final title = tester.widget<TextField>(
      find.byKey(const ValueKey('note-title')),
    );
    expect(title.controller!.text, '장보기');
    // 내용이 비어 있으니 내용 칸에 바로 커서
    final body = tester.widget<TextField>(
      find.byKey(const ValueKey('note-body')),
    );
    expect(body.focusNode!.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('마크다운 체크 박스를 누르면 원문이 바뀐다', (tester) async {
    // 좁은 창에서는 메모를 그 자리에서 펼쳐 마크다운으로 그린다
    tester.view.physicalSize = const Size(800, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final note = AppData.instance.noteById('n2')!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(child: DashboardPage()),
      ),
    );
    await tester.ensureVisible(find.text('만취 회의 안건').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('만취 회의 안건').last, warnIfMissed: false);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('11/17 정기 회의'), findsOneWidget); // ## 가 제목으로

    // 두 번째 체크 박스 = "회비 사용 내역 공유"
    final unchecked = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_TaskBox',
    );
    expect(unchecked, findsNWidgets(2));
    // 누르는 칸이 커져서 화면이 길어졌다. 보이게 내린 다음 누른다
    await tester.ensureVisible(unchecked.at(1));
    await tester.pumpAndSettle();
    await tester.tap(unchecked.at(1));
    await tester.pumpAndSettle();
    expect(note.body, contains('- [x] **회비**'));
    expect(find.byType(TextField), findsOneWidget, reason: '편집으로 안 넘어감');
    expect(tester.takeException(), isNull);
  });

  testWidgets('쓰는 동안 마크다운 모양이 입혀진다', (tester) async {
    late TextSpan span;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            final controller = MarkdownEditingController(
              text: '## 제목\n- [x] 끝난 일\n**굵게** 보통',
              accent: Colors.purple,
              muted: Colors.grey,
            );
            span = controller.buildTextSpan(
              context: context,
              style: const TextStyle(fontSize: 13),
              withComposing: false,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    TextStyle? styleOf(String part) => span.children!
        .cast<TextSpan>()
        .firstWhere((s) => s.text!.contains(part))
        .style;
    expect(styleOf('제목')!.fontWeight, FontWeight.w700);
    expect(styleOf('제목')!.fontSize, greaterThan(13));
    expect(styleOf('끝난 일')!.decoration, TextDecoration.lineThrough);
    expect(styleOf('굵게')!.fontWeight, FontWeight.w700);
    expect(styleOf(' 보통')!.fontWeight, isNot(FontWeight.w700));
    // 기호는 숨기고(노션처럼) 체크는 ☑로 바꾸되, 글자 수는 원문과 같다
    expect(styleOf('##')!.fontSize, lessThan(1));
    expect(styleOf('**')!.color!.a, 0);
    expect(span.toPlainText(), contains('☑'));
    expect(span.toPlainText().length, '## 제목\n- [x] 끝난 일\n**굵게** 보통'.length);
  });

  test('목록에서 엔터 치면 기호가 이어지고, 빈 항목에서 엔터면 끝난다', () {
    final c = MarkdownEditingController(
      accent: Colors.purple,
      muted: Colors.grey,
    );
    void type(String text) {
      final v = c.value;
      final at = v.selection.baseOffset < 0
          ? v.text.length
          : v.selection.baseOffset;
      c.value = TextEditingValue(
        text: v.text.substring(0, at) + text + v.text.substring(at),
        selection: TextSelection.collapsed(offset: at + text.length),
      );
    }

    void backspace() {
      final v = c.value;
      final at = v.selection.baseOffset;
      c.value = TextEditingValue(
        text: v.text.substring(0, at - 1) + v.text.substring(at),
        selection: TextSelection.collapsed(offset: at - 1),
      );
    }

    c.value = const TextEditingValue(
      text: '- 우유',
      selection: TextSelection.collapsed(offset: 4),
    );
    type('\n');
    expect(c.text, '- 우유\n- ');
    type('\n');
    expect(c.text, '- 우유\n', reason: '빈 항목이면 목록 끝');

    c.value = const TextEditingValue(
      text: '1. 첫째',
      selection: TextSelection.collapsed(offset: 5),
    );
    type('\n');
    expect(c.text, '1. 첫째\n2. ');

    c.value = const TextEditingValue(
      text: '- [x] 끝남',
      selection: TextSelection.collapsed(offset: 8),
    );
    type('\n');
    expect(c.text, '- [x] 끝남\n- [ ] ');
    backspace();
    expect(c.text, '- [x] 끝남\n', reason: '숨은 기호는 한 번에 지운다');
  });
}
