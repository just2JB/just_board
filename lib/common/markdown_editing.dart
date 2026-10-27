import 'package:flutter/material.dart';

/// 쓰는 그대로 마크다운 모양이 입혀지는 입력칸용 컨트롤러 (노션처럼).
/// 커서가 없는 줄은 기호(#, **, - [ ])를 숨기고 모양만 보인다.
/// 커서가 있는 줄만 기호를 흐리게 보여 줘서 고칠 수 있다.
/// 글자 수는 원문과 똑같이 둔다: 숨긴 기호는 아주 작게, 바꾼 기호(•, ☐)는 같은 길이로.
/// 줄 단위: # 제목, - 목록, - [ ] 체크(끝나면 취소선), > 인용
/// 글자 단위: **굵게**, *기울임*, ~~취소선~~, `코드`, 주소
class MarkdownEditingController extends TextEditingController {
  MarkdownEditingController({
    super.text,
    required this.accent,
    required this.muted,
  });

  Color accent;
  Color muted;

  /// 입력칸에 커서가 있을 때만 커서 줄의 기호를 보여 준다
  bool get focused => _focused;
  bool _focused = true;
  set focused(bool v) {
    if (v == _focused) return;
    _focused = v;
    notifyListeners();
  }

  static final _heading = RegExp(r'^(#{1,3})(\s+)');
  static final _task = RegExp(r'^(\s*)([-*])(\s+)\[( |x|X)\](\s+)');
  static final _bullet = RegExp(r'^(\s*)([-*])(\s+)');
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

    // 커서(또는 고른 범위)가 걸친 줄은 기호를 보여 준다
    final sel = selection;
    final selFrom = focused && sel.isValid ? sel.start : -1;
    final selTo = focused && sel.isValid ? sel.end : -1;

    var start = 0;
    for (final line in text.split('\n')) {
      final end = start + line.length;
      final active = selFrom >= 0 && selFrom <= end && selTo >= start;
      TextStyle mark(TextStyle s) =>
          active ? s.copyWith(color: muted) : _hidden;

      if (_heading.firstMatch(line) case final m?) {
        final level = m.group(1)!.length;
        final size = (base.fontSize ?? 13) + (4 - level) * 3;
        paint(
          start,
          end,
          (s) => s.copyWith(fontSize: size, fontWeight: FontWeight.w700),
        );
        paint(start, start + m.end, mark);
      } else if (_task.firstMatch(line) case final m?) {
        final indent = m.group(1)!.length;
        final dash = start + indent;
        final box = dash + m.group(2)!.length + m.group(3)!.length;
        final done = m.group(4)!.toLowerCase() == 'x';
        if (active) {
          paint(dash, box + 3, (s) => s.copyWith(color: accent));
        } else {
          // "- [ ]" → "☐" 하나만 보이게
          paint(dash, box, (_) => _hidden);
          chars[box] = done ? '☑' : '☐';
          paint(box, box + 1, (s) => s.copyWith(color: accent));
          paint(box + 1, box + 3, (_) => _hidden);
        }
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
        if (!active) chars[dash] = '•';
        paint(dash, dash + 1, (s) => s.copyWith(color: accent));
      } else if (_quote.firstMatch(line) case final m?) {
        paint(
          start,
          end,
          (s) => s.copyWith(color: muted, fontStyle: FontStyle.italic),
        );
        paint(
          start,
          start + m.end,
          (s) => active ? s.copyWith(color: accent) : _hidden,
        );
      }
      for (final (re, f) in _inline) {
        for (final m in re.allMatches(line)) {
          final inner = m.group(0)!.indexOf(m.group(1)!);
          paint(start + m.start, start + m.end, f);
          // 앞뒤 기호
          paint(start + m.start, start + m.start + inner, mark);
          paint(
            start + m.start + inner + m.group(1)!.length,
            start + m.end,
            mark,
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
