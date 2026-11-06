import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Supabase와 주고받는 곳. 화면 코드는 여기를 직접 부르지 않고 SampleData를 거친다.
///
/// 주소와 키는 빌드할 때 env.local.json에서 들어온다:
///   flutter run --dart-define-from-file=env.local.json
/// 키가 없으면(테스트, 처음 받은 사람) 예시 데이터로만 돈다.
class Remote {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get configured =>
      url.startsWith('https://') && _key.length > 20 && !_key.contains(' ');

  static bool _ready = false;

  static Future<void> init() async {
    if (!configured || _ready) return;
    await Supabase.initialize(url: url, publishableKey: _key);
    _ready = true;
  }

  static SupabaseClient get _db => Supabase.instance.client;

  static bool get signedIn => _ready && _db.auth.currentSession != null;

  static String? get email => _ready ? _db.auth.currentUser?.email : null;

  static Future<void> signIn(String email, String password) =>
      _db.auth.signInWithPassword(email: email.trim(), password: password);

  static Future<void> signOut() => _db.auth.signOut();

  // ── 메모 ──────────────────────────────────────────

  static Future<List<Note>> fetchNotes() async {
    final rows = await _db
        .from('notes')
        .select()
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false);
    return [for (final r in rows) noteFromRow(r)];
  }

  /// 메모 한 개의 마지막 상태를 통째로 보낸다(없으면 넣고 있으면 고침).
  /// 오프라인에서 쌓인 변경을 순서 걱정 없이 다시 보낼 수 있게.
  /// 지우면 deleted_at에 표시만 하고, 되돌리기는 표시를 지운다.
  static Future<void> upsertNote(Map<String, dynamic> row) =>
      _db.from('notes').upsert(row, onConflict: 'id');

  /// 폰 홈 위젯에서 할 일을 체크했을 때 (앱이 꺼져 있어도 뒤에서 돈다).
  ///
  /// Supabase를 따로 띄우면 로그인 토큰을 새로 받으면서 앱 쪽 토큰이 무효가 될 수 있어서,
  /// 기기에 저장된 토큰이 아직 살아 있을 때만 쓰고 새로 받지는 않는다.
  /// 못 보내면 false. 그래도 앱을 열 때 다시 반영된다.
  static Future<bool> markDoneFromWidget(String id) => _fromWidget(
    'PATCH',
    'notes?id=eq.${Uri.encodeQueryComponent(id)}',
    {'done': true},
  );

  /// 폰 홈 위젯에서 메모를 넣었을 때. 위와 같이 저장된 토큰이 살아 있을 때만
  static Future<bool> addNoteFromWidget(String id, String title) =>
      _fromWidget('POST', 'notes', {'id': id, 'title': title});

  static Future<bool> _fromWidget(
    String method,
    String path,
    Map<String, dynamic> body,
  ) async {
    if (!configured) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // 앱이 그새 토큰을 바꿨을 수 있다
    final raw = prefs.getString(
      'sb-${Uri.parse(url).host.split('.').first}-auth-token',
    );
    if (raw == null) return false;
    final session = jsonDecode(raw) as Map<String, dynamic>;
    final token = session['access_token'] as String?;
    final expiresAt = session['expires_at'] as int?;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (token == null || expiresAt == null || expiresAt < now + 60) {
      return false;
    }
    final req = http.Request(method, Uri.parse('$url/rest/v1/$path'))
      ..headers.addAll({
        'apikey': _key,
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Prefer': 'return=minimal',
      })
      ..body = jsonEncode(body);
    final res = await req.send();
    return res.statusCode >= 200 && res.statusCode < 300;
  }

  // ── 다가오는 것 ───────────────────────────────────

  static Future<List<DDay>> fetchReminders() async {
    final rows = await _db
        .from('reminders')
        .select()
        .isFilter('deleted_at', null)
        .order('day');
    return [
      for (final r in rows)
        DDay(
          name: r['name'] as String,
          date: DateTime.parse(r['day'] as String),
        ),
    ];
  }

  // ── 말로 일정 추가 ────────────────────────────────

  /// 서버 함수 parse-event가 제미나이로 문장을 해석한다. 캘린더에 넣지는 않는다.
  static Future<CalendarEvent> parseEvent(String text) async {
    try {
      final res = await _db.functions.invoke(
        'parse-event',
        body: {'text': text},
      );
      return eventFromParsed(
        (res.data as Map<String, dynamic>)['event'] as Map<String, dynamic>,
      );
    } on FunctionException catch (e) {
      final d = e.details;
      throw ParseEventError(
        d is Map && d['error'] is String
            ? d['error'] as String
            : '해석 실패 (${e.status})',
      );
    }
  }
}

// ── 행 ↔ 모델 (테스트하기 쉽게 밖으로 뺌) ─────────────

Note noteFromRow(Map<String, dynamic> r) => Note(
  id: r['id'] as String,
  title: r['title'] as String,
  body: (r['body'] as String?) ?? '',
  tag: (r['tag'] as String?) ?? '개인',
  done: (r['done'] as bool?) ?? false,
  pinned: (r['pinned'] as bool?) ?? false,
);

/// user_id는 서버가 로그인한 계정으로 채운다.
Map<String, dynamic> noteToRow(Note n) => {
  'id': n.id,
  'title': n.title,
  'body': n.body,
  'tag': n.tag,
  'done': n.done,
  'pinned': n.pinned,
};

/// 서버가 돌려준 일정. 시각은 +09:00이 붙어 오고, 종일이면 날짜만 온다.
CalendarEvent eventFromParsed(Map<String, dynamic> m) {
  final allDay = m['allDay'] == true;
  DateTime at(String key) {
    final t = DateTime.parse(m[key] as String);
    return allDay ? t : t.toLocal();
  }

  final location = (m['location'] as String?)?.trim();
  return CalendarEvent(
    title: m['title'] as String,
    start: at('start'),
    end: at('end'),
    allDay: allDay,
    location: location == null || location.isEmpty ? null : location,
  );
}

/// 화면에 그대로 보여 줄 실패 이유
class ParseEventError implements Exception {
  const ParseEventError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 메모 id를 앱에서 미리 만든다(uuid v4). 서버 응답을 안 기다리고 바로 화면에 넣기 위해서.
String newId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
