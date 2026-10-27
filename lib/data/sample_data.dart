import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app/platform.dart';
import 'ai_analysis.dart';
import 'google_calendar.dart';
import 'models.dart';
import 'remote.dart';
import 'timetable.dart';

/// 앱 데이터 한 곳. 로그인하면 메모와 다가오는 것은 Supabase에서 오고,
/// 키가 없으면(테스트) 아래 예시 데이터로 돈다. 일정은 구글 캘린더 연결 전까지 시간표만.
class SampleData extends ChangeNotifier {
  SampleData._();
  static final instance = SampleData._();

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime get today => dateOnly(DateTime.now());

  // ── 일정 ──────────────────────────────────────────

  /// 시간표 말고 한 번만 있는 일정
  final List<CalendarEvent> _oneOff = [
    CalendarEvent(
      start: DateTime(2026, 11, 17, 18),
      end: DateTime(2026, 11, 17, 19),
      title: '만취 정기 회의',
    ),
  ];

  /// 구글 캘린더에서 받은 일정 (오늘 기준 60일 전 ~ 120일 후)
  final List<CalendarEvent> _google = [];

  /// 연결 전에는 예시 일정, 연결하면 구글 캘린더 일정
  List<CalendarEvent> get _extra =>
      GoogleCalendar.connected ? _google : (usingRemote ? const [] : _oneOff);

  /// 그날의 일정: 시간표 + 캘린더. 하루 종일 일정이 맨 위, 나머지는 시작 시간 순
  List<CalendarEvent> eventsOn(DateTime day) {
    final d = dateOnly(day);
    final next = DateTime(d.year, d.month, d.day + 1);
    bool on(CalendarEvent e) => e.allDay
        ? !e.start.isAfter(d) && e.end.isAfter(d)
        : !e.start.isBefore(d) && e.start.isBefore(next);
    // 구글 캘린더를 연결하면 구글이 기준. 휴강으로 지운 수업은 앱에서도 사라진다
    return mergeWithClasses(
      Semester.eventsOn(d),
      _extra.where(on).toList(),
      keepUnmatched: !GoogleCalendar.connected,
    )..sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.start.compareTo(b.start);
    });
  }

  bool get calendarConfigured => GoogleCalendar.configured;
  bool get calendarConnected => GoogleCalendar.connected;

  Future<void> connectCalendar() async {
    try {
      await GoogleCalendar.connect();
      await loadCalendar();
    } catch (e) {
      syncError = '구글 연결 실패: $e';
      notifyListeners();
    }
  }

  Future<void> disconnectCalendar() async {
    await GoogleCalendar.disconnect();
    _google.clear();
    notifyListeners();
  }

  Future<void> loadCalendar() async {
    if (!GoogleCalendar.connected) return;
    try {
      final t = today;
      final list = await GoogleCalendar.fetch(
        DateTime(t.year, t.month, t.day - 60),
        DateTime(t.year, t.month, t.day + 120),
      );
      _google
        ..clear()
        ..addAll(list);
    } catch (e) {
      syncError = '캘린더 불러오기 실패: $e';
    }
    notifyListeners();
  }

  /// 구글 캘린더에 넣고, 성공하면 화면에도 넣는다
  Future<void> addEvent(CalendarEvent e) async {
    final saved = await GoogleCalendar.insert(e);
    _google.add(saved ?? e);
    notifyListeners();
  }

  /// 말로 일정 추가: 로그인 + 캘린더 연결이 둘 다 돼 있어야 쓴다
  bool get canQuickAdd => usingRemote && GoogleCalendar.connected;

  Future<CalendarEvent> parseEvent(String text) => Remote.parseEvent(text);

  /// 일정 카드에서 보고 있는 날. 기본은 오늘.
  late DateTime selectedDay = today;

  bool get isViewingToday => selectedDay == today;

  Timer? _clock;
  late DateTime _clockDay = today;

  /// 1분마다 다시 그려서 "n분 후"와 다음 일정을 갱신한다.
  /// 자정을 넘기면 오늘을 보고 있던 경우 선택 날짜도 같이 넘긴다.
  void startClock() {
    _clock ??= Timer.periodic(const Duration(minutes: 1), (_) => tick());
  }

  @visibleForTesting
  void tick() {
    final now = today;
    final newDay = now != _clockDay;
    if (newDay) {
      if (selectedDay == _clockDay) selectedDay = now;
      _clockDay = now;
    }
    // 15분마다, 그리고 날짜가 바뀌면 서버에서 다시 받는다
    if (++_ticks % 15 == 0 || newDay) {
      loadRemote();
      loadCalendar();
    }
    notifyListeners();
  }

  int _ticks = 0;

  void selectDay(DateTime day) {
    selectedDay = dateOnly(day);
    notifyListeners();
  }

  void shiftDay(int days) => selectDay(
    DateTime(selectedDay.year, selectedDay.month, selectedDay.day + days),
  );

  /// 지금 이후의 첫 일정 (오늘 기준). 없으면 null.
  CalendarEvent? get nextEvent {
    final now = DateTime.now();
    for (final e in eventsOn(today)) {
      if (!e.allDay && e.end.isAfter(now)) return e;
    }
    return null;
  }

  // ── 메모 (할 일 + 메모) ───────────────────────────

  int _nextId = 6;

  final List<Note> notes = [
    Note(id: 'n1', title: 'UMC 공지 쓰기', tag: 'UMC', body: '11기 데모데이 일정, 장소 공지'),
    Note(
      id: 'n2',
      title: '만취 회의 안건',
      tag: '만취',
      body:
          '## 11/17 정기 회의\n'
          '- [x] 안건 3개 정리\n'
          '- [ ] **회비** 사용 내역 공유\n'
          '> 회의록은 `만취/회의록` 폴더에',
    ),
    Note(id: 'n3', title: '알고리즘 복습', tag: '학교'),
    Note(id: 'n4', title: '구독 요금 정리', tag: '개인', body: '구독 정리 노트의 빈 요금 칸 채우기'),
    Note(id: 'n5', title: '데이터베이스 시험', tag: '학교', done: true),
  ];

  // ── Supabase 동기화 ──────────────────────────────
  // 로그인했으면 Supabase가 원본이고, 아니면 위 예시 데이터로 돈다.
  // 바꾸는 건 화면에 먼저 넣고 서버에는 뒤에서 보낸다.

  bool get usingRemote => Remote.signedIn;

  /// 키는 있는데 로그인 전이면 true. 대시보드가 로그인 화면을 띄운다.
  bool get needsLogin => Remote.configured && !Remote.signedIn;

  /// 마지막 동기화 실패 이유. 성공하면 지운다.
  String? syncError;

  Future<void> start() async {
    await Remote.init();
    await GoogleCalendar.init();
    if (Remote.configured && isDesktop) {
      analysis = await AiAnalyzer.load() ?? Analysis.empty;
    }
    if (needsLogin) {
      _clearPersonal();
    } else if (usingRemote) {
      await loadRemote();
    }
    await loadCalendar();
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    await Remote.signIn(email, password);
    await loadRemote();
  }

  Future<void> signOut() async {
    await Remote.signOut();
    _clearPersonal();
    notifyListeners();
  }

  void _clearPersonal() {
    notes.clear();
    ddays.clear();
    analysis = Analysis.empty;
  }

  Future<void> loadRemote() async {
    if (!usingRemote) return;
    try {
      final results = await Future.wait([
        Remote.fetchNotes(),
        Remote.fetchReminders(),
      ]);
      notes
        ..clear()
        ..addAll(results[0] as List<Note>);
      ddays
        ..clear()
        ..addAll(results[1] as List<DDay>);
      syncError = null;
    } catch (e) {
      syncError = '불러오기 실패: $e';
    }
    notifyListeners();
  }

  void _push(Future<void> Function() op) {
    if (!usingRemote) return;
    op().then(
      (_) {
        if (syncError != null) {
          syncError = null;
          notifyListeners();
        }
      },
      onError: (Object e) {
        syncError = '저장 실패: $e';
        notifyListeners();
      },
    );
  }

  void toggle(Note note) {
    note.done = !note.done;
    notifyListeners();
    _push(() => Remote.updateNote(note));
  }

  /// 새 메모를 맨 위에 넣고 돌려준다. 빈 제목이면 null.
  Note? addNote(String title) {
    final t = title.trim();
    if (t.isEmpty) return null;
    final n = Note(id: usingRemote ? newId() : 'n${_nextId++}', title: t);
    notes.insert(0, n);
    notifyListeners();
    _push(() => Remote.insertNote(n));
    return n;
  }

  /// 제목이나 내용을 고친다. 빈 제목은 받지 않는다.
  void updateNote(Note note, {String? title, String? body}) {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) note.title = t;
    if (body != null) note.body = body.trimRight();
    notifyListeners();
    _push(() => Remote.updateNote(note));
  }

  void togglePin(Note note) {
    note.pinned = !note.pinned;
    notifyListeners();
    _push(() => Remote.updateNote(note));
  }

  /// 마지막으로 지운 메모. 몇 초 동안 되돌릴 수 있다.
  Note? lastDeleted;
  int _lastDeletedIndex = 0;
  Timer? _undoTimer;

  void deleteNote(Note note) {
    _lastDeletedIndex = notes.indexOf(note);
    if (_lastDeletedIndex < 0) return;
    notes.removeAt(_lastDeletedIndex);
    _push(() => Remote.setDeleted(note.id, deleted: true));
    lastDeleted = note;
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 6), () {
      lastDeleted = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void undoDelete() {
    final n = lastDeleted;
    if (n == null) return;
    notes.insert(_lastDeletedIndex.clamp(0, notes.length), n);
    _push(() => Remote.setDeleted(n.id, deleted: false));
    lastDeleted = null;
    _undoTimer?.cancel();
    notifyListeners();
  }

  /// AI 분석 추천 순위 (1부터). 순위가 없으면 null.
  int? rankOf(Note note) {
    final i = analysis.priorities.indexWhere((p) => p.noteId == note.id);
    return i < 0 ? null : i + 1;
  }

  /// 안 끝난 메모를 추천 순위 → 고정 → 나머지 순으로, 끝난 메모는 맨 뒤로
  List<Note> get sortedNotes {
    int score(Note n) {
      if (n.done) return 1000;
      final r = rankOf(n);
      if (r != null) return r;
      return n.pinned ? 100 : 200;
    }

    return [...notes]..sort((a, b) => score(a).compareTo(score(b)));
  }

  List<Note> get openNotes => sortedNotes.where((n) => !n.done).toList();
  List<Note> get doneNotes => sortedNotes.where((n) => n.done).toList();

  // ── 다가오는 것, AI 분석 ──────────────────────────

  final List<DDay> ddays = [
    DDay(name: '3주년', date: DateTime(2026, 10, 30)),
    DDay(name: '1100일', date: DateTime(2026, 11, 2)),
    DDay(name: 'PM데이', date: DateTime(2026, 11, 28)),
  ];

  bool isDDay(DateTime day) => ddays.any((d) => dateOnly(d.date) == day);

  /// 마지막 AI 분석. 키 없는 예시 모드에서는 아래 예시로 시작한다.
  Analysis analysis = const Analysis(
    summary: '화요일 오후가 비어 있어. 21시 회의 전에 공지부터 끝내자.',
    busy: ['10/28(수) 수업 2개 + 저녁 회의'],
    free: ['10/27(화) 15:00-18:00'],
    priorities: [
      Priority(noteId: 'n1', reason: '21시 회의 전'),
      Priority(noteId: 'n2', reason: '11/17 회의'),
      Priority(noteId: 'n3', reason: '금요일 수업 전'),
    ],
  );

  bool analyzing = false;
  String? analysisError;

  /// 버튼을 눌렀을 때만: 앞으로 7일 일정 + 남은 메모를 Codex CLI로 분석
  Future<void> analyze() async {
    if (analyzing) return;
    analyzing = true;
    analysisError = null;
    notifyListeners();
    try {
      final now = DateTime.now();
      final events = [
        for (var i = 0; i < 7; i++)
          ...eventsOn(DateTime(today.year, today.month, today.day + i)),
      ].where((e) => e.allDay || e.end.isAfter(now)).toList();
      analysis = await AiAnalyzer.run(
        events: events,
        notes: openNotes,
        ddays: ddays,
        now: now,
      );
      await AiAnalyzer.save(analysis);
    } catch (e) {
      analysisError = '$e';
    }
    analyzing = false;
    notifyListeners();
  }
  // ── 검색 ─────────────────────────────────────────

  /// 제목이나 내용에 검색어가 들어간 메모 (끝난 메모 포함)
  List<Note> searchNotes(String query) {
    final k = query.trim().toLowerCase();
    if (k.isEmpty) return const [];
    return sortedNotes
        .where(
          (n) =>
              n.title.toLowerCase().contains(k) ||
              n.body.toLowerCase().contains(k),
        )
        .toList();
  }

  /// 학기 전체 일정에서 검색. 오늘과 가까운 순서로 [limit]개.
  List<CalendarEvent> searchEvents(String query, {int limit = 20}) {
    final k = query.trim().toLowerCase();
    if (k.isEmpty) return const [];
    bool hit(CalendarEvent e) =>
        e.title.toLowerCase().contains(k) ||
        (e.location?.toLowerCase().contains(k) ?? false);

    final found = <CalendarEvent>[];
    for (
      var d = Semester.start;
      !d.isAfter(Semester.end);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      found.addAll(Semester.eventsOn(d).where(hit));
    }
    found.addAll(_extra.where(hit));

    final now = DateTime.now();
    found.sort(
      (a, b) => a.start
          .difference(now)
          .abs()
          .compareTo(b.start.difference(now).abs()),
    );
    return found.take(limit).toList();
  }

  Note? noteById(String id) {
    for (final n in notes) {
      if (n.id == id) return n;
    }
    return null;
  }
}

/// 시간표 수업이 구글 캘린더에도 있으면(같은 시작, 비슷한 이름) 한 번만 보여 준다.
/// 구글 쪽을 쓰고 수업 표시와 강의실만 붙인다. 구글에서 고친 내용이 그대로 보이게.
/// [keepUnmatched]가 false면 구글에 없는 시간표 수업은 뺀다.
List<CalendarEvent> mergeWithClasses(
  List<CalendarEvent> classes,
  List<CalendarEvent> extra, {
  bool keepUnmatched = true,
}) {
  String n(String s) => s.replaceAll(RegExp(r'\s'), '');
  bool same(CalendarEvent g, CalendarEvent c) {
    final x = n(g.title), y = n(c.title);
    // ==는 UTC/로컬이 다르면 같은 순간이어도 false라서 isAtSameMomentAs
    return g.start.isAtSameMomentAs(c.start) &&
        x.isNotEmpty &&
        y.isNotEmpty &&
        (x.contains(y) || y.contains(x));
  }

  return [
    for (final g in extra)
      if (classes.where((c) => same(g, c)).firstOrNull case final c?)
        CalendarEvent(
          start: g.start,
          end: g.end,
          title: g.title,
          location: g.location ?? c.location,
          isClass: c.isClass, // 시간표에는 UMC 회의처럼 수업 아닌 것도 있다
        )
      else
        g,
    if (keepUnmatched) ...classes.where((c) => !extra.any((g) => same(g, c))),
  ];
}
