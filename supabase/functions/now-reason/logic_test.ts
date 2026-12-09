// 테스트에서는 일부러 틀린 모양을 만들려고 any를 써요.
// deno-lint-ignore-file no-explicit-any
import { deepStrictEqual as eq, ok, strictEqual } from "node:assert/strict";
import {
  BANNED_WORDS,
  cleanReason,
  MAX_REASON,
  parseLimit,
  parseReasonJson,
  SYSTEM_PROMPT,
  userMessage,
  validateInput,
} from "./logic.ts";
import { sample } from "./fixture_test_data.ts";


function withChange(change: (v: Record<string, any>) => void): unknown {
  const copy = structuredClone(sample) as Record<string, any>;
  change(copy);
  return copy;
}

Deno.test("받은 값을 검사해서 아는 값만 담아요", () => {
  const raw = withChange((v) => {
    v.condition = 82; // 컨디션 점수는 보내지 않지만, 와도 버려요.
    v.sleepMinutes = 410;
    v.task.linkedEventTitle = "치과";
  });
  const r = validateInput(raw);
  ok(r.ok);
  eq(r.value, sample);
  const message = userMessage(r.value);
  ok(!message.includes("82"));
  ok(!message.includes("410"));
  ok(!message.includes("치과"));
});

Deno.test("시작 시각, 집중 시간대, 다가오는 날, 다음 일정은 없어도 돼요", () => {
  const r = validateInput(withChange((v) => {
    v.task.start = null;
    v.focus = null;
    v.examDaysLeft = null;
    delete v.nextEventMin;
  }));
  ok(r.ok);
  const message = userMessage(r.value);
  ok(message.includes("정한 시각 없음"));
  ok(message.includes("정하지 않았어요"));
  ok(message.includes("아직 기록이 적어서 몰라요"));
});

Deno.test("이상한 값은 받지 않아요", () => {
  const bad: [string, (v: Record<string, any>) => void][] = [
    ["now", (v) => (v.now = "24:00")],
    ["now", (v) => (v.now = "9:05")],
    ["weekday", (v) => (v.weekday = "Mon")],
    ["task", (v) => (v.task.title = "가".repeat(61))],
    ["task", (v) => (v.task.title = "첫 줄\n둘째 줄")],
    ["task", (v) => (v.task.subject = "   ")],
    ["task", (v) => (v.task.start = "25:00")],
    ["subjects", (v) => (v.subjects = Array(21).fill({ name: "국어", doneMin: 0, goalMin: 60 }))],
    ["subjects", (v) => (v.subjects[0].doneMin = -1)],
    ["subjects", (v) => (v.subjects[0].doneMin = 1.5)],
    ["subjects", (v) => (v.subjects[0].goalMin = "60")],
    ["focus", (v) => delete v.focus.inside],
    ["examDaysLeft", (v) => (v.examDaysLeft = "23")],
    ["nextEventMin", (v) => (v.nextEventMin = 2000)],
  ];
  for (const [field, change] of bad) {
    const r = validateInput(withChange(change));
    ok(!r.ok, `${field}: 통과하면 안 돼요`);
    strictEqual(r.error, field);
  }
  ok(!validateInput(null).ok);
  ok(!validateInput([sample]).ok);
});

Deno.test("Claude에 주는 글에 할 일과 숫자가 들어가요", () => {
  const r = validateInput(sample);
  ok(r.ok);
  const message = userMessage(r.value);
  for (const part of ["수요일 14:20", "업무", "분기 보고서 초안", "14:30", "120", "13:00", "16:00", "23", "50"]) {
    ok(message.includes(part), part);
  }
  ok(SYSTEM_PROMPT.includes(`${MAX_REASON}자`));
});

Deno.test("범용 일정 앱: 수험 · 공부를 전제하지 않고, 목표 없는 분류는 목표 없음으로 넘겨요", () => {
  ok(!SYSTEM_PROMPT.includes("수험"));
  ok(SYSTEM_PROMPT.includes("일정"));
  const r = validateInput(sample);
  ok(r.ok);
  const message = userMessage(r.value);
  ok(!message.includes("과목"));
  ok(!message.includes("시험"));
  ok(message.includes("목표를 정하지 않았어요"));
  // 분류를 고르지 않은 할 일은 앱이 "분류 없음"으로 보내요.
  ok(validateInput(withChange((v) => (v.task.subject = "분류 없음"))).ok);
});

Deno.test("받은 문장을 다듬고 검사해요", () => {
  strictEqual(cleanReason("  \"업무 목표까지 80분 남아서 지금 하기 좋아요\"\n"), "업무 목표까지 80분 남아서 지금 하기 좋아요");
  strictEqual(cleanReason("집중 시간대라\n초안 쓰기에 좋아요"), "집중 시간대라 초안 쓰기에 좋아요");
  strictEqual(cleanReason("가".repeat(MAX_REASON)), "가".repeat(MAX_REASON));
  strictEqual(cleanReason("가".repeat(MAX_REASON + 1)), null);
  strictEqual(cleanReason("  "), null);
  for (const w of BANNED_WORDS) {
    strictEqual(cleanReason(`지금은 ${w} 이야기가 들어간 문장이에요`), null, w);
  }
});

Deno.test("Claude의 JSON 답에서 문장을 꺼내요", () => {
  strictEqual(parseReasonJson('{"reason":"지금 풀기 좋아요"}'), "지금 풀기 좋아요");
  strictEqual(parseReasonJson('{"text":"다른 모양"}'), null);
  strictEqual(parseReasonJson("JSON이 아니에요"), null);
});

Deno.test("하루 횟수 설정은 0~100 정수, 아니면 3회", () => {
  strictEqual(parseLimit(undefined), 3);
  strictEqual(parseLimit(""), 3);
  strictEqual(parseLimit("5"), 5);
  strictEqual(parseLimit("0"), 0);
  strictEqual(parseLimit("-1"), 3);
  strictEqual(parseLimit("2.5"), 3);
  strictEqual(parseLimit("많이"), 3);
});
