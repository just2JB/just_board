import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/ime_fix.dart';

void main() {
  const fix = ImeCaretFix(enabled: true);
  const old = TextEditingValue(text: '유닝');

  TextEditingValue composing(String text, int start, int caret) =>
      TextEditingValue(
        text: text,
        composing: TextRange(start: start, end: text.length),
        selection: TextSelection.collapsed(offset: caret),
      );

  test('조합 글자 앞에 놓인 커서를 뒤로 옮긴다 (유니 + 오)', () {
    final v = fix.formatEditUpdate(old, composing('유니오', 2, 2));
    expect(v.selection, const TextSelection.collapsed(offset: 3));
    expect(v.text, '유니오');
  });

  test('정상인 경우와 조합이 없는 경우는 그대로', () {
    final ok = composing('유니오', 2, 3);
    expect(fix.formatEditUpdate(old, ok), ok);
    const plain = TextEditingValue(
      text: '유니온',
      selection: TextSelection.collapsed(offset: 1),
    );
    expect(fix.formatEditUpdate(old, plain), plain);
    final off = const ImeCaretFix(enabled: false);
    final bad = composing('유니오', 2, 2);
    expect(off.formatEditUpdate(old, bad), bad);
  });
}
