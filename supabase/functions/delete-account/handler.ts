// delete-account: 부른 사람 자신의 계정을 지워요. 표의 줄은 auth.users를 따라 함께 지워져요(on delete cascade).
import { bearerToken, json } from "../_shared/http.ts";

export interface DeleteAccountDeps {
  verifyUser(token: string): Promise<string | null>;
  deleteUser(userId: string): Promise<void>;
  log?: (message: string) => void;
}

export function deleteAccountHandler(deps: DeleteAccountDeps): (req: Request) => Promise<Response> {
  const log = deps.log ?? ((m: string) => console.error(m));
  return async (req) => {
    if (req.method !== "POST") return json({ error: "method" }, 405);
    const token = bearerToken(req);
    const userId = token ? await deps.verifyUser(token).catch(() => null) : null;
    if (!userId) return json({ error: "unauthorized" }, 401);
    try {
      // 지우는 대상은 토큰의 주인뿐이에요. 요청 본문의 값은 보지 않아요.
      await deps.deleteUser(userId);
      return json({ deleted: true });
    } catch (e) {
      log(`delete-account: 삭제 실패 ${e instanceof Error ? e.name : typeof e}`);
      return json({ error: "failed" }, 500);
    }
  };
}
