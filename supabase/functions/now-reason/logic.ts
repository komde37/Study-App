// now-reason의 판단 부분: 받은 값 검사, Claude에 줄 글 만들기, 받은 문장 검사.
// 외부 패키지를 쓰지 않아서 네트워크 없이 테스트해요.

/** 이유 문장 최대 글자 수(개발 준비서: 60자 이내). */
export const MAX_REASON = 60;

/** 이 말이 들어간 문장은 쓰지 않고 앱의 문장 틀로 돌아가요. 일정 앱이 건강을 판단하는 것처럼 보이지 않게 해요. */
export const BANNED_WORDS = ["진단", "질병", "치료", "처방", "증상", "병원"];

const WEEKDAYS = ["월", "화", "수", "목", "금", "토", "일"];

/** 분류(예전 이름 subject) 하나의 오늘 집중한 분과 목표 분. 목표 0은 "목표를 정하지 않음"이에요. */
export interface SubjectToday {
  name: string;
  doneMin: number;
  goalMin: number;
}

/** 앱이 보내는 값. 건강 기록, 컨디션 점수, 캘린더 일정 제목, 다가오는 날 이름, 계정 정보는 없어요.
 * 이름은 예전 그대로예요(subject = 분류, examDaysLeft = 다가오는 날까지 남은 날): 이미 깐 앱과 맞추려고요. */
export interface ReasonInput {
  /** 폰의 지금 시각 'HH:MM'. */
  now: string;
  /** '월'~'일'. */
  weekday: string;
  task: { subject: string; title: string; start: string | null };
  subjects: SubjectToday[];
  focus: { start: string; end: string; inside: boolean } | null;
  examDaysLeft: number | null;
  nextEventMin: number | null;
}

export type WriteResult =
  | { kind: "ok"; text: string }
  | { kind: "refused" }
  | { kind: "failed"; reason: string };

type Checked<T> = { ok: true; value: T } | { ok: false; error: string };

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

// 줄바꿈 같은 제어 문자는 받지 않아요.
// deno-lint-ignore no-control-regex
const CONTROL = /[\u0000-\u001f\u007f]/;

function text(v: unknown, max: number): string | null {
  if (typeof v !== "string") return null;
  const s = v.trim();
  if (s.length === 0 || [...s].length > max || CONTROL.test(s)) return null;
  return s;
}

function hhmm(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const m = /^(\d{2}):(\d{2})$/.exec(v);
  if (!m || Number(m[1]) > 23 || Number(m[2]) > 59) return null;
  return v;
}

function int(v: unknown, min: number, max: number): number | null {
  return typeof v === "number" && Number.isInteger(v) && v >= min && v <= max ? v : null;
}

/** 앱이 보낸 JSON을 검사해서, 아는 값만 골라 담아요. 모르는 값은 버려서 Claude에 가지 않아요. */
export function validateInput(raw: unknown): Checked<ReasonInput> {
  if (!isRecord(raw)) return { ok: false, error: "input" };

  const now = hhmm(raw.now);
  if (!now) return { ok: false, error: "now" };
  if (typeof raw.weekday !== "string" || !WEEKDAYS.includes(raw.weekday)) return { ok: false, error: "weekday" };

  const t = raw.task;
  if (!isRecord(t)) return { ok: false, error: "task" };
  const subject = text(t.subject, 20);
  const title = text(t.title, 60);
  const start = t.start == null ? null : hhmm(t.start);
  if (!subject || !title || (t.start != null && !start)) return { ok: false, error: "task" };

  if (!Array.isArray(raw.subjects) || raw.subjects.length > 20) return { ok: false, error: "subjects" };
  const subjects: SubjectToday[] = [];
  for (const s of raw.subjects) {
    if (!isRecord(s)) return { ok: false, error: "subjects" };
    const name = text(s.name, 20);
    const doneMin = int(s.doneMin, 0, 1440);
    const goalMin = int(s.goalMin, 0, 1440);
    if (!name || doneMin == null || goalMin == null) return { ok: false, error: "subjects" };
    subjects.push({ name, doneMin, goalMin });
  }

  let focus: ReasonInput["focus"] = null;
  if (raw.focus != null) {
    const f = raw.focus;
    if (!isRecord(f)) return { ok: false, error: "focus" };
    const fs = hhmm(f.start), fe = hhmm(f.end);
    if (!fs || !fe || typeof f.inside !== "boolean") return { ok: false, error: "focus" };
    focus = { start: fs, end: fe, inside: f.inside };
  }

  const examDaysLeft = raw.examDaysLeft == null ? null : int(raw.examDaysLeft, 0, 3650);
  if (raw.examDaysLeft != null && examDaysLeft == null) return { ok: false, error: "examDaysLeft" };
  const nextEventMin = raw.nextEventMin == null ? null : int(raw.nextEventMin, 0, 1440);
  if (raw.nextEventMin != null && nextEventMin == null) return { ok: false, error: "nextEventMin" };

  return {
    ok: true,
    value: { now, weekday: raw.weekday, task: { subject, title, start }, subjects, focus, examDaysLeft, nextEventMin },
  };
}

export const SYSTEM_PROMPT = `당신은 일정 플래너 앱 안에서 짧은 문장을 쓰는 도우미예요.
이 앱은 계획이 틀어져도 다시 실행하게 돕는 범용 일정 앱이에요. 할 일은 업무, 개인 일, 운동, 공부처럼 무엇이든 될 수 있어요.
앱은 오늘 기록을 보고 "지금 할 일"을 이미 골랐어요. 당신은 그 할 일을 왜 지금 하면 좋은지 한 문장으로 써요. 이 문장은 홈 화면의 작은 줄 하나에 그대로 보여요.

지킬 것:
- 한 문장, 50자 안팎으로 쓰고 60자를 넘지 않아요. 화면 한 줄에 들어가야 해서예요.
- "~요"로 끝나는 부드러운 존댓말로 써요.
- 받은 값(시각, 분류별로 오늘 집중한 분과 목표 분, 집중 시간대, 다가오는 날까지 남은 날, 다음 일정까지 남은 분)만 근거로 써요. 받지 않은 사실을 지어내면 사용자가 앱을 믿지 못하게 돼요.
- 할 일이 공부나 시험 준비라고 가정하지 않아요. 할 일 제목과 분류에 맞는 말로 써요.
- 목표를 정하지 않은 분류는 목표 이야기를 하지 않아요.
- 숫자를 쓸 때는 받은 값을 그대로 쓰거나 간단히 빼서 쓰세요(예: 목표 120분, 한 40분이면 80분 남음).
- 할 일을 바꾸거나 다른 할 일을 권하지 않아요. 고르는 건 앱이 해요.
- 몸 상태, 건강, 질병, 진단, 치료, 약 이야기는 하지 않아요. 앱은 건강 기록을 이 문장에 쓰지 않아요.
- 이모지, 따옴표, 줄바꿈은 쓰지 않아요.

답은 {"reason": "문장"} 모양의 JSON으로만 줘요.`;

/** Claude 출력 모양. 문장 하나만 받아요. */
export const REASON_SCHEMA = {
  type: "object",
  properties: { reason: { type: "string" } },
  required: ["reason"],
  additionalProperties: false,
} as const;

export function userMessage(input: ReasonInput): string {
  const data = {
    지금: `${input.weekday}요일 ${input.now}`,
    지금_할_일: {
      분류: input.task.subject,
      제목: input.task.title,
      시작: input.task.start ?? "정한 시각 없음",
    },
    오늘_분류별_집중: input.subjects.map((s) => ({
      분류: s.name,
      집중한_분: s.doneMin,
      목표_분: s.goalMin > 0 ? s.goalMin : "목표를 정하지 않았어요",
    })),
    집중_시간대: input.focus
      ? { 시작: input.focus.start, 끝: input.focus.end, 지금이_그_안: input.focus.inside }
      : "아직 기록이 적어서 몰라요",
    다가오는_날까지_남은_날: input.examDaysLeft ?? "정하지 않았어요",
    다음_일정까지_남은_분: input.nextEventMin ?? "오늘 남은 일정이 없거나 몰라요",
  };
  return `앱이 고른 지금 할 일과 오늘 기록이에요. 이 할 일을 왜 지금 하면 좋은지 한 문장으로 써 주세요.\n\n${
    JSON.stringify(data, null, 2)
  }`;
}

/** Claude가 준 JSON 글에서 문장을 꺼내요. 모양이 다르면 null. */
export function parseReasonJson(raw: string): string | null {
  try {
    const parsed = JSON.parse(raw);
    return isRecord(parsed) && typeof parsed.reason === "string" ? parsed.reason : null;
  } catch {
    return null;
  }
}

const EDGE_QUOTES = /^["'“”‘’「」『』]+|["'“”‘’「」『』]+$/g;

/** 받은 문장을 다듬고 검사해요. 쓸 수 없으면 null이고, 앱은 문장 틀을 그대로 둬요. */
export function cleanReason(raw: string): string | null {
  const s = raw.replace(/\s+/g, " ").trim().replace(EDGE_QUOTES, "").trim();
  if (s.length === 0) return null;
  if ([...s].length > MAX_REASON) return null;
  if (BANNED_WORDS.some((w) => s.includes(w))) return null;
  return s;
}

/** AI_DAILY_LIMIT 값. 없거나 이상하면 3회. */
export function parseLimit(raw: string | undefined): number {
  if (raw == null || raw.trim() === "") return 3;
  const n = Number(raw);
  return Number.isInteger(n) && n >= 0 && n <= 100 ? n : 3;
}
