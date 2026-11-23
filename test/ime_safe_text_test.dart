import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/ime_safe_text.dart';
import 'package:just_board/common/markdown_editing.dart';

void main() {
  setUp(() => ImeSafeTextController.debugWindowsOverride = true);
  tearDown(() => ImeSafeTextController.debugWindowsOverride = null);

  // 윈도우 엔진이 보내는 잘못된 값: 조합 중인 '녕' 앞에 커서
  const broken = TextEditingValue(
    text: '안녕',
    selection: TextSelection.collapsed(offset: 1),
    composing: TextRange(start: 1, end: 2),
  );

  test('조합 중인 한글 앞의 커서를 조합 끝으로 옮긴다', () {
    final c = ImeSafeTextController()..value = broken;
    expect(c.selection, const TextSelection.collapsed(offset: 2));
    expect(c.value.composing, const TextRange(start: 1, end: 2));
  });

  test('조합이 없거나 한글이 아니면 그대로 둔다', () {
    const plain = TextEditingValue(
      text: '안녕',
      selection: TextSelection.collapsed(offset: 1),
    );
    expect(ImeSafeTextController.fixHangulCaret(plain), plain);
    const japanese = TextEditingValue(
      text: 'あいう',
      selection: TextSelection.collapsed(offset: 1),
      composing: TextRange(start: 0, end: 3),
    );
    expect(ImeSafeTextController.fixHangulCaret(japanese), japanese);
  });

  test('윈도우가 아니면 손대지 않는다', () {
    ImeSafeTextController.debugWindowsOverride = false;
    expect(ImeSafeTextController.fixHangulCaret(broken), broken);
  });

  test('메모 내용칸(마크다운)도 같이 고친다', () {
    final c = MarkdownEditingController(
      accent: Colors.white,
      muted: Colors.grey,
    )..value = broken;
    expect(c.selection, const TextSelection.collapsed(offset: 2));
  });

  testWidgets('입력칸에 한글을 칠 때 커서가 글자 뒤에 남는다', (tester) async {
    final c = ImeSafeTextController();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: TextField(controller: c)),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '안',
        selection: TextSelection.collapsed(offset: 0),
        composing: TextRange(start: 0, end: 1),
      ),
    );
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '안',
        selection: TextSelection.collapsed(offset: 1),
      ),
    );
    await tester.pump();
    tester.testTextInput.updateEditingValue(broken);
    await tester.pump();
    expect(c.text, '안녕');
    expect(c.selection.baseOffset, 2);
  });
}
