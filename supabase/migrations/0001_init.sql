-- just_board 3단계 첫 테이블
-- Supabase 대시보드 > SQL Editor > New query 에 통째로 붙여넣고 Run.
-- 일정은 구글 캘린더가 원본이라 여기 저장하지 않는다.

-- 수정 시각 자동 갱신
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ── 메모 (할 일 + 메모) ─────────────────────────────
create table public.notes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users on delete cascade,
  title       text not null check (length(trim(title)) > 0), -- 제목 = 할 일
  body        text not null default '',                       -- 마크다운
  tag         text not null default '개인',                    -- 학교, 만취, UMC, 개인
  done        boolean not null default false,
  pinned      boolean not null default false,
  image_paths text[] not null default '{}',                   -- Storage 'note-images' 안 경로
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz                                     -- 지우면 표시만 (폰 동기화용)
);
create index notes_user_updated on public.notes (user_id, updated_at desc);
create trigger notes_touch before update on public.notes
  for each row execute function public.touch_updated_at();

-- ── 아침 브리핑 (에이전트가 쓰고 앱이 읽음) ────────────
create table public.briefings (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users on delete cascade,
  day         date not null,
  summary     text not null,
  -- [{"note_id": "...", "reason": "21시 회의 전"}, ...] 처리 순서대로
  priorities  jsonb not null default '[]',
  cautions    jsonb not null default '[]',                    -- ["일정 겹침: ...", ...]
  read_at     timestamptz,
  created_at  timestamptz not null default now(),
  unique (user_id, day)
);

-- ── 다가오는 것 (기념일, 시험, 해지일) ───────────────
create table public.reminders (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users on delete cascade,
  name        text not null,
  day         date not null,
  repeat      text not null default 'none' check (repeat in ('none', 'yearly', 'monthly')),
  notify_days_before int not null default 3,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create trigger reminders_touch before update on public.reminders
  for each row execute function public.touch_updated_at();

-- ── 본인 것만 읽고 쓰기 ─────────────────────────────
-- 앱은 로그인한 제비 계정으로만 접근한다.
-- 브리핑 에이전트는 service_role 키(정기 작업 비밀 설정에만 보관)로 접근해서 이 규칙을 건너뛴다.
alter table public.notes     enable row level security;
alter table public.briefings enable row level security;
alter table public.reminders enable row level security;

create policy "own notes" on public.notes
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own briefings" on public.briefings
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own reminders" on public.reminders
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ── 메모 이미지 저장소 (비공개) ─────────────────────
-- 경로 규칙: <user_id>/<note_id>/<파일이름>
insert into storage.buckets (id, name, public) values ('note-images', 'note-images', false)
  on conflict (id) do nothing;

create policy "own note images" on storage.objects
  for all to authenticated
  using (bucket_id = 'note-images' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'note-images' and (storage.foldername(name))[1] = auth.uid()::text);
