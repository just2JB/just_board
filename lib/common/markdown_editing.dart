import 'package:flutter/material.dart';

/// 쓰는 그대로 마크다운 모양이 입혀지는 입력칸용 컨트롤러.
/// 기호(#, **, - [ ])는 지우지 않고 흐리게 남겨서 커서 위치가 글자와 어긋나지 않는다.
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

  static final _heading = RegExp(r'^(#{1,3})(\s+)');
  static final _task = RegExp(r'^(\s*[-*]\s+\[( |x|X)\])(\s+)');
  static final _bullet = RegExp(r'^(\s*(?:[-*]|\d+\.))(\s+)');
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

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final text = this.text;
    final styles = List<TextStyle>.filled(text.length, base);

    void paint(int from, int to, TextStyle Function(TextStyle) f) {
      for (var i = from; i < to && i < styles.length; i++) {
        styles[i] = f(styles[i]);
      }
    }

    TextStyle dim(TextStyle s) => s.copyWith(color: muted);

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
        paint(start, start + m.end, dim);
      } else if (_task.firstMatch(line) case final m?) {
        paint(
          start,
          start + m.group(1)!.length,
          (s) => s.copyWith(color: accent),
        );
        if (m.group(2)!.toLowerCase() == 'x') {
          paint(
            start + m.end,
            end,
            (s) => dim(s).copyWith(decoration: TextDecoration.lineThrough),
          );
        }
      } else if (_bullet.firstMatch(line) case final m?) {
        paint(
          start,
          start + m.group(1)!.length,
          (s) => s.copyWith(color: accent),
        );
      } else if (_quote.firstMatch(line) case final m?) {
        paint(start, end, (s) => dim(s).copyWith(fontStyle: FontStyle.italic));
        paint(start, start + m.end, (s) => s.copyWith(color: accent));
      }
      for (final (re, f) in _inline) {
        for (final m in re.allMatches(line)) {
          final inner = m.group(0)!.indexOf(m.group(1)!);
          paint(start + m.start, start + m.end, f);
          // 앞뒤 기호는 흐리게
          paint(start + m.start, start + m.start + inner, dim);
          paint(
            start + m.start + inner + m.group(1)!.length,
            start + m.end,
            dim,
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
        spans.add(TextSpan(text: text.substring(from, i), style: styles[from]));
        from = i;
      }
    }
    return TextSpan(style: base, children: spans);
  }
}
