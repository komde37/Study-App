// 실제 Supabase에 붙는 부분. 테스트는 이 파일 대신 가짜를 넣어요.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.120.0";
import { pickKey } from "./http.ts";

export interface SupabaseAccess {
  /** 토큰이 이 프로젝트에서 로그인한 사용자 것이면 사용자 ID, 아니면 null. */
  verifyUser(token: string): Promise<string | null>;
  /** RLS를 건너뛰는 관리자 클라이언트. 반드시 사용자 ID로 걸러서 써요. */
  admin: SupabaseClient;
}

export function supabaseFromEnv(env: (name: string) => string | undefined = (n) => Deno.env.get(n)): SupabaseAccess {
  const url = env("SUPABASE_URL");
  const publishable = pickKey(env, "SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY");
  const secret = pickKey(env, "SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publishable || !secret) {
    throw new Error("SUPABASE_URL과 Supabase 키가 함수 환경에 없어요");
  }
  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const authClient = createClient(url, publishable, options);
  const admin = createClient(url, secret, options);

  return {
    // 플랫폼의 verify_jwt는 공개 키만 보내도 통과시켜서, 함수 안에서 로그인 서버에 한 번 더 물어봐요.
    // getUser는 예전 방식(HS256) 토큰과 새 서명 키 토큰을 모두 확인해요.
    async verifyUser(token) {
      const { data, error } = await authClient.auth.getUser(token);
      if (error || !data.user) return null;
      return data.user.id;
    },
    admin,
  };
}
