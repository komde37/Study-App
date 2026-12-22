import 'focus_window.dart';
import 'models.dart';

/// 시작 시각이 지난 할 일이 "지금 할 일"로 남는 가장 긴 시간. 그 전에 다음 일정이 시작되면 거기까지예요.
const nowGrace = Duration(minutes: 30);

/// 시각이 있는 할 일이 "지금 할 일"일 수 있는 끝 시각.
///
/// 시작하고 [nowGrace]가 지나거나, 그 전에 다음 일정(시각이 더 늦은 다른 할 일, 앱 일정, 캘린더 일정)이
/// 시작되면 끝나요. 그 뒤에도 안 한 할 일은 놓친 할 일이에요("밀린 할 일", 다시 배치할 것).
/// 종일 일정과 24시간 넘는 일정(여행, 캠프)은 다음 일정으로 보지 않아요([CalendarEvent.contains]와 같은 기준).
/// 시각이 없는 할 일은 null.
DateTime? nowWindowEnd(StudyTask task, {required List<StudyTask> tasks, required List<CalendarEvent> events}) {
  final start = task.start;
  if (start == null) return null;
  var end = start.add(nowGrace);
  void cut(DateTime next) {
    if (next.isAfter(start) && next.isBefore(end)) end = next;
  }

  for (final t in tasks) {
    if (t.id != task.id && t.start != null) cut(t.start!);
  }
  for (final e in events) {
    if (!e.allDay && e.end.difference(e.start) < const Duration(hours: 24)) cut(e.start);
  }
  return end;
}

/// 안 한 할 일인데 "지금 할 일"일 수 있는 시간([nowWindowEnd])이 지났는지. 시각이 없거나 한 할 일은 false.
bool isMissedNow(
  StudyTask task, {
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  required DateTime now,
}) {
  if (task.done) return false;
  final end = nowWindowEnd(task, tasks: tasks, events: events);
  return end != null && !now.isBefore(end);
}

/// "지금 할 일" 고르기.
///
/// 1. 완료한 할 일과, 시작 시각이 캘린더 일정과 겹치는 할 일은 빼요.
/// 2. 놓친 할 일([isMissedNow])은 다른 할 일이 있으면 고르지 않아요. 다음 일정 시각이 되면 넘어가요.
/// 3. 지금이 집중 시간대면 오늘 목표 대비 가장 뒤처진 분류의 할 일을 먼저 골라요.
/// 4. 아니면 시작 시각 순서(지금 시작할 것 → 가장 가까운 것), 그다음 시간 정하지 않은 할 일이에요.
/// 5. 놓친 할 일만 남았으면 가장 최근에 놓친 것이에요(카드에 "지남"으로 보여요).
StudyTask? pickNowTask({
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  required DateTime now,
  required FocusWindow? focus,
  required Map<String, double> progressBySubject,
}) {
  final open = tasks.where((t) {
    if (t.done) return false;
    final s = t.start;
    if (s == null) return true;
    return !events.any((e) => e.contains(s));
  }).toList();
  if (open.isEmpty) return null;

  final live = [
    for (final t in open)
      if (!isMissedNow(t, tasks: tasks, events: events, now: now)) t,
  ];
  if (live.isEmpty) {
    // 모두 시각이 있는 할 일이라 시작 시각이 있어요. 같은 시각이면 앞에 있는 것.
    return open.reduce((best, t) => t.start!.isAfter(best.start!) ? t : best);
  }

  int byTime(StudyTask a, StudyTask b) {
    final sa = a.start, sb = b.start;
    if (sa == null && sb == null) return 0;
    if (sa == null) return 1;
    if (sb == null) return -1;
    return sa.compareTo(sb);
  }

  final inFocus = focus != null && focus.containsHour(now.hour);
  final sorted = [...live]
    ..sort((a, b) {
      if (inFocus) {
        final pa = progressBySubject[a.subjectId] ?? 1;
        final pb = progressBySubject[b.subjectId] ?? 1;
        final c = pa.compareTo(pb);
        if (c != 0) return c;
      }
      return byTime(a, b);
    });
  return sorted.first;
}
