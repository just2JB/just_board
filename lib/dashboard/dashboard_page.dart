import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../app/platform.dart';
import '../app/window_mode.dart';
import '../common/dash_card.dart';
import '../common/dday_card.dart';
import '../common/fade_in.dart';
import '../common/format.dart';
import '../common/live.dart';
import '../common/note_row.dart';
import '../common/swipe_nav.dart';
import '../common/tag_chips.dart';
import '../common/tap_target.dart';
import '../data/app_data.dart';
import '../data/models.dart';
import '../search/search_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/theme_mode.dart';
import '../theme/tokens.dart';
import 'availability_view.dart';
import 'event_edit.dart';
import 'login_card.dart';
import 'month_calendar.dart';
import 'note_detail.dart';
import 'quick_add.dart';

const _live = live;

/// 왼쪽은 달력 → 일정, 오른쪽은 메모 목록. 메모를 고르면 그 오른쪽에 내용 칸이 열린다.
/// AI 일정 분석은 오른쪽 아래 떠 있는 버튼 (올리면 결과, 누르면 분석).
/// 창이 좁으면 한 줄로 쌓고, 메모는 그 자리에서 펼친다.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;

    return ColoredBox(
      color: c.background,
      child: Column(
        children: [
          const _TitleBar(),
          Divider(height: 1, color: c.divider),
          Expanded(
            // 로그인 여부만 듣는다. 안쪽 카드는 카드마다 자기 부분을 듣는다
            child: ListenableBuilder(
              listenable: data.part(DataPart.account),
              builder: (context, _) => data.needsLogin
                  ? const LoginCard()
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, box) => box.maxWidth >= 900
                                ? const Padding(
                                    padding: EdgeInsets.all(JbSpace.l),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SizedBox(
                                          width: 300,
                                          child: ScheduleColumn(),
                                        ),
                                        SizedBox(width: JbSpace.l),
                                        Expanded(child: _MemoPane()),
                                      ],
                                    ),
                                  )
                                : const SingleChildScrollView(
                                    padding: EdgeInsets.all(JbSpace.l),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ScheduleColumn(scroll: false),
                                        SizedBox(height: JbSpace.l),
                                        _NotesCard(),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                        // AI 분석은 노트북의 Codex로만 돈다
                        if (isDesktop)
                          const Positioned(
                            right: JbSpace.l,
                            bottom: JbSpace.l,
                            child: _AnalysisFab(),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 달력(위) → 일정. 넓은 화면에서는 이 칸만 따로 스크롤한다.
class ScheduleColumn extends StatelessWidget {
  const ScheduleColumn({super.key, this.scroll = true, this.withDDays = true});

  final bool scroll;

  /// 폰 캘린더 탭은 오늘 탭에 D-day가 있어서 뺀다
  final bool withDDays;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MonthCalendar(),
        const SizedBox(height: JbSpace.l),
        const _ScheduleCard(),
        if (withDDays) ...[const SizedBox(height: JbSpace.l), const DDayCard()],
      ],
    );
    return scroll ? SingleChildScrollView(child: column) : column;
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
            child: _dragArea(
              Padding(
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
                      // 오프라인이거나 못 보낸 변경이 있으면 구름 아이콘.
                      // 마우스 올리면 이유, 누르면 바로 다시 연결해 본다
                      _live(on: const {DataPart.sync}, (context) {
                        final data = AppData.instance;
                        final status = data.syncStatus;
                        if (status == null) return const SizedBox.shrink();
                        final pending = data.pendingCount;
                        return Padding(
                          padding: const EdgeInsets.only(right: JbSpace.m),
                          child: Tooltip(
                            message: status,
                            child: GestureDetector(
                              onTap: data.reconnect,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      data.offline
                                          ? Icons.cloud_off
                                          : Icons.cloud_upload_outlined,
                                      size: 14,
                                      color: c.warning,
                                    ),
                                    if (data.offline || pending > 0) ...[
                                      const SizedBox(width: 4),
                                      Text(
                                        data.offline
                                            ? (pending > 0
                                                  ? '오프라인 · $pending'
                                                  : '오프라인')
                                            : '$pending',
                                        style: JbText.caption.copyWith(
                                          color: c.warning,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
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
          const _RefreshButton(),
          ValueListenableBuilder(
            valueListenable: ThemeModeController.instance,
            builder: (context, mode, _) => _BarButton(
              icon: ThemeModeController.iconOf(mode),
              tooltip: ThemeModeController.labelOf(mode),
              onTap: ThemeModeController.instance.cycle,
            ),
          ),
          if (isDesktop) ...[
            _BarButton(
              icon: Icons.picture_in_picture_alt_outlined,
              tooltip: '위젯으로',
              onTap: window.toggleDashboard,
            ),
            _BarButton(
              icon: Icons.close,
              tooltip: '닫기 (트레이로)',
              onTap: window.closeToTray,
            ),
          ],
        ],
      ),
    );
  }
}

/// 노트북에서는 제목 줄을 끌어 창을 옮긴다. 폰에는 옮길 창이 없다
Widget _dragArea(Widget child) =>
    isDesktop ? DragToMoveArea(child: child) : child;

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

/// 새로고침 (F5). 받는 동안은 작은 원이 돈다
class _RefreshButton extends StatelessWidget {
  const _RefreshButton();

  @override
  Widget build(BuildContext context) =>
      live(on: const {DataPart.sync}, (context) {
        final data = AppData.instance;
        if (!data.refreshing) {
          return _BarButton(
            icon: Icons.refresh,
            tooltip: '새로고침 (F5)',
            onTap: data.refresh,
          );
        }
        return const SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        );
      });
}

/// AI 일정 분석 결과. 떠 있는 분석 버튼에 마우스를 올리면 보인다.
/// 다른 카드와 같은 바탕에 왼쪽 강조색 줄 하나만.
class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard();

  @override
  Widget build(BuildContext context) =>
      _live(_build, on: const {DataPart.account, DataPart.notes});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;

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

  Widget _content(BuildContext context, AppData data) {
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
              Text(
                data.analyzing
                    ? '분석 중… (1분쯤)'
                    : (a.isEmpty ? '누르면 분석' : '누르면 다시 분석'),
                style: JbText.caption.copyWith(color: c.accent),
              ),
            ],
          ),
          const SizedBox(height: JbSpace.xs),
          if (a.isEmpty)
            Text(
              '앞으로 7일 일정과 남은 메모를 보고 정리해 줘.',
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

/// 오른쪽 아래 떠 있는 AI 분석 버튼.
/// 마우스를 올리면 위에 분석 결과 카드, 누르면 분석을 돌린다.
class _AnalysisFab extends StatefulWidget {
  const _AnalysisFab();

  @override
  State<_AnalysisFab> createState() => _AnalysisFabState();
}

class _AnalysisFabState extends State<_AnalysisFab> {
  bool _hover = false;
  bool _buttonHover = false;

  @override
  Widget build(BuildContext context) =>
      _live(_build, on: const {DataPart.account});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final motion = JbMotion.of(context, JbMotion.memo);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 버튼 쪽에서 커지며 나타난다
          AnimatedSwitcher(
            duration: motion,
            switchInCurve: JbMotion.curve,
            switchOutCurve: JbMotion.curve,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween(begin: 0.92, end: 1.0).animate(anim),
                alignment: Alignment.bottomRight,
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.bottomRight,
              children: [...previous, ?current],
            ),
            child: _hover
                ? Column(
                    key: const ValueKey('card'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 360, child: _AnalysisCard()),
                      // 카드와 버튼 사이 틈에서도 마우스가 빠지지 않게 투명하게 채운다
                      Container(
                        width: 360,
                        height: JbSpace.s,
                        color: Colors.transparent,
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          MouseRegion(
            cursor: data.analyzing
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click,
            onEnter: (_) => setState(() => _buttonHover = true),
            onExit: (_) => setState(() => _buttonHover = false),
            child: GestureDetector(
              onTap: data.analyzing ? null : data.analyze,
              child: AnimatedScale(
                scale: _buttonHover && !data.analyzing ? 1.08 : 1,
                duration: motion,
                curve: JbMotion.curve,
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: AnimatedSwitcher(
                    duration: motion,
                    child: data.analyzing
                        ? SizedBox(
                            key: const ValueKey('spin'),
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: c.background,
                            ),
                          )
                        : Icon(
                            Icons.auto_awesome,
                            size: 22,
                            color: c.background,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
    // 테두리 없는 한 줄 글: 번호만 강조색, 이유는 흐리게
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
  Widget build(BuildContext context) =>
      _live(_build, on: const {DataPart.schedule, DataPart.account});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final day = data.selectedDay;
    final events = data.eventsOn(day);
    final next = data.isViewingToday ? data.nextEvent : null;
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    return DashCard(
      header: Row(
        children: [
          _NavButton(icon: Icons.chevron_left, onTap: () => data.shiftDay(-1)),
          Expanded(
            child: FadeIn(
              key: ValueKey(day),
              child: Text(
                data.isViewingToday ? '오늘 · ${shortDate(day)}' : shortDate(day),
                textAlign: TextAlign.center,
                style: JbText.cardTitle,
              ),
            ),
          ),
          _NavButton(icon: Icons.chevron_right, onTap: () => data.shiftDay(1)),
          const SizedBox(width: JbSpace.m),
          // 이 날이 든 주의 빈 시간을 웬투밋처럼 본다
          Tooltip(
            message: '가능한 시간',
            child: _NavButton(
              icon: Icons.event_available_outlined,
              size: 16,
              color: c.accent,
              onTap: () => showAvailabilityDialog(context),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!data.isViewingToday)
            Padding(
              padding: const EdgeInsets.only(bottom: JbSpace.s),
              child: TapTarget(
                square: false,
                onTap: () => data.selectDay(data.today),
                child: Text(
                  '← 오늘로',
                  style: JbText.caption.copyWith(color: c.accent),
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
          if (data.canAddEvent) const QuickAdd(key: ValueKey('quick-add')),
          // 날짜를 넘기면 이전 일정은 바로 빠지고 새 일정만 살짝 떠오른다.
          // 옆으로 밀거나 트랙패드로 밀어도 하루씩 넘어간다
          SwipeNav(
            onPrev: () => data.shiftDay(-1),
            onNext: () => data.shiftDay(1),
            child: ConstrainedBox(
              // 일정이 없는 날도 밀 자리가 있게
              constraints: const BoxConstraints(
                minHeight: 64,
                minWidth: double.infinity,
              ),
              child: FadeIn(
                key: ValueKey(day),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (events.isEmpty)
                      Text(
                        '일정 없음',
                        style: JbText.body.copyWith(color: c.textMuted),
                      ),
                    for (final e in events)
                      EventRow(
                        event: e,
                        isNext: next != null && e.sameAs(next),
                      ),
                    if (data.isViewingToday) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: JbSpace.m,
                        ),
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
                        EventRow(event: e, isNext: false, dim: true),
                      if (data.eventsOn(tomorrow).isEmpty)
                        Text(
                          '일정 없음',
                          style: JbText.caption.copyWith(color: c.textMuted),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.onTap,
    this.size = 18,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => TapTarget(
    onTap: onTap,
    child: Icon(
      icon,
      size: isDesktop ? size : size + 4,
      color: color ?? context.colors.textMuted,
    ),
  );
}

/// 일정 한 줄. 수업은 왼쪽 세로줄 + 강의실, 다음 일정은 강조색 점.
class EventRow extends StatelessWidget {
  const EventRow({
    super.key,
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
    final row = _row(context, c, color);
    // 구글 캘린더 일정은 눌러서 고치거나 지운다
    if (!AppData.instance.canEdit(event)) return row;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showEventEditDialog(context, event),
        child: row,
      ),
    );
  }

  Widget _row(BuildContext context, JbColors c, Color color) {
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
  void initState() {
    super.initState();
    noteFilter.addListener(_refilter);
  }

  void _refilter() => setState(() {});

  @override
  void dispose() {
    noteFilter.removeListener(_refilter);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _live(_build, on: const {DataPart.notes});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final tag = noteFilter.value;
    final open = filterByTag(data.openNotes, tag);

    return DashCard(
      title: '메모',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TagChips(
            withAll: true,
            selected: tag,
            onPick: (t) => noteFilter.value = t,
          ),
          const SizedBox(height: JbSpace.s),
          NewNoteField(
            controller: _controller,
            onSubmitted: (text) {
              data.addNote(text, tag: tag);
              _controller.clear();
            },
          ),
          const SizedBox(height: JbSpace.m),
          for (final n in open) _row(data, n),
          if (open.isEmpty)
            Text(
              tag == null ? '남은 할 일 없음' : '$tag 할 일 없음',
              style: JbText.body.copyWith(color: c.textMuted),
            ),
          // 끝난 메모는 아래 접히는 칸으로 뺀다. 기본은 접힘
          if (filterByTag(data.doneNotes, tag) case final done
              when done.isNotEmpty) ...[
            DoneToggle(
              count: done.length,
              open: _showDone,
              onTap: () => setState(() => _showDone = !_showDone),
            ),
            if (_showDone)
              for (final n in done) _row(data, n),
          ],
          if (data.lastDeleted case final gone?) UndoBar(note: gone),
        ],
      ),
    );
  }

  Widget _row(AppData data, Note n) => NoteRow(
    key: ValueKey(n.id),
    note: n,
    rank: data.rankOf(n),
    expandable: true,
    showTag: noteFilter.value == null,
    onToggle: () => data.toggle(n),
    onEdit: ({title, body}) => data.updateNote(n, title: title, body: body),
    onPin: () => data.togglePin(n),
    onDelete: () => data.deleteNote(n),
  );
}

/// 넓은 화면의 메모 칸: 메모 목록(카드 없이 줄로) → 맨 아래 새 메모 칸.
/// 안 골랐으면 목록이 오른쪽 끝까지 차지하고, 고르면 오른쪽에 내용 칸이 열린다.
/// 새 메모를 넣으면 바로 골라서 내용을 쓴다.
class _MemoPane extends StatefulWidget {
  const _MemoPane();

  @override
  State<_MemoPane> createState() => _MemoPaneState();
}

class _MemoPaneState extends State<_MemoPane> {
  final _controller = TextEditingController();
  String? _selectedId;
  // 닫히는 동안에도 내용 칸을 그대로 보여 주려고 마지막에 고른 메모를 남겨 둔다
  String? _shownId;
  bool _showDone = false;

  @override
  void initState() {
    super.initState();
    noteFilter.addListener(_refilter);
  }

  void _refilter() => setState(() {});

  @override
  void dispose() {
    noteFilter.removeListener(_refilter);
    _controller.dispose();
    super.dispose();
  }

  void _select(Note n) => setState(() => _selectedId = _shownId = n.id);

  void _close() {
    FocusScope.of(context).unfocus();
    setState(() => _selectedId = null);
  }

  @override
  Widget build(BuildContext context) =>
      _live(_build, on: const {DataPart.notes});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final id = _selectedId;
    final selected = id == null ? null : data.noteById(id);
    final shownId = _shownId;
    final shown = shownId == null ? null : data.noteById(shownId);
    final motion = JbMotion.of(context, JbMotion.open);
    final tag = noteFilter.value;
    final open = filterByTag(data.openNotes, tag);
    final done = filterByTag(data.doneNotes, tag);
    final muted = JbText.body.copyWith(color: c.textMuted);

    return LayoutBuilder(
      builder: (context, box) {
        // 내용 칸은 전체의 5/9. 열고 닫을 때 폭이 미끄러지듯 바뀐다
        const gap = JbSpace.l * 2 + 1;
        final detailWidth = (box.maxWidth - gap) * 5 / 9;
        final list = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text('메모', style: JbText.cardTitle),
                const SizedBox(width: JbSpace.m),
                Expanded(
                  child: TagChips(
                    withAll: true,
                    selected: tag,
                    onPick: (t) => noteFilter.value = t,
                  ),
                ),
              ],
            ),
            const SizedBox(height: JbSpace.s),
            Expanded(
              child: ListView(
                children: [
                  for (final n in open) ..._line(data, n, selected),
                  if (open.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(JbSpace.s),
                      child: Text(
                        tag == null ? '남은 할 일 없음' : '$tag 할 일 없음',
                        style: muted,
                      ),
                    ),
                  if (done.isNotEmpty) ...[
                    DoneToggle(
                      count: done.length,
                      open: _showDone,
                      onTap: () => setState(() => _showDone = !_showDone),
                    ),
                    AnimatedSize(
                      duration: JbMotion.of(context, JbMotion.memo),
                      curve: JbMotion.curve,
                      alignment: Alignment.topLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_showDone)
                            for (final n in done) ..._line(data, n, selected),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (data.lastDeleted case final gone?) UndoBar(note: gone),
            const SizedBox(height: JbSpace.s),
            AnimatedPadding(
              duration: motion,
              curve: JbMotion.curve,
              // 안 골랐을 때는 오른쪽 아래 분석 버튼과 겹치지 않게 비운다
              padding: EdgeInsets.only(right: selected == null ? 64 : 0),
              child: NewNoteField(
                controller: _controller,
                // 태그로 거르고 있으면 새 메모도 그 태그로
                onSubmitted: (text) {
                  final n = data.addNote(text, tag: tag);
                  _controller.clear();
                  if (n != null) _select(n);
                },
              ),
            ),
          ],
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: list),
            AnimatedContainer(
              duration: motion,
              curve: JbMotion.curve,
              width: selected == null ? 0 : detailWidth + gap,
              // 다 닫히고 나면 내용 칸을 빼서 입력칸이 남지 않게
              onEnd: () {
                if (_selectedId == null && _shownId != null) {
                  setState(() => _shownId = null);
                }
              },
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: detailWidth + gap,
                  maxWidth: detailWidth + gap,
                  child: shown == null
                      ? const SizedBox.shrink()
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(width: JbSpace.l),
                            VerticalDivider(width: 1, color: c.divider),
                            const SizedBox(width: JbSpace.l),
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: JbMotion.of(context, JbMotion.memo),
                                switchInCurve: JbMotion.curve,
                                switchOutCurve: JbMotion.curve,
                                transitionBuilder: (child, anim) =>
                                    FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0.03, 0),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    ),
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.topLeft,
                                  children: [...previous, ?current],
                                ),
                                child: NoteDetail(
                                  key: ValueKey(shown.id),
                                  note: shown,
                                  onClose: _close,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 메모 한 줄과 그 아래 얇은 선
  List<Widget> _line(AppData data, Note n, Note? selected) => [
    NoteRow(
      key: ValueKey(n.id),
      note: n,
      rank: data.rankOf(n),
      selected: n.id == selected?.id,
      showTag: noteFilter.value == null,
      onSelect: () => _select(n),
      onToggle: () => data.toggle(n),
      onEdit: ({title, body}) => data.updateNote(n, title: title, body: body),
      onPin: () => data.togglePin(n),
      onDelete: () => data.deleteNote(n),
    ),
    Divider(height: 1, color: context.colors.divider),
  ];
}

/// 끝난 메모는 아래 접히는 칸으로 뺀다. 기본은 접힘
class DoneToggle extends StatelessWidget {
  const DoneToggle({
    super.key,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: JbSpace.m),
      child: TapTarget(
        square: false,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedRotation(
              turns: open ? 0.25 : 0,
              duration: JbMotion.of(context, JbMotion.memo),
              curve: JbMotion.curve,
              child: Icon(Icons.chevron_right, size: 16, color: c.textMuted),
            ),
            Text(
              '완료 $count개',
              style: JbText.caption.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class UndoBar extends StatelessWidget {
  const UndoBar({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: JbSpace.s),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '"${note.title}" 삭제함',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JbText.caption.copyWith(color: c.textMuted),
            ),
          ),
          TextButton(
            onPressed: AppData.instance.undoDelete,
            style: TextButton.styleFrom(
              foregroundColor: c.accent,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('되돌리기'),
          ),
        ],
      ),
    );
  }
}

class NewNoteField extends StatelessWidget {
  const NewNoteField({
    super.key,
    required this.controller,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 48,
      child: TextField(
        controller: controller,
        style: JbText.body.copyWith(fontSize: 15),
        cursorColor: c.accent,
        decoration: InputDecoration(
          hintText: '+ 새 메모',
          hintStyle: JbText.body.copyWith(fontSize: 15, color: c.textMuted),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: JbSpace.l,
            vertical: JbSpace.m + 2,
          ),
          enabledBorder: _border(c.divider),
          focusedBorder: _border(c.accent),
        ),
        onSubmitted: onSubmitted,
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.card),
    borderSide: BorderSide(color: color),
  );
}
