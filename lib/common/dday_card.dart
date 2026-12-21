import 'package:flutter/material.dart';

import '../app/platform.dart';
import '../data/app_data.dart';
import '../data/models.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'dash_card.dart';
import 'format.dart';
import 'live.dart';
import 'tap_target.dart';

/// D-day 카드: 다가오는 것만 날짜 순으로, + 로 넣고 줄을 누르면 고친다.
/// 지난 D-day는 아래 접힌 칸에서 꺼내 지울 수 있다. 폰 오늘 탭과 노트북 왼쪽 칸이 같이 쓴다
class DDayCard extends StatefulWidget {
  const DDayCard({super.key, this.max = 5});

  /// 다가오는 것 몇 개까지 보일지
  final int max;

  @override
  State<DDayCard> createState() => _DDayCardState();
}

class _DDayCardState extends State<DDayCard> {
  bool _showPast = false;

  @override
  Widget build(BuildContext context) =>
      live(_build, on: const {DataPart.schedule});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
    final today = data.today;
    final upcoming = data.ddays.where((d) => d.daysLeft(today) >= 0).toList()
      ..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)));
    final past = data.ddays.where((d) => d.daysLeft(today) < 0).toList();
    final muted = JbText.body.copyWith(color: c.textMuted);

    return DashCard(
      header: Row(
        children: [
          const Expanded(child: Text('D-day', style: JbText.cardTitle)),
          Tooltip(
            message: 'D-day 추가',
            child: TapTarget(
              key: const ValueKey('dday-add'),
              onTap: () => showDDayEditor(context),
              child: Icon(
                Icons.add,
                size: isDesktop ? 16 : 22,
                color: c.textMuted,
              ),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (upcoming.isEmpty) Text('다가오는 D-day 없음', style: muted),
          for (final d in upcoming.take(widget.max)) _row(context, d, today),
          if (upcoming.length > widget.max)
            Text('외 ${upcoming.length - widget.max}개', style: muted),
          if (past.isNotEmpty) ...[
            TapTarget(
              square: false,
              onTap: () => setState(() => _showPast = !_showPast),
              child: Text(
                _showPast ? '지난 D-day 접기' : '지난 D-day ${past.length}개',
                style: JbText.caption.copyWith(color: c.textMuted),
              ),
            ),
            if (_showPast)
              for (final d in past.reversed) _row(context, d, today, dim: true),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    DDay d,
    DateTime today, {
    bool dim = false,
  }) {
    final c = context.colors;
    return InkWell(
      key: ValueKey('dday-${d.id ?? d.name}'),
      borderRadius: BorderRadius.circular(JbRadius.button),
      onTap: () => showDDayEditor(context, dday: d),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minTap),
        child: Row(
          children: [
            Expanded(
              child: Text(
                d.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: JbText.body.copyWith(color: dim ? c.textMuted : c.text),
              ),
            ),
            Text(
              // 반복이면 다음에 돌아오는 날과 ↻ 표시
              '${d.repeating ? '↻ ' : ''}${shortDate(d.nextDate(today))}  ',
              style: JbText.caption.copyWith(color: c.textMuted),
            ),
            Text(
              dLabel(d.daysLeft(today)),
              style: JbText.pixel.copyWith(color: dim ? c.textMuted : c.accent),
            ),
          ],
        ),
      ),
    );
  }
}

/// D-day 넣기 · 고치기 창. [dday]가 있으면 고치기(삭제 버튼도 보인다)
Future<void> showDDayEditor(BuildContext context, {DDay? dday}) {
  final c = context.colors;
  // 노트북은 넓은 창 아래에서 올라오면 어색해서 가운데 작은 창으로
  if (isDesktop) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JbRadius.card),
          side: BorderSide(color: c.divider),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(JbSpace.l),
            child: _DDayEditor(dday: dday),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.card,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        JbSpace.l,
        0,
        JbSpace.l,
        JbSpace.l + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: _DDayEditor(dday: dday),
    ),
  );
}

class _DDayEditor extends StatefulWidget {
  const _DDayEditor({this.dday});

  final DDay? dday;

  @override
  State<_DDayEditor> createState() => _DDayEditorState();
}

class _DDayEditorState extends State<_DDayEditor> {
  late final _name = TextEditingController(text: widget.dday?.name ?? '');
  late DateTime _date =
      widget.dday?.date ?? AppData.instance.today.add(const Duration(days: 7));
  late String _repeat = widget.dday?.repeat ?? DDay.once;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      // Claude가 넣은 생일(1970년)처럼 오래된 반복 D-day도 열리게
      firstDate: _date.isBefore(DateTime(1900)) ? _date : DateTime(1900),
      lastDate: _date.isAfter(DateTime(2100)) ? _date : DateTime(2100),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _save() {
    final data = AppData.instance;
    if (_name.text.trim().isEmpty) return;
    if (widget.dday case final d?) {
      data.updateDDay(d, name: _name.text, date: _date, repeat: _repeat);
    } else {
      data.addDDay(_name.text, _date, repeat: _repeat);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final editing = widget.dday != null;
    final left = AppData.instance.today;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          editing ? 'D-day 고치기' : 'D-day 추가',
          style: JbText.cardTitle.copyWith(color: c.text),
        ),
        const SizedBox(height: JbSpace.m),
        TextField(
          key: const ValueKey('dday-name'),
          controller: _name,
          autofocus: !editing,
          style: JbText.body.copyWith(fontSize: 15),
          cursorColor: c.accent,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: '이름 (예: 기말고사)',
            hintStyle: JbText.body.copyWith(fontSize: 15, color: c.textMuted),
            enabledBorder: _border(c.divider),
            focusedBorder: _border(c.accent),
          ),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: JbSpace.m),
        OutlinedButton.icon(
          key: const ValueKey('dday-date'),
          onPressed: _pickDate,
          icon: Icon(Icons.event, size: 18, color: c.accent),
          label: Text(
            _dateLabel(left),
            style: JbText.body.copyWith(color: c.text),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: c.divider),
            minimumSize: const Size.fromHeight(48),
            alignment: Alignment.centerLeft,
          ),
        ),
        const SizedBox(height: JbSpace.m),
        // 기념일은 매년, 월급날 같은 건 매월
        SegmentedButton<String>(
          key: const ValueKey('dday-repeat'),
          segments: const [
            ButtonSegment(value: DDay.once, label: Text('한 번')),
            ButtonSegment(value: DDay.yearly, label: Text('매년')),
            ButtonSegment(value: DDay.monthly, label: Text('매월')),
          ],
          selected: {_repeat},
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            minimumSize: Size.fromHeight(isDesktop ? 36 : 44),
          ),
          onSelectionChanged: (s) => setState(() => _repeat = s.first),
        ),
        const SizedBox(height: JbSpace.l),
        Row(
          children: [
            if (editing)
              TextButton(
                key: const ValueKey('dday-delete'),
                onPressed: () {
                  AppData.instance.deleteDDay(widget.dday!);
                  Navigator.of(context).pop();
                },
                style: TextButton.styleFrom(
                  foregroundColor: c.warning,
                  minimumSize: const Size(64, 48),
                ),
                child: const Text('삭제'),
              ),
            const Spacer(),
            FilledButton(
              key: const ValueKey('dday-save'),
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: c.background,
                minimumSize: const Size(96, 48),
              ),
              child: const Text('저장'),
            ),
          ],
        ),
      ],
    );
  }

  /// 한 번짜리: 날짜 · D-n. 반복: 처음 날짜 · 다음 날 · D-n
  String _dateLabel(DateTime today) {
    final d = DDay(name: '', date: _date, repeat: _repeat);
    final left = dLabel(d.daysLeft(today));
    if (!d.repeating) return '${koreanDate(_date)} · $left';
    return '${_date.year}. ${koreanDate(_date)} · 다음 ${shortDate(d.nextDate(today))} $left';
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.card),
    borderSide: BorderSide(color: color),
  );
}
