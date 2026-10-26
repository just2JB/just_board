import 'dart:math';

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

  static Future<void> insertNote(Note n) =>
      _db.from('notes').insert(noteToRow(n));

  static Future<void> updateNote(Note n) =>
      _db.from('notes').update(noteToRow(n)).eq('id', n.id);

  /// 지우면 표시만 한다. 되돌리기는 표시를 지운다.
  static Future<void> setDeleted(String id, {required bool deleted}) => _db
      .from('notes')
      .update({
        'deleted_at': deleted ? DateTime.now().toUtc().toIso8601String() : null,
      })
      .eq('id', id);

  // ── 브리핑, 다가오는 것 ───────────────────────────

  static Future<Briefing?> fetchBriefing(DateTime day) async {
    final row = await _db
        .from('briefings')
        .select()
        .eq('day', _date(day))
        .maybeSingle();
    return row == null ? null : briefingFromRow(row);
  }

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

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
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

Briefing briefingFromRow(Map<String, dynamic> r) => Briefing(
  summary: r['summary'] as String,
  priorities: [
    for (final p in (r['priorities'] as List? ?? const []))
      if (p is Map && p['note_id'] is String)
        Priority(
          noteId: p['note_id'] as String,
          reason: (p['reason'] as String?) ?? '',
        ),
  ],
);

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
