import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/data/models.dart';
import 'package:just_board/data/offline.dart';
import 'package:just_board/data/app_data.dart';
import 'package:just_board/data/remote.dart';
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
  group('일정 변경 쌓기', () {
    CalendarEvent ev(String id, String title) => CalendarEvent(
      id: id,
      start: DateTime(2026, 11, 3, 15),
      end: DateTime(2026, 11, 3, 16),
      title: title,
    );

    test('넣고 고치면 고친 걸 넣고, 넣고 지우면 안 보낸다', () {
      final q = <String, EventChange>{};
      queueEventChange(q, EventOp.insert, ev('a', '처음'));
      queueEventChange(q, EventOp.update, ev('a', '고침'));
      expect(q['a']!.op, EventOp.insert);
      expect(q['a']!.event.title, '고침');
      queueEventChange(q, EventOp.delete, ev('a', '고침'));
      expect(q, isEmpty);
    });

    test('고치고 지우면 지운다', () {
      final q = <String, EventChange>{};
      queueEventChange(q, EventOp.update, ev('b', '고침'));
      queueEventChange(q, EventOp.delete, ev('b', '고침'));
      expect(q['b']!.op, EventOp.delete);
    });

    test('구글 일정 위에 못 보낸 변경을 덮는다', () {
      final q = <String, EventChange>{};
      queueEventChange(q, EventOp.update, ev('a', '새 제목'));
      queueEventChange(q, EventOp.delete, ev('b', '지울 것'));
      queueEventChange(q, EventOp.insert, ev('c', '오프라인에서 넣음'));
      final out = applyPendingEvents([
        ev('a', '옛 제목'),
        ev('b', '지울 것'),
        ev('d', '그대로'),
      ], q);
      expect(out.map((e) => e.title), ['새 제목', '그대로', '오프라인에서 넣음']);
    });

    test('저장했다 읽어도 그대로, 예전 저장분(일정만)은 넣기로 읽는다', () async {
      SharedPreferences.setMockInitialValues({});
      final q = <String, EventChange>{};
      queueEventChange(q, EventOp.update, ev('a', '고침'));
      await OfflineCache(account: 'me', pendingEvents: q).save();
      final r = (await OfflineCache.load())!;
      expect(r.pendingEvents['a']!.op, EventOp.update);
      expect(r.pendingEvents['a']!.event.title, '고침');

      final old = OfflineCache.fromJson({
        'account': 'me',
        'pendingEvents': [
          {
            'title': '예전',
            'start': '2026-11-03T15:00:00.000',
            'end': '2026-11-03T16:00:00.000',
          },
        ],
      });
      final c = old.pendingEvents.values.single;
      expect(c.op, EventOp.insert);
      expect(c.event.id, isNotNull);
    });
  });

  test('잠깐 끊긴 건 오프라인으로 안 띄우고, 10초 넘게 이어지면 띄운다', () {
    final data = AppData.instance..resetConnection();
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

  test('서버 D-day 위에 못 보낸 변경을 덮고 날짜 순으로', () {
    final server = [
      DDay(id: 'a', name: '시험', date: DateTime(2027, 1, 10)),
      DDay(id: 'b', name: '지울 것', date: DateTime(2027, 1, 5)),
    ];
    final out = applyPendingDdays(server, {
      'a': ddayToRow(DDay(id: 'a', name: '시험(연기)', date: DateTime(2027, 2, 1)))
        ..['deleted_at'] = null,
      'b': {...ddayToRow(server[1]), 'deleted_at': '2026-12-21T00:00:00Z'},
      'c': {
        ...ddayToRow(DDay(id: 'c', name: '새 것', date: DateTime(2027, 1, 1))),
        'deleted_at': null,
      },
    });
    expect(out.map((d) => d.name), ['새 것', '시험(연기)']);
    expect(ddayToRow(out.first)['day'], '2027-01-01');
  });

  test('D-day id와 못 보낸 D-day도 기기에 저장된다', () {
    final c = OfflineCache(
      account: 'me',
      ddays: [
        DDay(
          id: 'x',
          name: '기념일',
          date: DateTime(2027, 3, 1),
          repeat: DDay.yearly,
        ),
      ],
      pendingDdays: {
        'x': {'id': 'x', 'name': '기념일', 'day': '2027-03-01'},
      },
    );
    final back = OfflineCache.fromJson(
      jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>,
    );
    expect(back.ddays.single.id, 'x');
    expect(back.ddays.single.repeat, DDay.yearly);
    expect(back.pendingDdays['x']?['day'], '2027-03-01');
  });
}
