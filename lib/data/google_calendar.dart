import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/platform.dart';
import '../common/links.dart';
import 'models.dart';
import 'remote.dart' show newId;

/// 구글 캘린더 (기본 캘린더 하나). 패키지 없이 REST로 부른다.
///
/// 노트북 로그인: 브라우저를 열고, 이 컴퓨터의 임시 주소(127.0.0.1)로 돌아온 코드를
/// 토큰으로 바꾼다(PKCE). 다시 로그인하지 않도록 갱신 토큰만
/// %APPDATA%\just_board\google_token.json 에 저장한다. 연결 끊기를 누르면 지운다.
/// 폰 로그인은 아래 [_connectPhone].
class GoogleCalendar {
  static const _clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const _clientSecret = String.fromEnvironment('GOOGLE_CLIENT_SECRET');

  /// 일정 읽기 + 쓰기만 (캘린더 설정이나 공유는 못 건드림)
  static const _scope = 'https://www.googleapis.com/auth/calendar.events';
  static const _api =
      'https://www.googleapis.com/calendar/v3/calendars/primary';

  /// 폰(안드로이드)은 구글 로그인 창(google_sign_in)으로 권한만 받는다.
  /// 앱은 패키지 이름 + 서명 SHA-1로 구글에 등록돼 있어서 키가 필요 없다
  static bool get _phone => !isDesktop && Platform.isAndroid;

  static bool get configured =>
      _phone ||
      isDesktop &&
          _clientId.endsWith('.apps.googleusercontent.com') &&
          _clientSecret.isNotEmpty;

  static String? _refreshToken;
  static String? _accessToken;
  static DateTime _accessExpiry = DateTime(2000);

  static bool get connected => _phone ? _phoneLinked : _refreshToken != null;

  /// 폰에서 한 번 연결했는지. 토큰은 구글 로그인 쪽이 들고 있다
  static bool _phoneLinked = false;
  static const _linkedKey = 'google_calendar_linked';

  static File get _tokenFile {
    final base = Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    return File('$base\\just_board\\google_token.json');
  }

  /// 저장된 갱신 토큰 읽기 (네트워크 없음)
  static Future<void> init() async {
    if (!configured) return;
    if (_phone) {
      await GoogleSignIn.instance.initialize();
      final prefs = await SharedPreferences.getInstance();
      _phoneLinked = prefs.getBool(_linkedKey) ?? false;
      return;
    }
    try {
      final f = _tokenFile;
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _refreshToken = j['refresh_token'] as String?;
      }
    } catch (_) {
      _refreshToken = null;
    }
  }

  static Future<void> disconnect() async {
    if (_phone) {
      final token = _accessToken;
      _phoneLinked = false;
      _accessToken = null;
      try {
        if (token != null) {
          await GoogleSignIn.instance.authorizationClient
              .clearAuthorizationToken(accessToken: token);
        }
        await GoogleSignIn.instance.disconnect();
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_linkedKey);
      } catch (_) {}
      return;
    }
    _refreshToken = null;
    _accessToken = null;
    try {
      await _tokenFile.delete();
    } catch (_) {}
  }

  /// 폰: 계정을 고르고 캘린더 권한을 허용하는 구글 창이 뜬다
  static Future<void> _connectPhone() async {
    final authz = await GoogleSignIn.instance.authorizationClient
        .authorizeScopes(const [_scope]);
    _setPhoneAccess(authz.accessToken);
    _phoneLinked = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_linkedKey, true);
  }

  /// 구글은 폰 토큰 수명을 알려 주지 않는다. 보통 1시간이라 조금 일찍 다시 받는다
  static void _setPhoneAccess(String token) {
    _accessToken = token;
    _accessExpiry = DateTime.now().add(const Duration(minutes: 50));
  }

  /// 브라우저로 구글 로그인. 2분 안에 끝내야 한다.
  static Future<void> connect() async {
    if (_phone) return _connectPhone();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = 'http://127.0.0.1:${server.port}';
    final verifier = _randomString(64);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _randomString(24);

    final auth = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': _clientId,
      'redirect_uri': redirect,
      'response_type': 'code',
      'scope': _scope,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent', // 갱신 토큰을 꼭 받기 위해
    });
    await openUrl(auth.toString());

    try {
      final req = await server.first.timeout(const Duration(minutes: 2));
      final q = req.uri.queryParameters;
      final ok = q['state'] == state && q['code'] != null;
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.html
        ..write(
          '<meta charset="utf-8"><body style="font-family:sans-serif;'
          'background:#0B0B0C;color:#F2F2F2;padding:40px">'
          '${ok ? 'just_board 연결 완료. 이 창은 닫아도 돼.' : '연결 실패. 앱에서 다시 시도해줘.'}'
          '</body>',
        );
      await req.response.close();
      if (!ok) throw Exception(q['error'] ?? '로그인이 취소됐어');

      final tokens = await _postToken({
        'grant_type': 'authorization_code',
        'code': q['code']!,
        'code_verifier': verifier,
        'redirect_uri': redirect,
      });
      _refreshToken = tokens['refresh_token'] as String?;
      if (_refreshToken == null) throw Exception('갱신 토큰을 못 받았어');
      _setAccess(tokens);
      await _tokenFile.parent.create(recursive: true);
      await _tokenFile.writeAsString(
        jsonEncode({'refresh_token': _refreshToken}),
      );
    } finally {
      await server.close(force: true);
    }
  }

  // ── 일정 ──────────────────────────────────────────

  static Future<List<CalendarEvent>> fetch(DateTime from, DateTime to) async {
    final events = <CalendarEvent>[];
    String? page;
    do {
      final uri = Uri.parse('$_api/events').replace(
        queryParameters: {
          'timeMin': from.toUtc().toIso8601String(),
          'timeMax': to.toUtc().toIso8601String(),
          'singleEvents': 'true',
          'orderBy': 'startTime',
          'maxResults': '250',
          'pageToken': ?page,
        },
      );
      final j = await _call('GET', uri);
      for (final e in (j['items'] as List? ?? const [])) {
        final ev = eventFromJson(e as Map<String, dynamic>);
        if (ev != null) events.add(ev);
      }
      page = j['nextPageToken'] as String?;
    } while (page != null);
    return events;
  }

  /// 새 일정. id를 앱에서 정해 보내서, 응답을 못 받고 다시 보내도 두 개가 안 생긴다.
  /// 이미 들어가 있으면(409) 마지막 내용으로 고친다.
  static Future<CalendarEvent?> insert(CalendarEvent e) async {
    try {
      final j = await _call(
        'POST',
        Uri.parse('$_api/events'),
        body: {'id': ?e.id, ...eventToJson(e)},
      );
      return eventFromJson(j);
    } on GoogleApiError catch (err) {
      if (err.status == 409 && e.id != null) return update(e);
      rethrow;
    }
  }

  /// 제목 · 시각 · 장소만 바꾼다. 설명, 참석자, 알림은 그대로 둔다.
  static Future<CalendarEvent?> update(CalendarEvent e) async {
    final j = await _call(
      'PATCH',
      Uri.parse('$_api/events/${Uri.encodeComponent(e.id!)}'),
      body: eventPatchJson(e),
    );
    return eventFromJson(j);
  }

  /// 지운다. 이미 없으면(404, 410) 지운 걸로 본다.
  static Future<void> delete(String id) async {
    try {
      await _call(
        'DELETE',
        Uri.parse('$_api/events/${Uri.encodeComponent(id)}'),
      );
    } on GoogleApiError catch (err) {
      if (err.status != 404 && err.status != 410) rethrow;
    }
  }

  // ── 내부 ──────────────────────────────────────────

  static Future<Map<String, dynamic>> _call(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _access();
    final client = HttpClient();
    try {
      final req = await client.openUrl(method, uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 400) {
        if (res.statusCode == 401) await _dropAccess(token);
        throw GoogleApiError(res.statusCode, text);
      }
      return text.isEmpty ? {} : jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  /// 거절된 토큰은 버린다. 폰에서는 구글 로그인 쪽 저장분도 지워야 새로 받는다
  static Future<void> _dropAccess(String token) async {
    _accessToken = null;
    if (_phone) {
      await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
        accessToken: token,
      );
    }
  }

  static Future<String> _access() async {
    if (_accessToken != null && DateTime.now().isBefore(_accessExpiry)) {
      return _accessToken!;
    }
    if (_phone) {
      // 창 없이 다시 받는다. 권한을 해제했으면 null이라 다시 연결해야 한다
      final authz = await GoogleSignIn.instance.authorizationClient
          .authorizationForScopes(const [_scope]);
      if (authz == null) {
        await disconnect();
        throw const _TokenRevoked();
      }
      _setPhoneAccess(authz.accessToken);
      return authz.accessToken;
    }
    final rt = _refreshToken;
    if (rt == null) throw StateError('구글 캘린더 연결 안 됨');
    try {
      _setAccess(
        await _postToken({'grant_type': 'refresh_token', 'refresh_token': rt}),
      );
    } on _TokenRevoked {
      // 테스트 모드 7일 만료나 권한 해제: 다시 연결해야 한다
      await disconnect();
      rethrow;
    }
    return _accessToken!;
  }

  static void _setAccess(Map<String, dynamic> t) {
    _accessToken = t['access_token'] as String;
    final secs = (t['expires_in'] as num?)?.toInt() ?? 3600;
    _accessExpiry = DateTime.now().add(Duration(seconds: secs - 60));
  }

  static Future<Map<String, dynamic>> _postToken(Map<String, String> f) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(
        Uri.https('oauth2.googleapis.com', '/token'),
      );
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      req.write(
        Uri(
          queryParameters: {
            ...f,
            'client_id': _clientId,
            'client_secret': _clientSecret,
          },
        ).query,
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        if (j['error'] == 'invalid_grant') throw const _TokenRevoked();
        throw Exception('구글 로그인 ${res.statusCode}: ${j['error']}');
      }
      return j;
    } finally {
      client.close();
    }
  }

  static String _randomString(int n) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }
}

/// 구글이 거절한 요청 (400, 403, 409 …)
class GoogleApiError implements Exception {
  const GoogleApiError(this.status, this.body);
  final int status;
  final String body;

  @override
  String toString() => switch (status) {
    403 => '구글 캘린더 403: 이 일정은 고칠 권한이 없어 (초대받은 일정일 수 있어)',
    _ => '구글 캘린더 $status: $body',
  };
}

/// 앱에서 만드는 일정 id. 구글은 소문자 a-v와 숫자만 받아서 uuid의 16진수만 쓴다.
String newEventId() => newId().replaceAll('-', '');

class _TokenRevoked implements Exception {
  const _TokenRevoked();
  @override
  String toString() => '구글 연결이 만료됐어. 다시 연결해줘';
}

// ── JSON ↔ 모델 (테스트하기 쉽게 밖으로 뺌) ───────────

/// 취소된 일정이나 시간이 없는 항목은 null
CalendarEvent? eventFromJson(Map<String, dynamic> j) {
  if (j['status'] == 'cancelled') return null;
  final s = j['start'] as Map<String, dynamic>?;
  final e = j['end'] as Map<String, dynamic>?;
  if (s == null || e == null) return null;
  final allDay = s['dateTime'] == null;
  DateTime parse(Map<String, dynamic> m) => allDay
      ? DateTime.parse(m['date'] as String)
      : DateTime.parse(m['dateTime'] as String).toLocal();
  return CalendarEvent(
    id: j['id'] as String?,
    start: parse(s),
    end: parse(e),
    title: (j['summary'] as String?) ?? '(제목 없음)',
    location: j['location'] as String?,
    allDay: allDay,
  );
}

/// 고칠 때 보낼 내용. PATCH는 안 보낸 칸을 그대로 두므로, 종일 ↔ 시각 일정을
/// 바꿀 때 남는 칸과 지운 장소를 null / 빈 값으로 분명히 비운다.
Map<String, dynamic> eventPatchJson(CalendarEvent e) {
  final j = eventToJson(e);
  Map<String, dynamic> time(String key) => {
    'date': null,
    'dateTime': null,
    'timeZone': null,
    ...j[key] as Map<String, dynamic>,
  };
  return {
    ...j,
    'location': e.location ?? '',
    'start': time('start'),
    'end': time('end'),
  };
}

Map<String, dynamic> eventToJson(CalendarEvent e) {
  String date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String dateTime(DateTime d) {
    // 한국 시간으로 보낸다 (노트북 시간대가 달라도 같은 시각)
    final k = d.toUtc().add(const Duration(hours: 9));
    return '${date(k)}T${k.hour.toString().padLeft(2, '0')}:'
        '${k.minute.toString().padLeft(2, '0')}:00+09:00';
  }

  return {
    'summary': e.title,
    if (e.location != null && e.location!.isNotEmpty) 'location': e.location,
    'start': e.allDay
        ? {'date': date(e.start)}
        : {'dateTime': dateTime(e.start), 'timeZone': 'Asia/Seoul'},
    'end': e.allDay
        ? {'date': date(e.end)}
        : {'dateTime': dateTime(e.end), 'timeZone': 'Asia/Seoul'},
  };
}
