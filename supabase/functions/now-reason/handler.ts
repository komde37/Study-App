// now-reason의 흐름: 로그인 확인 → 값 검사 → 하루 횟수 쓰기 → Claude 호출 → 문장 검사(실패하면 횟수 돌려주기).
import { bearerToken, json } from "../_shared/http.ts";
import { cleanReason, type ReasonInput, validateInput, type WriteResult } from "./logic.ts";

export interface NowReasonDeps {
  verifyUser(token: string): Promise<string | null>;
  /** 한 번 쓰기. 다 썼으면 remaining이 -1이에요. day는 센 날짜(한국 시간)예요. */
  takeQuota(userId: string, limit: number): Promise<{ remaining: number; day: string }>;
  refundQuota(userId: string, day: string): Promise<void>;
  usedToday(userId: string): Promise<number>;
  writeReason(input: ReasonInput): Promise<WriteResult>;
  /** 하루 횟수(AI_DAILY_LIMIT). */
  limit: number;
  /** 사용자가 쓴 내용은 남기지 않고, 무엇이 실패했는지만 남겨요. */
  log?: (message: string) => void;
}

/**
 * 요청 본문:
 * - {"status": true}: 오늘 남은 횟수만 물어요(횟수를 쓰지 않아요).
 * - {"input": {...}}: 문장을 써 달라고 해요(ReasonInput).
 *
 * 응답은 늘 {limit, remaining}을 같이 줘요. 성공하면 reason, 실패하면 error.
 */
export function nowReasonHandler(deps: NowReasonDeps): (req: Request) => Promise<Response> {
  const log = deps.log ?? ((m: string) => console.error(m));
  const limit = deps.limit;

  return async (req) => {
    if (req.method !== "POST") return json({ error: "method" }, 405);

    const token = bearerToken(req);
    const userId = token ? await deps.verifyUser(token).catch(() => null) : null;
    if (!userId) return json({ error: "unauthorized" }, 401);

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return json({ error: "bad_input" }, 400);
    }
    if (typeof body !== "object" || body === null) return json({ error: "bad_input" }, 400);
    const b = body as Record<string, unknown>;

    if (b.status === true) {
      try {
        const used = await deps.usedToday(userId);
        return json({ limit, remaining: Math.max(limit - used, 0) });
      } catch (e) {
        log(`now-reason: 남은 횟수 읽기 실패 ${errorName(e)}`);
        return json({ error: "server" }, 500);
      }
    }

    const checked = validateInput(b.input);
    if (!checked.ok) return json({ error: "bad_input", field: checked.error }, 400);

    let quota: { remaining: number; day: string };
    try {
      quota = await deps.takeQuota(userId, limit);
    } catch (e) {
      log(`now-reason: 횟수 쓰기 실패 ${errorName(e)}`);
      return json({ error: "server" }, 500);
    }
    if (quota.remaining < 0) return json({ error: "quota", limit, remaining: 0 }, 429);

    let result: WriteResult;
    try {
      result = await deps.writeReason(checked.value);
    } catch (e) {
      result = { kind: "failed", reason: errorName(e) };
    }

    if (result.kind === "ok") {
      const reason = cleanReason(result.text);
      if (reason) return json({ reason, limit, remaining: quota.remaining });
      log("now-reason: 받은 문장이 검사를 통과하지 못했어요");
    } else if (result.kind === "failed") {
      log(`now-reason: Claude 호출 실패 ${result.reason}`);
    }

    // 쓸 수 있는 문장을 못 받았으니 횟수를 돌려줘요.
    let remaining = quota.remaining;
    try {
      await deps.refundQuota(userId, quota.day);
      remaining = quota.remaining + 1;
    } catch (e) {
      log(`now-reason: 횟수 돌려주기 실패 ${errorName(e)}`);
    }
    const error = result.kind === "refused" ? "refused" : result.kind === "ok" ? "unusable" : "failed";
    return json({ error, limit, remaining }, 502);
  };
}

function errorName(e: unknown): string {
  return e instanceof Error ? e.name : typeof e;
}
