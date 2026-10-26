import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// 메모 내용 속 http(s) 주소
final urlPattern = RegExp(r'https?://[^\s<>"]+');

/// 끝에 붙은 문장부호는 주소에서 뺀다 ("...com)." 같은 경우)
String trimUrl(String url) => url.replaceFirst(RegExp(r'[).,!?;:]+$'), '');

List<String> findUrls(String text) => {
  for (final m in urlPattern.allMatches(text)) trimUrl(m.group(0)!),
}.toList();

/// 화면에 보여 줄 짧은 주소: 도메인 + 경로 앞부분
String shortUrl(String url, {int max = 40}) {
  final s = url.replaceFirst(RegExp(r'^https?://(www\.)?'), '');
  return s.length <= max ? s : '${s.substring(0, max - 1)}…';
}

/// 기본 브라우저로 연다. 셸을 거치지 않아서 주소 속 &가 명령으로 안 읽힌다.
Future<void> openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) return;
  if (Platform.isWindows) {
    await Process.run('rundll32', ['url.dll,FileProtocolHandler', '$uri']);
  }
}

class LinkMeta {
  const LinkMeta({required this.url, required this.title, required this.host});
  final String url;
  final String title;
  final String host;
}

/// 북마크 카드용 사이트 제목. 주소마다 한 번만 가져와서 기억한다.
/// 3단계에서는 notes 테이블에 같이 저장해서 앱을 다시 켜도 안 가져오게 한다.
class LinkPreviews extends ChangeNotifier {
  LinkPreviews._();
  static final instance = LinkPreviews._();

  final _cache = <String, LinkMeta?>{};
  final _loading = <String>{};

  /// 테스트에서는 네트워크를 쓰지 않는다.
  @visibleForTesting
  static bool enabled = true;

  /// 있으면 바로 주고, 없으면 가져오기 시작하고 null.
  LinkMeta? get(String url) {
    if (_cache.containsKey(url)) return _cache[url];
    if (enabled && _loading.add(url)) _fetch(url);
    return null;
  }

  Future<void> _fetch(String url) async {
    final uri = Uri.parse(url);
    String? title;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'just_board/0.1');
      final res = await req.close().timeout(const Duration(seconds: 5));
      final type = res.headers.contentType?.mimeType ?? '';
      if (res.statusCode == 200 && type.contains('html')) {
        // 제목은 앞부분에 있으니 64KB까지만 읽는다.
        final bytes = <int>[];
        await for (final chunk in res.timeout(const Duration(seconds: 5))) {
          bytes.addAll(chunk);
          if (bytes.length > 64 * 1024) break;
        }
        title = extractTitle(utf8.decode(bytes, allowMalformed: true));
      }
    } catch (_) {
      // 못 가져오면 주소만 보여 준다.
    } finally {
      client.close(force: true);
    }
    _cache[url] = LinkMeta(
      url: url,
      title: title ?? shortUrl(url),
      host: uri.host.replaceFirst('www.', ''),
    );
    _loading.remove(url);
    notifyListeners();
  }
}

/// og:title을 먼저, 없으면 <title>
String? extractTitle(String html) {
  final og =
      RegExp(
        r'''<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)''',
        caseSensitive: false,
      ).firstMatch(html) ??
      RegExp(
        r'''<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:title''',
        caseSensitive: false,
      ).firstMatch(html);
  final raw =
      og?.group(1) ??
      RegExp(
        r'<title[^>]*>([^<]+)</title>',
        caseSensitive: false,
      ).firstMatch(html)?.group(1);
  if (raw == null) return null;
  final t = raw
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return t.isEmpty ? null : t;
}
