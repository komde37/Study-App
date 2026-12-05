/// 동기화가 쓰는 설정 키와, 서버로 올리는 설정 목록.
///
/// `sync.`로 시작하는 키는 이 폰에만 두고 서버로 올리지 않아요.
abstract final class SyncKeys {
  /// 다른 폰에서 받은 가장 늦은 "고친 시각"(밀리초). 이 폰에서 고칠 때는 늘 이보다 큰 시각을 써요.
  static const clock = 'sync.clock';

  /// 마지막으로 동기화한 계정 ID. 다른 계정으로 로그인하면 처음부터 다시 맞춰요.
  static const user = 'sync.user';

  /// 마지막으로 동기화를 마친 시각(ISO 8601).
  static const last = 'sync.last';

  /// 표마다 서버에서 마지막으로 받은 시각(서버 시계, 마이크로초).
  static String cursor(String table) => 'sync.cursor.$table';

  static const _syncedKeys = {'exam.name', 'exam.date', 'accent', 'goal.suggest'};
  static final _adjust = RegExp(r'^goal\.adjust\.\d{4}-\d{2}-\d{2}$');

  /// 서버로 올리는 설정(목표 탭 값). 서버 settings 표의 check와 같아요.
  /// 알림, 건강 기록 동의, AI 동의처럼 폰마다 따로인 값은 올리지 않아요.
  static bool isSyncedSetting(String key) => _syncedKeys.contains(key) || _adjust.hasMatch(key);
}
