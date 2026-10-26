import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/models.dart';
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

  test('브리핑 행: 이상한 항목은 건너뛴다', () {
    final b = briefingFromRow({
      'summary': '오후가 비어 있어',
      'priorities': [
        {'note_id': 'a', 'reason': '21시 전'},
        {'reason': 'id 없음'},
        'oops',
      ],
    });
    expect(b.priorities.map((p) => p.noteId), ['a']);
    expect(Briefing.empty.isEmpty, isTrue);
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
