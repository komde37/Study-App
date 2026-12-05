// 두 함수가 같이 쓰는 작은 도구. 외부 패키지를 쓰지 않아서 테스트가 네트워크 없이 돌아요.

/** Authorization: Bearer <토큰>에서 토큰만 꺼내요. 없으면 null. */
export function bearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization")?.trim() ?? "";
  const match = /^Bearer\s+(\S+)$/i.exec(header);
  return match ? match[1] : null;
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

/**
 * 함수 환경 변수에서 Supabase 키를 골라요.
 * 새 키 묶음(SUPABASE_PUBLISHABLE_KEYS 같은 JSON)의 default를 먼저 보고, 없으면 예전 이름(SUPABASE_ANON_KEY 등)을 봐요.
 */
export function pickKey(
  env: (name: string) => string | undefined,
  plural: string,
  legacy: string,
): string | null {
  const raw = env(plural);
  if (raw) {
    try {
      const keys = JSON.parse(raw);
      if (keys && typeof keys === "object" && typeof keys.default === "string" && keys.default) {
        return keys.default;
      }
    } catch {
      // JSON이 아니면 예전 이름으로 넘어가요.
    }
  }
  const single = env(legacy);
  return single ? single : null;
}
