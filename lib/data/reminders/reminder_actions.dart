import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter_local_notifications/flutter_local_notifications.dart' show NotificationResponse;
import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/reminder_reply.dart';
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
/// 연기에는 카톡 답장처럼 적을 수 있어요([reply], 읽는 규칙은 [parseReminderReply]). "30분 뒤", "4시",
/// "내일 9시", "금요일", "완료", "시작"처럼 적으면 그대로 하고, 어떻게 했는지 알림으로 알려 줘요.
/// 비어 있거나 "연기"면 버튼 연기와 같아요. 읽지 못하면 아무것도 바꾸지 않고 버튼이 있는 알림으로 다시 물어요.
///
/// 옮겼으면 옮긴 자리를 돌려줘요. 할 일이 없거나 이미 끝났으면 아무것도 바꾸지 않아요(알림만 다시 잡아요).
Future<replan.TaskMove?> applyReminderAction({
  required ReminderAction action,
  required String taskId,
  required StudyRepository study,
  required CalendarSource calendar,
  required ReminderScheduler reminders,
  required DateTime now,
  String? reply,
}) async {
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  // 알림은 가까운 3일치만 잡아요. 자정 무렵에 눌렀을 수도 있어서 어제부터 찾아요.
  final near = await study.tasksBetween(day(-1), day(reminderWindowDays + 1));
  final task = near.where((t) => t.id == taskId).firstOrNull;
  replan.TaskMove? move;
  String? result;
  var retry = false;
  if (task != null && !task.done) {
    final written = action == ReminderAction.postpone && reply != null && reply.trim().isNotEmpty;
    final answer = action == ReminderAction.postpone ? parseReminderReply(reply ?? '', now: now) : null;

    Future<List<CalendarEvent>> fixed(DateTime to) async => [
      ...await _phoneEvents(calendar, day(-1), to.add(const Duration(days: 1))),
      for (final n in await study.notesBetween(day(-1), to)) ?n.asEvent,
    ];
    Future<List<StudyTask>> around(DateTime to) async =>
        to.isAfter(day(reminderWindowDays + 1)) ? await study.tasksBetween(day(-1), to) : near;

    switch ((action, answer)) {
      case (ReminderAction.start, _) || (_, ReplyStart()):
        await study.startTimer(subjectId: task.subjectId, taskId: task.id, now: now);
        result = '타이머를 시작했어요';
      case (ReminderAction.done, _) || (_, ReplyDone()):
        await study.setTaskDone(task.id, true);
        result = '완료로 표시했어요';
      case (_, ReplyMove(day: final on, :final start)):
        final to = DateTime(on.year, on.month, on.day + 1);
        move = start != null
            ? replan.TaskMove(task: task, day: on, start: start)
            : replan.postponeToDay(task, on, events: await fixed(to), tasks: await around(to));
        await study.updateTask(move.moved);
        result = '옮겼어요 · ${_where(move, today)}';
      case (_, ReplyUnknown()):
        result = '"${reply!.trim()}" — 읽지 못했어요. 예: 30분 뒤 · 4시 · 내일 · 완료';
        retry = true;
      case (_, ReplyPast()):
        result = '"${reply!.trim()}" — 이미 지난 때예요. 예: 30분 뒤 · 4시 · 내일 · 완료';
        retry = true;
      case (_, ReplyNextDay()) || (_, null):
        move = replan.postponeToNextDay(task, now: now, events: await fixed(day(reminderWindowDays + 1)), tasks: near);
        await study.updateTask(move.moved);
        result = '옮겼어요 · ${_where(move, today)}';
    }
    // 버튼만 눌렀으면(적지 않았으면) 결과 알림 없이 끝내요. 예전처럼요.
    if (!written) result = null;
  }
  final subjects = (await study.load(now)).subjects;
  await reminders.replaceAll(await planUpcomingReminders(study: study, subjects: subjects, now: now));
  if (task != null && result != null) {
    await reminders.showReplyResult(taskId: task.id, title: task.title, body: result, retry: retry);
  }
  return move;
}

/// 옮긴 자리: "16:25", "내일 9:00", "12월 4일 14:00", 시각이 없으면 "내일", "12월 4일".
String _where(replan.TaskMove move, DateTime today) {
  final start = move.start;
  return start == null ? Fmt.dayName(move.day, today) : Fmt.when(start, today);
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
  unawaited(_runInBackground(action, taskId, response.input));
}

Future<void> _runInBackground(ReminderAction action, String taskId, String? reply) async {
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
      reply: reply,
    );
  } catch (e, st) {
    debugPrint('알림 버튼을 처리하지 못했어요: $e\n$st');
  } finally {
    await db.close();
  }
}
