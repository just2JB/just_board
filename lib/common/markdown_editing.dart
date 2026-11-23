import 'package:flutter/material.dart';

import 'ime_safe_text.dart';

/// 쓰는 그대로 마크다운 모양이 입혀지는 입력칸용 컨트롤러 (노션처럼).
/// 기호(#, -, - [ ], >, **, ~~)는 쓰는 순간 숨기고 모양만 보인다.
/// 글자 수는 원문과 똑같이 둔다: 숨긴 기호는 아주 작게, 바꾼 기호(•, ☐)는 같은 길이로.
/// 줄 단위: # 제목, - 목록, 1. 숫자 목록, - [ ] 체크(끝나면 취소선), > 인용
/// 글자 단위: **굵게**, *기울임*, ~~취소선~~, `코드`, 주소
class MarkdownEditingController extends ImeSafeTextController {
  MarkdownEditingController({
    super.text,
    required this.accent,
    required this.muted,
  });

  Color accent;
  Color muted;

  static final _heading = RegExp(r'^(#{1,3})(\s+)');
  static final _task = RegExp(r'^(\s*)([-*])(\s+)\[( |x|X)\](\s+)');
  static final _bullet = RegExp(r'^(\s*)([-*])(\s+)');
  static final _ordered = RegExp(r'^(\s*)(\d+[.)])(\s+)');
  static final _quote = RegExp(r'^(>\s?)');
  static final _inline = <(RegExp, TextStyle Function(TextStyle))>[
    (RegExp(r'\*\*(.+?)\*\*'), (s) => s.copyWith(fontWeight: FontWeight.w700)),
    (
      RegExp(r'~~(.+?)~~'),
      (s) => s.copyWith(decoration: TextDecoration.lineThrough),
    ),
    (
      RegExp(r'(?<![*\w])\*(?!\*)(.+?)(?<!\*)\*(?![*\w])'),
      (s) => s.copyWith(fontStyle: FontStyle.italic),
    ),
    (
      RegExp(r'`([^`]+)`'),
      (s) => s.copyWith(
        fontFamily: 'Consolas',
        backgroundColor: const Color(0x22888888),
      ),
    ),
  ];
  static final _url = RegExp(r'https?://[^\s)]+');

  /// 목록 줄 앞 기호: 엔터로 다음 줄에 잇는다
  static final _listPrefix = RegExp(
    r'^(\s*)(?:([-*])\s+\[[ xX]\]\s+|([-*])\s+|(\d+)([.)])\s+)',
  );

  /// 백스페이스 한 번으로 통째로 지우는 줄 앞 기호 (숨겨져 있어서)
  static final _blockPrefix = RegExp(
    r'^(\s*)(?:[-*]\s+\[[ xX]\]\s+|[-*]\s+|\d+[.)]\s+|#{1,3}\s+|>\s?)',
  );

  // 클로드 입력창처럼: 목록에서 엔터 → 다음 줄에 기호를 잇고,
  // 빈 항목에서 엔터 → 목록 끝. 기호 바로 뒤에서 백스페이스 → 기호만 지운다.
  @override
  set value(TextEditingValue next) => super.value = _listEdit(
    value,
    ImeSafeTextController.fixHangulCaret(next),
  );

  static TextEditingValue _listEdit(TextEditingValue old, TextEditingValue v) {
    final composing = v.composing;
    if (!v.selection.isCollapsed ||
        !old.selection.isCollapsed ||
        (composing.isValid && !composing.isCollapsed)) {
      return v;
    }
    final c = v.selection.baseOffset;
    final t = v.text;

    // 엔터 한 번
    if (t.length == old.text.length + 1 &&
        c > 0 &&
        t[c - 1] == '\n' &&
        t.substring(0, c - 1) + t.substring(c) == old.text) {
      final lineStart = c - 2 < 0 ? 0 : t.lastIndexOf('\n', c - 2) + 1;
      final line = t.substring(lineStart, c - 1);
      final m = _listPrefix.firstMatch(line);
      if (m == null) return v;
      if (m.end == line.length) {
        // 빈 항목이면 기호를 지우고 목록을 끝낸다
        return TextEditingValue(
          text: t.substring(0, lineStart) + t.substring(c),
          selection: TextSelection.collapsed(offset: lineStart),
        );
      }
      final indent = m.group(1)!;
      final prefix = m.group(2) != null
          ? '$indent${m.group(2)} [ ] '
          : m.group(3) != null
          ? '$indent${m.group(3)} '
          : '$indent${int.parse(m.group(4)!) + 1}${m.group(5)} ';
      return TextEditingValue(
        text: t.substring(0, c) + prefix + t.substring(c),
        selection: TextSelection.collapsed(offset: c + prefix.length),
      );
    }

    // 백스페이스 한 번
    final p = old.selection.baseOffset;
    if (t.length == old.text.length - 1 &&
        p > 0 &&
        c == p - 1 &&
        old.text[p - 1] != '\n' &&
        old.text.substring(0, p - 1) + old.text.substring(p) == t) {
      final lineStart = p - 2 < 0 ? 0 : old.text.lastIndexOf('\n', p - 2) + 1;
      final m = _blockPrefix.firstMatch(old.text.substring(lineStart));
      if (m != null && lineStart + m.end == p) {
        return TextEditingValue(
          text: old.text.substring(0, lineStart) + old.text.substring(p),
          selection: TextSelection.collapsed(offset: lineStart),
        );
      }
    }
    return v;
  }

  /// 숨긴 기호: 자리는 남기되 안 보이게
  static const _hidden = TextStyle(
    fontSize: 0.1,
    color: Color(0x00000000),
    letterSpacing: 0,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final text = this.text;
    final chars = text.split('');
    final styles = List<TextStyle>.filled(text.length, base);

    void paint(int from, int to, TextStyle Function(TextStyle) f) {
      for (var i = from; i < to && i < styles.length; i++) {
        styles[i] = f(styles[i]);
      }
    }

    var start = 0;
    for (final line in text.split('\n')) {
      final end = start + line.length;
      if (_heading.firstMatch(line) case final m?) {
        final level = m.group(1)!.length;
        final size = (base.fontSize ?? 13) + (4 - level) * 3;
        paint(
          start,
          end,
          (s) => s.copyWith(fontSize: size, fontWeight: FontWeight.w700),
        );
        paint(start, start + m.end, (_) => _hidden);
      } else if (_task.firstMatch(line) case final m?) {
        final indent = m.group(1)!.length;
        final dash = start + indent;
        final box = dash + m.group(2)!.length + m.group(3)!.length;
        final done = m.group(4)!.toLowerCase() == 'x';
        // "- [ ]" → "☐" 하나만 보이게
        paint(dash, box, (_) => _hidden);
        chars[box] = done ? '☑' : '☐';
        paint(box, box + 1, (s) => s.copyWith(color: accent));
        paint(box + 1, box + 3, (_) => _hidden);
        if (done) {
          paint(
            start + m.end,
            end,
            (s) => s.copyWith(
              color: muted,
              decoration: TextDecoration.lineThrough,
            ),
          );
        }
      } else if (_bullet.firstMatch(line) case final m?) {
        final dash = start + m.group(1)!.length;
        chars[dash] = '•';
        paint(dash, dash + 1, (s) => s.copyWith(color: accent));
      } else if (_ordered.firstMatch(line) case final m?) {
        // 숫자는 내용이라 남기고 색만 입힌다
        final from = start + m.group(1)!.length;
        paint(
          from,
          from + m.group(2)!.length,
          (s) => s.copyWith(color: accent),
        );
      } else if (_quote.firstMatch(line) case final m?) {
        paint(
          start,
          end,
          (s) => s.copyWith(color: muted, fontStyle: FontStyle.italic),
        );
        paint(start, start + m.end, (_) => _hidden);
      }
      for (final (re, f) in _inline) {
        for (final m in re.allMatches(line)) {
          final inner = m.group(0)!.indexOf(m.group(1)!);
          paint(start + m.start, start + m.end, f);
          // 앞뒤 기호
          paint(start + m.start, start + m.start + inner, (_) => _hidden);
          paint(
            start + m.start + inner + m.group(1)!.length,
            start + m.end,
            (_) => _hidden,
          );
        }
      }
      for (final m in _url.allMatches(line)) {
        paint(
          start + m.start,
          start + m.end,
          (s) =>
              s.copyWith(color: accent, decoration: TextDecoration.underline),
        );
      }
      start = end + 1;
    }

    // 한글 조합 중인 글자에는 밑줄 (IME가 조합 위치를 알 수 있게)
    final composing = value.composing;
    if (withComposing && composing.isValid && !composing.isCollapsed) {
      paint(
        composing.start,
        composing.end,
        (s) => s.copyWith(decoration: TextDecoration.underline),
      );
    }

    // 같은 모양끼리 묶어서 한 조각으로
    final spans = <TextSpan>[];
    var from = 0;
    for (var i = 1; i <= text.length; i++) {
      if (i == text.length || styles[i] != styles[from]) {
        spans.add(
          TextSpan(text: chars.sublist(from, i).join(), style: styles[from]),
        );
        from = i;
      }
    }
    return TextSpan(style: base, children: spans);
  }
}
