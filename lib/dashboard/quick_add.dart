import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/format.dart';
import '../data/event_guess.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 말로 일정 추가. Enter로 해석 → 확인 줄이 뜨면 한 번 더 Enter로 캘린더에 넣는다.
/// 문장을 고치면 확인은 사라지고, Esc는 취소.
/// 옆 버튼으로 칸을 직접 채울 수도 있고, 제미나이가 실패하면 문장에서 찾은
/// 날짜·시각·장소로 칸을 미리 채워 둔다. 확인하고 고쳐서 등록하면 된다.
class QuickAdd extends StatefulWidget {
  const QuickAdd({super.key});

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  CalendarEvent? _pending;
  String _pendingText = '';
  String? _error;
  String? _done;
  bool _busy = false;

  /// 직접 입력 칸. null이면 닫혀 있다.
  EventDraft? _draft;

  /// 칸을 새 값으로 다시 채울 때마다 올린다
  int _draftKey = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (_busy || text.isEmpty) return;
    // 문장을 그대로 두고 Enter면 확인, 고쳤으면 다시 해석
    if (_pending != null && _controller.text == _pendingText) return _confirm();
    setState(() {
      _busy = true;
      _pending = null;
      _error = null;
      _done = null;
      _draft = null;
    });
    try {
      _pending = await SampleData.instance.parseEvent(text);
      _pendingText = _controller.text;
    } catch (e) {
      // 제미나이가 안 되면 문장에서 찾은 걸로 칸을 채워 둔다
      _error = '$e 찾은 내용으로 칸을 채워 놨어. 확인하고 등록해줘.';
      _openDraft(guessEvent(text, DateTime.now()));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (_draft == null) _focus.requestFocus();
  }

  Future<void> _confirm() => _add(_pending!);

  Future<bool> _add(CalendarEvent e) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      await SampleData.instance.addEvent(e);
      SampleData.instance.selectDay(e.start);
      _done = '추가했어: ${e.title}';
      _pending = null;
      _draft = null;
      _controller.clear();
      ok = true;
    } catch (err) {
      _error = '캘린더에 못 넣었어: $err';
    }
    if (!mounted) return ok;
    setState(() => _busy = false);
    if (ok) _focus.requestFocus();
    return ok;
  }

  void _openDraft(EventDraft d) {
    _draft = d;
    _draftKey++;
  }

  /// 빈 칸으로 열기. 입력창에 문장이 있으면 그걸로 어림잡아 채운다.
  void _toggleManual() => setState(() {
    if (_draft != null) {
      _draft = null;
      return;
    }
    final text = _controller.text.trim();
    final now = DateTime.now();
    _pending = null;
    _error = null;
    _done = null;
    _openDraft(text.isEmpty ? _blank(now) : guessEvent(text, now));
  });

  /// 빈 칸: 보고 있는 날, 오늘이면 다음 정각 / 다른 날이면 10시
  EventDraft _blank(DateTime now) {
    final day = SampleData.instance.selectedDay;
    final today = SampleData.dateOnly(now) == day;
    final start = today && now.hour < 23 ? (now.hour + 1) * 60 : 10 * 60;
    return EventDraft(title: '', date: day, start: start);
  }

  /// 확인 줄에서 "고치기": 제미나이가 읽은 걸 칸으로 옮긴다
  void _editPending() => setState(() {
    _openDraft(draftFromEvent(_pending!));
    _pending = null;
  });

  void _cancel() => setState(() {
    _pending = null;
    _error = null;
    _draft = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pending = _pending;
    final draft = _draft;

    return Padding(
      padding: const EdgeInsets.only(bottom: JbSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            },
            // 메모 입력칸과 같은 모양 (높이 고정, 앞 아이콘 없음).
            // 앞 아이콘을 붙였을 때 한글 조합 중 글자가 밀려서 맞췄다.
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      readOnly: _busy,
                      style: JbText.body,
                      cursorColor: c.accent,
                      onSubmitted: (_) => _submit(),
                      decoration: _boxDecoration(
                        c,
                        '✦ 말로 일정 추가 · 내일 3시 동아리 회의',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: JbSpace.xs),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    key: const ValueKey('quick-add-manual'),
                    tooltip: draft == null ? '직접 입력' : '직접 입력 닫기',
                    padding: EdgeInsets.zero,
                    onPressed: _busy ? null : _toggleManual,
                    icon: Icon(
                      Icons.edit_calendar_outlined,
                      size: 16,
                      color: draft == null ? c.textMuted : c.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_busy && pending == null && draft == null)
            _Line('알아듣는 중…', color: c.textMuted),
          if (pending != null)
            _Confirm(event: pending, busy: _busy, onEdit: _editPending),
          if (_error != null) _Line(_error!, color: c.warning),
          if (draft != null)
            EventForm(
              key: ValueKey('quick-add-form-$_draftKey'),
              initial: draft,
              busy: _busy,
              onAdd: _add,
              onCancel: _cancel,
            ),
          if (_done != null && pending == null && _error == null)
            _Line(_done!, color: c.textMuted),
        ],
      ),
    );
  }
}

InputDecoration _boxDecoration(JbColors c, String hint) => InputDecoration(
  hintText: hint,
  hintStyle: JbText.caption.copyWith(color: c.textMuted),
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(
    horizontal: JbSpace.s,
    vertical: JbSpace.s,
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.button),
    borderSide: BorderSide(color: c.divider),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.button),
    borderSide: BorderSide(color: c.accent),
  ),
);

/// 직접 입력 칸: 제목, 날짜, 시작–끝(종일이면 없음), 장소.
/// 날짜·시각 칸은 "내일", "오후 3시"처럼 써도 읽고, 읽은 결과를 옆에 보여 준다.
/// 일정 고치기 창에서도 같은 칸을 쓴다 ([submitLabel] 저장, [onDelete] 삭제).
class EventForm extends StatefulWidget {
  const EventForm({
    super.key,
    required this.initial,
    required this.busy,
    required this.onAdd,
    required this.onCancel,
    this.submitLabel = '등록',
    this.onDelete,
    this.bordered = true,
  });

  final EventDraft initial;
  final bool busy;
  final Future<bool> Function(CalendarEvent) onAdd;
  final VoidCallback onCancel;
  final String submitLabel;

  /// 있으면 왼쪽 아래에 삭제 버튼. 한 번 누르면 "정말 삭제"로 바뀌고 한 번 더 눌러야 지운다.
  final VoidCallback? onDelete;

  /// 창 안에 넣을 때는 테두리 없이
  final bool bordered;

  @override
  State<EventForm> createState() => EventFormState();
}

class EventFormState extends State<EventForm> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _date = TextEditingController(
    text: draftDateText(widget.initial.date),
  );
  late final _start = TextEditingController(
    text: draftTimeText(widget.initial.start),
  );
  late final _end = TextEditingController(
    text: draftTimeText(widget.initial.end),
  );
  late final _place = TextEditingController(
    text: widget.initial.location ?? '',
  );
  late bool _allDay = widget.initial.allDay;
  final _titleFocus = FocusNode();
  String? _problem;
  bool _confirmDelete = false;

  @override
  void initState() {
    super.initState();
    for (final t in [_date, _start, _end]) {
      t.addListener(() => setState(() => _problem = null));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final t in [_title, _date, _start, _end, _place]) {
      t.dispose();
    }
    _titleFocus.dispose();
    super.dispose();
  }

  DateTime? get _day => readDateText(_date.text, DateTime.now());

  /// 칸 값 → 일정. 틀린 칸이 있으면 이유를 남기고 null.
  CalendarEvent? _read() {
    final title = _title.text.trim();
    if (title.isEmpty) return _fail('제목을 써줘.');
    final day = _day;
    if (day == null) return _fail('날짜를 못 읽었어. 2026-10-28처럼 써줘.');
    int? start, end;
    if (!_allDay) {
      start = readTimeText(_start.text);
      end = readTimeText(_end.text);
      if (start == null) return _fail('시작 시각을 써주거나 종일로 바꿔줘.');
      if (start < 0) return _fail('시작 시각을 못 읽었어. 15:00처럼 써줘.');
      if (end != null && end < 0) return _fail('끝 시각을 못 읽었어. 16:00처럼 써줘.');
    }
    return EventDraft(
      title: title,
      date: day,
      endDate: _allDay ? widget.initial.endDate : null,
      start: start,
      end: end,
      location: _place.text,
    ).toEvent();
  }

  CalendarEvent? _fail(String why) {
    setState(() => _problem = why);
    return null;
  }

  Future<void> _submit() async {
    if (widget.busy) return;
    final e = _read();
    if (e == null) return;
    await widget.onAdd(e);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final day = _day;
    final preview = _problem ?? (day == null ? null : _preview(day));

    Widget field(
      TextEditingController t,
      String hint, {
      double? width,
      FocusNode? focus,
      String? key,
    }) {
      final box = SizedBox(
        height: 32,
        width: width,
        child: TextField(
          key: key == null ? null : ValueKey(key),
          controller: t,
          focusNode: focus,
          readOnly: widget.busy,
          style: JbText.body,
          cursorColor: c.accent,
          onSubmitted: (_) => _submit(),
          decoration: _boxDecoration(c, hint),
        ),
      );
      return width == null ? Expanded(child: box) : box;
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
      },
      child: Container(
        margin: widget.bordered ? const EdgeInsets.only(top: JbSpace.xs) : null,
        padding: widget.bordered ? const EdgeInsets.all(JbSpace.s) : null,
        decoration: widget.bordered
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(JbRadius.button),
                border: Border.all(color: c.accent.withValues(alpha: 0.5)),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                field(_title, '제목', focus: _titleFocus, key: 'manual-title'),
              ],
            ),
            const SizedBox(height: JbSpace.xs),
            Row(
              children: [
                field(_date, '날짜 · 내일, 10/28', key: 'manual-date'),
                const SizedBox(width: JbSpace.xs),
                GestureDetector(
                  onTap: widget.busy
                      ? null
                      : () => setState(() {
                          _allDay = !_allDay;
                          _problem = null;
                        }),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _allDay
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          key: const ValueKey('manual-all-day'),
                          size: 16,
                          color: _allDay ? c.accent : c.textMuted,
                        ),
                        const SizedBox(width: 2),
                        Text('종일', style: JbText.caption),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (!_allDay) ...[
              const SizedBox(height: JbSpace.xs),
              Row(
                children: [
                  field(_start, '시작 15:00', key: 'manual-start'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: JbSpace.xs),
                    child: Text(
                      '–',
                      style: JbText.body.copyWith(color: c.textMuted),
                    ),
                  ),
                  field(_end, '끝 (비우면 1시간)', key: 'manual-end'),
                ],
              ),
            ],
            const SizedBox(height: JbSpace.xs),
            Row(children: [field(_place, '장소 (없어도 돼)', key: 'manual-place')]),
            if (preview != null)
              Padding(
                padding: const EdgeInsets.only(top: JbSpace.xs),
                child: Text(
                  preview,
                  style: JbText.caption.copyWith(
                    color: _problem != null ? c.warning : c.textMuted,
                  ),
                ),
              ),
            const SizedBox(height: JbSpace.xs),
            Row(
              children: [
                if (widget.onDelete != null)
                  TextButton(
                    key: const ValueKey('event-delete'),
                    onPressed: widget.busy
                        ? null
                        : () {
                            if (_confirmDelete) return widget.onDelete!();
                            setState(() => _confirmDelete = true);
                          },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(
                      _confirmDelete ? '정말 삭제' : '삭제',
                      style: JbText.caption.copyWith(color: c.warning),
                    ),
                  ),
                Expanded(
                  child: Text(
                    widget.busy
                        ? '보내는 중…'
                        : 'Enter ${widget.submitLabel} · Esc 취소',
                    style: JbText.caption.copyWith(
                      color: c.accent,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.busy ? null : widget.onCancel,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    '취소',
                    style: JbText.caption.copyWith(color: c.textMuted),
                  ),
                ),
                FilledButton(
                  key: const ValueKey('manual-add'),
                  onPressed: widget.busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.accent,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    widget.submitLabel,
                    style: JbText.caption.copyWith(color: Colors.white),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 칸을 읽은 결과: "10.28 수 15:00–16:00". 시각을 못 읽으면 날짜만.
  String _preview(DateTime day) {
    if (_allDay) return '${shortDate(day)} 종일';
    final s = readTimeText(_start.text);
    if (s == null || s < 0) return shortDate(day);
    final e = readTimeText(_end.text);
    final end = e == null || e < 0 ? s + 60 : e;
    final next = end <= s ? ' (다음 날)' : '';
    return '${shortDate(day)} ${draftTimeText(s)}–'
        '${draftTimeText(end % (24 * 60))}$next';
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: JbSpace.xs),
    child: Text(text, style: JbText.caption.copyWith(color: color)),
  );
}

/// 넣기 전에 한 번 보여 주는 줄: 제목, 언제, 어디
class _Confirm extends StatelessWidget {
  const _Confirm({
    required this.event,
    required this.busy,
    required this.onEdit,
  });

  final CalendarEvent event;
  final bool busy;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: JbSpace.xs),
      padding: const EdgeInsets.all(JbSpace.s),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(JbRadius.button),
        border: Border.all(color: c.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(event.title, style: JbText.body),
          Text(
            eventWhen(event),
            style: JbText.caption.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: JbSpace.xs),
          Row(
            children: [
              Text(
                busy ? '넣는 중…' : 'Enter 캘린더에 추가 · Esc 취소 · ',
                style: JbText.caption.copyWith(color: c.accent, fontSize: 10.5),
              ),
              if (!busy)
                GestureDetector(
                  key: const ValueKey('quick-add-edit'),
                  onTap: onEdit,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Text(
                      '고치기',
                      style: JbText.caption.copyWith(
                        color: c.accent,
                        fontSize: 10.5,
                        decoration: TextDecoration.underline,
                        decorationColor: c.accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 10.27 화 15:00–16:00 · 강남역 / 10.27 화 종일 / 10.27 화 – 10.29 목 종일
String eventWhen(CalendarEvent e) {
  final String when;
  if (e.allDay) {
    final last = e.end.subtract(const Duration(days: 1));
    when = SampleData.dateOnly(last) == SampleData.dateOnly(e.start)
        ? '${shortDate(e.start)} 종일'
        : '${shortDate(e.start)} – ${shortDate(last)} 종일';
  } else {
    final sameDay = SampleData.dateOnly(e.end) == SampleData.dateOnly(e.start);
    when =
        '${shortDate(e.start)} ${hhmm(e.start)}–'
        '${sameDay ? '' : '${shortDate(e.end)} '}${hhmm(e.end)}';
  }
  return e.location == null ? when : '$when · ${e.location}';
}
