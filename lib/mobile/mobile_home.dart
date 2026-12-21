import 'dart:async';

import 'package:flutter/material.dart';

import '../common/dash_card.dart';
import '../common/format.dart';
import '../common/live.dart';
import '../common/note_row.dart';
import '../common/tag_chips.dart';
import '../dashboard/dashboard_page.dart';
import '../dashboard/event_edit.dart';
import '../dashboard/login_card.dart';
import '../dashboard/note_detail.dart';
import '../dashboard/quick_add.dart';
import '../data/models.dart';
import '../data/app_data.dart';
import '../search/search_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/theme_mode.dart';
import '../theme/tokens.dart';
import 'home_widget_sync.dart';

/// 폰 화면: 아래 탭 3개(오늘 · 캘린더 · 메모) + 오른쪽 아래 추가 버튼.
/// 카드 안 줄(일정, 메모, 달력)은 노트북 대시보드 것을 그대로 쓴다.
class MobileHome extends StatefulWidget {
  const MobileHome({super.key});

  @override
  State<MobileHome> createState() => _MobileHomeState();
}

class _MobileHomeState extends State<MobileHome> {
  int _tab = 0;
  StreamSubscription<Uri?>? _widgetTaps;

  @override
  void initState() {
    super.initState();
    // 달력 위젯의 + 버튼: 앱을 열면서 바로 추가 창을 띄운다
    _widgetTaps = HomeWidgetSync.launches().listen(_fromWidget);
    AppData.instance.part(DataPart.notes).addListener(_offerUndo);
  }

  @override
  void dispose() {
    _widgetTaps?.cancel();
    AppData.instance.part(DataPart.notes).removeListener(_offerUndo);
    super.dispose();
  }

  /// 어느 화면에서 지우든(밀기, 메모 화면 휴지통) 아래에 되돌리기를 띄운다.
  /// 메모 화면이 닫혀도 남도록 앱 전체 스낵바로
  Note? _undoShown;

  void _offerUndo() {
    final gone = AppData.instance.lastDeleted;
    if (gone == null || identical(gone, _undoShown) || !mounted) return;
    _undoShown = gone;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('undo-snack'),
          content: Text(
            '"${gone.title}" 삭제함',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: '되돌리기',
            onPressed: AppData.instance.undoDelete,
          ),
        ),
      );
  }

  void _fromWidget(Uri? uri) {
    if (uri?.host == 'open') return _openFromWidget(uri!.queryParameters['id']);
    if (uri?.host != 'add' || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !AppData.instance.needsLogin) _showAddSheet(context);
    });
  }

  /// 위젯에서 할 일 글자를 눌렀을 때: 그 메모를 연다.
  /// 앱이 막 켜졌으면 메모를 다 받을 때까지(최대 10초) 기다렸다가 연다
  void _openFromWidget(String? id) {
    if (id == null) return;
    final data = AppData.instance;
    void tryOpen() {
      final note = data.noteById(id);
      if (note == null || !mounted) return;
      data.removeListener(tryOpen);
      Navigator.of(context).popUntil((r) => r.isFirst);
      openNote(context, note);
    }

    if (data.noteById(id) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tryOpen());
      return;
    }
    data.addListener(tryOpen);
    Future.delayed(
      const Duration(seconds: 10),
      () => data.removeListener(tryOpen),
    );
  }

  @override
  // 맨 위 틀은 로그인 · 동기화 표시만 듣는다. 탭 안은 탭마다 따로 듣는다
  Widget build(BuildContext context) =>
      live(_build, on: const {DataPart.account, DataPart.sync});

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;

    if (data.needsLogin) {
      return Scaffold(
        backgroundColor: c.background,
        body: const SafeArea(child: LoginCard()),
      );
    }
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        titleSpacing: JbSpace.l,
        // 날짜는 자정에 바뀌니까 시계(일정 부분)를 따로 듣는다
        title: live(
          (context) => Text(
            koreanDate(DateTime.now()),
            style: JbText.cardTitle.copyWith(fontSize: 17, color: c.text),
          ),
          on: const {DataPart.schedule},
        ),
        actions: [
          // 오프라인이거나 못 보낸 변경이 있으면 주황 구름 (노트북 제목 줄과 같다).
          // 누르면 이유를 보여 주고 바로 다시 연결해 본다
          if (data.syncStatus case final status?)
            _SyncChip(
              offline: data.offline,
              pending: data.pendingCount,
              onTap: () {
                data.reconnect();
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(status)));
              },
            ),
          IconButton(
            icon: Icon(Icons.widgets_outlined, color: c.textMuted),
            tooltip: '홈 화면 위젯',
            onPressed: () => _showWidgetSheet(context),
          ),
          IconButton(
            icon: Icon(Icons.search, color: c.textMuted),
            tooltip: '검색',
            onPressed: () => showSearchDialog(context),
          ),
          ValueListenableBuilder(
            valueListenable: ThemeModeController.instance,
            builder: (context, mode, _) => IconButton(
              icon: Icon(ThemeModeController.iconOf(mode), color: c.textMuted),
              tooltip: ThemeModeController.labelOf(mode),
              onPressed: ThemeModeController.instance.cycle,
            ),
          ),
        ],
      ),
      // 아래로 당기면 새로고침 (메모 · 일정 다시 받기). 위젯도 같이 바뀐다
      body: RefreshIndicator(
        color: c.accent,
        backgroundColor: c.card,
        onRefresh: data.refresh,
        child: IndexedStack(
          index: _tab,
          children: [
            _TodayTab(onMoreNotes: () => setState(() => _tab = 2)),
            const _CalendarTab(),
            const _MemoTab(),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: c.accent,
        foregroundColor: c.background,
        tooltip: '추가',
        onPressed: () => _showAddSheet(context),
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: c.card,
        indicatorColor: c.accent.withValues(alpha: 0.25),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), label: '오늘'),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: '캘린더',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            label: '메모',
          ),
        ],
      ),
    );
  }
}

/// 메모 전체 화면. 지워지면 스스로 닫힌다
void openNote(BuildContext context, Note note) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => _NotePage(id: note.id)));
}

class _NotePage extends StatelessWidget {
  const _NotePage({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) =>
      live(on: const {DataPart.notes}, (context) {
        final c = context.colors;
        final note = AppData.instance.noteById(id);
        if (note == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
        }
        return Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            backgroundColor: c.background,
            surfaceTintColor: Colors.transparent,
            iconTheme: IconThemeData(color: c.textMuted),
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                JbSpace.l,
                0,
                JbSpace.l,
                JbSpace.l,
              ),
              child: note == null
                  ? const SizedBox.shrink()
                  : NoteDetail(key: ValueKey(note.id), note: note),
            ),
          ),
        );
      });
}

/// 추가 버튼: 메모 여러 개를 연달아, 또는 일정 추가 (구글 캘린더가 연결돼 있을 때).
Future<void> _showAddSheet(BuildContext context) {
  final c = context.colors;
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
      child: const _AddSheet(),
    ),
  );
}

class _AddSheet extends StatefulWidget {
  const _AddSheet();

  /// 마지막으로 고른 태그. 다음에 열어도 그대로
  static String tag = Note.defaultTag;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _event = false;

  /// 이번에 연달아 넣은 메모 제목 (최근 것이 위)
  final List<String> _added = [];

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Enter: 넣고 칸을 비운 채 키보드를 그대로 둔다. 빈 칸에서 Enter면 닫는다
  void _submit() {
    final text = _controller.text;
    if (text.trim().isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    AppData.instance.addNote(text, tag: _AddSheet.tag);
    setState(() => _added.insert(0, text.trim()));
    _controller.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.canAddEvent) ...[
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('메모')),
              ButtonSegment(value: true, label: Text('일정')),
            ],
            selected: {_event},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
            onSelectionChanged: (s) => setState(() => _event = s.first),
          ),
          const SizedBox(height: JbSpace.m),
        ],
        if (_event)
          const QuickAdd(key: ValueKey('quick-add'), startOpen: true)
        else ...[
          TextField(
            key: const ValueKey('add-note'),
            controller: _controller,
            focusNode: _focus,
            autofocus: true,
            style: JbText.body.copyWith(fontSize: 16),
            cursorColor: c.accent,
            textInputAction: TextInputAction.send,
            decoration: InputDecoration(
              hintText: _added.isEmpty ? '새 메모' : '이어서 쓰기 (빈 칸에서 완료하면 닫힘)',
              hintStyle: JbText.body.copyWith(fontSize: 16, color: c.textMuted),
              enabledBorder: _border(c.divider),
              focusedBorder: _border(c.accent),
              suffixIcon: IconButton(
                key: const ValueKey('add-note-send'),
                tooltip: '넣기',
                icon: Icon(Icons.arrow_upward, color: c.accent),
                onPressed: _submit,
              ),
            ),
            // 키보드가 내려가지 않게 Enter 기본 동작(포커스 풀기)을 막는다
            onEditingComplete: () {},
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: JbSpace.m),
          TagChips(
            selected: _AddSheet.tag,
            onPick: (t) => setState(() => _AddSheet.tag = t ?? Note.defaultTag),
          ),
          if (_added.isNotEmpty) ...[
            const SizedBox(height: JbSpace.m),
            Text(
              '${_added.length}개 넣음',
              style: JbText.caption.copyWith(color: c.textMuted),
            ),
            for (final t in _added.take(3))
              Padding(
                padding: const EdgeInsets.only(top: JbSpace.xs),
                child: Row(
                  children: [
                    Icon(Icons.check, size: 16, color: c.textMuted),
                    const SizedBox(width: JbSpace.s),
                    Expanded(
                      child: Text(
                        t,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: JbText.body.copyWith(
                          fontSize: 14,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ],
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.card),
    borderSide: BorderSide(color: color),
  );
}

/// 할 일 한 줄: 누르면 전체 화면, 오른쪽으로 밀면 완료, 왼쪽으로 밀면 삭제.
/// 오늘 탭과 메모 탭이 같이 쓴다. 지우면 아래에 되돌리기가 뜬다
Widget _swipeNote(BuildContext context, Note n, {bool showTag = false}) {
  final data = AppData.instance;
  final c = context.colors;
  Widget hint(IconData icon, String label, Alignment alignment) => Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: JbSpace.l),
    color: c.accent.withValues(alpha: 0.15),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: c.accent),
        const SizedBox(width: JbSpace.xs),
        Text(label, style: JbText.body.copyWith(color: c.accent)),
      ],
    ),
  );

  return Dismissible(
    key: ValueKey('swipe-${n.id}'),
    background: hint(
      n.done ? Icons.undo : Icons.check,
      n.done ? '되살리기' : '완료',
      Alignment.centerLeft,
    ),
    secondaryBackground: hint(
      Icons.delete_outline,
      '삭제',
      Alignment.centerRight,
    ),
    confirmDismiss: (dir) async {
      // 완료는 줄이 제자리로 돌아온 뒤 완료 칸으로 옮겨 간다
      if (dir == DismissDirection.startToEnd) {
        data.toggle(n);
        return false;
      }
      return true;
    },
    onDismissed: (_) => data.deleteNote(n),
    child: NoteRow(
      note: n,
      rank: data.rankOf(n),
      showTag: showTag,
      onToggle: () => data.toggle(n),
      onSelect: () => openNote(context, n),
    ),
  );
}

/// 오늘: 다음 일정 → 오늘 남은 일정 → 할 일 몇 개 → D-day.
/// 노트북 미니 위젯과 같은 순서
class _TodayTab extends StatelessWidget {
  const _TodayTab({required this.onMoreNotes});

  final VoidCallback onMoreNotes;

  static const _maxNotes = 5;

  @override
  Widget build(BuildContext context) => live(
    _build,
    on: const {DataPart.notes, DataPart.schedule, DataPart.account},
  );

  Widget _build(BuildContext context) {
    final c = context.colors;
    final data = AppData.instance;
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
    final open = data.openNotes;
    final ddays = data.ddays.where((d) => d.daysLeft(now) >= 0).take(5);
    final muted = JbText.body.copyWith(color: c.textMuted);

    return ListView(
      // 추가 버튼에 마지막 줄이 가리지 않게 아래를 비운다
      padding: const EdgeInsets.fromLTRB(JbSpace.l, 0, JbSpace.l, 88),
      children: [
        // 폰에서 아직 캘린더를 안 이었으면 맨 위에서 바로 잇는다
        if (data.calendarConfigured && !data.calendarConnected) ...[
          OutlinedButton.icon(
            onPressed: data.connectCalendar,
            icon: Icon(Icons.event, size: 18, color: c.accent),
            label: Text(
              '구글 캘린더 연결',
              style: JbText.body.copyWith(color: c.text),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: c.divider),
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: JbSpace.m),
        ],
        DashCard(
          title: '다음 일정',
          child: next == null
              ? Text('오늘 남은 일정 없음', style: muted)
              : _editable(
                  context,
                  next,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${hhmm(next.start)}  ${next.title}',
                        style: JbText.cardTitle.copyWith(fontSize: 17),
                      ),
                      const SizedBox(height: JbSpace.xs),
                      Text(
                        [
                          next.start.isBefore(now)
                              ? '진행 중'
                              : timeUntil(next.start, now),
                          if (next.location != null) next.location!,
                        ].join(' · '),
                        style: JbText.body.copyWith(color: c.accent),
                      ),
                    ],
                  ),
                ),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: JbSpace.m),
          DashCard(
            title: '오늘 남은 일정',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in rest) EventRow(event: e, isNext: false),
              ],
            ),
          ),
        ],
        const SizedBox(height: JbSpace.m),
        DashCard(
          title: '할 일',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (open.isEmpty) Text('남은 할 일 없음', style: muted),
              for (final n in open.take(_maxNotes))
                KeyedSubtree(
                  key: ValueKey(n.id),
                  child: _swipeNote(context, n),
                ),
              if (open.length > _maxNotes)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onMoreNotes,
                    style: TextButton.styleFrom(
                      foregroundColor: c.accent,
                      minimumSize: const Size(0, 44),
                    ),
                    child: Text('+${open.length - _maxNotes}개 더 보기'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: JbSpace.m),
        DashCard(
          header: Row(
            children: [
              const Expanded(child: Text('D-day', style: JbText.cardTitle)),
              IconButton(
                key: const ValueKey('dday-add'),
                tooltip: 'D-day 추가',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.add, size: 22, color: c.textMuted),
                onPressed: () => showDDayEditor(context),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ddays.isEmpty) Text('다가오는 D-day 없음', style: muted),
              for (final d in ddays)
                InkWell(
                  key: ValueKey('dday-${d.id ?? d.name}'),
                  borderRadius: BorderRadius.circular(JbRadius.button),
                  onTap: () => showDDayEditor(context, dday: d),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JbText.body.copyWith(
                              fontSize: 15,
                              color: c.text,
                            ),
                          ),
                        ),
                        Text(
                          '${shortDate(d.date)}  ',
                          style: JbText.caption.copyWith(color: c.textMuted),
                        ),
                        Text(
                          dLabel(d.daysLeft(now)),
                          style: JbText.pixel.copyWith(
                            fontSize: 14,
                            color: c.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// D-day 넣기 · 고치기 창. [dday]가 있으면 고치기(삭제 버튼도 보인다)
Future<void> showDDayEditor(BuildContext context, {DDay? dday}) {
  final c = context.colors;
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _save() {
    final data = AppData.instance;
    if (_name.text.trim().isEmpty) return;
    if (widget.dday case final d?) {
      data.updateDDay(d, name: _name.text, date: _date);
    } else {
      data.addDDay(_name.text, _date);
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
          style: JbText.cardTitle.copyWith(fontSize: 16, color: c.text),
        ),
        const SizedBox(height: JbSpace.m),
        TextField(
          key: const ValueKey('dday-name'),
          controller: _name,
          autofocus: !editing,
          style: JbText.body.copyWith(fontSize: 16),
          cursorColor: c.accent,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: '이름 (예: 기말고사)',
            hintStyle: JbText.body.copyWith(fontSize: 16, color: c.textMuted),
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
            '${koreanDate(_date)} · ${dLabel(DDay(name: '', date: _date).daysLeft(left))}',
            style: JbText.body.copyWith(fontSize: 15, color: c.text),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: c.divider),
            minimumSize: const Size.fromHeight(48),
            alignment: Alignment.centerLeft,
          ),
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

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(JbRadius.card),
    borderSide: BorderSide(color: color),
  );
}

/// 구글 캘린더 일정이면 눌러서 고치거나 지운다 (일정 줄 [EventRow]와 같다)
Widget _editable(BuildContext context, CalendarEvent e, Widget child) {
  if (!AppData.instance.canEdit(e)) return child;
  return InkWell(
    key: const ValueKey('next-event'),
    borderRadius: BorderRadius.circular(JbRadius.button),
    onTap: () => showEventEditDialog(context, e),
    child: SizedBox(width: double.infinity, child: child),
  );
}

/// 홈 화면 위젯 설정: 배경 투명도. 손을 떼면 위젯에 바로 반영된다
Future<void> _showWidgetSheet(BuildContext context) {
  final c = context.colors;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: c.card,
    showDragHandle: true,
    builder: (context) => const Padding(
      padding: EdgeInsets.fromLTRB(JbSpace.l, 0, JbSpace.l, JbSpace.l),
      child: _WidgetSettings(),
    ),
  );
}

class _WidgetSettings extends StatefulWidget {
  const _WidgetSettings();

  @override
  State<_WidgetSettings> createState() => _WidgetSettingsState();
}

class _WidgetSettingsState extends State<_WidgetSettings> {
  double? _value;
  String _bg = HomeWidgetSync.backgrounds.first;
  String _accent = HomeWidgetSync.accents.first;

  @override
  void initState() {
    super.initState();
    HomeWidgetSync.transparency().then((v) {
      if (mounted) setState(() => _value = v.toDouble());
    });
    HomeWidgetSync.colors().then((c) {
      if (!mounted) return;
      setState(() {
        _bg = c.$1;
        _accent = c.$2;
      });
    });
  }

  /// 색 동그라미 한 줄. 누르면 위젯에 바로 반영된다
  Widget _swatches(
    String label,
    List<String> colors,
    String selected,
    ValueChanged<String> onPick,
  ) {
    final c = context.colors;
    // 색이 많아도 화면 밖으로 넘치지 않게 줄을 바꾼다
    return Padding(
      padding: const EdgeInsets.only(top: JbSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: JbText.body.copyWith(color: c.text)),
          const SizedBox(height: JbSpace.s),
          Wrap(
            spacing: JbSpace.s,
            runSpacing: JbSpace.s,
            children: [
              for (final hex in colors)
                GestureDetector(
                  key: ValueKey('widget-color-$hex'),
                  onTap: () => onPick(hex),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(
                        int.parse('FF${hex.substring(1)}', radix: 16),
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: hex == selected ? c.text : c.divider,
                        width: hex == selected ? 2 : 1,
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final value = _value ?? HomeWidgetSync.defaultTransparency.toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('홈 화면 위젯', style: JbText.cardTitle.copyWith(color: c.text)),
        const SizedBox(height: JbSpace.m),
        Row(
          children: [
            Text('배경 투명도', style: JbText.body.copyWith(color: c.text)),
            const Spacer(),
            Text(
              '${value.round()}%',
              style: JbText.body.copyWith(color: c.accent),
            ),
          ],
        ),
        Slider(
          key: const ValueKey('widget-transparency'),
          value: value,
          max: 100,
          divisions: 20,
          activeColor: c.accent,
          onChanged: (v) => setState(() => _value = v),
          onChangeEnd: (v) => HomeWidgetSync.setTransparency(v.round()),
        ),
        Text(
          '0%면 불투명, 100%면 배경 없이 글자만 보여',
          style: JbText.caption.copyWith(color: c.textMuted),
        ),
        _swatches('배경색', HomeWidgetSync.backgrounds, _bg, (hex) {
          setState(() => _bg = hex);
          HomeWidgetSync.setColors(background: hex);
        }),
        _swatches('포인트 색', HomeWidgetSync.accents, _accent, (hex) {
          setState(() => _accent = hex);
          HomeWidgetSync.setColors(accent: hex);
        }),
      ],
    );
  }
}

/// 앱 바의 동기화 표시: 구름 + "오프라인 · 3"처럼 못 보낸 개수
class _SyncChip extends StatelessWidget {
  const _SyncChip({
    required this.offline,
    required this.pending,
    required this.onTap,
  });

  final bool offline;
  final int pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = offline
        ? (pending > 0 ? '오프라인 · $pending' : '오프라인')
        : (pending > 0 ? '$pending' : null);
    return InkWell(
      key: const ValueKey('sync-status'),
      borderRadius: BorderRadius.circular(JbRadius.button),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: JbSpace.s,
          vertical: JbSpace.s,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off : Icons.cloud_upload_outlined,
              size: 20,
              color: c.warning,
            ),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(label, style: JbText.caption.copyWith(color: c.warning)),
            ],
          ],
        ),
      ),
    );
  }
}

/// 캘린더: 위에 달력, 아래에 고른 날 일정 (노트북 왼쪽 칸 그대로)
class _CalendarTab extends StatelessWidget {
  const _CalendarTab();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(JbSpace.l, 0, JbSpace.l, 88),
    child: ScheduleColumn(scroll: false),
  );
}

/// 메모: 위에 태그 고르기 → 남은 것 → 접힌 완료 칸. 누르면 전체 화면,
/// 오른쪽으로 밀면 완료, 왼쪽으로 밀면 삭제 (아래에 되돌리기)
class _MemoTab extends StatefulWidget {
  const _MemoTab();

  @override
  State<_MemoTab> createState() => _MemoTabState();
}

class _MemoTabState extends State<_MemoTab> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: noteFilter,
    builder: (context, tag, _) =>
        live((context) => _build(context, tag), on: const {DataPart.notes}),
  );

  Widget _build(BuildContext context, String? tag) {
    final c = context.colors;
    final data = AppData.instance;
    final open = filterByTag(data.openNotes, tag);
    final done = filterByTag(data.doneNotes, tag);

    return ListView(
      padding: const EdgeInsets.fromLTRB(JbSpace.l, 0, JbSpace.l, 88),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: JbSpace.s),
          child: TagChips(
            withAll: true,
            selected: tag,
            onPick: (t) => noteFilter.value = t,
          ),
        ),
        for (final n in open) ..._line(n, tag),
        if (open.isEmpty)
          Padding(
            padding: const EdgeInsets.all(JbSpace.s),
            child: Text(
              tag == null ? '남은 할 일 없음' : '$tag 할 일 없음',
              style: JbText.body.copyWith(color: c.textMuted),
            ),
          ),
        if (done.isNotEmpty) ...[
          DoneToggle(
            count: done.length,
            open: _showDone,
            onTap: () => setState(() => _showDone = !_showDone),
          ),
          if (_showDone)
            for (final n in done) ..._line(n, tag),
        ],
      ],
    );
  }

  List<Widget> _line(Note n, String? tag) => [
    KeyedSubtree(
      key: ValueKey(n.id),
      child: _swipeNote(context, n, showTag: tag == null),
    ),
    Divider(height: 1, color: context.colors.divider),
  ];
}
