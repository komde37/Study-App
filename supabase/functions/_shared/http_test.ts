import { strictEqual } from "node:assert/strict";
import { bearerToken, pickKey } from "./http.ts";

Deno.test("Authorization에서 토큰만 꺼내요", () => {
  const req = (value?: string) =>
    new Request("http://local", value === undefined ? {} : { headers: { Authorization: value } });
  strictEqual(bearerToken(req("Bearer abc.def.ghi")), "abc.def.ghi");
  strictEqual(bearerToken(req("bearer abc")), "abc");
  strictEqual(bearerToken(req("Basic abc")), null);
  strictEqual(bearerToken(req("Bearer ")), null);
  strictEqual(bearerToken(req()), null);
});

Deno.test("새 키 묶음의 default를 먼저, 없으면 예전 이름을 써요", () => {
  const env = (values: Record<string, string>) => (name: string) => values[name];
  strictEqual(
    pickKey(env({ KEYS: '{"default":"sb_secret_new"}', OLD: "old" }), "KEYS", "OLD"),
    "sb_secret_new",
  );
  strictEqual(pickKey(env({ KEYS: '{"other":"x"}', OLD: "old" }), "KEYS", "OLD"), "old");
  strictEqual(pickKey(env({ KEYS: "JSON 아님", OLD: "old" }), "KEYS", "OLD"), "old");
  strictEqual(pickKey(env({}), "KEYS", "OLD"), null);
});
