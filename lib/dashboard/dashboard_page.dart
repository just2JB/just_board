import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../app/window_mode.dart';
import '../common/dash_card.dart';
import '../common/format.dart';
import '../common/live.dart';
import '../common/note_row.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../search/search_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'login_card.dart';
import 'month_calendar.dart';
import 'quick_add.dart';

const _live = live;

/// AI 분석과 추천 순서(뭐부터) → 일정(언제) → 메모(뭐를) → 달력과 D-day(앞으로).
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
              builder: (context, _) => data.needsLogin
                  ? const LoginCard()
                  : LayoutBuilder(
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
                              const _AnalysisCard(),
                              const SizedBox(height: JbSpace.l),
                              _Columns(
                                columns: columns,
                                children: const [
                                  _ScheduleCard(),
                                  _NotesCard(),
                                  _CalendarAndDDay(),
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
                      // 서버에 못 보냈으면 주황 점. 마우스 올리면 이유
                      _live((context) {
                        final err = SampleData.instance.syncError;
                        if (err == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(right: JbSpace.m),
                          child: Tooltip(
                            message: err,
                            child: Icon(
                              Icons.cloud_off,
                              size: 14,
                              color: c.warning,
                            ),
                          ),
                        );
                      }),
                      // 좁은 창에서는 검색 칸을 숨긴다
                      if (box.maxWidth >= 520)
                        GestureDetector(
                          onTap: () => showSearchDialog(context),
                          child: Container(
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
                              style: JbText.caption.copyWith(
                                color: c.textMuted,
                              ),
                            ),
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced(children, vertical: true),
      );
    }
    // 2단일 때는 마지막 카드를 아래로 내린다
    final top = children.take(columns).toList();
    final rest = children.skip(columns).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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

/// 버튼을 누를 때만 도는 AI 일정 분석 (Codex CLI).
/// 다른 카드와 같은 바탕에 왼쪽 보라 줄 하나만. 시선을 뺏지 않게.
class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard();

  @override
  Widget build(BuildContext context) => _live(_build);

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;

    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(JbRadius.card),
        border: Border.all(color: c.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: c.accent.withValues(alpha: 0.7)),
            Expanded(child: _content(context, data)),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, SampleData data) {
    final c = context.colors;
    final a = data.analysis;
    final muted = JbText.caption.copyWith(color: c.textMuted);
    final at = a.at;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: JbSpace.l,
        vertical: JbSpace.m,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('AI 일정 분석', style: muted),
              if (at != null) Text('  ·  ${_ago(at)}', style: muted),
              const Spacer(),
              TextButton.icon(
                onPressed: data.analyzing ? null : data.analyze,
                icon: Icon(Icons.auto_awesome, size: 14, color: c.accent),
                label: Text(
                  data.analyzing ? '분석 중… (1분쯤)' : (a.isEmpty ? '분석' : '다시 분석'),
                  style: JbText.caption.copyWith(color: c.text),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          if (a.isEmpty)
            Text(
              '누르면 앞으로 7일 일정과 남은 메모를 보고 정리해 줘.',
              style: JbText.body.copyWith(color: c.textMuted),
            )
          else ...[
            Text(a.summary, style: JbText.body),
            if (a.busy.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: JbSpace.xs),
                child: Text('바쁜 날  ${a.busy.join('  ·  ')}', style: muted),
              ),
            if (a.free.isNotEmpty)
              Text('빈 시간  ${a.free.join('  ·  ')}', style: muted),
          ],
          if (data.analysisError case final err?)
            Padding(
              padding: const EdgeInsets.only(top: JbSpace.xs),
              child: Text(
                err,
                style: JbText.caption.copyWith(color: c.warning),
              ),
            ),
          if (a.priorities.isNotEmpty) ...[
            const SizedBox(height: JbSpace.s),
            Wrap(
              spacing: JbSpace.l,
              runSpacing: JbSpace.xs,
              children: [
                for (final (i, p) in a.priorities.indexed)
                  _PriorityChip(
                    rank: i + 1,
                    note: data.noteById(p.noteId),
                    reason: p.reason,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return '방금';
    if (m < 60) return '$m분 전';
    if (m < 60 * 24) return '${m ~/ 60}시간 전';
    return '${at.month}/${at.day}';
  }
}

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({
    required this.rank,
    required this.note,
    required this.reason,
  });

  final int rank;
  final Note? note;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = note?.done ?? false;
    // 테두리 없는 한 줄 글: 번호만 보라, 이유는 흐리게
    return Text.rich(
      TextSpan(
        style: JbText.caption.copyWith(
          decoration: done ? TextDecoration.lineThrough : null,
          decorationColor: c.textMuted,
        ),
        children: [
          TextSpan(
            text: '$rank  ',
            style: TextStyle(
              color: done ? c.textMuted : c.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(
            text: note?.title ?? '(지워진 메모)',
            style: TextStyle(color: done ? c.textMuted : c.text),
          ),
          TextSpan(
            text: '  $reason',
            style: TextStyle(color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard();

  @override
  Widget build(BuildContext context) => _live(_build);

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final day = data.selectedDay;
    final events = data.eventsOn(day);
    final next = data.isViewingToday ? data.nextEvent : null;
    final tomorrow = DateTime(day.year, day.month, day.day + 1);

    return DashCard(
      header: Row(
        children: [
          _NavButton(icon: Icons.chevron_left, onTap: () => data.shiftDay(-1)),
          Expanded(
            child: Text(
              data.isViewingToday ? '오늘 · ${shortDate(day)}' : shortDate(day),
              textAlign: TextAlign.center,
              style: JbText.cardTitle,
            ),
          ),
          _NavButton(icon: Icons.chevron_right, onTap: () => data.shiftDay(1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!data.isViewingToday)
            Padding(
              padding: const EdgeInsets.only(bottom: JbSpace.s),
              child: GestureDetector(
                onTap: () => data.selectDay(data.today),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Text(
                    '← 오늘로',
                    style: JbText.caption.copyWith(color: c.accent),
                  ),
                ),
              ),
            ),
          if (data.calendarConfigured && !data.calendarConnected)
            Padding(
              padding: const EdgeInsets.only(bottom: JbSpace.s),
              child: OutlinedButton.icon(
                onPressed: data.connectCalendar,
                icon: Icon(Icons.event, size: 14, color: c.accent),
                label: Text(
                  '구글 캘린더 연결',
                  style: JbText.caption.copyWith(color: c.text),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: c.divider),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          if (data.canQuickAdd) const QuickAdd(key: ValueKey('quick-add')),
          if (events.isEmpty)
            Text('일정 없음', style: JbText.body.copyWith(color: c.textMuted)),
          for (final e in events)
            _EventRow(event: e, isNext: next != null && e.sameAs(next)),
          if (data.isViewingToday) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: JbSpace.m),
              child: Divider(height: 1, color: c.divider),
            ),
            Text(
              '내일 (${weekdayName(tomorrow)}) 미리보기',
              style: JbText.caption.copyWith(
                color: c.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: JbSpace.xs),
            for (final e in data.eventsOn(tomorrow).take(3))
              _EventRow(event: e, isNext: false, dim: true),
            if (data.eventsOn(tomorrow).isEmpty)
              Text('일정 없음', style: JbText.caption.copyWith(color: c.textMuted)),
          ],
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Icon(icon, size: 18, color: context.colors.textMuted),
      ),
    );
  }
}

/// 일정 한 줄. 수업은 왼쪽 세로줄 + 강의실, 다음 일정은 보라 점.
class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.isNext,
    this.dim = false,
  });

  final CalendarEvent event;
  final bool isNext;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final past = !dim && !event.allDay && event.end.isBefore(DateTime.now());
    final color = (past || dim) ? c.textMuted : c.text;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JbSpace.xs),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 12,
              child: Align(
                alignment: Alignment.centerLeft,
                child: event.isClass
                    ? Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: c.textMuted,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      )
                    : isNext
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
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.allDay
                        ? '종일  ${event.title}'
                        : '${hhmm(event.start)}  ${event.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JbText.body.copyWith(
                      color: color,
                      fontWeight: isNext ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if ((event.isClass || event.location != null) && !dim)
                    Text(
                      [
                        if (event.isClass) '수업',
                        if (event.location != null) event.location!,
                        '~${hhmm(event.end)}',
                      ].join(' · '),
                      style: JbText.caption.copyWith(
                        fontSize: 10.5,
                        color: c.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            if (isNext && event.isClass)
              Padding(
                padding: const EdgeInsets.only(left: JbSpace.s),
                child: Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotesCard extends StatefulWidget {
  const _NotesCard();

  @override
  State<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends State<_NotesCard> {
  final _controller = TextEditingController();
  bool _showDone = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _live(_build);

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;

    return DashCard(
      title: '메모',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 32,
            child: TextField(
              controller: _controller,
              style: JbText.body,
              cursorColor: c.accent,
              decoration: InputDecoration(
                hintText: '+ 새 메모 (제목이 곧 할 일)',
                hintStyle: JbText.caption.copyWith(color: c.textMuted),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: JbSpace.s,
                  vertical: JbSpace.s,
                ),
                enabledBorder: _border(c.divider),
                focusedBorder: _border(c.accent),
              ),
              onSubmitted: (text) {
                data.addNote(text);
                _controller.clear();
              },
            ),
          ),
          const SizedBox(height: JbSpace.m),
          for (final n in data.openNotes) _row(data, n),
          if (data.openNotes.isEmpty)
            Text('남은 할 일 없음', style: JbText.body.copyWith(color: c.textMuted)),
          // 끝난 메모는 아래 접히는 칸으로 뺀다. 기본은 접힘
          if (data.doneNotes case final done when done.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: JbSpace.m),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(() => _showDone = !_showDone),
                  child: Row(
                    children: [
                      Icon(
                        _showDone ? Icons.expand_more : Icons.chevron_right,
                        size: 16,
                        color: c.textMuted,
                      ),
                      Text(
                        '완료 ${done.length}개',
                        style: JbText.caption.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_showDone)
              for (final n in done) _row(data, n),
          ],
          if (data.lastDeleted case final gone?)
            Padding(
              padding: const EdgeInsets.only(top: JbSpace.s),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '"${gone.title}" 삭제함',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JbText.caption.copyWith(color: c.textMuted),
                    ),
                  ),
                  TextButton(
                    onPressed: data.undoDelete,
                    style: TextButton.styleFrom(
                      foregroundColor: c.accent,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('되돌리기'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(SampleData data, Note n) => NoteRow(
    key: ValueKey(n.id),
    note: n,
    rank: data.rankOf(n),
    expandable: true,
    showTag: true,
    onToggle: () => data.toggle(n),
    onEdit: ({title, body}) => data.updateNote(n, title: title, body: body),
    onPin: () => data.togglePin(n),
    onDelete: () => data.deleteNote(n),
  );

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide(color: color),
  );
}

class _CalendarAndDDay extends StatelessWidget {
  const _CalendarAndDDay();

  @override
  Widget build(BuildContext context) => _live(_build);

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final today = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MonthCalendar(),
        const SizedBox(height: JbSpace.l),
        DashCard(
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
