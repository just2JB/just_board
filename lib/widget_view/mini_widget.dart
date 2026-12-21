import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../app/window_mode.dart';
import '../common/busy_dot.dart';
import '../common/format.dart';
import '../common/note_row.dart';
import '../common/widget_palette.dart';
import '../data/app_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 바탕화면에 떠 있는 미니 위젯.
/// 크기가 커져도 위쪽 순서(다음 일정 → 추천 순서대로 메모 → 메모 입력, D-day, 달력)는 그대로다.
class MiniWidget extends StatelessWidget {
  const MiniWidget({super.key, required this.mode});

  final ViewMode mode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;

    return WidgetSurface(
      child: ListenableBuilder(
        listenable: data,
        // 넘치면 휠로 내려 본다 (마우스로 끌면 창이 움직인다)
        builder: (context, _) => SingleChildScrollView(
          // Ctrl+휠은 투명도에 쓴다
          physics: const NoCtrlScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // const면 데이터가 바뀌어도 다시 안 그려진다.
              // ignore: prefer_const_constructors
              _NextEvent(),
              if (mode != ViewMode.widgetS)
                ..._laterToday(context, data, mode == ViewMode.widgetL ? 5 : 2),
              if (mode != ViewMode.widgetS) ...[
                _divider(c),
                ..._notes(context, data, mode == ViewMode.widgetL ? 7 : 4),
              ],
              if (mode == ViewMode.widgetL) ...[
                _divider(c),
                QuickMemo(onSubmit: data.addNote),
                const SizedBox(height: JbSpace.m),
                _ddayLine(context, data),
                _divider(c),
                _MiniMonth(data: data),
              ],
            ],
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
  List<Widget> _laterToday(BuildContext context, AppData data, int max) {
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
  List<Widget> _notes(BuildContext context, AppData data, int max) {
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

  Widget _ddayLine(BuildContext context, AppData data) {
    final today = DateTime.now();
    // 반복 D-day는 다음 날짜 기준이라 남은 날 순으로 다시 줄 세운다
    final upcoming =
        (data.ddays.where((d) => d.daysLeft(today) >= 0).toList()
              ..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today))))
            .take(3);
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

/// 위젯 창의 바탕: 배경 투명도를 따르는 카드, 끌면 창 이동, 두 번 누르면 대시보드,
/// Ctrl+휠로 투명도 조절. 할 일 위젯과 달력 위젯이 같이 쓴다
class WidgetSurface extends StatelessWidget {
  const WidgetSurface({
    super.key,
    required this.child,
    this.doubleTapToDashboard = true,
  });

  final Widget child;

  /// 아무 데나 두 번 누르면 대시보드. 누를 곳이 많은 달력은 끈다
  /// (켜 두면 한 번 누르기가 0.3초 늦고, 빨리 두 번 누르면 대시보드로 넘어간다)
  final bool doubleTapToDashboard;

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
        final theme = Theme.of(context);
        final bg = WidgetPalette.parse(window.background.value);
        // 고른 포인트 색과 배경색을 위젯 안 전체(체크, 오늘 표시, 칩)에 입힌다
        final c = context.colors.copyWith(
          accent: WidgetPalette.parse(window.accent.value),
          card: bg,
        );
        // 배경과 테두리만 옅어지고 글자는 그대로
        final keep = 1 - window.transparency.value / 100;
        return Theme(
          data: theme.copyWith(extensions: [c]),
          child: _TransparencyWheel(
            // 끌면 창이 움직인다. window_manager의 DragToMoveArea는 두 번 누르기를
            // 최대화에 써서 모든 누르기가 늦어지므로 직접 건다. 트랙패드 두 손가락은
            // 스크롤과 달력 넘기기에 쓰도록 빼 둔다
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              supportedDevices: const {
                PointerDeviceKind.mouse,
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
              },
              onPanStart: (_) => windowManager.startDragging(),
              // 오른쪽 클릭: 색 · 투명도 고르기
              onSecondaryTap: window.openCustomize,
              child: GestureDetector(
                onDoubleTap: doubleTapToDashboard
                    ? window.toggleDashboard
                    : null,
                child: AnimatedContainer(
                  duration: JbMotion.of(context, JbMotion.dot),
                  padding: const EdgeInsets.fromLTRB(
                    JbSpace.l,
                    JbSpace.m,
                    JbSpace.l,
                    JbSpace.m,
                  ),
                  decoration: BoxDecoration(
                    color: bg.withValues(alpha: keep),
                    borderRadius: BorderRadius.circular(JbRadius.card),
                    border: Border.all(
                      color: c.divider.withValues(alpha: c.divider.a * keep),
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Ctrl을 누르고 있는 동안은 휠로 목록이 안 굴러가게 한다
class NoCtrlScrollPhysics extends ScrollPhysics {
  const NoCtrlScrollPhysics({super.parent});

  @override
  NoCtrlScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      NoCtrlScrollPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      !HardwareKeyboard.instance.isControlPressed &&
      super.shouldAcceptUserOffset(position);
}

/// 위젯 위에서 Ctrl+휠: 배경 투명도를 5%씩 바꾼다. 바꾸는 동안 오른쪽 위에 값이 잠깐 뜬다.
/// 휠을 위로 굴리면 진해지고 아래로 굴리면 옅어진다
class _TransparencyWheel extends StatefulWidget {
  const _TransparencyWheel({required this.child});

  final Widget child;

  @override
  State<_TransparencyWheel> createState() => _TransparencyWheelState();
}

class _TransparencyWheelState extends State<_TransparencyWheel> {
  final _window = WindowModeController.instance;
  bool _showing = false;
  int _shownAt = 0;

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent ||
        !HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    // Ctrl을 누른 휠은 목록 스크롤 대신 여기서만 쓴다
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      if (dy == 0) return;
      _window.setTransparency(_window.transparency.value + (dy > 0 ? 5 : -5));
      final at = ++_shownAt;
      setState(() => _showing = true);
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted && at == _shownAt) setState(() => _showing = false);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Listener(
      onPointerSignal: _onSignal,
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          Positioned(
            top: JbSpace.s,
            right: JbSpace.s,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showing ? 1 : 0,
                duration: JbMotion.of(context, JbMotion.dot),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: JbSpace.s,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.background.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _window.transparency,
                    builder: (context, t, _) => Text(
                      '배경 투명도 $t%',
                      style: JbText.caption.copyWith(color: c.text),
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

class _NextEvent extends StatelessWidget {
  const _NextEvent();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final next = AppData.instance.nextEvent;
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

class QuickMemo extends StatefulWidget {
  const QuickMemo({super.key, required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<QuickMemo> createState() => QuickMemoState();
}

class QuickMemoState extends State<QuickMemo> {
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

/// L 위젯 맨 아래 이번 달 달력. 일정 있는 날은 점, D-day는 강조색 점.
/// 보기만 한다 (누르면 창이 끌리니까)
class _MiniMonth extends StatelessWidget {
  const _MiniMonth({required this.data});

  final AppData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = data.today;
    final first = DateTime(today.year, today.month);
    final daysInMonth = DateTime(today.year, today.month + 1, 0).day;
    final cells = <DateTime?>[
      for (var i = 0; i < first.weekday % 7; i++) null, // 일요일 시작
      for (var d = 1; d <= daysInMonth; d++)
        DateTime(today.year, today.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final small = JbText.caption.copyWith(fontSize: 10.5, color: c.textMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${today.month}월', style: JbText.caption.copyWith(color: c.text)),
        const SizedBox(height: JbSpace.xs),
        Row(
          children: [
            for (final w in ['일', '월', '화', '수', '목', '금', '토'])
              Expanded(
                child: Text(w, textAlign: TextAlign.center, style: small),
              ),
          ],
        ),
        for (var r = 0; r < cells.length; r += 7)
          SizedBox(
            height: 32,
            child: Row(
              children: [
                for (final day in cells.sublist(r, r + 7))
                  Expanded(
                    child: day == null
                        ? const SizedBox.shrink()
                        : _miniDay(c, day, day == today),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _miniDay(JbColors c, DateTime day, bool isToday) {
    final isDDay = data.isDDay(day);
    final eventCount = data.eventsOn(day).length;
    return Container(
      margin: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: isToday ? c.accent.withValues(alpha: 0.3) : null,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${day.day}',
            style: JbText.caption.copyWith(
              fontSize: 10.5,
              height: 1.1,
              color: c.text,
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 1),
          Container(
            width: isDDay ? 4 : 3,
            height: isDDay ? 4 : 3,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDDay ? c.accent : busyDotColor(c, eventCount),
            ),
          ),
        ],
      ),
    );
  }
}
