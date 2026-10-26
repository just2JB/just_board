import { test } from "node:test";
import assert from "node:assert/strict";
import { kstNow, readGemini, systemPrompt, toEvent, type Parsed } from "./parse.ts";

const base: Parsed = {
  ok: true, reason: null, title: "동아리 회의", date: "2026-10-27",
  endDate: null, startTime: "15:00", endTime: null, location: null,
};

test("시간만 있으면 한 시간짜리", () => {
  assert.deepEqual(toEvent(base), {
    title: "동아리 회의", start: "2026-10-27T15:00:00+09:00",
    end: "2026-10-27T16:00:00+09:00", allDay: false, location: null,
  });
});

test("자정 넘기는 일정", () => {
  const e = toEvent({ ...base, startTime: "23:00", endTime: "01:00" });
  assert.equal(e.end, "2026-10-28T01:00:00+09:00");
  assert.equal(toEvent({ ...base, startTime: "23:30" }).end, "2026-10-28T00:30:00+09:00");
});

test("종일, 여러 날", () => {
  const one = toEvent({ ...base, startTime: null, location: "  강남역 " });
  assert.deepEqual([one.allDay, one.start, one.end, one.location], [true, "2026-10-27", "2026-10-28", "강남역"]);
  assert.equal(toEvent({ ...base, startTime: null, endDate: "2026-10-29" }).end, "2026-10-30");
});

test("못 알아들은 경우", () => {
  assert.throws(() => toEvent({ ...base, ok: false, reason: "일정이 아니야." }), /일정이 아니야/);
  assert.throws(() => toEvent({ ...base, title: " " }), /제목/);
  assert.throws(() => toEvent({ ...base, date: "내일" }), /날짜/);
  assert.throws(() => toEvent({ ...base, startTime: "25:00" }), /시간/);
});

test("서울 시간, 프롬프트", () => {
  const n = kstNow(new Date("2026-10-26T16:30:00Z")); // 서울 27일 01:30 화요일
  assert.deepEqual(n, { date: "2026-10-27", time: "01:30", weekday: "화" });
  assert.match(systemPrompt(new Date("2026-10-26T16:30:00Z")), /2026-10-27 \(화요일\) 01:30/);
});

test("제미나이 응답 읽기", () => {
  const body = { candidates: [{ content: { parts: [{ text: "생각", thought: true }, { text: JSON.stringify(base) }] } }] };
  assert.deepEqual(readGemini(body), base);
  assert.throws(() => readGemini({ promptFeedback: { blockReason: "SAFETY" } }), /SAFETY/);
  assert.throws(() => readGemini({ candidates: [{ finishReason: "MAX_TOKENS", content: { parts: [] } }] }), /MAX_TOKENS/);
  assert.throws(() => readGemini({ candidates: [{ content: { parts: [{ text: "{" }] } }] }), /읽지/);
});
