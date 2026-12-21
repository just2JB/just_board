// 테스트용: 메모리에 두는 Store와 MCP 요청 보내기
import { createMcpHandler } from '@modelcontextprotocol/server';
import type {
  BriefingRow,
  NewBriefing,
  NewNote,
  NewReminder,
  NotePatch,
  NoteRow,
  ReminderPatch,
  ReminderRow,
  Store,
} from './store.ts';
import { buildServer } from './tools.ts';

let seq = 0;
export const uuid = () =>
  `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;

export class MemoryStore implements Store {
  notes: NoteRow[] = [];
  reminders: ReminderRow[] = [];
  briefings: BriefingRow[] = [];

  note(p: Partial<NoteRow> & { title: string }): NoteRow {
    const n: NoteRow = {
      id: uuid(),
      body: '',
      tag: '개인',
      done: false,
      pinned: false,
      created_at: new Date(Date.UTC(2026, 11, 1, 0, 0, seq)).toISOString(),
      updated_at: '2026-12-01T00:00:00.000Z',
      deleted_at: null,
      ...p,
    };
    this.notes.push(n);
    return n;
  }

  listNotes() {
    return Promise.resolve(this.notes.filter((n) => !n.deleted_at));
  }
  getNote(id: string) {
    return Promise.resolve(this.notes.find((n) => n.id === id) ?? null);
  }
  addNote(n: NewNote) {
    return Promise.resolve(this.note(n));
  }
  updateNote(id: string, patch: NotePatch) {
    const n = this.notes.find((x) => x.id === id);
    if (n) Object.assign(n, patch);
    return Promise.resolve(n ?? null);
  }
  listReminders() {
    return Promise.resolve(this.reminders.filter((r) => !r.deleted_at));
  }
  addReminder(r: NewReminder) {
    const row: ReminderRow = {
      id: uuid(),
      created_at: '',
      updated_at: '',
      deleted_at: null,
      ...r,
    };
    this.reminders.push(row);
    return Promise.resolve(row);
  }
  updateReminder(id: string, patch: ReminderPatch) {
    const r = this.reminders.find((x) => x.id === id && !x.deleted_at);
    if (r) Object.assign(r, patch);
    return Promise.resolve(r ?? null);
  }
  deleteReminder(id: string) {
    const r = this.reminders.find((x) => x.id === id && !x.deleted_at);
    if (r) r.deleted_at = 'now';
    return Promise.resolve(!!r);
  }
  getBriefing(day: string) {
    return Promise.resolve(this.briefings.find((b) => b.day === day) ?? null);
  }
  saveBriefing(b: NewBriefing) {
    this.briefings = this.briefings.filter((x) => x.day !== b.day);
    const row: BriefingRow = { id: uuid(), read_at: null, created_at: '', ...b };
    this.briefings.push(row);
    return Promise.resolve(row);
  }
}

/** JSON-RPC 한 번 보내고 결과(result 또는 error)를 돌려준다 */
export async function rpc(
  fetcher: (req: Request) => Promise<Response>,
  method: string,
  params: unknown = {},
  headers: Record<string, string> = {},
) {
  const res = await fetcher(
    new Request('http://localhost/mcp', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        accept: 'application/json, text/event-stream',
        'mcp-protocol-version': '2025-06-18',
        ...headers,
      },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
    }),
  );
  const text = await res.text();
  // 응답이 SSE로 올 수도 있다
  const payload = text.startsWith('{')
    ? text
    : text.split('\n').filter((l) => l.startsWith('data:')).map((l) => l.slice(5)).join('');
  return { status: res.status, headers: res.headers, body: payload ? JSON.parse(payload) : null };
}

export function toolCaller(store: Store, now = new Date('2026-12-15T01:00:00Z')) {
  const mcp = createMcpHandler(() => buildServer(store, () => now));
  return async (name: string, args: Record<string, unknown> = {}) => {
    const { body } = await rpc((r) => mcp.fetch(r), 'tools/call', { name, arguments: args });
    if (body.error) throw new Error(JSON.stringify(body.error));
    const r = body.result;
    return { isError: !!r.isError, text: r.content[0].text as string, data: safeJson(r.content[0].text) };
  };
}

function safeJson(s: string) {
  try {
    return JSON.parse(s);
  } catch {
    return null;
  }
}
