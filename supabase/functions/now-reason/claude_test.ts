// 테스트에서는 일부러 틀린 모양을 만들려고 any를 써요.
// deno-lint-ignore-file no-explicit-any
// 실제 SDK로 요청을 만들되, 네트워크 대신 가짜 fetch가 답해요. Claude API는 부르지 않아요.
import { deepStrictEqual as eq, ok, strictEqual } from "node:assert/strict";
import { claudeWriter } from "./claude.ts";
import { REASON_SCHEMA, SYSTEM_PROMPT, validateInput } from "./logic.ts";
import { sample } from "./fixture_test_data.ts";

const checked = validateInput(sample);
if (!checked.ok) throw new Error("sample");
const input = checked.value;

function message(text: string, stopReason = "end_turn") {
  return {
    id: "msg_test",
    type: "message",
    role: "assistant",
    model: "claude-haiku-5-5",
    content: [{ type: "text", text }],
    stop_reason: stopReason,
    stop_sequence: null,
    usage: { input_tokens: 10, output_tokens: 5 },
  };
}

function fakeFetch(responses: { status: number; body: unknown }[]) {
  const requests: { url: string; body: any; headers: Headers }[] = [];
  const fn = ((url: string | URL | Request, init?: RequestInit) => {
    requests.push({
      url: String(url),
      body: JSON.parse(String(init?.body)),
      headers: new Headers(init?.headers),
    });
    const next = responses.shift() ?? { status: 500, body: {} };
    return Promise.resolve(
      new Response(JSON.stringify(next.body), {
        status: next.status,
        headers: { "content-type": "application/json", "retry-after-ms": "0" },
      }),
    );
  }) as typeof fetch;
  return { fn, requests };
}

Deno.test("Claude Haiku 5.5에 생각 끄기, effort low, JSON 모양으로 요청하고 문장을 받아요", async () => {
  const { fn, requests } = fakeFetch([{ status: 200, body: message('{"reason":"수학 목표까지 80분 남아 지금 풀기 좋아요"}') }]);
  const write = claudeWriter({ apiKey: "test-key", model: "claude-haiku-5-5", fetch: fn });
  eq(await write(input), { kind: "ok", text: "수학 목표까지 80분 남아 지금 풀기 좋아요" });

  strictEqual(requests.length, 1);
  const { url, body, headers } = requests[0];
  ok(url.endsWith("/v1/messages"), url);
  // SDK 1.x는 API 키를 Authorization: Bearer로 보내요.
  strictEqual(headers.get("authorization"), "Bearer test-key");
  strictEqual(body.model, "claude-haiku-5-5");
  eq(body.thinking, { type: "disabled" });
  eq(body.output_config, { effort: "low", format: { type: "json_schema", schema: REASON_SCHEMA } });
  strictEqual(body.system, SYSTEM_PROMPT);
  strictEqual(body.messages.length, 1);
  strictEqual(body.messages[0].role, "user");
  ok(String(body.messages[0].content).includes("미적분 기출 3회"));
  // Claude Haiku 5.5는 기본값이 아닌 temperature 등을 받지 않아요.
  for (const key of ["temperature", "top_p", "top_k"]) ok(!(key in body), key);
});

Deno.test("Claude가 거절하면 refused", async () => {
  const { fn } = fakeFetch([{ status: 200, body: message("", "refusal") }]);
  const write = claudeWriter({ apiKey: "test-key", model: "claude-haiku-5-5", fetch: fn });
  eq(await write(input), { kind: "refused" });
});

Deno.test("모양이 다르거나 잘린 답, API 오류는 failed", async () => {
  const cases: [{ status: number; body: unknown }[], string][] = [
    [[{ status: 200, body: message("JSON 아님") }], "json"],
    [[{ status: 200, body: message('{"reason":"잘', "max_tokens") }], "stop_reason max_tokens"],
    [[{ status: 400, body: { type: "error", error: { type: "invalid_request_error", message: "bad" } } }], "api 400"],
    // 429는 SDK가 한 번 다시 해 봐요(maxRetries: 1).
    [[
      { status: 429, body: { type: "error", error: { type: "rate_limit_error", message: "slow" } } },
      { status: 429, body: { type: "error", error: { type: "rate_limit_error", message: "slow" } } },
    ], "api 429"],
  ];
  for (const [responses, reason] of cases) {
    const { fn } = fakeFetch(responses);
    const write = claudeWriter({ apiKey: "test-key", model: "claude-haiku-5-5", fetch: fn });
    eq(await write(input), { kind: "failed", reason });
  }
});
