import 'package:flutter/material.dart';

import '../common/link_card.dart';
import '../common/links.dart';
import '../common/markdown.dart';
import '../common/note_row.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 대시보드 오른쪽 칸: 목록에서 고른 메모의 제목과 내용.
/// 내용을 누르면 그 자리에서 고친다. 내용이 비어 있으면 바로 쓰기로 열린다.
class NoteDetail extends StatefulWidget {
  const NoteDetail({super.key, required this.note});

  final Note note;

  @override
  State<NoteDetail> createState() => _NoteDetailState();
}

class _NoteDetailState extends State<NoteDetail> {
  late bool _editingBody = !widget.note.hasBody;
  bool _editingTitle = false;

  SampleData get _data => SampleData.instance;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final note = widget.note;
    final muted = JbText.caption.copyWith(color: c.textMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _editingTitle
                  ? InlineEditor(
                      initial: note.title,
                      style: JbText.cardTitle,
                      onDone: (text) {
                        setState(() => _editingTitle = false);
                        if (text != null) _data.updateNote(note, title: text);
                      },
                    )
                  : MouseRegion(
                      cursor: SystemMouseCursors.text,
                      child: GestureDetector(
                        onTap: () => setState(() => _editingTitle = true),
                        child: Text(
                          note.title,
                          style: JbText.cardTitle.copyWith(
                            color: note.done ? c.textMuted : c.text,
                            decoration: note.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
            ),
            _IconAction(
              icon: note.pinned ? Icons.push_pin : Icons.push_pin_outlined,
              tooltip: note.pinned ? '고정 해제' : '고정',
              onTap: () => _data.togglePin(note),
            ),
            _IconAction(
              icon: Icons.delete_outline,
              tooltip: '삭제',
              onTap: () => _data.deleteNote(note),
            ),
          ],
        ),
        const SizedBox(height: JbSpace.s),
        Divider(height: 1, color: c.divider),
        const SizedBox(height: JbSpace.m),
        Expanded(
          child: SingleChildScrollView(
            child: _editingBody ? _editor(c) : _view(note, muted),
          ),
        ),
      ],
    );
  }

  Widget _editor(JbColors c) => InlineEditor(
    initial: widget.note.body,
    style: JbText.body.copyWith(color: c.text),
    multiline: true,
    minLines: 12,
    onDone: (text) {
      setState(() => _editingBody = false);
      if (text != null) _data.updateNote(widget.note, body: text);
    },
  );

  Widget _view(Note note, TextStyle muted) {
    // 링크 카드는 메모 하나에 3개까지만 (많으면 화면이 길어진다)
    final urls = findUrls(note.body).take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.text,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _editingBody = true),
            child: SizedBox(
              width: double.infinity,
              child: note.hasBody
                  ? MarkdownView(
                      note.body,
                      style: JbText.body,
                      onToggleTask: (line) => _data.updateNote(
                        note,
                        body: toggleTaskLine(note.body, line),
                      ),
                    )
                  : Text(
                      '+ 내용 추가',
                      style: muted.copyWith(fontStyle: FontStyle.italic),
                    ),
            ),
          ),
        ),
        for (final u in urls) LinkCard(url: u),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 16, color: context.colors.textMuted),
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
  );
}
