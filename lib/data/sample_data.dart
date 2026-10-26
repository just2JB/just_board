import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'timetable.dart';

/// 2단계용 예시 데이터. 3단계에서 Supabase와 구글 캘린더로 바꾼다.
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

  /// 그날의 일정: 시간표 + 한 번만 있는 일정, 시작 시간 순
  List<CalendarEvent> eventsOn(DateTime day) {
    final d = dateOnly(day);
    return [
      ...Semester.eventsOn(d),
      ..._oneOff.where((e) => dateOnly(e.start) == d),
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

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
    if (now != _clockDay) {
      if (selectedDay == _clockDay) selectedDay = now;
      _clockDay = now;
    }
    notifyListeners();
  }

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
      if (e.end.isAfter(now)) return e;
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

  void toggle(Note note) {
    note.done = !note.done;
    notifyListeners();
  }

  void addNote(String title) {
    final t = title.trim();
    if (t.isEmpty) return;
    notes.insert(0, Note(id: 'n${_nextId++}', title: t));
    notifyListeners();
  }

  /// 제목이나 내용을 고친다. 빈 제목은 받지 않는다.
  void updateNote(Note note, {String? title, String? body}) {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) note.title = t;
    if (body != null) note.body = body.trimRight();
    notifyListeners();
  }

  void togglePin(Note note) {
    note.pinned = !note.pinned;
    notifyListeners();
  }

  /// 마지막으로 지운 메모. 몇 초 동안 되돌릴 수 있다.
  Note? lastDeleted;
  int _lastDeletedIndex = 0;
  Timer? _undoTimer;

  void deleteNote(Note note) {
    _lastDeletedIndex = notes.indexOf(note);
    if (_lastDeletedIndex < 0) return;
    notes.removeAt(_lastDeletedIndex);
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
    lastDeleted = null;
    _undoTimer?.cancel();
    notifyListeners();
  }

  /// 에이전트 추천 순위 (1부터). 순위가 없으면 null.
  int? rankOf(Note note) {
    final i = briefing.priorities.indexWhere((p) => p.noteId == note.id);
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

  // ── 다가오는 것, 브리핑 ───────────────────────────

  final List<DDay> ddays = [
    DDay(name: '3주년', date: DateTime(2026, 10, 30)),
    DDay(name: '1100일', date: DateTime(2026, 11, 2)),
    DDay(name: 'PM데이', date: DateTime(2026, 11, 28)),
  ];

  bool isDDay(DateTime day) => ddays.any((d) => dateOnly(d.date) == day);

  final Briefing briefing = const Briefing(
    summary: '오후가 비어 있어. 21시 회의 전에 공지부터 끝내자 · 1100일 D-7',
    priorities: [
      Priority(noteId: 'n1', reason: '21시 회의 전'),
      Priority(noteId: 'n2', reason: '11/17 회의'),
      Priority(noteId: 'n3', reason: '금요일 수업 전'),
    ],
  );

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
    found.addAll(_oneOff.where(hit));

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
