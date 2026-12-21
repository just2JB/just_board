import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../app/platform.dart';
import 'ai_analysis.dart';
import 'google_calendar.dart';
import 'models.dart';
import 'offline.dart';
import 'remote.dart';
import 'timetable.dart';

/// 앱 데이터 한 곳. 로그인하면 메모와 다가오는 것은 Supabase에서 오고,
/// 키가 없으면(테스트) 아래 예시 데이터로 돈다. 일정은 구글 캘린더 연결 전까지 시간표만.
class AppData extends ChangeNotifier {
  AppData._();
  static final instance = AppData._();

  // ── 바뀐 부분만 알리기 ────────────────────────────
  // 화면은 [part]로 자기가 보는 부분만 듣는다. 예전에는 무엇이 바뀌든
  // 모든 카드가 다시 그려져서, 메모를 칠 때마다 달력까지 다시 그렸다.
  // 바뀔 때마다 부분별 지문을 비교해서 정말 달라진 부분에만 알린다.

  final Map<DataPart, _PartNotifier> _parts = {
    for (final p in DataPart.values) p: _PartNotifier(),
  };
  final Map<DataPart, int> _prints = {};

  /// [p] 부분이 바뀔 때만 울린다
  Listenable part(DataPart p) => _parts[p]!;

  @override
  void notifyListeners() {
    super.notifyListeners();
    for (final p in DataPart.values) {
      final f = _fingerprint(p);
      if (_prints[p] == f) continue;
      _prints[p] = f;
      _parts[p]!.ping();
    }
  }

  int _fingerprint(DataPart p) => switch (p) {
    DataPart.notes => Object.hash(
      Object.hashAll([
        for (final n in notes)
          // 다시 받으면 내용이 같아도 새 객체로 바뀐다. 화면이 옛 객체를 붙잡고
          // 있지 않게 객체가 바뀐 것도 바뀐 걸로 본다
          Object.hash(
            identityHashCode(n),
            n.id,
            n.title,
            n.body,
            n.tag,
            n.done,
            n.pinned,
          ),
      ]),
      Object.hashAll(_leaving),
      lastDeleted?.id,
      Object.hashAll(analysis.priorities.map((x) => x.noteId)),
    ),
    DataPart.schedule => Object.hash(
      Object.hashAll([
        for (final e in _google)
          Object.hash(e.id, e.start, e.end, e.title, e.location, e.allDay),
      ]),
      selectedDay,
      // "n분 후"가 매분 바뀌니까 분이 바뀌면 다시 그린다
      DateTime.now().millisecondsSinceEpoch ~/ 60000,
      Object.hashAll([
        for (final d in ddays)
          Object.hash(identityHashCode(d), d.name, d.date, d.repeat),
      ]),
      GoogleCalendar.connected,
      usingRemote,
    ),
    DataPart.sync => Object.hash(offline, syncError, pendingCount, refreshing),
    DataPart.account => Object.hash(
      needsLogin,
      usingRemote,
      GoogleCalendar.connected,
      analyzing,
      analysisError,
      analysis.at,
      analysis.summary,
    ),
  };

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
        ..addAll(applyPendingEvents(list, _pendingEvents)); // 못 보낸 변경도 계속 보이게
      _setOnline();
      _saveCache();
    } catch (e) {
      // 끊겼으면 마지막으로 받은 일정을 그대로 보여 준다
      if (isNetworkError(e)) {
        _failed(e, '캘린더 불러오기 실패');
      } else {
        syncError = '캘린더 불러오기 실패: $e';
      }
    }
    notifyListeners();
  }

  /// 구글 캘린더에 넣고, 성공하면 화면에도 넣는다.
  /// 인터넷이 없으면 화면에 먼저 넣고, 다시 연결되면 보낸다.
  Future<void> addEvent(CalendarEvent e) async {
    final ev = e.id == null ? e.withId(newEventId()) : e;
    try {
      final saved = await GoogleCalendar.insert(ev);
      _google.add(saved ?? ev);
      _saveCache();
    } catch (err) {
      if (!isNetworkError(err) || !usingRemote) rethrow;
      _google.add(ev);
      queueEventChange(_pendingEvents, EventOp.insert, ev);
      _failed(err, '일정 저장 실패');
      _saveCache();
    }
    notifyListeners();
  }

  /// 앱에서 고칠 수 있는 일정: 구글 캘린더에 있는 것만 (시간표에서만 온 수업은 안 됨)
  bool canEdit(CalendarEvent e) =>
      canAddEvent && e.id != null && _google.any((g) => g.id == e.id);

  /// 일정을 고친다. 화면에 먼저 바꾸고 구글에 보낸다.
  /// 인터넷이 없으면 들고 있다가 다시 연결되면 보내고, 구글이 거절하면 되돌린다.
  Future<void> updateEvent(CalendarEvent before, CalendarEvent after) =>
      _changeEvent(EventOp.update, before, after.withId(before.id!));

  /// 일정을 지운다. 되돌리는 방법은 같다.
  Future<void> deleteEvent(CalendarEvent e) =>
      _changeEvent(EventOp.delete, e, e);

  Future<void> _changeEvent(
    EventOp op,
    CalendarEvent before,
    CalendarEvent after,
  ) async {
    final id = before.id!;
    final i = _google.indexWhere((g) => g.id == id);
    if (i < 0) return;
    final old = _google[i];
    if (op == EventOp.delete) {
      _google.removeAt(i);
    } else {
      // 시간표와 합쳐 보이던 수업 표시는 구글 쪽 일정에 다시 붙는다
      _google[i] = after;
    }
    notifyListeners();

    // 아직 못 보낸 새 일정이면 목록에서 합치기만 한다 (넣을 때 마지막 모습으로 들어감)
    if (_pendingEvents.containsKey(id)) {
      queueEventChange(_pendingEvents, op, after);
      _saveCache();
      unawaited(_flush());
      return;
    }
    try {
      if (op == EventOp.delete) {
        await GoogleCalendar.delete(id);
      } else {
        final saved = await GoogleCalendar.update(after);
        final j = _google.indexWhere((g) => g.id == id);
        if (saved != null && j >= 0) _google[j] = saved;
      }
      _saveCache();
    } catch (err) {
      if (isNetworkError(err) && usingRemote) {
        queueEventChange(_pendingEvents, op, after);
        _failed(err, '일정 저장 실패');
        _saveCache();
      } else {
        // 거절당하면 원래대로
        final j = _google.indexWhere((g) => g.id == id);
        if (j >= 0) {
          _google[j] = old;
        } else {
          _google.insert(i.clamp(0, _google.length), old);
        }
        notifyListeners();
        rethrow;
      }
    }
    notifyListeners();
  }

  /// 앱에서 일정 넣기: 로그인 + 캘린더 연결이 둘 다 돼 있어야 쓴다
  bool get canAddEvent => usingRemote && GoogleCalendar.connected;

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
    if (++_ticks % 15 == 0 || newDay) reconnect();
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

  /// 오늘 남은 일정이 없을 때 보여 줄 다음 일정: 내일부터 [days]일 안의 첫 시간 일정
  CalendarEvent? firstAfterToday({int days = 7}) {
    final t = today;
    for (var i = 1; i <= days; i++) {
      for (final e in eventsOn(DateTime(t.year, t.month, t.day + i))) {
        if (!e.allDay) return e;
      }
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
  // 바꾸는 건 화면에 먼저 넣고 기기에 저장한 다음 서버에는 뒤에서 보낸다.
  // 인터넷이 끊기면 변경을 쌓아 두고, 다시 연결되면 한꺼번에 보낸다.

  bool get usingRemote => Remote.signedIn;

  /// 키는 있는데 로그인 전이면 true. 대시보드가 로그인 화면을 띄운다.
  bool get needsLogin => Remote.configured && !Remote.signedIn;

  /// 마지막 동기화 실패 이유. 성공하면 지운다.
  String? syncError;

  /// 인터넷이 끊겨서 서버에 못 닿는 중
  bool offline = false;

  /// 아직 서버에 못 보낸 메모 변경 (id → 마지막 상태)
  final Map<String, Map<String, dynamic>> _pendingNotes = {};

  /// 아직 구글에 못 보낸 일정 변경 (일정 id → 마지막 변경)
  final Map<String, EventChange> _pendingEvents = {};

  /// 아직 서버에 못 보낸 D-day 변경 (id → 마지막 상태)
  final Map<String, Map<String, dynamic>> _pendingDdays = {};

  /// 아직 못 보낸 변경 개수 (메모 + 일정 + D-day)
  int get pendingCount =>
      _pendingNotes.length + _pendingEvents.length + _pendingDdays.length;

  /// 상단 구름 아이콘에 띄울 한 줄. 문제가 없으면 null.
  String? get syncStatus {
    if (!usingRemote) return syncError;
    final n = pendingCount;
    final waiting = n > 0 ? ' · 못 보낸 변경 $n개' : '';
    if (offline) return '오프라인$waiting\n다시 연결되면 자동으로 보내. 눌러서 지금 다시 시도';
    if (syncError != null) return '$syncError$waiting\n눌러서 다시 시도';
    // 보내는 중인 건 조용히 둔다. 타자 칠 때마다 아이콘이 깜빡이지 않게
    return null;
  }

  /// 앱으로 돌아올 때(폰에서 다시 열거나 노트북 창을 다시 고를 때) 다시 받는다.
  /// Claude가 MCP로 바꾼 메모 · D-day가 바로 보이게. 1분 안에 받은 적이 있으면 건너뛴다
  AppLifecycleListener? _lifecycle;
  DateTime? _lastLoad;

  /// start()가 끝나기 전에는 돌아와도 다시 받지 않는다. 기기에 둔 못 보낸 변경을
  /// 읽기 전에 받으면 그 변경이 저장분에서 지워질 수 있어서
  bool _started = false;

  @visibleForTesting
  void onResume({DateTime? now}) {
    if (!_started || !usingRemote) return;
    final t = now ?? DateTime.now();
    final last = _lastLoad;
    if (last != null && t.difference(last) < const Duration(minutes: 1)) return;
    _lastLoad = t;
    unawaited(reconnect());
  }

  Future<void> start() async {
    await Remote.init();
    await GoogleCalendar.init();
    if (Remote.configured && isDesktop) {
      analysis = await AiAnalyzer.load() ?? Analysis.empty;
    }
    if (needsLogin) {
      _clearPersonal();
    } else if (usingRemote) {
      // 인터넷이 없어도 마지막으로 본 화면부터 띄운다
      await _restoreCache();
      notifyListeners();
      await _flush();
      await loadRemote();
    }
    await loadCalendar();
    notifyListeners();
    _started = true;
    _lifecycle ??= AppLifecycleListener(onResume: onResume);
  }

  Future<void> signIn(String email, String password) async {
    await Remote.signIn(email, password);
    await _restoreCache();
    await _flush();
    await loadRemote();
  }

  Future<void> signOut() async {
    // 못 보낸 게 있으면 마지막으로 한 번 보내 본다
    await _flush();
    await Remote.signOut();
    _pendingNotes.clear();
    _pendingEvents.clear();
    _pendingDdays.clear();
    offline = false;
    _stopRetry();
    await OfflineCache.clear();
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
      // 받는 동안 바꾼 것이나 아직 못 보낸 것은 서버 내용 위에 덮는다
      final fresh = applyPendingNotes(results[0] as List<Note>, _pendingNotes);
      notes
        ..clear()
        ..addAll(fresh);
      ddays
        ..clear()
        ..addAll(applyPendingDdays(results[1] as List<DDay>, _pendingDdays));
      _lastLoad = DateTime.now();
      syncError = null;
      _setOnline();
      _saveCache();
    } catch (e) {
      _failed(e, '불러오기 실패');
    }
    notifyListeners();
  }

  // ── 기기 저장 ────────────────────────────────────

  String get _account => Remote.email ?? '';

  Future<void> _restoreCache() async {
    final c = await OfflineCache.load();
    if (c == null || c.account != _account) return;
    notes
      ..clear()
      ..addAll(c.notes);
    ddays
      ..clear()
      ..addAll(c.ddays);
    _pendingNotes
      ..clear()
      ..addAll(c.pendingNotes);
    _pendingEvents
      ..clear()
      ..addAll(c.pendingEvents);
    _pendingDdays
      ..clear()
      ..addAll(c.pendingDdays);
    if (GoogleCalendar.connected) {
      _google
        ..clear()
        ..addAll(c.events);
    }
  }

  Future<void>? _saving;
  bool _saveAgain = false;

  /// 기기에 저장. 연달아 불려도 한 번에 하나씩, 마지막 상태로.
  void _saveCache() {
    if (!usingRemote) return;
    if (_saving != null) {
      _saveAgain = true;
      return;
    }
    _saving = _snapshot().save().whenComplete(() {
      _saving = null;
      if (_saveAgain) {
        _saveAgain = false;
        _saveCache();
      }
    });
  }

  OfflineCache _snapshot() => OfflineCache(
    account: _account,
    notes: [...notes],
    ddays: [...ddays],
    events: [..._google],
    pendingNotes: {
      for (final e in _pendingNotes.entries) e.key: {...e.value},
    },
    pendingEvents: {..._pendingEvents},
    pendingDdays: {
      for (final e in _pendingDdays.entries) e.key: {...e.value},
    },
  );

  // ── 서버로 보내기 ─────────────────────────────────

  /// 메모의 지금 상태를 보낼 목록에 올리고 바로 보내 본다.
  void _push(Note note, {bool? deleted}) {
    if (!usingRemote) return;
    final prev = _pendingNotes[note.id];
    final wasDeleted = prev?['deleted_at'];
    _pendingNotes[note.id] = {
      ...noteToRow(note),
      'deleted_at': switch (deleted) {
        true => DateTime.now().toUtc().toIso8601String(),
        false => null,
        null => wasDeleted,
      },
    };
    _saveCache();
    unawaited(_flush());
  }

  Future<void>? _flushing;

  /// 쌓인 변경을 보낸다. 이미 보내는 중이면 그게 끝날 때까지 기다린다.
  Future<void> _flush() {
    if (!usingRemote) return Future.value();
    return _flushing ??= _flushAll().whenComplete(() => _flushing = null);
  }

  Future<void> _flushAll() async {
    var sent = false;
    try {
      // 보내는 동안 새로 바뀐 게 생기면 그것까지 보낸다
      while (_pendingNotes.isNotEmpty) {
        final MapEntry(key: id, value: row) = _pendingNotes.entries.first;
        await Remote.upsertNote(row);
        // 보내는 사이 또 바뀌었으면 남겨 두고 다음 바퀴에 보낸다
        if (identical(_pendingNotes[id], row)) _pendingNotes.remove(id);
        sent = true;
      }
      while (_pendingDdays.isNotEmpty) {
        final MapEntry(key: id, value: row) = _pendingDdays.entries.first;
        await Remote.upsertReminder(row);
        if (identical(_pendingDdays[id], row)) _pendingDdays.remove(id);
        sent = true;
      }
      while (_pendingEvents.isNotEmpty && GoogleCalendar.connected) {
        final MapEntry(key: id, value: change) = _pendingEvents.entries.first;
        final e = change.event;
        CalendarEvent? saved;
        try {
          saved = switch (change.op) {
            EventOp.insert => await GoogleCalendar.insert(e),
            EventOp.update => await GoogleCalendar.update(e),
            EventOp.delete => await GoogleCalendar.delete(id).then((_) => null),
          };
        } on GoogleApiError {
          // 구글이 거절한 변경(권한 없음, 그새 지워진 일정 등)은 계속 붙잡지 않는다.
          // 다음에 불러올 때 구글 내용으로 돌아간다.
          if (identical(_pendingEvents[id], change)) _pendingEvents.remove(id);
          rethrow;
        }
        // 보내는 사이 또 바뀌었으면 남겨 두고 다음 바퀴에 보낸다
        if (identical(_pendingEvents[id], change)) {
          _pendingEvents.remove(id);
          final i = _google.indexWhere((g) => g.id == id);
          if (i >= 0 && saved != null) _google[i] = saved;
        }
        sent = true;
      }
      if (syncError != null || offline || _failingSince != null) {
        syncError = null;
        _setOnline();
        notifyListeners();
      }
    } catch (e) {
      _failed(e, '저장 실패');
      notifyListeners();
    }
    if (sent) {
      _saveCache();
      notifyListeners();
    }
  }

  // ── 다시 연결 ─────────────────────────────────────

  Timer? _retry;
  int _retryStep = 0;

  /// 실패하면 2초 → 4초 → 8초 → 15초 → 30초 → 1분 간격으로 다시 시도한다
  static const _retryDelays = [2, 4, 8, 15, 30, 60];

  /// 이만큼 계속 실패해야 오프라인으로 띄운다.
  /// 한 번 끊긴 요청이나 잠깐 느린 건 다시 보내서 조용히 넘긴다.
  static const offlineAfter = Duration(seconds: 10);

  /// 연달아 실패하기 시작한 때. 한 번이라도 성공하면 지운다.
  DateTime? _failingSince;

  void _failed(Object e, String what) => reportFailure(e, what);

  @visibleForTesting
  void reportFailure(Object e, String what, {DateTime? now}) {
    if (isNetworkError(e)) {
      final t = now ?? DateTime.now();
      _failingSince ??= t;
      if (t.difference(_failingSince!) >= offlineAfter) offline = true;
      syncError = null;
      _scheduleRetry();
    } else {
      syncError = '$what: $e';
    }
  }

  void _setOnline() {
    offline = false;
    _failingSince = null;
    _retryStep = 0;
    _stopRetry();
  }

  /// 테스트용: 연결 상태를 처음으로
  @visibleForTesting
  void resetConnection() {
    _setOnline();
    syncError = null;
  }

  void _stopRetry() {
    _retry?.cancel();
    _retry = null;
  }

  void _scheduleRetry() {
    if (_retry != null) return;
    final secs = _retryDelays[_retryStep.clamp(0, _retryDelays.length - 1)];
    _retryStep++;
    _retry = Timer(Duration(seconds: secs), () {
      _retry = null;
      reconnect();
    });
  }

  bool _reconnecting = false;

  /// 쌓인 변경을 보내고 최신 내용을 다시 받는다. 구름 아이콘을 눌러도 부른다.
  /// 새로고침 버튼 · 당겨서 새로고침: 못 보낸 걸 보내고 메모 · 일정을 다시 받는다
  bool refreshing = false;

  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    try {
      await reconnect();
    } finally {
      refreshing = false;
      notifyListeners();
    }
  }

  Future<void> reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    _stopRetry();
    try {
      await _flush();
      await loadRemote();
      await loadCalendar();
    } finally {
      _reconnecting = false;
    }
  }

  /// 방금 체크해서 체크 모션을 보여 주는 중인 할 일. 잠깐 할 일 목록에 남았다가 빠진다
  final Set<String> _leaving = {};
  bool isLeaving(Note note) => _leaving.contains(note.id);

  /// 체크 모션 길이: 체크 표시(0.2초) → 잠깐 보여 줌 → 줄이 접힘
  static const checkLinger = Duration(milliseconds: 700);

  /// 화면이 들고 있던 메모가 다시 받기 전 옛 객체여도 지금 목록의 것으로 바꾼다
  Note? _current(Note note) => notes.contains(note) ? note : noteById(note.id);

  /// 화면을 먼저 바꾸고(낙관적 업데이트) 서버에는 뒤에서 보낸다. 실패하면 쌓아 뒀다 다시 보낸다
  void toggle(Note stale) {
    final note = _current(stale);
    if (note == null) return;
    note.done = !note.done;
    if (note.done) {
      _leaving.add(note.id);
      Timer(checkLinger, () {
        if (_leaving.remove(note.id)) notifyListeners();
      });
    } else {
      _leaving.remove(note.id);
    }
    _push(note);
    notifyListeners();
  }

  /// 새 메모를 맨 위에 넣고 돌려준다. 빈 제목이면 null.
  /// [id]는 폰 위젯에서 미리 정해 넣은 메모일 때만.
  Note? addNote(String title, {String? id, String? tag}) {
    final t = title.trim();
    if (t.isEmpty) return null;
    final n = Note(
      id: id ?? (usingRemote ? newId() : 'n${_nextId++}'),
      title: t,
      tag: tag ?? Note.defaultTag,
    );
    notes.insert(0, n);
    _push(n);
    notifyListeners();
    return n;
  }

  /// 제목이나 내용을 고친다. 빈 제목은 받지 않는다.
  void updateNote(Note stale, {String? title, String? body}) {
    final note = _current(stale);
    if (note == null) return;
    final t = title?.trim();
    if (t != null && t.isNotEmpty) note.title = t;
    if (body != null) note.body = body.trimRight();
    _push(note);
    notifyListeners();
  }

  void setTag(Note stale, String tag) {
    final note = _current(stale);
    if (note == null || note.tag == tag) return;
    note.tag = tag;
    _push(note);
    notifyListeners();
  }

  void togglePin(Note stale) {
    final note = _current(stale);
    if (note == null) return;
    note.pinned = !note.pinned;
    _push(note);
    notifyListeners();
  }

  /// 마지막으로 지운 메모. 몇 초 동안 되돌릴 수 있다.
  Note? lastDeleted;
  int _lastDeletedIndex = 0;
  Timer? _undoTimer;

  void deleteNote(Note stale) {
    final note = _current(stale);
    if (note == null) return;
    _lastDeletedIndex = notes.indexOf(note);
    if (_lastDeletedIndex < 0) return;
    notes.removeAt(_lastDeletedIndex);
    lastDeleted = note;
    _push(note, deleted: true);
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 6), () {
      lastDeleted = null;
      _saveCache();
      notifyListeners();
    });
    notifyListeners();
  }

  void undoDelete() {
    final n = lastDeleted;
    if (n == null) return;
    notes.insert(_lastDeletedIndex.clamp(0, notes.length), n);
    lastDeleted = null;
    _push(n, deleted: false);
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
      if (n.done && !isLeaving(n)) return 1000;
      final r = rankOf(n);
      if (r != null) return r;
      return n.pinned ? 100 : 200;
    }

    return [...notes]..sort((a, b) => score(a).compareTo(score(b)));
  }

  /// 안 끝난 할 일. 방금 체크한 건 접히는 모션이 끝날 때까지 제자리에 남는다
  List<Note> get openNotes =>
      sortedNotes.where((n) => !n.done || isLeaving(n)).toList();
  List<Note> get doneNotes =>
      sortedNotes.where((n) => n.done && !isLeaving(n)).toList();

  // ── 다가오는 것, AI 분석 ──────────────────────────

  final List<DDay> ddays = [
    DDay(name: '3주년', date: DateTime(2026, 10, 30)),
    DDay(name: '1100일', date: DateTime(2026, 11, 2)),
    DDay(name: 'PM데이', date: DateTime(2026, 11, 28)),
  ];

  /// D-day 넣기 · 고치기 · 지우기. 메모처럼 화면을 먼저 바꾸고 뒤에서 보낸다.
  /// 빈 이름이면 null.
  DDay? addDDay(String name, DateTime date, {String repeat = DDay.once}) {
    final t = name.trim();
    if (t.isEmpty) return null;
    final d = DDay(
      id: usingRemote ? newId() : 'd${_nextId++}',
      name: t,
      date: dateOnly(date),
      repeat: repeat,
    );
    ddays
      ..add(d)
      ..sort((a, b) => a.date.compareTo(b.date));
    _pushDDay(d);
    notifyListeners();
    return d;
  }

  /// 다시 받은 뒤라 객체가 바뀌었어도 id로 찾는다
  int _ddayIndex(DDay d) {
    final i = ddays.indexOf(d);
    if (i >= 0 || d.id == null) return i;
    return ddays.indexWhere((x) => x.id == d.id);
  }

  void updateDDay(DDay stale, {String? name, DateTime? date, String? repeat}) {
    final i = _ddayIndex(stale);
    if (i < 0) return;
    final before = ddays[i];
    final t = name?.trim();
    final after = before.copyWith(
      name: t == null || t.isEmpty ? null : t,
      date: date == null ? null : dateOnly(date),
      repeat: repeat,
    );
    ddays
      ..[i] = after
      ..sort((a, b) => a.date.compareTo(b.date));
    _pushDDay(after);
    notifyListeners();
  }

  void deleteDDay(DDay stale) {
    final i = _ddayIndex(stale);
    if (i < 0) return;
    final d = ddays.removeAt(i);
    _pushDDay(d, deleted: true);
    notifyListeners();
  }

  void _pushDDay(DDay d, {bool deleted = false}) {
    if (!usingRemote || d.id == null) return;
    _pendingDdays[d.id!] = {
      ...ddayToRow(d),
      'deleted_at': deleted ? DateTime.now().toUtc().toIso8601String() : null,
    };
    _saveCache();
    unawaited(_flush());
  }

  bool isDDay(DateTime day) => ddays.any((d) => d.occursOn(day));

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
          id: g.id,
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

/// 화면이 따로 들을 수 있는 데이터 부분
enum DataPart {
  /// 메모 · 할 일 (추천 순위 포함)
  notes,

  /// 일정, 고른 날, D-day, 시계
  schedule,

  /// 오프라인 · 못 보낸 변경 · 새로고침 중
  sync,

  /// 로그인, 캘린더 연결, AI 분석
  account,
}

class _PartNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}
