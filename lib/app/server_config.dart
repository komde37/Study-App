/// 서버(Supabase) 주소와 공개 키. 빌드할 때 `--dart-define`으로 넣어요(supabase/README.md).
///
/// 둘 중 하나라도 없으면 계정 · 동기화 · AI 기능이 없는 빌드예요. 앱은 1차처럼 폰 안에서만 돌아요.
/// 공개 키(publishable key)는 앱에 들어가도 되는 키예요. 비밀 키와 Anthropic API 키는 앱에 넣지 않아요.
abstract final class ServerConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get enabled => url.isNotEmpty && publishableKey.isNotEmpty;
}
