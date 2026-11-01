import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthRetryableFetchException;

import 'models.dart';
import 'remote.dart';

/// 오프라인 저장. 마지막으로 받은 메모 · 다가오는 것 · 구글 일정과
/// 아직 서버에 못 보낸 변경을 기기에 둔다. 인터넷이 없어도 켜면 그대로 보이고,
/// 바꾼 것은 다시 연결되면 순서대로 보낸다.
///
/// 노트북은 %APPDATA%\just_board\shared_preferences.json, 폰은 앱 설정 저장소.
class OfflineCache {
  OfflineCache({
    required this.account,
    this.notes = const [],
    this.ddays = const [],
    this.events = const [],
    Map<String, Map<String, dynamic>>? pendingNotes,
    List<CalendarEvent>? pendingEvents,
  }) : pendingNotes = pendingNotes ?? {},
       pendingEvents = pendingEvents ?? [];

  /// 로그인한 계정. 다른 계정으로 로그인하면 이 저장분은 안 쓴다.
  final String account;
  final List<Note> notes;
  final List<DDay> ddays;
  final List<CalendarEvent> events;

  /// 메모 id → 서버에 보낼 행(마지막 상태만). deleted_at이 있으면 지운 것.
  final Map<String, Map<String, dynamic>> pendingNotes;

  /// 오프라인일 때 넣은 구글 일정
  final List<CalendarEvent> pendingEvents;

  static const _key = 'just_board.offline.v1';

  Map<String, dynamic> toJson() => {
    'account': account,
    'notes': [for (final n in notes) noteToRow(n)],
    'ddays': [
      for (final d in ddays) {'name': d.name, 'day': d.date.toIso8601String()},
    ],
    'events': [for (final e in events) cachedEventToJson(e)],
    'pendingNotes': pendingNotes,
    'pendingEvents': [for (final e in pendingEvents) cachedEventToJson(e)],
  };

  factory OfflineCache.fromJson(Map<String, dynamic> j) => OfflineCache(
    account: j['account'] as String,
    notes: [
      for (final r in (j['notes'] as List? ?? const []))
        noteFromRow(r as Map<String, dynamic>),
    ],
    ddays: [
      for (final d in (j['ddays'] as List? ?? const []))
        DDay(
          name: (d as Map)['name'] as String,
          date: DateTime.parse(d['day'] as String),
        ),
    ],
    events: [
      for (final e in (j['events'] as List? ?? const []))
        cachedEventFromJson(e as Map<String, dynamic>),
    ],
    pendingNotes: {
      for (final MapEntry(:key, :value)
          in ((j['pendingNotes'] as Map?) ?? const {}).entries)
        key as String: Map<String, dynamic>.from(value as Map),
    },
    pendingEvents: [
      for (final e in (j['pendingEvents'] as List? ?? const []))
        cachedEventFromJson(e as Map<String, dynamic>),
    ],
  );

  /// 저장된 게 없거나 깨졌으면 null
  static Future<OfflineCache?> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s == null) return null;
      return OfflineCache.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(toJson()));
    } catch (_) {
      // 저장소가 막혀도 앱은 계속 돈다
    }
  }

  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }
}

/// 서버에서 받은 메모 위에 아직 못 보낸 변경을 덮는다.
/// 지운 메모는 빼고, 고친 메모는 바꾸고, 새 메모는 맨 위에 넣는다.
List<Note> applyPendingNotes(
  List<Note> server,
  Map<String, Map<String, dynamic>> pending,
) {
  final out = [...server];
  final added = <Note>[];
  for (final MapEntry(key: id, value: row) in pending.entries) {
    final i = out.indexWhere((n) => n.id == id);
    if (row['deleted_at'] != null) {
      if (i >= 0) out.removeAt(i);
    } else if (i >= 0) {
      out[i] = noteFromRow(row);
    } else {
      added.add(noteFromRow(row));
    }
  }
  return [...added.reversed, ...out];
}

/// 인터넷이 끊겨서 난 실패인지. 이런 실패는 변경을 들고 있다가 다시 보낸다.
bool isNetworkError(Object e) {
  if (e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is HttpException ||
      e is AuthRetryableFetchException) {
    return true;
  }
  final s = '$e';
  return s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Failed host lookup') ||
      s.contains('Connection refused') ||
      s.contains('Connection reset') ||
      s.contains('Connection closed') ||
      s.contains('Network is unreachable') ||
      s.contains('TimeoutException');
}

Map<String, dynamic> cachedEventToJson(CalendarEvent e) => {
  'title': e.title,
  'start': e.start.toIso8601String(),
  'end': e.end.toIso8601String(),
  'location': ?e.location,
  'isClass': e.isClass,
  'allDay': e.allDay,
};

CalendarEvent cachedEventFromJson(Map<String, dynamic> j) => CalendarEvent(
  title: j['title'] as String,
  start: DateTime.parse(j['start'] as String),
  end: DateTime.parse(j['end'] as String),
  location: j['location'] as String?,
  isClass: j['isClass'] == true,
  allDay: j['allDay'] == true,
);
