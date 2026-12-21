import { assert, assertEquals } from 'jsr:@std/assert@1';
import { MemoryStore, toolCaller, uuid } from './test_helpers.ts';
import { nextOccurrence, todayInSeoul } from './tools.ts';

Deno.test('오늘은 한국 시간 기준', () => {
  // UTC 15일 16시 = 한국 16일 1시
  assertEquals(todayInSeoul(new Date('2026-12-15T16:00:00Z')), '2026-12-16');
  assertEquals(todayInSeoul(new Date('2026-12-15T14:59:00Z')), '2026-12-15');
});

Deno.test('반복 D-day의 다음 날짜', () => {
  const today = '2026-12-15';
  assertEquals(nextOccurrence({ day: '2027-01-02', repeat: 'none' }, today), '2027-01-02');
  assertEquals(nextOccurrence({ day: '2023-10-30', repeat: 'yearly' }, today), '2027-10-30');
  assertEquals(nextOccurrence({ day: '2023-12-15', repeat: 'yearly' }, today), '2026-12-15');
  assertEquals(nextOccurrence({ day: '2026-01-10', repeat: 'monthly' }, today), '2027-01-10');
  assertEquals(nextOccurrence({ day: '2026-01-31', repeat: 'monthly' }, '2027-02-01'), '2027-02-28');
  assertEquals(nextOccurrence({ day: '2024-02-29', repeat: 'yearly' }, '2026-03-01'), '2027-02-28');
});

Deno.test('list_notes: 기본은 안 끝난 것, 고정 먼저, 태그와 검색', async () => {
  const s = new MemoryStore();
  s.note({ title: '시험 공부', tag: '학교' });
  s.note({ title: '공지 쓰기', tag: 'UMC', pinned: true });
  s.note({ title: '끝난 일', done: true });
  s.note({ title: '지운 일', deleted_at: '2026-12-01T00:00:00Z' });
  s.note({ title: '장보기', body: '우유, 계란'.repeat(50) });
  const call = toolCaller(s);

  const open = (await call('list_notes')).data;
  assertEquals(open.total, 3);
  assertEquals(open.notes[0].title, '공지 쓰기');
  assert(open.notes.find((n: { title: string }) => n.title === '장보기').body.endsWith('…'));

  assertEquals((await call('list_notes', { status: 'done' })).data.notes.map((n: { title: string }) => n.title), ['끝난 일']);
  assertEquals((await call('list_notes', { status: 'all' })).data.total, 4);
  assertEquals((await call('list_notes', { tag: '학교' })).data.notes[0].title, '시험 공부');
  assertEquals((await call('list_notes', { query: '계란' })).data.notes[0].title, '장보기');
});

Deno.test('add_note → update_note(done) → delete → restore', async () => {
  const s = new MemoryStore();
  const call = toolCaller(s);

  const added = (await call('add_note', { title: '  과제 내기 ', tag: '학교' })).data;
  assertEquals(added.title, '과제 내기');
  assertEquals(added.tag, '학교');

  const done = (await call('update_note', { id: added.id, done: true })).data;
  assertEquals(done.done, true);
  assertEquals(done.title, '과제 내기');

  assert((await call('update_note', { id: added.id })).isError, '바꿀 게 없으면 에러');
  assert((await call('update_note', { id: added.id, title: '   ' })).isError, '빈 제목은 안 됨');

  const del = (await call('delete_note', { id: added.id })).data;
  assertEquals(del.deleted, true);
  assertEquals(s.notes[0].deleted_at, '2026-12-15T01:00:00.000Z');
  assert((await call('update_note', { id: added.id, title: '새 제목' })).isError, '지운 메모는 못 고침');
  assertEquals((await call('list_notes', { status: 'all' })).data.total, 0);

  const back = (await call('restore_note', { id: added.id })).data;
  assertEquals(back.deleted_at, undefined);
  assertEquals((await call('list_notes', { status: 'all' })).data.total, 1);

  assert((await call('get_note', { id: uuid() })).isError);
});

Deno.test('D-day: 추가, 목록(지난 것 빼기, 기간), 지우기', async () => {
  const s = new MemoryStore();
  const call = toolCaller(s); // 오늘 = 2026-12-15 (한국)

  const exam = (await call('add_reminder', { name: '기말고사', day: '2026-12-18' })).data;
  assertEquals(exam.days_left, 3);
  await call('add_reminder', { name: '지난 일', day: '2026-12-01' });
  await call('add_reminder', { name: '3주년', day: '2023-10-30', repeat: 'yearly' });
  assert((await call('add_reminder', { name: '이상한 날', day: '2026-02-30' })).isError);

  const list = (await call('list_reminders')).data;
  assertEquals(list.today, '2026-12-15');
  assertEquals(list.reminders.map((r: { name: string }) => r.name), ['기말고사', '3주년']);
  assertEquals((await call('list_reminders', { within_days: 7 })).data.reminders.length, 1);
  assertEquals((await call('list_reminders', { include_past: true })).data.reminders.length, 3);

  // 시험이 미뤄졌다: 날짜만 고친다
  const moved = (await call('update_reminder', { id: exam.id, day: '2026-12-22' })).data;
  assertEquals(moved.name, '기말고사');
  assertEquals(moved.days_left, 7);
  assert((await call('update_reminder', { id: exam.id })).isError);
  assert((await call('update_reminder', { id: exam.id, day: '2026-13-01' })).isError);

  assertEquals((await call('delete_reminder', { id: exam.id })).data.deleted, true);
  assert((await call('update_reminder', { id: exam.id, name: '지운 것' })).isError);
  assert((await call('delete_reminder', { id: exam.id })).isError);
});

Deno.test('브리핑: 저장(덮어쓰기)과 보기, 없는 메모 id는 거절', async () => {
  const s = new MemoryStore();
  const n = s.note({ title: '보고서 쓰기' });
  const call = toolCaller(s);

  assertEquals((await call('get_briefing')).data, { day: '2026-12-15', briefing: null });

  assert((await call('save_briefing', { summary: '바쁜 날', priorities: [{ note_id: uuid(), reason: 'x' }] })).isError);

  await call('save_briefing', { summary: '첫 번째' });
  const saved = (await call('save_briefing', {
    summary: '오후에 회의가 몰려 있다',
    priorities: [{ note_id: n.id, reason: '내일 마감' }],
    cautions: ['21시 회의와 과외가 겹침'],
  })).data;
  assertEquals(saved.day, '2026-12-15');
  assertEquals(s.briefings.length, 1);
  assertEquals((await call('get_briefing', { day: '2026-12-15' })).data.summary, '오후에 회의가 몰려 있다');
});
