import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter_local_notifications/flutter_local_notifications.dart' show NotificationResponse;
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/reminders.dart';
import '../../domain/replan.dart' as replan;
import '../calendar/calendar_source.dart';
import '../calendar/device_calendar_source.dart';
import '../calendar/schedule_scan.dart';
import '../db/database.dart';
import '../study/study_repository.dart';
import 'device_reminder_scheduler.dart';
import 'reminder_scheduler.dart';

/// 할 일 알림의 버튼(개발 메모 "알림에서 바로 시작 / 연기 / 완료").
///
/// - 시작: 앱을 열고 그 할 일로 타이머를 재요.
/// - 연기: 다음 날, 고정 약속(휴대폰 캘린더 일정 · 앱에서 적은 일정)과 다른 할 일을 피한 빈 시간으로 옮겨요.
/// - 완료: 완료로 표시해요.
///
/// 어느 버튼이든 끝나면 가까운 3일치 알림을 다시 잡아요(연기한 할 일은 새 시각에 다시 울려요).
/// 연기 · 완료는 앱을 열지 않고 처리해요. 앱이 꺼져 있으면 [reminderActionInBackground]가 따로 돌아요.
///
/// 연기했으면 옮긴 자리를 돌려줘요. 할 일이 없거나 이미 끝났으면 아무것도 바꾸지 않아요(알림만 다시 잡아요).
Future<replan.TaskMove?> applyReminderAction({
  required ReminderAction action,
  required String taskId,
  required StudyRepository study,
  required CalendarSource calendar,
  required ReminderScheduler reminders,
  required DateTime now,
}) async {
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  // 알림은 가까운 3일치만 잡아요. 자정 무렵에 눌렀을 수도 있어서 어제부터 찾아요.
  final near = await study.tasksBetween(day(-1), day(reminderWindowDays + 1));
  final task = near.where((t) => t.id == taskId).firstOrNull;
  replan.TaskMove? move;
  if (task != null && !task.done) {
    switch (action) {
      case ReminderAction.start:
        await study.startTimer(subjectId: task.subjectId, taskId: task.id, now: now);
      case ReminderAction.done:
        await study.setTaskDone(task.id, true);
      case ReminderAction.postpone:
        final events = [
          ...await _phoneEvents(calendar, day(-1), day(reminderWindowDays + 2)),
          for (final n in await study.notesBetween(day(-1), day(reminderWindowDays + 1))) ?n.asEvent,
        ];
        move = replan.postponeToNextDay(task, now: now, events: events, tasks: near);
        await study.updateTask(move.moved);
    }
  }
  final subjects = (await study.load(now)).subjects;
  await reminders.replaceAll(await planUpcomingReminders(study: study, subjects: subjects, now: now));
  return move;
}

/// 휴대폰 캘린더 일정. 권한이 없거나 읽지 못하면 빈 목록이에요(앱에서 적은 일정과 다른 할 일은 그래도 피해요).
Future<List<CalendarEvent>> _phoneEvents(CalendarSource calendar, DateTime from, DateTime to) async {
  try {
    if (await calendar.access() != CalendarAccess.granted) return const [];
    return await calendar.read(from, to);
  } catch (e) {
    debugPrint('알림 연기: 캘린더를 읽지 못했어요: $e');
    return const [];
  }
}

/// 앱이 꺼져 있거나 뒤에 있을 때 누른 알림 버튼. 화면 없는 엔진(따로 도는 isolate)에서 불려요.
///
/// 앱을 다시 열면 데이터베이스를 새로 읽어서 바뀐 것이 보여요.
@pragma('vm:entry-point')
void reminderActionInBackground(NotificationResponse response) {
  final action = ReminderAction.fromId(response.actionId);
  final taskId = response.payload;
  if (action == null || taskId == null || taskId.isEmpty) return;
  unawaited(_runInBackground(action, taskId));
}

Future<void> _runInBackground(ReminderAction action, String taskId) async {
  // 이 isolate에서도 데이터베이스 · 캘린더 · 알림 플러그인을 쓸 수 있게 해요.
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await applyReminderAction(
      action: action,
      taskId: taskId,
      study: StudyRepository(db),
      calendar: DeviceCalendarSource(),
      reminders: DeviceReminderScheduler(),
      now: DateTime.now(),
    );
  } catch (e, st) {
    debugPrint('알림 버튼을 처리하지 못했어요: $e\n$st');
  } finally {
    await db.close();
  }
}
