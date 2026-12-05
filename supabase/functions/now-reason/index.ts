// now-reason: 홈의 "AI로 쓰기". 로그인한 앱만 불러요.
// 배포: supabase functions deploy now-reason (supabase/README.md)
import { supabaseFromEnv } from "../_shared/supabase.ts";
import { claudeWriter } from "./claude.ts";
import { nowReasonHandler } from "./handler.ts";
import { parseLimit } from "./logic.ts";

const supabase = supabaseFromEnv();
const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
if (!apiKey) throw new Error("ANTHROPIC_API_KEY 비밀값이 없어요");

const handler = nowReasonHandler({
  limit: parseLimit(Deno.env.get("AI_DAILY_LIMIT")),
  verifyUser: supabase.verifyUser,
  async takeQuota(userId, limit) {
    const { data, error } = await supabase.admin.rpc("take_ai_quota", { p_user: userId, p_limit: limit });
    if (error) throw new Error(`take_ai_quota: ${error.code}`);
    const row = Array.isArray(data) ? data[0] : data;
    return { remaining: Number(row.remaining), day: String(row.quota_day) };
  },
  async refundQuota(userId, day) {
    const { error } = await supabase.admin.rpc("refund_ai_quota", { p_user: userId, p_day: day });
    if (error) throw new Error(`refund_ai_quota: ${error.code}`);
  },
  async usedToday(userId) {
    const { data, error } = await supabase.admin.rpc("ai_quota_used", { p_user: userId });
    if (error) throw new Error(`ai_quota_used: ${error.code}`);
    return Number(data);
  },
  writeReason: claudeWriter({ apiKey, model: Deno.env.get("CLAUDE_MODEL") || "claude-haiku-5-5" }),
});

Deno.serve(handler);
