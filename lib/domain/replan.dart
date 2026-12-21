import 'models.dart';
import 'now_task.dart';

/// 계획이 틀어졌을 때 할 일을 다시 놓는 규칙.
///
/// - 고정 약속(캘린더 일정)은 움직이지 않아요. 할 일만 그 사이 빈 시간으로 옮겨요.
/// - 할 일에는 길이가 없어서 한 개가 [taskBlock]만큼 자리를 차지한다고 봐요.
/// - 빈 시간은 하루 [dayOpenHour]시 ~ [dayCloseHour]시 안에서 [slotStep] 간격으로 찾아요.

/// 할 일 하나가 차지한다고 보는 시간.
const taskBlock = Duration(hours: 1);

/// 빈 시간을 찾는 하루 범위(이 시각부터 이 시각까지 끝나야 해요).
const dayOpenHour = 8;
const dayCloseHour = 23;

/// 빈 시간 후보 간격.
const slotStep = Duration(minutes: 30);

/// 막힌 시간 하나.
class Busy {
  const Busy(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool overlaps(DateTime s, DateTime e) => s.isBefore(end) && start.isBefore(e);

  @override
  String toString() => 'Busy($start, $end)';
}

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// [day]에 막힌 시간: 시각이 있는 캘린더 일정(종일·24시간 넘는 일정은 빼요)과,
/// 시각이 정해진 안 한 할 일([except]의 할 일은 빼요).
List<Busy> busyOn(
  DateTime day, {
  required List<CalendarEvent> events,
  required List<StudyTask> tasks,
  Set<String> except = const {},
}) {
  final from = _dayOf(day);
  final to = DateTime(from.year, from.month, from.day + 1);
  return [
    for (final e in events)
      if (!e.allDay &&
          e.end.difference(e.start) < const Duration(hours: 24) &&
          e.start.isBefore(to) &&
          e.end.isAfter(from))
        Busy(e.start, e.end),
    for (final t in tasks)
      if (!t.done && t.start != null && !except.contains(t.id) && _dayOf(t.start!) == from)
        Busy(t.start!, t.start!.add(taskBlock)),
  ];
}

/// [t]를 [step] 단위로 올려요(14:10 → 14:30). 이미 맞으면 그대로.
DateTime roundUpTo(DateTime t, Duration step) {
  final minutes = t.hour * 60 + t.minute + (t.second > 0 || t.millisecond > 0 || t.microsecond > 0 ? 1 : 0);
  final s = step.inMinutes;
  final up = (minutes + s - 1) ~/ s * s;
  return DateTime(t.year, t.month, t.day, 0, up);
}

/// [day]에서 [length]만큼 비어 있는 시작 시각. 없으면 null.
///
/// [prefer]가 있으면 그 시각에 가장 가까운 빈 시간(같은 거리면 이른 쪽), 없으면 가장 이른 빈 시간이에요.
/// [notBefore]보다 이른 시각은 고르지 않아요(오늘 다시 놓을 때 "지금 이후").
DateTime? freeSlot({
  required DateTime day,
  required List<Busy> busy,
  DateTime? prefer,
  DateTime? notBefore,
  Duration length = taskBlock,
}) {
  final d = _dayOf(day);
  final close = DateTime(d.year, d.month, d.day, dayCloseHour);
  var first = DateTime(d.year, d.month, d.day, dayOpenHour);
  if (notBefore != null && notBefore.isAfter(first)) first = roundUpTo(notBefore, slotStep);
  bool fits(DateTime s) => !s.isBefore(first) && !s.add(length).isAfter(close);
  bool free(DateTime s) => !busy.any((b) => b.overlaps(s, s.add(length)));

  if (prefer != null && fits(prefer) && free(prefer)) return prefer;
  DateTime? best;
  for (var s = first; fits(s); s = s.add(slotStep)) {
    if (!free(s)) continue;
    if (prefer == null) return s;
    if (best == null || s.difference(prefer).abs() < best.difference(prefer).abs()) best = s;
  }
  return best;
}

/// 할 일 하나를 옮기는 계획.
class TaskMove {
  const TaskMove({required this.task, required this.day, this.start});

  /// 옮기기 전 할 일.
  final StudyTask task;

  /// 옮길 날(0시).
  final DateTime day;

  /// 옮길 시각. null이면 시간 없이.
  final DateTime? start;

  /// 다른 날로 옮기는지.
  bool get changesDay => task.onDay != day;

  /// 옮긴 뒤의 할 일. 다른 날로 가면 처음 날짜를 기억하고([StudyTask.movedFrom]),
  /// 캘린더 일정과의 연결은 끊어요(그 일정의 날을 떠나니까요).
  StudyTask get moved => task.moveTo(day: day, start: start);

  @override
  bool operator ==(Object other) =>
      other is TaskMove && other.task.id == task.id && other.day == day && other.start == start;

  @override
  int get hashCode => Object.hash(task.id, day, start);

  @override
  String toString() => 'TaskMove(${task.title} → $day $start)';
}

/// 연기: 다음 날, 원래 시각에 가장 가까운 빈 시간으로 옮겨요. 고정 약속과 다른 할 일을 피해요.
///
/// - 지난 날의 할 일이면 내일로 가요(다음 날이 이미 지났으니까요).
/// - 시각이 없던 할 일은 시간 없이 다음 날로 가요.
/// - 다음 날에 빈 시간이 없으면 시간 없이 다음 날로 가요(알림 없이 목록에 남아요).
TaskMove postponeToNextDay(
  StudyTask task, {
  required DateTime now,
  required List<CalendarEvent> events,
  required List<StudyTask> tasks,
}) {
  final today = _dayOf(now);
  final from = task.onDay ?? today;
  final base = from.isBefore(today) ? today : from;
  return postponeToDay(task, DateTime(base.year, base.month, base.day + 1), events: events, tasks: tasks);
}

/// [day]로, 원래 시각에 가장 가까운 빈 시간으로 옮겨요(알림 답장 "금요일"처럼 날만 정했을 때).
/// 시각이 없던 할 일이나 그 날 빈 시간이 없으면 시간 없이 옮겨요.
TaskMove postponeToDay(
  StudyTask task,
  DateTime day, {
  required List<CalendarEvent> events,
  required List<StudyTask> tasks,
}) {
  final start = task.start;
  if (start == null) return TaskMove(task: task, day: day);
  final slot = freeSlot(
    day: day,
    busy: busyOn(day, events: events, tasks: tasks, except: {task.id}),
    prefer: DateTime(day.year, day.month, day.day, start.hour, start.minute),
  );
  return TaskMove(task: task, day: day, start: slot);
}

/// 오늘의 밀린 할 일: 안 한 할 일 중 "지금 할 일"일 수 있는 시간이 지난 것. 시작 시각 순서.
///
/// "지금 할 일" 고르기와 같은 기준([isMissedNow])이에요. 시작하고 [nowGrace]가 지났거나,
/// 그 전에 다음 일정(다른 할 일, 앱 일정, 캘린더 일정)이 시작됐으면 밀린 할 일이에요.
List<StudyTask> overdueToday(List<StudyTask> tasks, DateTime now, {required List<CalendarEvent> events}) {
  final today = _dayOf(now);
  return [
    for (final t in tasks)
      if (t.onDay == today && isMissedNow(t, tasks: tasks, events: events, now: now)) t,
  ]..sort((a, b) => a.start!.compareTo(b.start!));
}

/// 남은 일 다시 배치: 밀린 할 일을 앞에서부터 오늘 지금 이후의 빈 시간에 하나씩 놓아요.
/// 캘린더 일정과 아직 안 지난 할 일은 그대로 두고 피해요. 오늘 자리가 모자라면 [postponeToNextDay]처럼 다음 날로.
List<TaskMove> replanRemaining({
  required DateTime now,
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
}) {
  final today = _dayOf(now);
  final late = overdueToday(tasks, now, events: events);
  final ids = {for (final t in late) t.id};
  final placed = [
    for (final t in tasks)
      if (!ids.contains(t.id)) t,
  ];
  final moves = <TaskMove>[];
  for (final t in late) {
    final slot = freeSlot(
      day: today,
      busy: busyOn(today, events: events, tasks: placed),
      notBefore: now,
    );
    final move = slot != null
        ? TaskMove(task: t, day: today, start: slot)
        : postponeToNextDay(t, now: now, events: events, tasks: placed);
    moves.add(move);
    placed.add(move.moved);
  }
  return moves;
}

/// 못 한 일 한 번에 다음 날로(하루 회고): [late]를 앞에서부터 [postponeToNextDay]처럼 옮기되,
/// 먼저 옮긴 할 일의 자리도 피해요.
List<TaskMove> postponeAll(
  List<StudyTask> late, {
  required DateTime now,
  required List<CalendarEvent> events,
  required List<StudyTask> tasks,
}) {
  final ids = {for (final t in late) t.id};
  final placed = [
    for (final t in tasks)
      if (!ids.contains(t.id)) t,
  ];
  final sorted = [...late]
    ..sort((a, b) {
      final sa = a.start, sb = b.start;
      if (sa == null || sb == null) return sa == null ? (sb == null ? 0 : 1) : -1;
      return sa.compareTo(sb);
    });
  final moves = <TaskMove>[];
  for (final t in sorted) {
    final move = postponeToNextDay(t, now: now, events: events, tasks: placed);
    moves.add(move);
    placed.add(move.moved);
  }
  return moves;
}
