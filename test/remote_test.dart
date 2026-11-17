import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/remote.dart';

void main() {
  test('키 없이 빌드하면 예시 데이터로 돈다', () {
    expect(Remote.configured, isFalse);
    expect(Remote.signedIn, isFalse);
  });

  test('메모 행 ↔ 모델', () {
    final n = noteFromRow({
      'id': 'a',
      'title': 'UMC 공지',
      'body': null,
      'tag': 'UMC',
      'done': true,
      'pinned': false,
      'user_id': 'x',
    });
    expect((n.title, n.body, n.tag, n.done), ('UMC 공지', '', 'UMC', true));
    expect(noteToRow(n).containsKey('user_id'), isFalse, reason: '서버가 채움');
  });

  test('uuid v4 모양', () {
    final id = newId();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    expect(newId(), isNot(id));
  });
}
