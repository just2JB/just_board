import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/voice.dart';
import '../common/format.dart';
import '../data/event_guess.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../common/ime_safe_text.dart';

/// 일정 추가. "일정 추가"를 누르면 칸(제목·날짜·시각·장소)이 열리고, Enter로 캘린더에 넣는다.
/// 옆 마이크를 누르면 말로 추가: 들은 문장에서 날짜·시각·장소·제목을 찾아 같은 칸에 채워 둔다.
/// 확인하고 고쳐서 등록하면 된다. 문장 읽기는 앱 안에서 해서 API 키가 필요 없다.
/// Esc나 취소로 닫는다. [startOpen]이면 처음부터 칸을 연 채로 뜬다 (폰 추가 시트).
class QuickAdd extends StatefulWidget {
  const QuickAdd({super.key, this.startOpen = false});

  final bool startOpen;

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  String? _error;
  String? _done;
  bool _busy = false;

  /// 입력 칸. null이면 닫혀 있다.
  EventDraft? _draft;

  /// 칸을 새 값으로 다시 열 때마다 올린다
  int _draftKey = 0;

  /// 말로 추가 문장 칸 (윈도우는 여기에 받아 적고, 폰은 들은 문장을 보여 준다)
  final _sentence = ImeSafeTextController();
  final _sentenceFocus = FocusNode();
  bool _saying = false;

  /// 마지막으로 칸을 채운 문장
  String? _heard;

  @override
  void initState() {
    super.initState();
    if (widget.startOpen) _draft = _blank(DateTime.now());
  }

  @override
  void dispose() {
    _sentence.dispose();
    _sentenceFocus.dispose();
    super.dispose();
  }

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
      _draft = null;
      _heard = null;
      ok = true;
    } catch (err) {
      _error = '캘린더에 못 넣었어: $err';
    }
    if (!mounted) return ok;
    setState(() => _busy = false);
    return ok;
  }

  void _toggle() => setState(() {
    _error = null;
    _done = null;
    _saying = false;
    _heard = null;
    if (_draft != null) {
      _draft = null;
      return;
    }
    _draft = _blank(DateTime.now());
    _draftKey++;
  });

  /// 빈 칸: 보고 있는 날, 오늘이면 다음 정각 / 다른 날이면 10시
  EventDraft _blank(DateTime now) {
    final day = SampleData.instance.selectedDay;
    final today = SampleData.dateOnly(now) == day;
    final start = today && now.hour < 23 ? (now.hour + 1) * 60 : 10 * 60;
    return EventDraft(title: '', date: day, start: start);
  }

  /// 마이크: 폰은 받아 적기 창을 띄워 바로 칸을 채우고,
  /// 윈도우는 문장 칸을 열어 음성 입력을 켠다 (말하고 Enter).
  Future<void> _listen() async {
    setState(() {
      _error = null;
      _done = null;
      _saying = true;
      if (!Voice.returnsText) _sentence.clear();
    });
    if (!Voice.returnsText) {
      // 음성 입력은 커서가 있는 칸에 적으니, 칸에 먼저 커서를 둔다
      _sentenceFocus.requestFocus();
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    try {
      final text = await Voice.listen();
      if (!mounted) return;
      if (text != null) {
        _sentence.text = text;
        _fill(text);
      } else if (Voice.returnsText) {
        // 받아 적기 창을 그냥 닫았다
        setState(() => _saying = false);
      }
    } on VoiceUnavailable catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e. 문장을 직접 써도 돼.');
      _sentenceFocus.requestFocus();
    }
  }

  /// 문장 → 칸 채우기
  void _fill(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    setState(() {
      _error = null;
      _saying = false;
      _heard = t;
      _draft = guessEvent(
        t,
        DateTime.now(),
        fallbackDay: SampleData.instance.selectedDay,
      );
      _draftKey++;
    });
  }

  void _cancel() => setState(() {
    _error = null;
    _draft = null;
    _saying = false;
    _heard = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final draft = _draft;

    final mic = SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        key: const ValueKey('quick-add-voice'),
        tooltip: '말로 일정 추가',
        padding: EdgeInsets.zero,
        onPressed: _busy ? null : _listen,
        icon: Icon(
          Icons.mic_none,
          size: 18,
          color: _saying ? c.accent : c.textMuted,
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: JbSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saying)
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _cancel,
              },
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 32,
                      child: TextField(
                        key: const ValueKey('quick-add-sentence'),
                        controller: _sentence,
                        focusNode: _sentenceFocus,
                        style: JbText.body,
                        cursorColor: c.accent,
                        onSubmitted: _fill,
                        decoration: _boxDecoration(
                          c,
                          Voice.returnsText
                              ? '듣는 중… · 내일 3시 동아리 회의'
                              : '말하고 Enter · 내일 3시 동아리 회의',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: JbSpace.xs),
                  mic,
                ],
              ),
            )
          else if (draft == null)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: OutlinedButton.icon(
                      key: const ValueKey('quick-add-manual'),
                      onPressed: _busy ? null : _toggle,
                      icon: Icon(Icons.add, size: 16, color: c.textMuted),
                      label: Text(
                        '일정 추가',
                        style: JbText.caption.copyWith(color: c.textMuted),
                      ),
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: JbSpace.s,
                        ),
                        side: BorderSide(color: c.divider),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(JbRadius.button),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: JbSpace.xs),
                mic,
              ],
            )
          else if (widget.startOpen || _heard != null)
            // 칸이 열려 있어도 말로 다시 채울 수 있게 (폰 추가 시트, 들은 문장 확인)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _heard == null ? '말로 채우기' : '들은 말: $_heard',
                    key: const ValueKey('quick-add-heard'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: JbText.caption.copyWith(color: c.textMuted),
                  ),
                ),
                mic,
              ],
            ),
          if (draft != null && !_saying)
            EventForm(
              key: ValueKey('quick-add-form-$_draftKey'),
              initial: draft,
              busy: _busy,
              onAdd: _add,
              onCancel: _cancel,
            ),
          if (_error != null) _Line(_error!, color: c.warning),
          if (_done != null && draft == null && _error == null && !_saying)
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
  late final _title = ImeSafeTextController(text: widget.initial.title);
  late final _date = ImeSafeTextController(
    text: draftDateText(widget.initial.date),
  );
  late final _start = ImeSafeTextController(
    text: draftTimeText(widget.initial.start),
  );
  late final _end = ImeSafeTextController(
    text: draftTimeText(widget.initial.end),
  );
  late final _place = ImeSafeTextController(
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
