// just_board 데이터에 닿는 곳.
// 도구(tools.ts)는 이 Store만 부르고, 실제 Supabase 대신 테스트용 메모리 Store도 끼울 수 있다.
//
// SupabaseStore는 로그인한 사용자의 토큰으로 만든 클라이언트를 받는다.
// 그래서 앱과 똑같이 RLS("본인 것만")가 그대로 적용된다. service_role 키는 쓰지 않는다.

export type NoteRow = {
  id: string;
  title: string;
  body: string;
  tag: string;
  done: boolean;
  pinned: boolean;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
};

export type NotePatch = Partial<
  Pick<NoteRow, 'title' | 'body' | 'tag' | 'done' | 'pinned' | 'deleted_at'>
>;

export type NewNote = Pick<NoteRow, 'title' | 'body' | 'tag' | 'pinned'>;

export type ReminderRow = {
  id: string;
  name: string;
  day: string; // YYYY-MM-DD
  repeat: 'none' | 'yearly' | 'monthly';
  notify_days_before: number;
  created_at: string;
  updated_at: string;
  deleted_at: string | null;
};

export type NewReminder = Pick<
  ReminderRow,
  'name' | 'day' | 'repeat' | 'notify_days_before'
>;

export type ReminderPatch = Partial<NewReminder>;

export type BriefingRow = {
  id: string;
  day: string;
  summary: string;
  priorities: { note_id: string; reason: string }[];
  cautions: string[];
  read_at: string | null;
  created_at: string;
};

export type NewBriefing = Pick<
  BriefingRow,
  'day' | 'summary' | 'priorities' | 'cautions'
>;

export interface Store {
  /** 지우지 않은 메모 전부 (한 사람 것이라 많지 않다) */
  listNotes(): Promise<NoteRow[]>;
  /** 지운 메모도 포함해서 하나 */
  getNote(id: string): Promise<NoteRow | null>;
  addNote(note: NewNote): Promise<NoteRow>;
  /** 없으면 null */
  updateNote(id: string, patch: NotePatch): Promise<NoteRow | null>;

  listReminders(): Promise<ReminderRow[]>;
  addReminder(r: NewReminder): Promise<ReminderRow>;
  updateReminder(id: string, patch: ReminderPatch): Promise<ReminderRow | null>;
  deleteReminder(id: string): Promise<boolean>;

  getBriefing(day: string): Promise<BriefingRow | null>;
  /** 같은 날 브리핑이 있으면 덮어쓴다 (user_id, day 가 유일) */
  saveBriefing(b: NewBriefing): Promise<BriefingRow>;
}

// supabase-js 클라이언트에서 쓰는 부분만. 타입 생성(database.types.ts) 없이도 돌게 느슨하게 둔다.
// deno-lint-ignore no-explicit-any
type Client = { from(table: string): any };

const NOTE_COLUMNS =
  'id,title,body,tag,done,pinned,created_at,updated_at,deleted_at';
const REMINDER_COLUMNS =
  'id,name,day,repeat,notify_days_before,created_at,updated_at,deleted_at';
const BRIEFING_COLUMNS =
  'id,day,summary,priorities,cautions,read_at,created_at';

function check<T>(res: { data: T; error: { message: string } | null }): T {
  if (res.error) throw new Error(res.error.message);
  return res.data;
}

export class SupabaseStore implements Store {
  constructor(private db: Client) {}

  async listNotes(): Promise<NoteRow[]> {
    return check(
      await this.db
        .from('notes')
        .select(NOTE_COLUMNS)
        .is('deleted_at', null)
        .order('created_at', { ascending: false })
        .limit(1000),
    );
  }

  async getNote(id: string): Promise<NoteRow | null> {
    return check(
      await this.db
        .from('notes')
        .select(NOTE_COLUMNS)
        .eq('id', id)
        .maybeSingle(),
    );
  }

  async addNote(note: NewNote): Promise<NoteRow> {
    return check(
      await this.db
        .from('notes')
        .insert(note)
        .select(NOTE_COLUMNS)
        .single(),
    );
  }

  async updateNote(id: string, patch: NotePatch): Promise<NoteRow | null> {
    return check(
      await this.db
        .from('notes')
        .update(patch)
        .eq('id', id)
        .select(NOTE_COLUMNS)
        .maybeSingle(),
    );
  }

  async listReminders(): Promise<ReminderRow[]> {
    return check(
      await this.db
        .from('reminders')
        .select(REMINDER_COLUMNS)
        .is('deleted_at', null)
        .order('day'),
    );
  }

  async addReminder(r: NewReminder): Promise<ReminderRow> {
    return check(
      await this.db
        .from('reminders')
        .insert(r)
        .select(REMINDER_COLUMNS)
        .single(),
    );
  }

  /** 지운 D-day는 고치지 않는다 (없으면 null) */
  async updateReminder(
    id: string,
    patch: ReminderPatch,
  ): Promise<ReminderRow | null> {
    return check(
      await this.db
        .from('reminders')
        .update(patch)
        .eq('id', id)
        .is('deleted_at', null)
        .select(REMINDER_COLUMNS)
        .maybeSingle(),
    );
  }

  async deleteReminder(id: string): Promise<boolean> {
    const rows = check<unknown[]>(
      await this.db
        .from('reminders')
        .update({ deleted_at: new Date().toISOString() })
        .eq('id', id)
        .is('deleted_at', null)
        .select('id'),
    );
    return rows.length > 0;
  }

  async getBriefing(day: string): Promise<BriefingRow | null> {
    return check(
      await this.db
        .from('briefings')
        .select(BRIEFING_COLUMNS)
        .eq('day', day)
        .maybeSingle(),
    );
  }

  async saveBriefing(b: NewBriefing): Promise<BriefingRow> {
    // user_id는 기본값 auth.uid()로 채워지고, (user_id, day) 가 겹치면 고친다.
    // 새로 쓰면 앱에서 다시 읽도록 read_at은 비운다.
    return check(
      await this.db
        .from('briefings')
        .upsert({ ...b, read_at: null }, { onConflict: 'user_id,day' })
        .select(BRIEFING_COLUMNS)
        .single(),
    );
  }
}
