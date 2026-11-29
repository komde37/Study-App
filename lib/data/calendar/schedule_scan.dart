import 'package:material_ui/material_ui.dart';

import '../../domain/focus_window.dart';
import '../../domain/models.dart';
import '../../domain/reminders.dart';
import '../../domain/schedule_changes.dart';
import '../../domain/study_stats.dart';
import '../study/study_repository.dart';
import 'calendar_source.dart';

/// 일정 변경은 오늘부터 이만큼(오늘 포함)만 확인해요.
const scheduleWindowDays = 7;

/// 할 일 알림은 가까운 이만큼만 예약해요(iOS 예약 수 제한).
const reminderWindowDays = 3;

/// 캘린더를 한 번 읽은 결과.
class ScheduleScan {
  const ScheduleScan({required this.events, required this.changes});

  /// 이번 주 월요일부터 다음 주 일요일까지의 일정. 홈과 캘린더 탭에서 날짜를 눌러도 보이게 넓게 읽어요.
  final List<CalendarEvent> events;

  /// 일정에 붙은 할 일 중 일정이 바뀐 것.
  final List<ScheduleChange> changes;
}

/// 캘린더를 다시 읽고, 일정에 붙은 할 일과 비교해요. 앱과 백그라운드 작업이 같이 써요.
///
/// 캘린더 권한이 있을 때만 불러요.
Future<ScheduleScan> scanSchedule({
  required CalendarSource calendar,
  required StudyRepository study,
  required DateTime now,
  FocusWindow? focus,
}) async {
  final today = DateTime(now.year, now.month, now.day);
  final windowEnd = DateTime(today.year, today.month, today.day + scheduleWindowDays);
  final weekStart = weekStartOf(now);
  // 홈과 캘린더 탭에 보여 줄 이번 주와 다음 주 일정. 변경 확인 범위(오늘+7일)도 이 안에 들어가요.
  final events = await calendar.read(weekStart, DateTime(weekStart.year, weekStart.month, weekStart.day + plannedDays));

  final linked = [
    for (final t in await study.tasksBetween(today, DateTime(windowEnd.year, windowEnd.month, windowEnd.day - 1)))
      if (t.link != null && !t.done) t,
  ];

  // 7일 안에서 못 찾은 일반 일정은 ID로 한 번 더 찾아요(멀리 옮겨졌을 수 있어요).
  // 찾다가 실패하면 없어졌다고 잘못 말하지 않도록 그 할 일은 이번에 묻지 않아요.
  final lookup = <String, CalendarEvent?>{};
  final skip = <String>{};
  for (final t in linked) {
    final link = t.link!;
    if (matchLinkedEvent(link, events) != null || link.eventId.contains('@')) continue;
    try {
      lookup[link.eventId] = await calendar.find(link.eventId);
    } catch (e) {
      debugPrint('일정을 다시 찾지 못했어요: $e');
      skip.add(t.id);
    }
  }

  final changes = detectScheduleChanges(
    tasks: [
      for (final t in linked)
        if (!skip.contains(t.id)) t,
    ],
    events: events,
    from: today,
    to: windowEnd,
    now: now,
    focus: focus,
    lookup: lookup,
  );
  return ScheduleScan(events: events, changes: changes);
}

/// 가까운 3일치 할 일로 알림 계획을 만들어요. 이번 주 밖(다음 주 월요일 등)도 읽어요.
Future<List<PlannedReminder>> planUpcomingReminders({
  required StudyRepository study,
  required List<Subject> subjects,
  required DateTime now,
}) async {
  final today = DateTime(now.year, now.month, now.day);
  final tasks = await study.tasksBetween(today, DateTime(today.year, today.month, today.day + reminderWindowDays));
  return planReminders(
    tasks: tasks,
    subjectOf: (id) => subjects.where((s) => s.id == id).firstOrNull,
    now: now,
    days: reminderWindowDays,
  );
}
