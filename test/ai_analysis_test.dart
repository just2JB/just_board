import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/ai_analysis.dart';
import 'package:just_board/data/models.dart';

void main() {
  final now = DateTime(2026, 10, 26, 14, 30);

  test('프롬프트에 일정, 메모 id, D-day가 들어간다', () {
    final p = buildPrompt(
      [
        CalendarEvent(
          start: DateTime(2026, 10, 27, 10, 30),
          end: DateTime(2026, 10, 27, 12),
          title: '인간공학과실습',
          location: '융합교육관 504호',
          isClass: true,
        ),
        CalendarEvent(
          start: DateTime(2026, 10, 30),
          end: DateTime(2026, 10, 31),
          title: '축제',
          allDay: true,
        ),
      ],
      [Note(id: 'n1', title: 'UMC 공지 올리기', tag: 'UMC', pinned: true)],
      [
        DDay(name: '3주년', date: DateTime(2026, 10, 30)),
        DDay(name: '지난 것', date: DateTime(2026, 10, 1)),
      ],
      now,
    );
    expect(p, contains('10/26(월) 14:30'));
    expect(p, contains('- 10/27(화) 10:30-12:00 인간공학과실습 [수업] @융합교육관 504호'));
    expect(p, contains('- 10/30(금) 종일 축제'));
    expect(p, contains('- n1 [UMC] UMC 공지 올리기 (고정)'));
    expect(p, contains('3주년: 10/30(금) (D-4)'));
    expect(p, isNot(contains('지난 것')));
  });

  test('Codex 답 읽기: 모르는 메모 id와 빈 줄은 버리고 3개까지', () {
    final a = parseAnalysis(
      jsonEncode({
        'summary': ' 화요일 오후가 비어 있어. ',
        'busy': ['10/28(수) 수업 3개', ' ', '목', '금', '토'],
        'free': ['10/27(화) 15:00-18:00'],
        'order': [
          {'noteId': 'n1', 'reason': '회의 전'},
          {'noteId': '없는거', 'reason': 'x'},
        ],
      }),
      {'n1'},
      now,
    );
    expect(a.summary, '화요일 오후가 비어 있어.');
    expect(a.busy, ['10/28(수) 수업 3개', '목', '금']);
    expect(a.priorities.map((p) => p.noteId), ['n1']);
    expect(a.at, now);

    expect(() => parseAnalysis('{', {}, now), throwsA(isA<AnalysisError>()));
    expect(
      () => parseAnalysis('{"summary": ""}', {}, now),
      throwsA(isA<AnalysisError>()),
    );
  });

  test('저장했다 다시 읽어도 같다', () {
    final a = Analysis(
      summary: '요약',
      busy: const ['b'],
      free: const ['f'],
      priorities: const [Priority(noteId: 'n2', reason: 'r')],
      at: now,
    );
    final back = analysisFromJson(
      jsonDecode(jsonEncode(analysisToJson(a))) as Map<String, dynamic>,
    );
    expect((back.summary, back.at), ('요약', now));
    expect([...back.busy, ...back.free], ['b', 'f']);
    expect(back.priorities.single.noteId, 'n2');
  });

  test('스키마는 구조화 출력 규칙대로 모든 칸이 required', () {
    final props = (analysisSchema['properties'] as Map).keys.toSet();
    expect((analysisSchema['required'] as List).toSet(), props);
    expect(analysisSchema['additionalProperties'], false);
  });
}
