import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/platform.dart';
import '../data/models.dart';
import '../data/app_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'link_card.dart';
import 'links.dart';
import 'markdown.dart';

typedef NoteEdit = void Function({String? title, String? body});

/// 메모 한 줄: 체크 박스 + 제목(= 할 일) + 내용 표시(≡) + 추천 순위.
/// [expandable]이면 제목을 눌렀을 때 내용이 아래로 펼쳐진다.
/// [onEdit]이 있으면 고칠 수 있다: 제목 더블클릭, 펼친 내용 클릭, 우클릭 메뉴.
/// [onSelect]가 있으면 펼치는 대신 고르기만 한다 (내용은 옆 칸에서 본다).
class NoteRow extends StatefulWidget {
  const NoteRow({
    super.key,
    required this.note,
    required this.onToggle,
    this.rank,
    this.expandable = false,
    this.onEdit,
    this.onPin,
    this.onDelete,
    this.onSelect,
    this.selected = false,
    this.showTag = false,
  });

  final Note note;
  final VoidCallback onToggle;
  final int? rank;
  final bool expandable;
  final NoteEdit? onEdit;
  final VoidCallback? onPin;
  final VoidCallback? onDelete;
  final VoidCallback? onSelect;
  final bool selected;

  /// 제목 옆에 태그를 작게 보여 준다 (태그로 안 거른 목록에서)
  final bool showTag;

  @override
  State<NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends State<NoteRow> {
  bool _open = false;
  bool _editingTitle = false;
  bool _editingBody = false;
  bool _hover = false;

  /// 고르는 목록에서는 마우스를 올리면 살짝 밝히고, 줄 어디를 눌러도 고른다
  Widget _hoverable(bool on, bool canOpen, Widget child) => on
      ? MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _onTitleTap(canOpen),
            onSecondaryTapDown: _editable ? _showMenu : null,
            child: child,
          ),
        )
      : child;

  bool get _editable => widget.onEdit != null;

  void _editTitle() => setState(() => _editingTitle = true);

  // onDoubleTap을 같이 걸면 한 번 누른 것도 더블클릭인지 기다리느라
  // 300ms 늦게 펼쳐진다. 누르자마자 펼치고, 곧바로 또 누르면 제목 고치기로 바꾼다.
  DateTime? _lastTap;

  void _onTitleTap(bool canOpen) {
    final now = DateTime.now();
    final last = _lastTap;
    final isDouble = last != null && now.difference(last) < kDoubleTapTimeout;
    _lastTap = isDouble ? null : now;
    if (isDouble && _editable) {
      // 첫 번째 탭에서 바꾼 펼침 상태는 되돌린다
      setState(() {
        if (canOpen) _open = !_open;
        _editingTitle = true;
      });
      return;
    }
    if (widget.onSelect case final select?) {
      select();
      return;
    }
    if (canOpen) setState(() => _open = !_open);
  }

  void _editBody() => setState(() {
    _open = true;
    _editingBody = true;
  });

  Future<void> _showMenu(TapDownDetails d) async {
    final note = widget.note;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final pos = RelativeRect.fromRect(
      d.globalPosition & const Size(1, 1),
      Offset.zero & overlay.size,
    );
    final picked = await showMenu<String>(
      context: context,
      position: pos,
      items: [
        const PopupMenuItem(value: 'title', height: 32, child: Text('제목 고치기')),
        PopupMenuItem(
          value: 'body',
          height: 32,
          child: Text(note.hasBody ? '내용 고치기' : '내용 추가'),
        ),
        if (widget.onPin != null)
          PopupMenuItem(
            value: 'pin',
            height: 32,
            child: Text(note.pinned ? '고정 해제' : '고정'),
          ),
        if (widget.onDelete != null)
          const PopupMenuItem(value: 'delete', height: 32, child: Text('삭제')),
      ],
    );
    if (!mounted) return;
    switch (picked) {
      case 'title':
        _editTitle();
      case 'body':
        // 옆 칸에서 내용을 보는 목록이면 고르기만 한다
        if (widget.onSelect case final select?) {
          select();
          return;
        }
        _editBody();
      case 'pin':
        widget.onPin!();
      case 'delete':
        widget.onDelete!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final note = widget.note;
    // 고칠 수 있으면 내용이 없어도 펼쳐서 "내용 추가"를 보여 준다.
    final canOpen = widget.expandable && (note.hasBody || _editable);
    final selectable = widget.onSelect != null;

    return _CheckOut(
      leaving: AppData.instance.isLeaving(note),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _hoverable(
            selectable,
            canOpen,
            AnimatedContainer(
              duration: JbMotion.of(context, JbMotion.dot),
              curve: JbMotion.curve,
              padding: EdgeInsets.symmetric(
                // 고르는 목록에서는 한 줄을 크게.
                // 폰은 체크 칸(44)이 이미 높이를 잡아 줘서 위아래 여백을 줄인다
                vertical: !isDesktop
                    ? 2
                    : selectable
                    ? JbSpace.m + 2
                    : JbSpace.xs - 3,
                horizontal: selectable
                    ? (isDesktop ? JbSpace.m : JbSpace.xs)
                    : 0,
              ),
              decoration: BoxDecoration(
                color: widget.selected
                    ? c.accent.withValues(alpha: 0.12)
                    : _hover
                    ? c.text.withValues(alpha: 0.04)
                    : c.text.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  _CheckBox(done: note.done, onTap: widget.onToggle),
                  // 체크 칸이 누르는 여백을 품고 있어서 간격은 조금만
                  SizedBox(width: isDesktop ? JbSpace.xs : 0),
                  Expanded(
                    child: _editingTitle
                        ? InlineEditor(
                            initial: note.title,
                            style: JbText.body,
                            onDone: (text) {
                              setState(() => _editingTitle = false);
                              if (text != null) widget.onEdit!(title: text);
                            },
                          )
                        : MouseRegion(
                            cursor: canOpen || selectable
                                ? SystemMouseCursors.click
                                : MouseCursor.defer,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: canOpen || _editable || selectable
                                  ? () => _onTitleTap(canOpen)
                                  : null,
                              onSecondaryTapDown: _editable ? _showMenu : null,
                              child: _StrikeText(
                                note.title,
                                done: note.done,
                                bold: _open,
                                size: selectable ? 15 : null,
                              ),
                            ),
                          ),
                  ),
                  if (widget.showTag) ...[
                    const SizedBox(width: JbSpace.s),
                    Text(
                      note.tag,
                      key: ValueKey('row-tag-${note.id}'),
                      style: JbText.caption.copyWith(color: c.textMuted),
                    ),
                  ],
                  if (note.pinned) ...[
                    const SizedBox(width: JbSpace.s),
                    Icon(Icons.push_pin, size: 12, color: c.textMuted),
                  ],
                  if (note.hasBody) ...[
                    const SizedBox(width: JbSpace.s),
                    Tooltip(
                      message: '내용 있음',
                      child: Icon(Icons.notes, size: 14, color: c.textMuted),
                    ),
                  ],
                  if (widget.rank != null && !note.done) ...[
                    const SizedBox(width: JbSpace.s),
                    RankBadge(rank: widget.rank!),
                  ],
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: JbMotion.of(context, JbMotion.memo),
            curve: JbMotion.curve,
            alignment: Alignment.topLeft,
            child: _open && canOpen
                ? Container(
                    margin: const EdgeInsets.only(
                      left: 6,
                      top: JbSpace.xs,
                      bottom: JbSpace.s,
                    ),
                    padding: const EdgeInsets.only(left: JbSpace.m),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: c.accent, width: 1.5),
                      ),
                    ),
                    child: _bodyView(context, note),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _bodyView(BuildContext context, Note note) {
    final c = context.colors;
    final style = JbText.caption.copyWith(color: c.textMuted);
    if (_editingBody) {
      return InlineEditor(
        initial: note.body,
        style: style.copyWith(color: c.text),
        multiline: true,
        onDone: (text) {
          setState(() {
            _editingBody = false;
            if (text != null && text.trim().isEmpty) _open = false;
          });
          if (text != null) widget.onEdit!(body: text);
        },
      );
    }
    // 링크 카드는 메모 하나에 3개까지만 (많으면 화면이 길어진다)
    final urls = findUrls(note.body).take(3);
    final view = note.hasBody
        ? MarkdownView(
            note.body,
            style: style,
            onToggleTask: _editable
                ? (line) =>
                      widget.onEdit!(body: toggleTaskLine(note.body, line))
                : null,
          )
        : Text('+ 내용 추가', style: style.copyWith(fontStyle: FontStyle.italic));
    final text = _editable
        ? MouseRegion(
            cursor: SystemMouseCursors.text,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _editBody,
              child: SizedBox(width: double.infinity, child: view),
            ),
          )
        : view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        text,
        for (final u in urls) LinkCard(url: u),
      ],
    );
  }
}

/// 그 자리에서 고치는 입력칸.
/// 한 줄: Enter 저장. 여러 줄: Ctrl+Enter 저장, Enter는 줄바꿈.
/// Esc는 취소, 다른 곳을 누르면 저장. 취소면 null을 넘긴다.
class InlineEditor extends StatefulWidget {
  const InlineEditor({
    super.key,
    required this.initial,
    required this.style,
    required this.onDone,
    this.multiline = false,
    this.minLines = 2,
  });

  final String initial;
  final TextStyle style;
  final bool multiline;
  final int minLines;
  final ValueChanged<String?> onDone;

  @override
  State<InlineEditor> createState() => _InlineEditorState();
}

class _InlineEditorState extends State<InlineEditor> {
  late final _controller = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish(save: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _controller.selection = widget.multiline
          ? TextSelection.collapsed(offset: _controller.text.length)
          : TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
    });
  }

  void _finish({required bool save}) {
    if (_finished) return;
    _finished = true;
    widget.onDone(save ? _controller.text : null);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _finish(save: false),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
            _finish(save: true),
      },
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        style: widget.style,
        cursorColor: c.accent,
        maxLines: widget.multiline ? null : 1,
        minLines: widget.multiline ? widget.minLines : 1,
        keyboardType: widget.multiline
            ? TextInputType.multiline
            : TextInputType.text,
        onSubmitted: widget.multiline ? null : (_) => _finish(save: true),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: JbSpace.s,
            vertical: JbSpace.xs + 2,
          ),
          hintText: widget.multiline ? '내용 (Ctrl+Enter 저장, Esc 취소)' : null,
          hintStyle: JbText.caption.copyWith(color: c.textMuted),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: c.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: c.accent),
          ),
        ),
      ),
    );
  }
}

/// 강조색 동그라미 안의 추천 순위 숫자
class RankBadge extends StatelessWidget {
  const RankBadge({super.key, required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      // 채우지 않고 얇은 테두리만: 목록에서 튀지 않게
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c.accent.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$rank',
        style: JbText.caption.copyWith(
          fontSize: 10,
          color: c.accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CheckBox extends StatelessWidget {
  const _CheckBox({required this.done, required this.onTap});

  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // 폰은 손가락 기준: 상자 20, 누르는 칸 44.
    // 노트북은 상자 14 그대로, 누르는 칸만 24로 넓혀서 빗나가지 않게
    final touch = !isDesktop;
    final box = touch ? 20.0 : 14.0;
    final hit = touch ? 44.0 : 24.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // 폰은 체크할 때 살짝 떨린다
          if (touch) HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          // 폰은 상자를 왼쪽에 붙여서 카드 제목과 줄이 맞게, 남는 칸은 오른쪽으로
          width: touch ? hit - 8 : hit,
          height: hit,
          child: Align(
            alignment: touch ? Alignment.centerLeft : Alignment.center,
            child: AnimatedContainer(
              duration: JbMotion.of(context, JbMotion.check),
              curve: JbMotion.curve,
              width: box,
              height: box,
              decoration: BoxDecoration(
                color: done ? c.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(touch ? 6 : 4),
                border: Border.all(
                  color: done ? c.accent : c.textMuted,
                  width: touch ? 1.5 : 1,
                ),
              ),
              child: done
                  ? Icon(Icons.check, size: box - 3, color: c.background)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// 체크하면 왼쪽에서 오른쪽으로 줄이 그어진다 (200ms)
class _StrikeText extends StatelessWidget {
  const _StrikeText(
    this.text, {
    required this.done,
    this.bold = false,
    this.size,
  });

  final String text;
  final bool done;
  final bool bold;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 1 : 0),
      duration: JbMotion.of(context, JbMotion.check),
      curve: JbMotion.curve,
      builder: (context, t, _) => Align(
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JbText.body.copyWith(
                color: Color.lerp(c.text, c.textMuted, t),
                fontSize: size,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            Positioned.fill(
              child: CustomPaint(painter: _StrikePainter(t, c.textMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;
    final y = size.height / 2 + 1;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * progress, y),
      Paint()
        ..color = color
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.progress != progress || old.color != color;
}

/// 할 일을 체크하면: 체크 표시와 취소선이 먼저 그려지고, 잠깐 뒤 줄이 위로 접히며 사라진다.
/// 실제로 목록에서 빠지는 건 [AppData.checkLinger] 뒤 (그때쯤 높이는 이미 0)
class _CheckOut extends StatefulWidget {
  const _CheckOut({required this.leaving, required this.child});

  final bool leaving;
  final Widget child;

  @override
  State<_CheckOut> createState() => _CheckOutState();
}

class _CheckOutState extends State<_CheckOut>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    // 남겨 두는 시간보다 살짝 짧게: 빠지기 전에 다 접힌다
    duration: AppData.checkLinger - const Duration(milliseconds: 50),
  );
  late final _fold = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.6, 1, curve: Curves.easeInCubic),
  );

  @override
  void initState() {
    super.initState();
    if (widget.leaving) _c.forward();
  }

  @override
  void didUpdateWidget(_CheckOut old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    } else if (!widget.leaving && old.leaving) {
      _c.value = 0; // 체크를 바로 풀었으면 제자리
    }
  }

  @override
  void dispose() {
    _fold.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _fold,
    builder: (context, child) => _fold.value == 0
        ? child!
        : ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1 - _fold.value,
              child: Opacity(opacity: 1 - _fold.value, child: child),
            ),
          ),
    child: widget.child,
  );
}
