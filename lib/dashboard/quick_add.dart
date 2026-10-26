import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/format.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 말로 일정 추가. Enter로 해석 → 확인 줄이 뜨면 한 번 더 Enter로 캘린더에 넣는다.
/// 문장을 고치면 확인은 사라지고, Esc는 취소.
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

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      if (_pending != null && _controller.text != _pendingText) {
        setState(() => _pending = null);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (_busy || text.isEmpty) return;
    if (_pending != null) return _confirm();
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      _pending = await SampleData.instance.parseEvent(text);
      _pendingText = _controller.text;
    } catch (e) {
      _error = '$e';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _focus.requestFocus();
  }

  Future<void> _confirm() async {
    final e = _pending!;
    setState(() => _busy = true);
    try {
      await SampleData.instance.addEvent(e);
      SampleData.instance.selectDay(e.start);
      _done = '추가했어: ${e.title}';
      _pending = null;
      _controller.clear();
    } catch (err) {
      _error = '캘린더에 못 넣었어: $err';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _focus.requestFocus();
  }

  void _cancel() => setState(() {
    _pending = null;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pending = _pending;

    return Padding(
      padding: const EdgeInsets.only(bottom: JbSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            },
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              enabled: !_busy,
              style: JbText.body,
              cursorColor: c.accent,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: '말로 추가 · 내일 3시 동아리 회의',
                hintStyle: JbText.caption.copyWith(color: c.textMuted),
                isDense: true,
                prefixIcon: Icon(Icons.auto_awesome, size: 14, color: c.accent),
                prefixIconConstraints: const BoxConstraints(minWidth: 30),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: JbSpace.s,
                  vertical: JbSpace.s,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(JbRadius.button),
                  borderSide: BorderSide(color: c.divider),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(JbRadius.button),
                  borderSide: BorderSide(color: c.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(JbRadius.button),
                  borderSide: BorderSide(color: c.accent),
                ),
              ),
            ),
          ),
          if (_busy && pending == null)
            _Line('알아듣는 중…', color: c.textMuted),
          if (pending != null) _Confirm(event: pending, busy: _busy),
          if (_error != null) _Line(_error!, color: c.warning),
          if (_done != null && pending == null && _error == null)
            _Line(_done!, color: c.textMuted),
        ],
      ),
    );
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
  const _Confirm({required this.event, required this.busy});

  final CalendarEvent event;
  final bool busy;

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
          Text(
            busy ? '넣는 중…' : 'Enter 캘린더에 추가 · Esc 취소',
            style: JbText.caption.copyWith(color: c.accent, fontSize: 10.5),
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
