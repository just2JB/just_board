// Claude(클로드 듀엣 등)가 부르는 just_board 도구들.
// 일정은 구글 캘린더가 원본이라 여기서는 다루지 않는다(Claude가 캘린더에 직접 연결된다).

import { McpServer } from '@modelcontextprotocol/server';
import { z } from 'zod';
import type { NoteRow, ReminderRow, Store } from './store.ts';

export const SERVER_INFO = { name: 'just_board', version: '0.1.0' };

const INSTRUCTIONS = `just_board는 제비의 개인 대시보드 앱(윈도우 + 안드로이드)이다.
- 메모 = 할 일. 제목이 할 일이고 내용(body)은 마크다운이다. 태그는 보통 학교, 만취, UMC, 개인 중 하나.
- 다가오는 것(reminders)은 기념일 · 시험 · 해지일 같은 D-day다.
- 아침 브리핑(briefings)은 하루에 하나, 요약과 처리 순서를 담는다.
- 일정은 구글 캘린더가 원본이라 이 서버에는 없다.
- 날짜는 모두 한국 시간(Asia/Seoul) 기준이다.
- 앱은 새로고침하거나, 다시 켜거나, 앱으로 돌아올 때 바뀐 내용을 받는다.`;

// ── 날짜 (한국 시간) ─────────────────────────────

/** 한국 시간 기준 오늘 (YYYY-MM-DD) */
export function todayInSeoul(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Seoul',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

function parseDay(day: string): Date {
  return new Date(`${day}T00:00:00Z`);
}

function formatDay(d: Date): string {
  return d.toISOString().slice(0, 10);
}

function daysBetween(from: string, to: string): number {
  return Math.round((parseDay(to).getTime() - parseDay(from).getTime()) / 86_400_000);
}

/** 해당 달에 없는 날(31일, 2월 29일)은 그 달 마지막 날로 */
function clampedDate(year: number, month0: number, day: number): Date {
  const last = new Date(Date.UTC(year, month0 + 1, 0)).getUTCDate();
  return new Date(Date.UTC(year, month0, Math.min(day, last)));
}

/** 반복되는 D-day의 오늘 이후 첫 날 (반복 없으면 원래 날짜) */
export function nextOccurrence(r: Pick<ReminderRow, 'day' | 'repeat'>, today: string): string {
  if (r.repeat === 'none') return r.day;
  const base = parseDay(r.day);
  const t = parseDay(today);
  if (base >= t) return r.day;
  const d = base.getUTCDate();
  if (r.repeat === 'yearly') {
    let next = clampedDate(t.getUTCFullYear(), base.getUTCMonth(), d);
    if (next < t) next = clampedDate(t.getUTCFullYear() + 1, base.getUTCMonth(), d);
    return formatDay(next);
  }
  let next = clampedDate(t.getUTCFullYear(), t.getUTCMonth(), d);
  if (next < t) next = clampedDate(t.getUTCFullYear(), t.getUTCMonth() + 1, d);
  return formatDay(next);
}

// ── 응답 모양 ────────────────────────────────────

function json(value: unknown) {
  return { content: [{ type: 'text' as const, text: JSON.stringify(value, null, 2) }] };
}

function fail(message: string) {
  return { content: [{ type: 'text' as const, text: message }], isError: true };
}

function noteOut(n: NoteRow, full = true) {
  const body = full || n.body.length <= 200 ? n.body : `${n.body.slice(0, 200)}…`;
  return {
    id: n.id,
    title: n.title,
    body,
    tag: n.tag,
    done: n.done,
    pinned: n.pinned,
    created_at: n.created_at,
    updated_at: n.updated_at,
    ...(n.deleted_at ? { deleted_at: n.deleted_at } : {}),
  };
}

function reminderOut(r: ReminderRow, today: string) {
  const next = nextOccurrence(r, today);
  return {
    id: r.id,
    name: r.name,
    day: r.day,
    repeat: r.repeat,
    notify_days_before: r.notify_days_before,
    next_day: next,
    days_left: daysBetween(today, next),
  };
}

// ── 입력 모양 ────────────────────────────────────

const id = z.string().uuid().describe('메모 id (uuid)');
const day = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, 'YYYY-MM-DD 형식')
  .refine((s) => !Number.isNaN(parseDay(s).getTime()) && formatDay(parseDay(s)) === s, '없는 날짜')
  .describe('YYYY-MM-DD (한국 날짜)');
const title = z.string().trim().min(1, '빈 제목은 안 된다').max(300);
const tag = z.string().trim().min(1).max(20);

export function buildServer(store: Store, now: () => Date = () => new Date()): McpServer {
  const server = new McpServer(SERVER_INFO, { instructions: INSTRUCTIONS });

  // ── 메모 · 할 일 ─────────────────────────────

  server.registerTool(
    'list_notes',
    {
      title: '메모 · 할 일 목록',
      description:
        '메모(= 할 일)를 가져온다. 기본은 안 끝난 것만. 고정한 것이 먼저, 그다음 최근에 만든 순. ' +
        '목록에서는 내용이 200자에서 잘리니 전체가 필요하면 get_note를 쓴다.',
      inputSchema: z.object({
        status: z.enum(['open', 'done', 'all']).default('open').describe('open: 안 끝난 것, done: 끝난 것, all: 전부'),
        tag: tag.optional().describe('이 태그만 (예: 학교, 만취, UMC, 개인)'),
        query: z.string().trim().min(1).max(100).optional().describe('제목이나 내용에 들어간 글자'),
        limit: z.number().int().min(1).max(200).default(50),
      }),
      annotations: { readOnlyHint: true },
    },
    async ({ status, tag, query, limit }) => {
      const q = query?.toLowerCase();
      const notes = (await store.listNotes())
        .filter((n) => status === 'all' || (status === 'done') === n.done)
        .filter((n) => !tag || n.tag === tag)
        .filter((n) => !q || n.title.toLowerCase().includes(q) || n.body.toLowerCase().includes(q))
        .sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.created_at.localeCompare(a.created_at));
      return json({
        total: notes.length,
        notes: notes.slice(0, limit).map((n) => noteOut(n, false)),
      });
    },
  );

  server.registerTool(
    'get_note',
    {
      title: '메모 하나 보기',
      description: '메모 하나를 내용 전체와 함께 가져온다.',
      inputSchema: z.object({ id }),
      annotations: { readOnlyHint: true },
    },
    async ({ id }) => {
      const n = await store.getNote(id);
      return n ? json(noteOut(n)) : fail('그 id의 메모가 없다.');
    },
  );

  server.registerTool(
    'add_note',
    {
      title: '메모 · 할 일 추가',
      description: '새 메모(할 일)를 만든다. 제목이 곧 할 일이다.',
      inputSchema: z.object({
        title: title.describe('할 일 / 메모 제목'),
        body: z.string().max(20_000).default('').describe('마크다운 내용 (없어도 됨)'),
        tag: tag.default('개인').describe('학교, 만취, UMC, 개인 중 하나가 보통'),
        pinned: z.boolean().default(false).describe('맨 위에 고정'),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false },
    },
    async ({ title, body, tag, pinned }) => {
      const n = await store.addNote({ title, body: body.trimEnd(), tag, pinned });
      return json(noteOut(n));
    },
  );

  server.registerTool(
    'update_note',
    {
      title: '메모 · 할 일 고치기',
      description:
        '메모의 제목, 내용, 태그, 고정, 완료 여부를 고친다. 넘긴 것만 바뀐다. ' +
        '할 일을 끝냈으면 done: true. 지운 메모는 restore_note로 먼저 되살려야 한다.',
      inputSchema: z.object({
        id,
        title: title.optional(),
        body: z.string().max(20_000).optional().describe('내용 전체를 이걸로 바꾼다'),
        tag: tag.optional(),
        pinned: z.boolean().optional(),
        done: z.boolean().optional(),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    async ({ id, ...rest }) => {
      const patch = Object.fromEntries(
        Object.entries(rest).filter(([, v]) => v !== undefined),
      ) as Record<string, unknown>;
      if (typeof patch.body === 'string') patch.body = patch.body.trimEnd();
      if (Object.keys(patch).length === 0) return fail('바꿀 것을 하나 이상 넘겨야 한다.');
      const current = await store.getNote(id);
      if (!current) return fail('그 id의 메모가 없다.');
      if (current.deleted_at) return fail('지운 메모다. 고치려면 restore_note로 먼저 되살린다.');
      const n = await store.updateNote(id, patch);
      return n ? json(noteOut(n)) : fail('그 id의 메모가 없다.');
    },
  );

  server.registerTool(
    'delete_note',
    {
      title: '메모 지우기',
      description:
        '메모를 지운다. 앱과 같이 지운 표시(deleted_at)만 하므로 restore_note로 되살릴 수 있다.',
      inputSchema: z.object({ id }),
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: true },
    },
    async ({ id }) => {
      const current = await store.getNote(id);
      if (!current) return fail('그 id의 메모가 없다.');
      if (current.deleted_at) return json({ id, deleted: true, already: true });
      await store.updateNote(id, { deleted_at: now().toISOString() });
      return json({ id, title: current.title, deleted: true });
    },
  );

  server.registerTool(
    'restore_note',
    {
      title: '지운 메모 되살리기',
      description: 'delete_note로 지운 메모를 되살린다.',
      inputSchema: z.object({ id }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    async ({ id }) => {
      const current = await store.getNote(id);
      if (!current) return fail('그 id의 메모가 없다.');
      const n = current.deleted_at ? await store.updateNote(id, { deleted_at: null }) : current;
      return n ? json(noteOut(n)) : fail('그 id의 메모가 없다.');
    },
  );

  // ── 다가오는 것 (D-day) ──────────────────────

  server.registerTool(
    'list_reminders',
    {
      title: '다가오는 것 (D-day) 목록',
      description:
        '기념일 · 시험 · 해지일 같은 D-day를 가져온다. 반복되는 것은 오늘 이후 첫 날(next_day)과 ' +
        '남은 날(days_left)을 같이 준다. 기본은 지나간 것 빼고 가까운 순.',
      inputSchema: z.object({
        within_days: z.number().int().min(0).max(3660).optional().describe('앞으로 며칠 안의 것만'),
        include_past: z.boolean().default(false).describe('이미 지난 (반복 없는) 것도 포함'),
      }),
      annotations: { readOnlyHint: true },
    },
    async ({ within_days, include_past }) => {
      const today = todayInSeoul(now());
      const items = (await store.listReminders())
        .map((r) => reminderOut(r, today))
        .filter((r) => include_past || r.days_left >= 0)
        .filter((r) => within_days === undefined || r.days_left <= within_days)
        .sort((a, b) => a.days_left - b.days_left);
      return json({ today, reminders: items });
    },
  );

  server.registerTool(
    'add_reminder',
    {
      title: '다가오는 것 (D-day) 추가',
      description: '기념일 · 시험 · 해지일 같은 D-day를 추가한다.',
      inputSchema: z.object({
        name: z.string().trim().min(1).max(100),
        day,
        repeat: z.enum(['none', 'yearly', 'monthly']).default('none'),
        notify_days_before: z.number().int().min(0).max(60).default(3).describe('며칠 전부터 알릴지'),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false },
    },
    async (args) => {
      const r = await store.addReminder(args);
      return json(reminderOut(r, todayInSeoul(now())));
    },
  );

  server.registerTool(
    'update_reminder',
    {
      title: '다가오는 것 (D-day) 고치기',
      description:
        'D-day의 이름 · 날짜 · 반복 · 미리 알림 날을 고친다. 준 것만 바뀐다. 시험이 미뤄졌을 때 같은 경우.',
      inputSchema: z.object({
        id: z.string().uuid(),
        name: z.string().trim().min(1).max(100).optional(),
        day: day.optional(),
        repeat: z.enum(['none', 'yearly', 'monthly']).optional(),
        notify_days_before: z.number().int().min(0).max(60).optional(),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    async ({ id, ...patch }) => {
      const fields = Object.fromEntries(
        Object.entries(patch).filter(([, v]) => v !== undefined),
      );
      if (Object.keys(fields).length === 0) return fail('바꿀 것을 하나 이상 줘야 한다.');
      const r = await store.updateReminder(id, fields);
      return r
        ? json(reminderOut(r, todayInSeoul(now())))
        : fail('그 id의 D-day가 없거나 지운 것이다.');
    },
  );

  server.registerTool(
    'delete_reminder',
    {
      title: '다가오는 것 (D-day) 지우기',
      description: 'D-day를 지운다 (지운 표시만 한다).',
      inputSchema: z.object({ id: z.string().uuid() }),
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: true },
    },
    async ({ id }) => {
      const ok = await store.deleteReminder(id);
      return ok ? json({ id, deleted: true }) : fail('그 id의 D-day가 없거나 이미 지웠다.');
    },
  );

  // ── 아침 브리핑 ──────────────────────────────

  server.registerTool(
    'get_briefing',
    {
      title: '아침 브리핑 보기',
      description: '그날의 브리핑(요약, 처리 순서, 주의할 것)을 가져온다. 날짜를 안 주면 오늘.',
      inputSchema: z.object({ day: day.optional() }),
      annotations: { readOnlyHint: true },
    },
    async ({ day }) => {
      const d = day ?? todayInSeoul(now());
      const b = await store.getBriefing(d);
      return b ? json(b) : json({ day: d, briefing: null });
    },
  );

  server.registerTool(
    'save_briefing',
    {
      title: '아침 브리핑 저장',
      description:
        '그날의 브리핑을 저장한다. 같은 날 것이 있으면 덮어쓴다. ' +
        'priorities는 처리할 순서대로 메모 id와 이유를 넣는다 (메모 id는 list_notes에서).',
      inputSchema: z.object({
        day: day.optional().describe('YYYY-MM-DD, 안 주면 오늘 (한국 시간)'),
        summary: z.string().trim().min(1).max(2000),
        priorities: z
          .array(z.object({ note_id: z.string().uuid(), reason: z.string().trim().min(1).max(200) }))
          .max(20)
          .default([]),
        cautions: z.array(z.string().trim().min(1).max(200)).max(20).default([]),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    async ({ day, summary, priorities, cautions }) => {
      const notes = new Set((await store.listNotes()).map((n) => n.id));
      const unknown = priorities.filter((p) => !notes.has(p.note_id)).map((p) => p.note_id);
      if (unknown.length) return fail(`없는 메모 id: ${unknown.join(', ')}`);
      const b = await store.saveBriefing({
        day: day ?? todayInSeoul(now()),
        summary,
        priorities,
        cautions,
      });
      return json(b);
    },
  );

  return server;
}
