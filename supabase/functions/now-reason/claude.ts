// Claude API 호출. 키는 Supabase 함수 비밀값(ANTHROPIC_API_KEY)에만 있어요.
import Anthropic from "npm:@anthropic-ai/sdk@1.17.0";
import { parseReasonJson, REASON_SCHEMA, type ReasonInput, SYSTEM_PROMPT, userMessage, type WriteResult } from "./logic.ts";

export interface ClaudeOptions {
  apiKey: string;
  model: string;
  /** 테스트에서 가짜 응답을 넣을 때만 써요. */
  fetch?: typeof fetch;
}

export function claudeWriter(options: ClaudeOptions): (input: ReasonInput) => Promise<WriteResult> {
  const client = new Anthropic({ apiKey: options.apiKey, maxRetries: 1, timeout: 20_000, fetch: options.fetch });

  return async (input) => {
    try {
      const message = await client.messages.create({
        model: options.model,
        max_tokens: 400,
        // 한 문장이라 생각 없이 바로 써요. Claude Haiku 5.5는 effort high 이하에서 생각 끄기를 받아요.
        thinking: { type: "disabled" },
        output_config: { effort: "low", format: { type: "json_schema", schema: REASON_SCHEMA } },
        system: SYSTEM_PROMPT,
        messages: [{ role: "user", content: userMessage(input) }],
      });

      if (message.stop_reason === "refusal") return { kind: "refused" };
      if (message.stop_reason !== "end_turn") return { kind: "failed", reason: `stop_reason ${message.stop_reason}` };

      const raw = message.content.flatMap((block) => block.type === "text" ? [block.text] : []).join("");
      const reason = parseReasonJson(raw);
      return reason == null ? { kind: "failed", reason: "json" } : { kind: "ok", text: reason };
    } catch (e) {
      if (e instanceof Anthropic.APIError) return { kind: "failed", reason: `api ${e.status ?? "connection"}` };
      return { kind: "failed", reason: e instanceof Error ? e.name : "unknown" };
    }
  };
}
