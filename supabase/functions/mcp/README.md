# just_board MCP 서버 (Claude 연결용)

Claude(클로드 듀엣, claude.ai, Claude 데스크톱 · 모바일, Claude Code)가 just_board의
메모 · 할 일, 다가오는 것(D-day), 아침 브리핑을 읽고 쓸 수 있게 하는 원격 MCP 서버다.
Supabase Edge Function 하나로 돌고, 로그인은 Supabase Auth의 OAuth 2.1 서버를 쓴다.

```
Claude ──(MCP, HTTPS)──▶ Edge Function "mcp" ──(내 토큰, RLS)──▶ notes / reminders / briefings
   │                          │ 토큰 없으면 401 + 로그인 안내
   └──(OAuth 2.1)──▶ Supabase Auth ──▶ 동의 화면 (GitHub Pages: docs/oauth/consent)
```

- 앱과 같은 계정으로 로그인하고, 앱과 똑같이 RLS("본인 것만") 안에서만 움직인다. service_role 키는 안 쓴다.
- 일정은 구글 캘린더가 원본이라 여기 없다. Claude는 구글 캘린더에 직접 연결하면 된다.
- 앱은 새로고침하거나, 다시 켜거나, 앱으로 돌아올 때 Claude가 바꾼 내용을 받는다
  (돌아올 때 다시 받기는 `claude/ui-polish` 브랜치에 있다).

## 도구

| 도구 | 하는 일 |
| --- | --- |
| `list_notes` | 메모 · 할 일 목록 (안 끝난 것 / 끝난 것 / 전부, 태그, 검색) |
| `get_note` | 메모 하나 전체 |
| `add_note` | 메모 · 할 일 추가 |
| `update_note` | 제목 · 내용 · 태그 · 고정 · 완료 고치기 |
| `delete_note` / `restore_note` | 지우기(앱처럼 `deleted_at` 표시만) / 되살리기 |
| `list_reminders` | D-day 목록 (반복은 다음 날짜와 남은 날 계산, 한국 시간) |
| `add_reminder` / `update_reminder` / `delete_reminder` | D-day 추가 / 고치기(이름 · 날짜 · 반복) / 지우기 |
| `get_briefing` / `save_briefing` | 그날 브리핑 보기 / 저장(같은 날이면 덮어쓰기) |

## 처음 한 번 설정

1. **JWT 서명 키를 비대칭(ES256)으로** — Supabase 대시보드 > Project Settings > JWT Keys.
   새 키를 만들고 교체한다. `@supabase/server`가 HS256(옛 방식) 토큰을 받지 않기 때문이다.
   옛 비밀값은 "이전 키"로 남아서 지금 anon · service_role 키는 계속 쓸 수 있다(폐기만 하지 않으면).
   앱 로그인이 한 번 풀릴 수 있다.
2. **OAuth 서버 켜기** — Authentication > OAuth Server
   - OAuth 2.1 server: 켜기
   - Dynamic client registration: 켜기 (Claude가 스스로 등록한다)
   - Authorization Path: `/oauth/consent`
3. **동의 화면 올리기 (GitHub Pages)**
   - `docs/config.js`에 Supabase 주소와 publishable(anon) 키를 넣는다. 앱에도 들어 있는 공개용 값이다.
   - 저장소 Settings > Pages > Source: `main` 브랜치 `/docs` 폴더
   - 주소: `https://just2jb.github.io/just_board/oauth/consent/`
4. **Site URL** — Authentication > URL Configuration > Site URL을 `https://just2jb.github.io/just_board`로.
   Supabase는 "Site URL + Authorization Path"로 동의 화면을 연다.
   Site URL에 붙은 `/just_board` 경로가 유지되는지는 문서에 없어서, 연결할 때 동의 화면이 안 뜨면
   이 부분부터 본다. (앱은 비밀번호 로그인만 써서 Site URL을 바꿔도 앱 쪽 영향은 없다.)
5. **배포**
   ```powershell
   supabase link --project-ref <project-ref>
   supabase functions deploy mcp --no-verify-jwt
   ```
   `supabase config push`는 쓰지 않는다. `supabase/config.toml`에 인증 설정이 없어서 대시보드 값이 덮일 수 있다.
6. **Claude에 연결** — 커스텀 커넥터 추가 > URL: `https://<project-ref>.supabase.co/functions/v1/mcp`
   연결을 누르면 동의 화면이 열린다 → 앱 계정으로 로그인 → 허락.

## 테스트

```bash
cd supabase/functions/mcp
deno test --allow-env --allow-read
```

- `tools_test.ts`: 메모리 저장소로 도구 동작 (목록 거르기, 완료 · 지우기 · 되살리기, D-day 반복 계산, 브리핑)
- `server_test.ts`: 토큰 없으면 401 + 안내 주소, 보호 리소스 메타데이터, 올바른 토큰이면 도구 목록

배포 후 직접 확인하려면 `npx @modelcontextprotocol/inspector`로 함수 주소에 Streamable HTTP로 붙는다.
