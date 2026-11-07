import 'package:flutter/material.dart';

import '../app/window_mode.dart';
import '../common/widget_palette.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 위젯 꾸미기: 배경색 · 포인트 색 · 배경 투명도. 고르면 바로 저장되고,
/// 대시보드에서 띄우므로 위젯 대신 위에 미리보기를 보여 준다.
/// 트레이 메뉴 "위젯 꾸미기"나 위젯 오른쪽 클릭으로 연다
Future<void> showWidgetCustomizeDialog(BuildContext context) => showDialog(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: context.colors.card,
    child: const SizedBox(width: 420, child: WidgetCustomizer()),
  ),
);

class WidgetCustomizer extends StatelessWidget {
  const WidgetCustomizer({super.key});

  @override
  Widget build(BuildContext context) {
    final window = WindowModeController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        window.transparency,
        window.background,
        window.accent,
      ]),
      builder: (context, _) {
        final c = context.colors;
        final t = window.transparency.value;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(JbSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('위젯 꾸미기', style: JbText.cardTitle.copyWith(color: c.text)),
              const SizedBox(height: JbSpace.m),
              _Preview(
                background: WidgetPalette.parse(window.background.value),
                accent: WidgetPalette.parse(window.accent.value),
                transparency: t,
              ),
              const SizedBox(height: JbSpace.l),
              _swatches(
                context,
                '배경색',
                WidgetPalette.backgrounds,
                window.background.value,
                (hex) => window.setColors(background: hex),
              ),
              const SizedBox(height: JbSpace.m),
              _swatches(
                context,
                '포인트 색',
                WidgetPalette.accents,
                window.accent.value,
                (hex) => window.setColors(accent: hex),
              ),
              const SizedBox(height: JbSpace.m),
              Row(
                children: [
                  Text('배경 투명도', style: JbText.body.copyWith(color: c.text)),
                  const Spacer(),
                  Text('$t%', style: JbText.body.copyWith(color: c.accent)),
                ],
              ),
              Slider(
                key: const ValueKey('widget-transparency'),
                value: t.toDouble(),
                max: 100,
                divisions: 20,
                activeColor: c.accent,
                onChanged: (v) => window.setTransparency(v.round()),
              ),
              Text(
                '0%면 불투명, 100%면 배경 없이 글자만. 위젯 위에서 Ctrl+휠로도 바꿀 수 있어',
                style: JbText.caption.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: JbSpace.m),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('닫기', style: TextStyle(color: c.accent)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 색 동그라미 줄. 많으면 줄을 바꾼다 (폰과 같은 모양)
  Widget _swatches(
    BuildContext context,
    String label,
    List<String> colors,
    String selected,
    ValueChanged<String> onPick,
  ) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: JbText.body.copyWith(color: c.text)),
        const SizedBox(height: JbSpace.s),
        Wrap(
          spacing: JbSpace.s,
          runSpacing: JbSpace.s,
          children: [
            for (final hex in colors)
              Tooltip(
                message: hex,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: ValueKey('swatch-$label-$hex'),
                    onTap: () => onPick(hex),
                    child: AnimatedContainer(
                      duration: JbMotion.of(context, JbMotion.dot),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: WidgetPalette.parse(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: hex == selected ? c.text : c.divider,
                          width: hex == selected ? 2.5 : 1,
                        ),
                      ),
                      child: hex == selected
                          ? Icon(
                              Icons.check,
                              size: 16,
                              color: WidgetPalette.onColor(
                                WidgetPalette.parse(hex),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// 위젯이 어떻게 보일지: 바탕화면 비슷한 무늬 위에 고른 색으로 작은 위젯을 그린다
class _Preview extends StatelessWidget {
  const _Preview({
    required this.background,
    required this.accent,
    required this.transparency,
  });

  final Color background;
  final Color accent;
  final int transparency;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final keep = 1 - transparency / 100;
    final onAccent = WidgetPalette.onColor(accent);
    final small = JbText.caption.copyWith(color: c.text);
    return Container(
      height: 150,
      padding: const EdgeInsets.all(JbSpace.l),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(JbRadius.card),
        // 투명도가 보이게 바탕화면 같은 그라데이션
        gradient: const LinearGradient(
          colors: [Color(0xFF3A4A5C), Color(0xFF8A96A3), Color(0xFF2B3440)],
        ),
      ),
      child: AnimatedContainer(
        duration: JbMotion.of(context, JbMotion.dot),
        padding: const EdgeInsets.all(JbSpace.m),
        decoration: BoxDecoration(
          color: background.withValues(alpha: keep),
          borderRadius: BorderRadius.circular(JbRadius.card),
          border: Border.all(
            color: c.divider.withValues(alpha: c.divider.a * keep),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: JbSpace.s),
                Text('14:00  데이터베이스', style: small),
              ],
            ),
            const SizedBox(height: JbSpace.s),
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(Icons.check, size: 11, color: onAccent),
                ),
                const SizedBox(width: JbSpace.s),
                Text('할 일 체크', style: small),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '달력 일정',
                    style: JbText.caption.copyWith(
                      fontSize: 10,
                      color: onAccent,
                    ),
                  ),
                ),
                const SizedBox(width: JbSpace.s),
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '7',
                    style: JbText.caption.copyWith(
                      fontSize: 11,
                      color: onAccent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
