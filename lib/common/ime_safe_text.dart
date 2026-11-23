import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 윈도우에서 한글을 칠 때 커서가 조합 중인 글자 앞으로 튀는 문제를 막는 입력칸 컨트롤러.
///
/// 플러터 윈도우 엔진이 마이크로소프트 한글 IME의 조합 커서 위치를 잘못 읽어서
/// (GCS_CURSORPOS가 없는 업데이트에서 묵은 값을 씀) 커서를 조합 글자 앞에 둔다.
/// 엔진 버그(flutter/flutter#140739)라 앱에서는 받은 값을 고쳐 둔다:
/// 한글을 조합하는 중에 커서가 조합 칸 안에 있으면 조합 칸 끝으로 옮긴다.
/// 한글은 조합이 늘 한 글자라 커서가 끝에 있는 게 맞다.
/// 엔진이 고쳐진 버전에서는 이미 끝에 있어서 아무것도 안 바뀐다.
class ImeSafeTextController extends TextEditingController {
  ImeSafeTextController({super.text});

  @override
  set value(TextEditingValue next) => super.value = fixHangulCaret(next);

  /// 테스트에서 윈도우인 척할 때만 쓴다
  @visibleForTesting
  static bool? debugWindowsOverride;

  static bool get _windows =>
      debugWindowsOverride ?? (!kIsWeb && Platform.isWindows);

  static final _hangul = RegExp(r'^[ᄀ-ᇿ㄰-㆏가-힣]+$');

  /// 조합 중인 한글 앞에 놓인 커서를 조합 끝으로
  static TextEditingValue fixHangulCaret(TextEditingValue v) {
    if (!_windows) return v;
    final comp = v.composing;
    final sel = v.selection;
    if (!comp.isValid ||
        comp.isCollapsed ||
        !sel.isValid ||
        !sel.isCollapsed ||
        comp.end > v.text.length) {
      return v;
    }
    final at = sel.baseOffset;
    if (at < comp.start || at >= comp.end) return v;
    if (!_hangul.hasMatch(v.text.substring(comp.start, comp.end))) return v;
    return v.copyWith(selection: TextSelection.collapsed(offset: comp.end));
  }
}
