import 'package:flutter/material.dart';

import '../common/format.dart';
import '../common/ime_safe_text.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Ctrl+K: 지난 메모와 일정을 한 번에 검색한다.
/// 일정을 누르면 일정 카드가 그날로 넘어간다.
Future<void> showSearchDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _SearchDialog(),
  );
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog();

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  String _query = '';
  final _controller = ImeSafeTextController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = SampleData.instance;
    final notes = data.searchNotes(_query);
    final events = data.searchEvents(_query);

    return Dialog(
      backgroundColor: c.card,
      alignment: const Alignment(0, -0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(JbRadius.card),
        side: BorderSide(color: c.divider),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(JbSpace.l),
              child: TextField(
                controller: _controller,
                autofocus: true,
                style: JbText.body,
                cursorColor: c.accent,
                decoration: InputDecoration(
                  hintText: '메모, 일정 검색',
                  hintStyle: JbText.body.copyWith(color: c.textMuted),
                  prefixIcon: Icon(Icons.search, size: 18, color: c.textMuted),
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Divider(height: 1, color: c.divider),
            Flexible(
              child: _query.trim().isEmpty
                  ? _hint(c, '제목, 내용, 강의실 이름으로 찾을 수 있어')
                  : (notes.isEmpty && events.isEmpty)
                  ? _hint(c, '찾는 게 없어')
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: JbSpace.s),
                      children: [
                        if (notes.isNotEmpty) _section(c, '메모'),
                        for (final n in notes) _NoteResult(note: n),
                        if (events.isNotEmpty) _section(c, '일정'),
                        for (final e in events) _EventResult(event: e),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hint(JbColors c, String text) => Padding(
    padding: const EdgeInsets.all(JbSpace.xl),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: JbText.caption.copyWith(color: c.textMuted),
    ),
  );

  Widget _section(JbColors c, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(
      JbSpace.l,
      JbSpace.s,
      JbSpace.l,
      JbSpace.xs,
    ),
    child: Text(
      title,
      style: JbText.caption.copyWith(
        color: c.textMuted,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.title,
    this.subtitle,
    this.done = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      hoverColor: c.divider,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: JbSpace.l,
          vertical: JbSpace.s,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JbText.body.copyWith(
                color: done ? c.textMuted : c.text,
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: JbText.caption.copyWith(color: c.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoteResult extends StatelessWidget {
  const _NoteResult({required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return _ResultTile(
      title: note.title,
      subtitle: [
        note.tag,
        note.body.replaceAll('\n', ' '),
      ].where((s) => s.isNotEmpty).join(' · '),
      done: note.done,
      onTap: () => Navigator.of(context).pop(),
    );
  }
}

class _EventResult extends StatelessWidget {
  const _EventResult({required this.event});

  final CalendarEvent event;

  @override
  Widget build(BuildContext context) {
    return _ResultTile(
      title: '${shortDate(event.start)}  ${hhmm(event.start)}  ${event.title}',
      subtitle: [
        if (event.isClass) '수업',
        if (event.location != null) event.location!,
      ].join(' · '),
      onTap: () {
        SampleData.instance.selectDay(event.start);
        Navigator.of(context).pop();
      },
    );
  }
}
