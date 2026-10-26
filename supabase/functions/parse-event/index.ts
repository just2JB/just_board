// 말로 일정 추가: 앱이 보낸 문장을 제미나이로 해석해 일정 하나로 돌려준다.
// 캘린더에 넣는 건 앱이 확인 카드를 띄운 뒤에 한다. 여기서는 해석만.
// 비밀값: GEMINI_API_KEY (Supabase 함수 설정에만). GEMINI_MODEL로 모델을 바꿀 수 있다.

import { eventSchema, readGemini, systemPrompt, toEvent } from "./parse.ts";

const MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.8-flash";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

// 로그인한 사용자만 쓴다. 남의 무료 한도를 쓰지 못하게.
async function signedIn(req: Request) {
  const auth = req.headers.get("Authorization");
  if (!auth?.startsWith("Bearer ")) return false;
  const res = await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, {
    headers: { Authorization: auth, apikey: Deno.env.get("SUPABASE_ANON_KEY") ?? "" },
  });
  return res.ok;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "POST만 돼." });
  if (!(await signedIn(req))) return reply(401, { error: "로그인이 필요해." });

  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return reply(500, { error: "서버에 GEMINI_API_KEY가 없어." });

  let text = "";
  try {
    text = String((await req.json()).text ?? "").trim();
  } catch { /* 아래에서 처리 */ }
  if (!text) return reply(400, { error: "문장이 비었어." });
  if (text.length > 300) return reply(400, { error: "300자 안으로 써줘." });

  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
    {
      method: "POST",
      headers: { "x-goog-api-key": key, "Content-Type": "application/json" },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: systemPrompt() }] },
        contents: [{ role: "user", parts: [{ text }] }],
        generationConfig: {
          thinkingConfig: { thinkingLevel: "low" },
          responseFormat: { text: { mimeType: "APPLICATION_JSON", schema: eventSchema } },
        },
      }),
    },
  );
  if (res.status === 429) return reply(429, { error: "오늘 무료 한도를 다 썼어. 잠시 뒤에 다시 해줘." });
  if (!res.ok) {
    console.error("gemini", res.status, await res.text());
    return reply(502, { error: `제미나이 호출 실패 (${res.status}).` });
  }

  try {
    return reply(200, { event: toEvent(readGemini(await res.json())) });
  } catch (e) {
    return reply(422, { error: (e as Error).message });
  }
});
