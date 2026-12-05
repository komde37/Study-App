// delete-account: 계정 화면의 "계정 삭제". 로그인한 앱만 불러요.
// 배포: supabase functions deploy delete-account (supabase/README.md)
import { supabaseFromEnv } from "../_shared/supabase.ts";
import { deleteAccountHandler } from "./handler.ts";

const supabase = supabaseFromEnv();

Deno.serve(deleteAccountHandler({
  verifyUser: supabase.verifyUser,
  async deleteUser(userId) {
    const { error } = await supabase.admin.auth.admin.deleteUser(userId);
    if (error) throw new Error(`deleteUser: ${error.status ?? "?"}`);
  },
}));
