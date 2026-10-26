import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/links.dart';

void main() {
  test('내용에서 주소 찾기: 끝의 문장부호는 빼고 중복은 한 번만', () {
    const body =
        '공지 초안 https://www.notion.so/umc/demo-day). 참고\n'
        '다시 https://www.notion.so/umc/demo-day 그리고 http://a.com/x?a=1&b=2';
    expect(findUrls(body), [
      'https://www.notion.so/umc/demo-day',
      'http://a.com/x?a=1&b=2',
    ]);
    expect(findUrls('주소 없음'), isEmpty);
  });

  test('짧은 주소', () {
    expect(shortUrl('https://www.notion.so/umc'), 'notion.so/umc');
    expect(shortUrl('https://a.com/${'x' * 60}').length, 40);
  });

  test('사이트 제목: og:title 먼저, 없으면 title', () {
    expect(
      extractTitle(
        '<title>무시</title><meta property="og:title" content="UMC &amp; 데모데이">',
      ),
      'UMC & 데모데이',
    );
    expect(extractTitle('<TITLE>\n  만취  공지 \n</TITLE>'), '만취 공지');
    expect(extractTitle('<html></html>'), isNull);
  });
}
