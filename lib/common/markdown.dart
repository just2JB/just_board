import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'links.dart';

/// 메모 내용용 작은 마크다운. 패키지 없이 자주 쓰는 것만 그린다.
/// 줄 단위: # 제목, - 목록, 1. 번호, - [ ] 체크, > 인용, ``` 코드, ---
/// 글자 단위: **굵게**, *기울임*, ~~취소선~~, `코드`, [글](주소), 그냥 주소
sealed class MdBlock {
  const MdBlock();
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.text);
  final int level;
  final String text;
}

class MdBullet extends MdBlock {
  const MdBullet(this.depth, this.text, {this.number});
  final int depth;
  final String text;
  final int? number; // 번호 목록이면 번호
}

class MdTask extends MdBlock {
  const MdTask(this.depth, this.text, {required this.done, required this.line});
  final int depth;
  final String text;
  final bool done;
  final int line; // 원문에서 몇 번째 줄인지 (체크할 때 고칠 줄)
}

class MdQuote extends MdBlock {
  const MdQuote(this.text);
  final String text;
}

class MdCode extends MdBlock {
  const MdCode(this.text);
  final String text;
}

class MdRule extends MdBlock {
  const MdRule();
}

class MdGap extends MdBlock {
  const MdGap();
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.text);
  final String text;
}

final _heading = RegExp(r'^(#{1,3})\s+(.*)$');
final _task = RegExp(r'^(\s*)[-*]\s+\[( |x|X)\]\s+(.*)$');
final _bullet = RegExp(r'^(\s*)[-*]\s+(.*)$');
final _ordered = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$');
final _quote = RegExp(r'^>\s?(.*)$');
final _rule = RegExp(r'^\s*(-{3,}|\*{3,})\s*$');

List<MdBlock> parseMarkdown(String text) {
  final lines = text.split('\n');
  final out = <MdBlock>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trimLeft().startsWith('```')) {
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        code.add(lines[i]);
        i++;
      }
      out.add(MdCode(code.join('\n')));
      continue;
    }
    if (line.trim().isEmpty) {
      if (out.isNotEmpty && out.last is! MdGap) out.add(const MdGap());
      continue;
    }
    if (_rule.hasMatch(line)) {
      out.add(const MdRule());
      continue;
    }
    if (_heading.firstMatch(line) case final m?) {
      out.add(MdHeading(m.group(1)!.length, m.group(2)!));
    } else if (_task.firstMatch(line) case final m?) {
      out.add(
        MdTask(
          _depth(m.group(1)!),
          m.group(3)!,
          done: m.group(2) != ' ',
          line: i,
        ),
      );
    } else if (_bullet.firstMatch(line) case final m?) {
      out.add(MdBullet(_depth(m.group(1)!), m.group(2)!));
    } else if (_ordered.firstMatch(line) case final m?) {
      out.add(
        MdBullet(
          _depth(m.group(1)!),
          m.group(3)!,
          number: int.parse(m.group(2)!),
        ),
      );
    } else if (_quote.firstMatch(line) case final m?) {
      out.add(MdQuote(m.group(1)!));
    } else {
      out.add(MdParagraph(line));
    }
  }
  if (out.isNotEmpty && out.last is MdGap) out.removeLast();
  return out;
}

int _depth(String indent) => indent.replaceAll('\t', '  ').length ~/ 2;

/// [line]번째 줄의 체크 상태를 뒤집은 원문
String toggleTaskLine(String text, int line) {
  final lines = text.split('\n');
  if (line < 0 || line >= lines.length) return text;
  lines[line] = lines[line].replaceFirstMapped(
    RegExp(r'\[( |x|X)\]'),
    (m) => m.group(1) == ' ' ? '[x]' : '[ ]',
  );
  return lines.join('\n');
}

final _inline = RegExp(
  r'\*\*(.+?)\*\*' // 1 굵게
  r'|~~(.+?)~~' // 2 취소선
  r'|`([^`]+)`' // 3 코드
  r'|\[([^\]]+)\]\((https?://[^)\s]+)\)' // 4,5 [글](주소)
  r'|(https?://[^\s<>"]+)' // 6 그냥 주소
  r'|\*([^*\s][^*]*?)\*', // 7 기울임
);

/// 마크다운 내용을 그린다. 체크 박스를 누르면 [onToggleTask]로 줄 번호를 넘긴다.
class MarkdownView extends StatefulWidget {
  const MarkdownView(
    this.text, {
    super.key,
    required this.style,
    this.onToggleTask,
  });

  final String text;
  final TextStyle style;
  final ValueChanged<int>? onToggleTask;

  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final c = context.colors;
    final base = widget.style;
    final bright = base.copyWith(color: c.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in parseMarkdown(widget.text))
          switch (b) {
            MdHeading(:final level, :final text) => Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: _rich(
                text,
                bright.copyWith(
                  fontSize: const [15.0, 14.0, 13.0][level - 1],
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            MdBullet(:final depth, :final text, :final number) => _item(
              depth,
              Text(number == null ? '•' : '$number.', style: base),
              _rich(text, base),
            ),
            MdTask(:final depth, :final text, :final done, :final line) =>
              _item(
                depth,
                _TaskBox(
                  done: done,
                  onTap: widget.onToggleTask == null
                      ? null
                      : () => widget.onToggleTask!(line),
                ),
                _rich(
                  text,
                  done
                      ? base.copyWith(
                          decoration: TextDecoration.lineThrough,
                          decorationColor: c.textMuted,
                        )
                      : bright,
                ),
              ),
            MdQuote(:final text) => Container(
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.only(left: JbSpace.s),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: c.divider, width: 2)),
              ),
              child: _rich(text, base.copyWith(fontStyle: FontStyle.italic)),
            ),
            MdCode(:final text) => Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.all(JbSpace.s),
              decoration: BoxDecoration(
                color: c.divider.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(text, style: bright.copyWith(fontFamily: 'Consolas')),
            ),
            MdRule() => Divider(height: JbSpace.m, color: c.divider),
            MdGap() => const SizedBox(height: JbSpace.xs),
            MdParagraph(:final text) => _rich(text, base),
          },
      ],
    );
  }

  Widget _item(int depth, Widget marker, Widget body) => Padding(
    padding: EdgeInsets.only(left: depth * 14.0, top: 1, bottom: 1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 16, child: marker),
        Expanded(child: body),
      ],
    ),
  );

  Widget _rich(String text, TextStyle style) =>
      Text.rich(TextSpan(style: style, children: _spans(text)));

  List<InlineSpan> _spans(String text) {
    final c = context.colors;
    final spans = <InlineSpan>[];
    var last = 0;
    TextSpan link(String label, String url) {
      final r = TapGestureRecognizer()..onTap = () => openUrl(url);
      _recognizers.add(r);
      return TextSpan(
        text: label,
        recognizer: r,
        mouseCursor: SystemMouseCursors.click,
        style: TextStyle(
          color: c.accent,
          decoration: TextDecoration.underline,
          decorationColor: c.accent.withValues(alpha: 0.5),
        ),
      );
    }

    for (final m in _inline.allMatches(text)) {
      var end = m.end;
      final InlineSpan span;
      if (m.group(1) != null) {
        span = TextSpan(
          text: m.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        );
      } else if (m.group(2) != null) {
        span = TextSpan(
          text: m.group(2),
          style: const TextStyle(decoration: TextDecoration.lineThrough),
        );
      } else if (m.group(3) != null) {
        span = TextSpan(
          text: m.group(3),
          style: TextStyle(
            fontFamily: 'Consolas',
            color: c.text,
            backgroundColor: c.divider,
          ),
        );
      } else if (m.group(4) != null) {
        span = link(m.group(4)!, m.group(5)!);
      } else if (m.group(6) != null) {
        final url = trimUrl(m.group(6)!);
        end = m.start + url.length;
        span = link(shortUrl(url), url);
      } else {
        span = TextSpan(
          text: m.group(7),
          style: const TextStyle(fontStyle: FontStyle.italic),
        );
      }
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      spans.add(span);
      last = end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }
}

class _TaskBox extends StatelessWidget {
  const _TaskBox({required this.done, this.onTap});

  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(top: 2),
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: done ? c.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: done ? c.accent : c.textMuted),
          ),
          child: done ? Icon(Icons.check, size: 9, color: c.background) : null,
        ),
      ),
    );
  }
}
