import { deepStrictEqual as eq, ok, strictEqual } from "node:assert/strict";
import { nowReasonHandler, type NowReasonDeps } from "./handler.ts";
import type { WriteResult } from "./logic.ts";
import { sample } from "./fixture_test_data.ts";

const USER = "11111111-1111-1111-1111-111111111111";

/** 가짜 서버: 하루 횟수를 메모리에서 세요. */
function fake(write: () => Promise<WriteResult>, options: { refundFails?: boolean; takeFails?: boolean } = {}) {
  const calls = { take: 0, refund: 0, write: 0 };
  const logs: string[] = [];
  let used = 0;
  const deps: NowReasonDeps = {
    limit: 3,
    verifyUser: (token) => Promise.resolve(token === "good-token" ? USER : null),
    takeQuota(userId, limit) {
      calls.take++;
      strictEqual(userId, USER);
      if (options.takeFails) return Promise.reject(new Error("db"));
      if (used >= limit) return Promise.resolve({ remaining: -1, day: "2026-12-05" });
      used++;
      return Promise.resolve({ remaining: limit - used, day: "2026-12-05" });
    },
    refundQuota(_userId, day) {
      calls.refund++;
      strictEqual(day, "2026-12-05");
      if (options.refundFails) return Promise.reject(new Error("db"));
      used--;
      return Promise.resolve();
    },
    usedToday: () => Promise.resolve(used),
    writeReason() {
      calls.write++;
      return write();
    },
    log: (m) => logs.push(m),
  };
  return { handler: nowReasonHandler(deps), calls, logs };
}

function post(body: unknown, token: string | null = "good-token"): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  return new Request("http://local/now-reason", { method: "POST", headers, body: JSON.stringify(body) });
}

const ok_ = () => Promise.resolve<WriteResult>({ kind: "ok", text: "수학 목표까지 80분 남아서 지금 풀기 좋아요" });

Deno.test("로그인한 사용자에게 문장과 남은 횟수를 줘요", async () => {
  const { handler, calls } = fake(ok_);
  const res = await handler(post({ input: sample }));
  strictEqual(res.status, 200);
  eq(await res.json(), { reason: "수학 목표까지 80분 남아서 지금 풀기 좋아요", limit: 3, remaining: 2 });
  eq(calls, { take: 1, refund: 0, write: 1 });
});

Deno.test("POST가 아니거나 로그인하지 않았으면 받지 않아요", async () => {
  const { handler, calls } = fake(ok_);
  strictEqual((await handler(new Request("http://local/now-reason"))).status, 405);
  strictEqual((await handler(post({ input: sample }, null))).status, 401);
  strictEqual((await handler(post({ input: sample }, "bad-token"))).status, 401);
  eq(calls, { take: 0, refund: 0, write: 0 });
});

Deno.test("남은 횟수만 물으면 횟수를 쓰지 않아요", async () => {
  const { handler, calls } = fake(ok_);
  await handler(post({ input: sample }));
  const res = await handler(post({ status: true }));
  strictEqual(res.status, 200);
  eq(await res.json(), { limit: 3, remaining: 2 });
  eq(calls, { take: 1, refund: 0, write: 1 });
});

Deno.test("값이 이상하면 횟수를 쓰지 않고 400", async () => {
  const { handler, calls } = fake(ok_);
  const res = await handler(post({ input: { ...sample, now: "25:00" } }));
  strictEqual(res.status, 400);
  eq(await res.json(), { error: "bad_input", field: "now" });
  strictEqual((await handler(new Request("http://local/now-reason", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
    body: "JSON 아님",
  }))).status, 400);
  eq(calls, { take: 0, refund: 0, write: 0 });
});

Deno.test("하루 3회를 다 쓰면 429, Claude를 부르지 않아요", async () => {
  const { handler, calls } = fake(ok_);
  for (let i = 0; i < 3; i++) strictEqual((await handler(post({ input: sample }))).status, 200);
  const res = await handler(post({ input: sample }));
  strictEqual(res.status, 429);
  eq(await res.json(), { error: "quota", limit: 3, remaining: 0 });
  strictEqual(calls.write, 3);
});

Deno.test("Claude가 답하지 않거나 오류가 나거나 문장이 검사에 걸리면 횟수를 돌려줘요", async () => {
  const cases: [string, () => Promise<WriteResult>][] = [
    ["refused", () => Promise.resolve({ kind: "refused" })],
    ["failed", () => Promise.resolve({ kind: "failed", reason: "api 529" })],
    ["failed", () => Promise.reject(new Error("network"))],
    ["unusable", () => Promise.resolve({ kind: "ok", text: "지금은 치료보다 공부가 먼저예요" })],
    ["unusable", () => Promise.resolve({ kind: "ok", text: "가".repeat(61) })],
  ];
  for (const [error, write] of cases) {
    const { handler, calls } = fake(write);
    const res = await handler(post({ input: sample }));
    strictEqual(res.status, 502, error);
    eq(await res.json(), { error, limit: 3, remaining: 3 });
    eq(calls, { take: 1, refund: 1, write: 1 });
  }
});

Deno.test("돌려주기가 실패하면 남은 횟수를 그대로 알려요", async () => {
  const { handler } = fake(() => Promise.resolve({ kind: "refused" }), { refundFails: true });
  const res = await handler(post({ input: sample }));
  strictEqual(res.status, 502);
  eq(await res.json(), { error: "refused", limit: 3, remaining: 2 });
});

Deno.test("횟수 표에 못 쓰면 Claude를 부르지 않고 500", async () => {
  const { handler, calls } = fake(ok_, { takeFails: true });
  strictEqual((await handler(post({ input: sample }))).status, 500);
  strictEqual(calls.write, 0);
});

Deno.test("로그에는 사용자가 쓴 내용을 남기지 않아요", async () => {
  const { handler, logs } = fake(() => Promise.resolve({ kind: "ok", text: "미적분 기출 3회는 진단이 필요해요" }));
  await handler(post({ input: sample }));
  ok(logs.length > 0);
  for (const line of logs) {
    ok(!line.includes("미적분"), line);
    ok(!line.includes("수학"), line);
  }
});
