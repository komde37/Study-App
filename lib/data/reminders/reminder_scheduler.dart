import '../../domain/reminders.dart';

/// 휴대폰 안에서 예약하는 알림(서버 없음).
///
/// 앱은 이 인터페이스만 써요. 테스트에서는 가짜로 바꿔 끼워요.
abstract interface class ReminderScheduler {
  /// 앱이나 백그라운드 작업이 시작할 때 한 번.
  Future<void> init();

  /// 알림 권한 창(안드로이드 13 이상, iOS). 이미 정했으면 창 없이 결과만 돌려줘요.
  Future<bool> requestPermission();

  /// 알림이 켜져 있는지. 알 수 없으면 null.
  Future<bool?> enabled();

  /// 예약해 둔 할 일 알림을 다 지우고 [reminders]로 다시 잡아요.
  Future<void> replaceAll(List<PlannedReminder> reminders);

  /// 백그라운드에서 일정 변경을 찾았을 때 바로 띄우는 알림.
  Future<void> showScheduleChanged(int count);

  /// 할 일 알림의 "연기"에 적은 답을 어떻게 처리했는지 알려요. [retry]면 읽지 못한 답이라
  /// 시작 · 연기 · 완료 버튼을 다시 붙여 한 번 더 물어요.
  Future<void> showReplyResult({
    required String taskId,
    required String title,
    required String body,
    bool retry = false,
  });
}
