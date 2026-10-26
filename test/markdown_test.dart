import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/markdown.dart';

void main() {
  test('줄 단위 마크다운 읽기', () {
    final blocks = parseMarkdown(
      '# 제목\n'
      '- 하나\n'
      '  - 안쪽\n'
      '1. 번호\n'
      '- [ ] 할 것\n'
      '- [x] 한 것\n'
      '> 인용\n'
      '\n\n'
      '---\n'
      '```\ncode # 아님\n```\n'
      '그냥 글',
    );
    expect(blocks.map((b) => b.runtimeType), [
      MdHeading,
      MdBullet,
      MdBullet,
      MdBullet,
      MdTask,
      MdTask,
      MdQuote,
      MdGap, // 빈 줄 여러 개는 하나로
      MdRule,
      MdCode,
      MdParagraph,
    ]);
    expect((blocks[2] as MdBullet).depth, 1);
    expect((blocks[3] as MdBullet).number, 1);
    expect((blocks[4] as MdTask).done, isFalse);
    expect((blocks[5] as MdTask).line, 5);
    expect((blocks[9] as MdCode).text, 'code # 아님');
  });

  test('체크 박스 누르면 그 줄만 바뀐다', () {
    const body = '- [ ] 안건\n- [x] 회비';
    expect(toggleTaskLine(body, 0), '- [x] 안건\n- [x] 회비');
    expect(toggleTaskLine(body, 1), '- [ ] 안건\n- [ ] 회비');
    expect(toggleTaskLine(body, 9), body);
  });
}
