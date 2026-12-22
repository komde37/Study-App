import 'format.dart';
import 'models.dart';

/// 할 일 알림의 버튼. [id]는 안드로이드 알림 동작과 iOS 알림 동작에 같이 써요.
enum ReminderAction {
  start('start', '시작'),
  postpone('postpone', '연기'),
  done('done', '완료');

  const ReminderAction(this.id, this.label);
  final String id;
  final String label;

  /// iOS 알림의 "적어서 미루기"(글자 입력 동작). 처리는 [postpone]과 같아요(적은 말을 읽어요).
  /// iOS는 버튼을 넷까지 보여 줘서 한 번에 미루는 [postpone]을 그대로 두고 이 동작을 따로 붙였어요.
  static const replyId = 'postpone_reply';

  /// 알림에서 받은 동작 ID. 버튼이 아닌 알림 자체를 눌렀거나 모르는 ID면 null.
  static ReminderAction? fromId(String? id) => id == replyId ? postpone : values.where((a) => a.id == id).firstOrNull;
}

/// 휴대폰에 예약해 둘 알림 하나.
class PlannedReminder {
  const PlannedReminder({required this.id, required this.at, required this.title, required this.body, this.taskId});

  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// 알림의 할 일. 버튼(시작 · 연기 · 완료)을 누르면 이 할 일을 찾아요.
  final String? taskId;

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.id == id &&
      other.at == at &&
      other.title == title &&
      other.body == body &&
      other.taskId == taskId;

  @override
  int get hashCode => Object.hash(id, at, title, body, taskId);

  @override
  String toString() => 'PlannedReminder($id, $at, $title, $body, $taskId)';
}

/// "일정이 바뀌었어요" 알림의 번호. 할 일 알림은 이 번호를 쓰지 않아요.
const scheduleChangedNotificationId = 1;

/// iOS는 앱 하나가 예약해 둘 수 있는 알림이 64개라 여유를 두고 줄여요.
const maxPlannedReminders = 60;

/// 가까운 [days]일 동안 시작할, 아직 안 한 할 일마다 시작 시각에 알림 하나.
///
/// iOS 예약 수 제한 때문에 가까운 3일치만 잡고, 앱을 열 때와 백그라운드 작업 때 다시 채워요.
List<PlannedReminder> planReminders({
  required List<StudyTask> tasks,
  required Subject? Function(String? id) subjectOf,
  required DateTime now,
  int days = 3,
}) {
  final until = now.add(Duration(days: days));
  final upcoming = [
    for (final t in tasks)
      if (!t.done && t.start != null && t.start!.isAfter(now) && t.start!.isBefore(until)) t,
  ]..sort((a, b) => a.start!.compareTo(b.start!));
  return [
    for (final t in upcoming.take(maxPlannedReminders))
      PlannedReminder(
        id: reminderIdOf(t.id),
        at: t.start!,
        title: t.title,
        body: [?subjectOf(t.subjectId)?.name, '${Fmt.time(t.start!)}에 시작해요'].join(' · '),
        taskId: t.id,
      ),
  ];
}

/// 할 일 ID로 늘 같은 알림 번호를 만들어요(FNV-1a, 31비트). 0과 1은 피해요.
int reminderIdOf(String taskId) {
  var h = 0x811c9dc5;
  for (final unit in taskId.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  final id = h & 0x7fffffff;
  return id <= scheduleChangedNotificationId ? id + 2 : id;
}

/// 알림에 적은 답을 처리한 결과 알림의 번호. 할 일마다 하나라서, 다시 답하면 앞의 결과 알림을 바꿔요.
int replyResultIdOf(String taskId) => reminderIdOf('reply:$taskId');
