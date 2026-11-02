import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/offline.dart';
import 'package:just_board/data/sample_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('기기 저장분은 저장했다 읽어도 그대로', () async {
    SharedPreferences.setMockInitialValues({});
    final c = OfflineCache(
      account: 'me@x.com',
      notes: [Note(id: 'a', title: 'UMC 공지', body: '내용', tag: 'UMC')],
      ddays: [DDay(name: 'PM데이', date: DateTime(2026, 11, 28))],
      events: [
        CalendarEvent(
          start: DateTime(2026, 11, 3, 15),
          end: DateTime(2026, 11, 3, 16),
          title: '회의',
          location: '학생회관',
        ),
        CalendarEvent(
          start: DateTime(2026, 11, 5),
          end: DateTime(2026, 11, 6),
          title: '축제',
          allDay: true,
        ),
      ],
      pendingNotes: {
        'b': {'id': 'b', 'title': '새 메모', 'deleted_at': null},
      },
    );
    await c.save();

    final r = (await OfflineCache.load())!;
    expect(r.account, 'me@x.com');
    expect(r.notes.single.title, 'UMC 공지');
    expect(r.notes.single.tag, 'UMC');
    expect(r.ddays.single.date, DateTime(2026, 11, 28));
    expect(r.events.map((e) => e.title), ['회의', '축제']);
    expect(r.events.first.start, DateTime(2026, 11, 3, 15));
    expect(r.events.first.location, '학생회관');
    expect(r.events.last.allDay, isTrue);
    expect(r.pendingNotes.keys, ['b']);

    await OfflineCache.clear();
    expect(await OfflineCache.load(), isNull);
  });

  test('깨진 저장분은 무시한다', () async {
    SharedPreferences.setMockInitialValues({'just_board.offline.v1': '{깨짐'});
    expect(await OfflineCache.load(), isNull);
  });

  test('서버 메모 위에 못 보낸 변경을 덮는다', () {
    final server = [
      Note(id: 'a', title: '그대로'),
      Note(id: 'b', title: '옛 제목'),
      Note(id: 'c', title: '지울 것'),
    ];
    final merged = applyPendingNotes(server, {
      'b': {'id': 'b', 'title': '새 제목', 'done': true, 'deleted_at': null},
      'c': {'id': 'c', 'title': '지울 것', 'deleted_at': '2026-11-01T00:00:00Z'},
      'd': {'id': 'd', 'title': '오프라인에서 쓴 메모', 'deleted_at': null},
    });
    expect(merged.map((n) => n.title), ['오프라인에서 쓴 메모', '그대로', '새 제목']);
    expect(merged.last.done, isTrue);
  });

  test('인터넷 끊김만 오프라인으로 본다', () {
    expect(isNetworkError(const SocketException('Failed host lookup')), isTrue);
    expect(
      isNetworkError(Exception('ClientException with SocketException')),
      isTrue,
    );
    expect(isNetworkError(Exception('구글 캘린더 400: bad request')), isFalse);
  });

  test('잠깐 끊긴 건 오프라인으로 안 띄우고, 10초 넘게 이어지면 띄운다', () {
    final data = SampleData.instance..resetConnection();
    final t0 = DateTime(2026, 11, 2, 9);
    const err = SocketException('Connection reset');

    data.reportFailure(err, '저장 실패', now: t0);
    expect(data.offline, isFalse);
    data.reportFailure(err, '저장 실패', now: t0.add(const Duration(seconds: 4)));
    expect(data.offline, isFalse);
    data.reportFailure(err, '저장 실패', now: t0.add(const Duration(seconds: 12)));
    expect(data.offline, isTrue);

    // 한 번 성공하면 처음부터 다시 센다
    data.resetConnection();
    data.reportFailure(err, '저장 실패', now: t0.add(const Duration(seconds: 30)));
    expect(data.offline, isFalse);
    data.resetConnection();
  });
}
