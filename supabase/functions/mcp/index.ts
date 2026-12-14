// just_board MCP 서버 (Supabase Edge Function "mcp")
// 주소: https://<project-ref>.supabase.co/functions/v1/mcp
// 설정과 배포 방법은 같은 폴더의 README.md

import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { handler } from './server.ts';

Deno.serve(handler);
