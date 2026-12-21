// 로그인 흐름의 입구만 확인한다: 토큰 없으면 401 + 안내 주소, 메타데이터, 올바른 토큰이면 도구 목록.
// (실제 DB에는 붙지 않는다. 도구 목록은 DB를 안 부른다.)
import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1';
import { exportJWK, generateKeyPair, SignJWT } from 'jose';
import { rpc } from './test_helpers.ts';

const ORIGIN = 'https://abcd.supabase.co';
const { publicKey, privateKey } = await generateKeyPair('ES256');
const jwk = { ...(await exportJWK(publicKey)), kid: 'test', alg: 'ES256', use: 'sig' };

Deno.env.set('SUPABASE_URL', ORIGIN);
Deno.env.set('SUPABASE_JWKS', JSON.stringify({ keys: [jwk] }));
Deno.env.set('SUPABASE_PUBLISHABLE_KEYS', JSON.stringify({ default: 'sb_publishable_test' }));
Deno.env.set('SUPABASE_SECRET_KEYS', JSON.stringify({ default: 'sb_secret_test' }));
Deno.env.set('SUPABASE_FUNCTION_SLUG', 'mcp');
Deno.env.set('SB_EXECUTION_ID', 'test');

const { handler } = await import('./server.ts');
const fwd = { 'x-forwarded-host': 'abcd.supabase.co', 'x-forwarded-proto': 'https' };
const call = (req: Request) => Promise.resolve(handler(req));

Deno.test('토큰 없이 부르면 401 + 메타데이터 주소', async () => {
  const res = await rpc(call, 'tools/list', {}, fwd);
  assertEquals(res.status, 401);
  assertStringIncludes(
    res.headers.get('www-authenticate') ?? '',
    `resource_metadata="${ORIGIN}/functions/v1/mcp/oauth-protected-resource"`,
  );
});

Deno.test('보호 리소스 메타데이터는 Supabase Auth를 가리킨다', async () => {
  const res = await call(
    new Request('http://localhost/mcp/oauth-protected-resource', { headers: fwd }),
  );
  assertEquals(res.status, 200);
  const meta = await res.json();
  assertEquals(meta.resource, `${ORIGIN}/functions/v1/mcp`);
  assertEquals(meta.authorization_servers, [`${ORIGIN}/auth/v1`]);
});

Deno.test('로그인한 토큰이면 도구 목록이 나온다', async () => {
  const token = await new SignJWT({ role: 'authenticated', email: 'me@example.com' })
    .setProtectedHeader({ alg: 'ES256', kid: 'test' })
    .setSubject('11111111-1111-4111-8111-111111111111')
    .setAudience('authenticated')
    .setIssuer(`${ORIGIN}/auth/v1`)
    .setIssuedAt()
    .setExpirationTime('10m')
    .sign(privateKey);
  const res = await rpc(call, 'tools/list', {}, { ...fwd, authorization: `Bearer ${token}` });
  assertEquals(res.status, 200);
  const names = res.body.result.tools.map((t: { name: string }) => t.name).sort();
  assertEquals(names, [
    'add_note', 'add_reminder', 'delete_note', 'delete_reminder', 'get_briefing', 'get_note',
    'list_notes', 'list_reminders', 'restore_note', 'save_briefing', 'update_note',
    'update_reminder',
  ]);
  const del = res.body.result.tools.find((t: { name: string }) => t.name === 'delete_note');
  assert(del.annotations.destructiveHint);
});
