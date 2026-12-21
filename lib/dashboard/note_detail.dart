import 'dart:async';

import 'package:flutter/material.dart';

import '../app/platform.dart';
import '../common/link_card.dart';
import '../common/links.dart';
import '../common/markdown_editing.dart';
import '../common/tag_chips.dart';
import '../data/models.dart';
import '../data/app_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 대시보드 오른쪽 칸: 목록에서 고른 메모의 제목과 내용.
/// 누를 필요 없이 바로 고친다. 마크다운은 쓰는 동안 그 자리에서 모양이 입혀진다.
/// 고친 내용은 잠깐 멈추면(0.6초) 저장한다.
class NoteDetail extends StatefulWidget {
  const NoteDetail({super.key, required this.note, this.onClose});

  final Note note;

  /// 닫으면 메모 목록이 다시 오른쪽 끝까지 넓어진다
  final VoidCallback? onClose;

  @override
  State<NoteDetail> createState() => _NoteDetailState();
}

class _NoteDetailState extends State<NoteDetail> {
  late final _title = TextEditingController(text: widget.note.title);
  late final MarkdownEditingController _body;
  final _titleFocus = FocusNode();
  final _bodyFocus = FocusNode();
  Timer? _saveTimer;

  AppData get _data => AppData.instance;

  @override
  void initState() {
    super.initState();
    _body = MarkdownEditingController(
      text: widget.note.body,
      // 실제 색은 didChangeDependencies에서 테마 값으로 바뀐다
      accent: JbColors.dark.accent,
      muted: JbColors.dark.textMuted,
    );
    // 새 메모처럼 내용이 비어 있으면 바로 쓸 수 있게
    if (!widget.note.hasBody) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bodyFocus.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = context.colors;
    _body
      ..accent = c.accent
      ..muted = c.textMuted;
  }

  @override
  void didUpdateWidget(NoteDetail old) {
    super.didUpdateWidget(old);
    // 다른 곳(목록 더블클릭, 위젯)에서 고쳤으면 따라간다. 쓰는 중이면 건드리지 않는다
    final note = widget.note;
    if (!_titleFocus.hasFocus && _title.text != note.title) {
      _title.text = note.title;
    }
    if (!_bodyFocus.hasFocus && _body.text.trimRight() != note.body) {
      _body.text = note.body;
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _save);
  }

  void _save({bool later = false}) {
    _saveTimer?.cancel();
    final note = widget.note;
    final title = _title.text.trim();
    final body = _body.text.trimRight();
    if ((title.isEmpty || title == note.title) && body == note.body) return;
    void write() => _data.updateNote(note, title: title, body: body);
    // 화면을 치우는 중에는 바로 알리면 안 돼서 한 박자 뒤에
    if (later) {
      Future.microtask(write);
    } else {
      write();
    }
  }

  @override
  void dispose() {
    // 다른 메모로 넘어가거나 닫을 때 마지막으로 쓴 것까지 저장
    if (_saveTimer?.isActive ?? false) _save(later: true);
    _title.dispose();
    _body.dispose();
    _titleFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final note = widget.note;
    // 링크 카드는 메모 하나에 3개까지만 (많으면 화면이 길어진다)
    final urls = findUrls(note.body).take(3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('note-title'),
                controller: _title,
                focusNode: _titleFocus,
                style: JbText.cardTitle.copyWith(
                  fontSize: 18,
                  color: note.done ? c.textMuted : c.text,
                ),
                cursorColor: c.accent,
                decoration: const InputDecoration.collapsed(hintText: '제목'),
                onChanged: (_) => _scheduleSave(),
                onSubmitted: (_) => _bodyFocus.requestFocus(),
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
            if (widget.onClose case final close?)
              _IconAction(icon: Icons.close, tooltip: '닫기', onTap: close),
          ],
        ),
        const SizedBox(height: JbSpace.s),
        TagChips(
          key: const ValueKey('note-tag'),
          selected: note.tag,
          onPick: (t) => _data.setTag(note, t ?? Note.defaultTag),
        ),
        const SizedBox(height: JbSpace.s),
        Divider(height: 1, color: c.divider),
        const SizedBox(height: JbSpace.m),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('note-body'),
                  controller: _body,
                  focusNode: _bodyFocus,
                  style: JbText.body.copyWith(color: c.text, height: 1.6),
                  cursorColor: c.accent,
                  maxLines: null,
                  minLines: 12,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration.collapsed(
                    hintText: '내용 (# 제목, - [ ] 할 일, **굵게**)',
                    hintStyle: JbText.body.copyWith(color: c.textMuted),
                  ),
                  onChanged: (_) => _scheduleSave(),
                ),
                for (final u in urls) LinkCard(url: u),
              ],
            ),
          ),
        ),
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
    // 폰에서는 손가락으로 누르기 좋게 아이콘 22, 누르는 칸 48
    icon: Icon(
      icon,
      size: isDesktop ? 16 : 22,
      color: context.colors.textMuted,
    ),
    tooltip: tooltip,
    visualDensity: isDesktop ? VisualDensity.compact : VisualDensity.standard,
    onPressed: onTap,
  );
}
