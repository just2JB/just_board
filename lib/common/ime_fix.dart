import 'dart:io';

import 'package:flutter/services.dart';

/// 윈도우 한글 입력 버그 우회 (flutter/flutter#140739).
/// 받침이 다음 글자로 넘어갈 때(유니+ㅇ+ㅗ → 유니온) 윈도우 IME가 커서 위치를
/// 빼먹고 보내서, 커서가 조합 중인 글자 앞에 놓인다. 그대로 두면 "유온니"가 된다.
/// 한글 조합 중 커서는 늘 조합 글자 뒤에 있어야 하니 거기로 옮겨 준다.
class ImeCaretFix extends TextInputFormatter {
  const ImeCaretFix({this.enabled});

  /// 테스트에서 켜고 끄려고. 기본은 윈도우에서만.
  final bool? enabled;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!(enabled ?? Platform.isWindows)) return newValue;
    final c = newValue.composing;
    final s = newValue.selection;
    if (c.isValid &&
        !c.isCollapsed &&
        s.isValid &&
        s.isCollapsed &&
        s.baseOffset == c.start) {
      return newValue.copyWith(
        selection: TextSelection.collapsed(offset: c.end),
      );
    }
    return newValue;
  }
}

/// 한글을 치는 칸마다 inputFormatters에 넣는다
const imeFixes = <TextInputFormatter>[ImeCaretFix()];
