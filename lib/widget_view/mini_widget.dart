import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../app/window_mode.dart';
import '../common/format.dart';
import '../common/note_row.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 바탕화면에 떠 있는 미니 위젯.
/// 크기가 커져도 위쪽 순서(다음 일정 → 추천 순서대로 메모 → 메모 입력, D-day, AI 분석)는 그대로다.
class MiniWidget extends StatelessWidget {
  const MiniWidget({super.key, required this.mode});

  final ViewMode mode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;

    return DragToMoveArea(
      child: GestureDetector(
        onDoubleTap: WindowModeController.instance.toggleDashboard,
        child: Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(JbRadius.card),
            border: Border.all(color: c.divider),
          ),
          padding: const EdgeInsets.fromLTRB(
            JbSpace.l,
            JbSpace.m,
            JbSpace.l,
            JbSpace.m,
          ),
          child: ListenableBuilder(
            listenable: data,
            // 넘치면 휠로 내려 본다 (마우스로 끌면 창이 움직인다)
            builder: (context, _) => SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // const면 데이터가 바뀌어도 다시 안 그려진다.
                  // ignore: prefer_const_constructors
                  _NextEvent(),
                  if (mode != ViewMode.widgetS)
                    ..._laterToday(
                      context,
                      data,
                      mode == ViewMode.widgetL ? 5 : 2,
                    ),
                  if (mode != ViewMode.widgetS) ...[
                    _divider(c),
                    ..._notes(context, data, mode == ViewMode.widgetL ? 7 : 4),
                  ],
                  if (mode == ViewMode.widgetL) ...[
                    _divider(c),
                    _QuickMemo(onSubmit: data.addNote),
                    const SizedBox(height: JbSpace.m),
                    _ddayLine(context, data),
                    const SizedBox(height: JbSpace.s),
                    Text(
                      data.analysis.isEmpty
                          ? 'AI 분석: 대시보드에서 눌러 줘'
                          : 'AI 분석: ${data.analysis.summary}',
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: JbText.caption.copyWith(color: c.textMuted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider(JbColors c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: JbSpace.s),
    child: Divider(height: 1, color: c.divider),
  );

  /// 다음 일정 뒤로 오늘 남은 일정 몇 개. 종일 일정은 맨 앞
  List<Widget> _laterToday(BuildContext context, SampleData data, int max) {
    final c = context.colors;
    final now = DateTime.now();
    final next = data.nextEvent;
    final rest = data
        .eventsOn(data.today)
        .where(
          (e) =>
              e.allDay ||
              (e.start.isAfter(now) && (next == null || !e.sameAs(next))),
        )
        .toList();
    if (rest.isEmpty) return const [];
    return [
      const SizedBox(height: JbSpace.xs),
      for (final e in rest.take(max))
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 2),
          child: Text(
            '${e.allDay ? '종일' : hhmm(e.start)}  ${e.title}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: JbText.caption.copyWith(color: c.textMuted),
          ),
        ),
      if (rest.length > max)
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 2),
          child: Text(
            '+${rest.length - max}개 더',
            style: JbText.caption.copyWith(color: c.textMuted, fontSize: 10.5),
          ),
        ),
    ];
  }

  /// 추천 순서대로 [max]개
  List<Widget> _notes(BuildContext context, SampleData data, int max) {
    final open = data.openNotes;
    final muted = JbText.caption.copyWith(color: context.colors.textMuted);
    if (data.needsLogin) {
      return [Text('대시보드(Ctrl+D)에서 로그인해줘', style: muted)];
    }
    if (open.isEmpty) return [Text('남은 할 일 없음', style: muted)];
    return [
      for (final n in open.take(max))
        NoteRow(note: n, rank: data.rankOf(n), onToggle: () => data.toggle(n)),
      if (open.length > max)
        Padding(
          padding: const EdgeInsets.only(top: JbSpace.xs),
          child: Text(
            '+${open.length - max}개 더',
            style: JbText.caption.copyWith(color: context.colors.textMuted),
          ),
        ),
    ];
  }

  Widget _ddayLine(BuildContext context, SampleData data) {
    final today = DateTime.now();
    final upcoming = data.ddays.where((d) => d.daysLeft(today) >= 0).take(3);
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, d) in upcoming.indexed) ...[
            if (i > 0) const TextSpan(text: '  ·  '),
            TextSpan(text: '${d.name} '),
            TextSpan(text: dLabel(d.daysLeft(today)), style: JbText.pixel),
          ],
        ],
      ),
      style: JbText.caption.copyWith(color: context.colors.text),
    );
  }
}

class _NextEvent extends StatelessWidget {
  const _NextEvent();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final next = SampleData.instance.nextEvent;
    final now = DateTime.now();
    final ongoing = next != null && next.start.isBefore(now);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: next == null ? c.textMuted : c.accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: JbSpace.s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                next == null
                    ? '오늘 남은 일정 없음'
                    : '${hhmm(next.start)} ${next.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: JbText.cardTitle,
              ),
              if (next != null)
                Text(
                  [
                    ongoing ? '진행 중' : timeUntil(next.start, now),
                    if (next.location != null) next.location!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: JbText.caption.copyWith(color: c.textMuted),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickMemo extends StatefulWidget {
  const _QuickMemo({required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<_QuickMemo> createState() => _QuickMemoState();
}

class _QuickMemoState extends State<_QuickMemo> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 30,
      child: TextField(
        controller: _controller,
        style: JbText.caption,
        cursorColor: c.accent,
        decoration: InputDecoration(
          hintText: '+ 새 메모',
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
          widget.onSubmit(text);
          _controller.clear();
        },
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide(color: color),
  );
}
