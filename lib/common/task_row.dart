import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 할 일 한 줄. 체크하면 왼쪽에서 오른쪽으로 줄이 그어지고
/// 체크 박스가 퍼플로 잠깐 차오른다 (200ms).
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.onToggle,
    this.showTag = true,
  });

  final TaskItem task;
  final VoidCallback onToggle;
  final bool showTag;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = JbMotion.of(context, JbMotion.check);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
          child: Row(
            children: [
              AnimatedContainer(
                duration: d,
                curve: JbMotion.curve,
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: task.done ? c.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: task.done ? c.accent : c.textMuted,
                    width: 1,
                  ),
                ),
                child: task.done
                    ? Icon(Icons.check, size: 11, color: c.background)
                    : null,
              ),
              const SizedBox(width: JbSpace.s),
              Expanded(child: _StrikeText(task.title, done: task.done)),
              if (showTag) ...[
                const SizedBox(width: JbSpace.s),
                Text(
                  task.tag,
                  style: JbText.caption.copyWith(color: c.textMuted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StrikeText extends StatelessWidget {
  const _StrikeText(this.text, {required this.done});

  final String text;
  final bool done;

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
