// 요청 하나를 받는 곳. index.ts가 이걸 Deno.serve로 띄우고, 테스트는 직접 부른다.
//
// 1. withOAuthProtectedResource: 토큰 없이 오면 401 + "어디서 로그인하는지" 주소를 붙여 준다.
//    Claude는 그 주소를 따라가 Supabase Auth(OAuth 2.1 서버)로 로그인 · 허락을 받는다.
// 2. withSupabase({ auth: 'user' }): 토큰을 확인하고, 그 사람으로 로그인한 Supabase 클라이언트를 준다.
//    그래서 도구는 앱과 똑같이 RLS("본인 것만") 안에서만 읽고 쓴다.

import { pipeline } from '@supabase/middleware';
import { withOAuthProtectedResource, withSupabase } from '@supabase/server';
import { createMcpHandler } from '@modelcontextprotocol/server';
import { SupabaseStore } from './store.ts';
import { buildServer } from './tools.ts';

export const handler = pipeline(
  [withOAuthProtectedResource(), withSupabase({ auth: 'user' })],
  async (req, { supabase }) => {
    const mcp = createMcpHandler(
      () => buildServer(new SupabaseStore(supabase)),
      { onerror: (error) => console.error('MCP request failed', error) },
    );
    return mcp.fetch(req);
  },
);
