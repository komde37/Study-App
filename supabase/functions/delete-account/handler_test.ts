import { deepStrictEqual as eq, strictEqual } from "node:assert/strict";
import { deleteAccountHandler } from "./handler.ts";

const USER = "11111111-1111-1111-1111-111111111111";

function fake(fails = false) {
  const deleted: string[] = [];
  const handler = deleteAccountHandler({
    verifyUser: (token) => Promise.resolve(token === "good-token" ? USER : null),
    deleteUser(userId) {
      if (fails) return Promise.reject(new Error("auth"));
      deleted.push(userId);
      return Promise.resolve();
    },
    log: () => {},
  });
  return { handler, deleted };
}

function post(token: string | null, body: unknown = {}): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  return new Request("http://local/delete-account", { method: "POST", headers, body: JSON.stringify(body) });
}

Deno.test("토큰 주인의 계정만 지워요", async () => {
  const { handler, deleted } = fake();
  // 본문에 다른 사람 ID를 넣어도 보지 않아요.
  const res = await handler(post("good-token", { userId: "22222222-2222-2222-2222-222222222222" }));
  strictEqual(res.status, 200);
  eq(await res.json(), { deleted: true });
  eq(deleted, [USER]);
});

Deno.test("로그인하지 않았거나 POST가 아니면 지우지 않아요", async () => {
  const { handler, deleted } = fake();
  strictEqual((await handler(post(null))).status, 401);
  strictEqual((await handler(post("bad-token"))).status, 401);
  strictEqual((await handler(new Request("http://local/delete-account"))).status, 405);
  eq(deleted, []);
});

Deno.test("삭제가 실패하면 500", async () => {
  const { handler } = fake(true);
  const res = await handler(post("good-token"));
  strictEqual(res.status, 500);
  eq(await res.json(), { error: "failed" });
});
