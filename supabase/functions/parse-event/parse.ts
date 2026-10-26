// 자연어 일정 → 캘린더 이벤트. 제미나이 호출 없이 테스트할 수 있게 순수 함수만 둔다.

export const KST = "+09:00";
const WEEKDAYS = ["일", "월", "화", "수", "목", "금", "토"];

// 모델이 채우는 모양. 시각 계산은 모델 대신 여기서 한다.
export const eventSchema = {
  type: "object",
  properties: {
    ok: { type: "boolean", description: "일정으로 해석할 수 있으면 true" },
    reason: { type: ["string", "null"], description: "ok가 false일 때 이유, 한국어 한 문장" },
    title: { type: "string", description: "일정 제목. 날짜·시간·장소 표현은 빼고 짧게" },
    date: { type: "string", format: "date", description: "시작 날짜 YYYY-MM-DD" },
    endDate: { type: ["string", "null"], format: "date", description: "여러 날이면 마지막 날짜, 아니면 null" },
    startTime: { type: ["string", "null"], description: "시작 시각 HH:MM (24시간). 시간이 없으면 null" },
    endTime: { type: ["string", "null"], description: "끝 시각 HH:MM. 말하지 않았으면 null" },
    location: { type: ["string", "null"], description: "장소. 없으면 null" },
  },
  required: ["ok", "reason", "title", "date", "endDate", "startTime", "endTime", "location"],
  additionalProperties: false,
};

export type Parsed = {
  ok: boolean;
  reason: string | null;
  title: string;
  date: string;
  endDate: string | null;
  startTime: string | null;
  endTime: string | null;
  location: string | null;
};

export type ParsedEvent = {
  title: string;
  start: string; // ISO, 종일이면 YYYY-MM-DD
  end: string; // 종일이면 끝 다음 날 (구글 캘린더 규칙)
  allDay: boolean;
  location: string | null;
};

const pad = (n: number) => String(n).padStart(2, "0");

// 서울 기준 지금. 모델이 "내일", "다음 주 금요일"을 풀 수 있게 프롬프트에 넣는다.
export function kstNow(now = new Date()) {
  const k = new Date(now.getTime() + 9 * 3600_000);
  const date = `${k.getUTCFullYear()}-${pad(k.getUTCMonth() + 1)}-${pad(k.getUTCDate())}`;
  return { date, time: `${pad(k.getUTCHours())}:${pad(k.getUTCMinutes())}`, weekday: WEEKDAYS[k.getUTCDay()] };
}

export function systemPrompt(now = new Date()) {
  const n = kstNow(now);
  return [
    "너는 한국어 일정 문장을 캘린더 일정 하나로 바꾼다.",
    `지금은 ${n.date} (${n.weekday}요일) ${n.time}, 서울 시간이다.`,
    "규칙:",
    "- 날짜가 없으면 오늘, 이미 지난 시각이면 내일로 본다.",
    "- 연도가 없는 날짜가 이미 지났으면 내년으로 본다.",
    "- '이번 주 X요일'은 이번 주(월~일), '다음 주 X요일'은 다음 주의 그 요일이다.",
    "- 오전/오후가 없고 1~6시면 오후로 본다. '저녁 7시'는 19:00, '밤 11시'는 23:00, '새벽 2시'는 02:00.",
    "- '3시 반'은 HH:30. 시간이 아예 없으면 startTime과 endTime은 null (종일 일정).",
    "- 제목에는 날짜·시간·장소 표현을 넣지 않는다.",
    "- 일정이 아닌 문장이면 ok=false와 이유를 쓴다.",
  ].join("\n");
}

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

function addDays(date: string, days: number) {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

function addMinutes(date: string, time: string, minutes: number) {
  const d = new Date(`${date}T${time}:00Z`);
  d.setUTCMinutes(d.getUTCMinutes() + minutes);
  return { date: d.toISOString().slice(0, 10), time: d.toISOString().slice(11, 16) };
}

// 모델 출력 검사 + 시각 계산. 실패하면 사용자에게 보일 이유를 던진다.
export function toEvent(p: Parsed): ParsedEvent {
  if (!p.ok) throw new Error(p.reason || "일정으로 알아듣지 못했어.");
  const title = (p.title ?? "").trim();
  if (!title) throw new Error("일정 제목을 못 찾았어.");
  if (!DATE.test(p.date) || isNaN(Date.parse(p.date))) throw new Error("날짜를 못 알아들었어.");
  const location = p.location?.trim() || null;

  if (!p.startTime) {
    const last = p.endDate && DATE.test(p.endDate) && p.endDate >= p.date ? p.endDate : p.date;
    return { title, start: p.date, end: addDays(last, 1), allDay: true, location };
  }
  if (!TIME.test(p.startTime)) throw new Error("시간을 못 알아들었어.");

  let end: { date: string; time: string };
  if (p.endTime && TIME.test(p.endTime)) {
    const endDate = p.endDate && DATE.test(p.endDate) ? p.endDate : p.date;
    end = { date: endDate, time: p.endTime };
    // "밤 11시~1시"처럼 끝이 시작보다 이르면 다음 날로 넘긴다.
    if (`${end.date}T${end.time}` <= `${p.date}T${p.startTime}`) end.date = addDays(p.date, 1);
  } else {
    end = addMinutes(p.date, p.startTime, 60);
  }
  return {
    title,
    start: `${p.date}T${p.startTime}:00${KST}`,
    end: `${end.date}T${end.time}:00${KST}`,
    allDay: false,
    location,
  };
}

// 제미나이 generateContent 응답에서 JSON 본문을 꺼낸다.
// deno-lint-ignore no-explicit-any
export function readGemini(body: any): Parsed {
  const block = body?.promptFeedback?.blockReason;
  if (block) throw new Error(`제미나이가 거절했어 (${block}).`);
  const cand = body?.candidates?.[0];
  const text = (cand?.content?.parts ?? [])
    // deno-lint-ignore no-explicit-any
    .filter((p: any) => typeof p.text === "string" && !p.thought)
    // deno-lint-ignore no-explicit-any
    .map((p: any) => p.text)
    .join("");
  if (!text) throw new Error(`제미나이 응답이 비었어 (${cand?.finishReason ?? "이유 없음"}).`);
  try {
    return JSON.parse(text) as Parsed;
  } catch {
    throw new Error("제미나이 응답을 읽지 못했어.");
  }
}
