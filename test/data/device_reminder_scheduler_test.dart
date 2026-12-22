import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/reminders/device_reminder_scheduler.dart';
import 'package:study_planner/domain/reminders.dart';
import 'package:study_planner/domain/reminder_reply.dart';

void main() {
  test('할 일 알림 버튼은 셋(시작 · 연기 · 완료)이고, 연기를 누르면 답장 칸이 열려요', () {
    final actions = DeviceReminderScheduler.taskChannel.actions!;
    // 안드로이드 알림은 버튼을 셋까지만 보여 줘요.
    expect(actions.map((a) => a.id), [ReminderAction.start.id, ReminderAction.postpone.id, ReminderAction.done.id]);

    final postpone = actions[1];
    expect(postpone.inputs, hasLength(1));
    final input = postpone.inputs.single;
    expect(input.allowFreeFormInput, isTrue);
    expect(input.label, DeviceReminderScheduler.replyHint);
    expect(input.choices, DeviceReminderScheduler.replyChoices);

    // 시작 · 완료는 지금처럼 한 번에 눌러요.
    expect(actions[0].inputs, isEmpty);
    expect(actions[2].inputs, isEmpty);
  });

  test('iOS는 한 번에 미루는 연기를 그대로 두고 "적어서 미루기"를 따로 붙여요(처리는 연기와 같아요)', () {
    final actions = DeviceReminderScheduler.iosTaskActions;
    expect(actions.map((a) => a.identifier), [
      ReminderAction.start.id,
      ReminderAction.postpone.id,
      ReminderAction.replyId,
      ReminderAction.done.id,
    ]);
    expect(actions.map((a) => a.type.name), ['plain', 'plain', 'text', 'plain']);
    expect(ReminderAction.fromId(ReminderAction.replyId), ReminderAction.postpone);
    expect(ReminderAction.fromId(ReminderAction.postpone.id), ReminderAction.postpone);
  });

  test('바로 고르는 답과 안내 예시는 모두 읽을 수 있는 답이에요', () {
    final now = DateTime(2026, 12, 2, 15, 55);
    final examples = [
      ...DeviceReminderScheduler.replyChoices,
      // 안내 문구 "언제로? 30분 뒤 · 4시 · 내일"의 예시들.
      ...DeviceReminderScheduler.replyHint.split('?').last.split('·').map((s) => s.trim()),
    ];
    for (final text in examples) {
      expect(parseReminderReply(text, now: now), isNot(isA<ReplyUnknown>()), reason: text);
    }
  });
}
