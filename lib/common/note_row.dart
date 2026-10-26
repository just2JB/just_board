import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 메모 한 줄: 체크 박스 + 제목(= 할 일) + 내용 표시(≡) + 추천 순위.
/// [expandable]이면 제목을 눌렀을 때 내용이 아래로 펼쳐진다.
class NoteRow extends StatefulWidget {
  const NoteRow({
    super.key,
    required this.note,
    required this.onToggle,
    this.rank,
    this.expandable = false,
    this.showTag = false,
  });

  final Note note;
  final VoidCallback onToggle;
  final int? rank;
  final bool expandable;
  final bool showTag;

  @override
  State<NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends State<NoteRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final note = widget.note;
    final canOpen = widget.expandable && note.hasBody;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
          child: Row(
            children: [
              _CheckBox(done: note.done, onTap: widget.onToggle),
              const SizedBox(width: JbSpace.s),
              Expanded(
                child: MouseRegion(
                  cursor: canOpen
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: canOpen
                        ? () => setState(() => _open = !_open)
                        : null,
                    child: _StrikeText(
                      note.title,
                      done: note.done,
                      bold: _open,
                    ),
                  ),
                ),
              ),
              if (note.hasBody) ...[
                const SizedBox(width: JbSpace.s),
                Tooltip(
                  message: '내용 있음',
                  child: Icon(Icons.notes, size: 14, color: c.textMuted),
                ),
              ],
              if (widget.showTag) ...[
                const SizedBox(width: JbSpace.s),
                Text(
                  note.tag,
                  style: JbText.caption.copyWith(color: c.textMuted),
                ),
              ],
              if (widget.rank != null && !note.done) ...[
                const SizedBox(width: JbSpace.s),
                RankBadge(rank: widget.rank!),
              ],
            ],
          ),
        ),
        AnimatedSize(
          duration: JbMotion.of(context, JbMotion.memo),
          curve: JbMotion.curve,
          alignment: Alignment.topLeft,
          child: _open && canOpen
              ? Container(
                  margin: const EdgeInsets.only(
                    left: 6,
                    top: JbSpace.xs,
                    bottom: JbSpace.s,
                  ),
                  padding: const EdgeInsets.only(left: JbSpace.m),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: c.accent, width: 1.5),
                    ),
                  ),
                  child: Text(
                    note.body,
                    style: JbText.caption.copyWith(color: c.textMuted),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// 보라색 동그라미 안의 추천 순위 숫자
class RankBadge extends StatelessWidget {
  const RankBadge({super.key, required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: c.accent),
      ),
      child: Text(
        '$rank',
        style: JbText.caption.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CheckBox extends StatelessWidget {
  const _CheckBox({required this.done, required this.onTap});

  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: JbMotion.of(context, JbMotion.check),
          curve: JbMotion.curve,
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: done ? c.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: done ? c.accent : c.textMuted),
          ),
          child: done ? Icon(Icons.check, size: 11, color: c.background) : null,
        ),
      ),
    );
  }
}

/// 체크하면 왼쪽에서 오른쪽으로 줄이 그어진다 (200ms)
class _StrikeText extends StatelessWidget {
  const _StrikeText(this.text, {required this.done, this.bold = false});

  final String text;
  final bool done;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 1 : 0),
      duration: JbMotion.of(context, JbMotion.check),
      curve: JbMotion.curve,
      builder: (context, t, _) => Align(
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JbText.body.copyWith(
                color: Color.lerp(c.text, c.textMuted, t),
                fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            Positioned.fill(
              child: CustomPaint(painter: _StrikePainter(t, c.textMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;
    final y = size.height / 2 + 1;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * progress, y),
      Paint()
        ..color = color
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.progress != progress || old.color != color;
}
