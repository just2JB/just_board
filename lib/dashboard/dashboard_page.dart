import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../app/window_mode.dart';
import '../common/format.dart';
import '../common/task_row.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 하루를 한 화면에: 브리핑이 맨 위, 그 아래 일정 · 할 일 · 메모와 D-day.
/// 창이 좁아지면 3단 → 2단 → 1단으로 바뀐다.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;

    return ColoredBox(
      color: c.background,
      child: Column(
        children: [
          const _TitleBar(),
          Divider(height: 1, color: c.divider),
          Expanded(
            child: ListenableBuilder(
              listenable: data,
              builder: (context, _) => LayoutBuilder(
                builder: (context, box) {
                  final columns = box.maxWidth >= 900
                      ? 3
                      : box.maxWidth >= 600
                      ? 2
                      : 1;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(JbSpace.l),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BriefingCard(text: data.briefing.summary),
                        const SizedBox(height: JbSpace.l),
                        _Columns(
                          columns: columns,
                          children: const [
                            _ScheduleCard(),
                            _TasksCard(),
                            _MemoAndDDay(),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final window = WindowModeController.instance;

    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: JbSpace.l),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      const Text('just_board', style: JbText.cardTitle),
                      const SizedBox(width: JbSpace.l),
                      Expanded(
                        child: Text(
                          koreanDate(DateTime.now()),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: JbText.caption.copyWith(color: c.textMuted),
                        ),
                      ),
                      // 좁은 창에서는 검색 칸을 숨긴다
                      if (box.maxWidth >= 520)
                        Container(
                          width: 136,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border.all(color: c.divider),
                            borderRadius: BorderRadius.circular(
                              JbRadius.button,
                            ),
                          ),
                          child: Text(
                            'Ctrl+K 검색',
                            style: JbText.caption.copyWith(color: c.textMuted),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _BarButton(
            icon: Icons.picture_in_picture_alt_outlined,
            tooltip: '위젯으로',
            onTap: window.toggleDashboard,
          ),
          _BarButton(
            icon: Icons.close,
            tooltip: '닫기 (위젯으로)',
            onTap: window.toggleDashboard,
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 16, color: context.colors.textMuted),
      tooltip: tooltip,
      onPressed: onTap,
    );
  }
}

class _Columns extends StatelessWidget {
  const _Columns({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (columns == 1) {
      return Column(children: _spaced(children, vertical: true));
    }
    // 2단일 때는 마지막 카드를 아래로 내린다
    final top = children.take(columns).toList();
    final rest = children.skip(columns).toList();
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced([
              for (final w in top) Expanded(child: w),
            ], vertical: false),
          ),
        ),
        for (final w in rest) ...[const SizedBox(height: JbSpace.l), w],
      ],
    );
  }

  List<Widget> _spaced(List<Widget> items, {required bool vertical}) => [
    for (final (i, w) in items.indexed) ...[
      if (i > 0)
        SizedBox(
          width: vertical ? 0 : JbSpace.l,
          height: vertical ? JbSpace.l : 0,
        ),
      w,
    ],
  ];
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(JbSpace.l),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(JbRadius.card),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: JbText.cardTitle),
          const SizedBox(height: JbSpace.m),
          child,
        ],
      ),
    );
  }
}

class _BriefingCard extends StatelessWidget {
  const _BriefingCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: JbSpace.l,
        vertical: JbSpace.m,
      ),
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(JbRadius.card),
        border: Border.all(color: c.accent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('아침 브리핑', style: JbText.cardTitle),
          const SizedBox(height: JbSpace.xs),
          Text(text, style: JbText.body),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final now = DateTime.now();
    final next = data.nextEvent;

    return _Card(
      title: '오늘 일정',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in data.todayEvents)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
              child: Row(
                children: [
                  SizedBox(
                    width: 12,
                    child: e == next
                        ? Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: c.accent,
                              shape: BoxShape.circle,
                            ),
                          )
                        : null,
                  ),
                  Text(
                    '${hhmm(e.start)}  ',
                    style: JbText.body.copyWith(
                      color: e.start.isBefore(now) ? c.textMuted : c.text,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JbText.body.copyWith(
                        color: e.start.isBefore(now) ? c.textMuted : c.text,
                        fontWeight: e == next
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TasksCard extends StatelessWidget {
  const _TasksCard();

  @override
  Widget build(BuildContext context) {
    final data = SampleData.instance;
    return _Card(
      title: '할 일',
      child: Column(
        children: [
          for (final t in data.tasks)
            TaskRow(task: t, onToggle: () => data.toggle(t)),
        ],
      ),
    );
  }
}

class _MemoAndDDay extends StatelessWidget {
  const _MemoAndDDay();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final today = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          title: '메모',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final m in data.memos)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
                  child: Text(
                    m.pinned ? '고정: ${m.text}' : m.text,
                    style: JbText.body,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: JbSpace.l),
        _Card(
          title: '다가오는 것',
          child: Column(
            children: [
              for (final d in data.ddays.where((d) => d.daysLeft(today) >= 0))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
                  child: Row(
                    children: [
                      Expanded(child: Text(d.name, style: JbText.body)),
                      Text(
                        dLabel(d.daysLeft(today)),
                        style: JbText.pixel.copyWith(color: c.text),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
