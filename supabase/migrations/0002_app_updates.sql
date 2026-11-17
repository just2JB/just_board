-- ── 새 버전 저장소 (비공개) ─────────────────────────
-- release.ps1이 service_role 키로 올리고, 앱은 켤 때 로그인한 계정으로 읽기만 한다.
--   latest.json, windows-<버전>.zip, android-<버전>.apk
insert into storage.buckets (id, name, public) values ('app-updates', 'app-updates', false)
  on conflict (id) do nothing;

create policy "read app updates" on storage.objects
  for select to authenticated
  using (bucket_id = 'app-updates');
