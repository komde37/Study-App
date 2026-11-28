import 'focus_window.dart';
import 'models.dart';

/// 일정이 바뀌어서 할 일을 어떻게 할지 물어볼 것 하나.
sealed class ScheduleChange {
  const ScheduleChange(this.task);

  /// 일정에 붙은 할 일. 시작 시각과 [StudyTask.link]가 있어요.
  final StudyTask task;

  /// 고를 수 있는 것. 첫 번째가 기본으로 골라 둔 것이에요.
  List<ChangeChoice> get choices;

  /// 같은 변경을 두 번 알리지 않으려고 비교하는 값.
  String get key;
}

/// 일정 시각이 바뀌었어요.
final class EventMoved extends ScheduleChange {
  const EventMoved(super.task, {required this.event, required this.followStart, this.nextDayStart});

  /// 바뀐 뒤의 일정.
  final CalendarEvent event;

  /// 일정을 따라가면 할 일이 시작할 시각(일정 시작 기준 같은 차이).
  final DateTime followStart;

  /// 따라가면 늦은 밤이 돼서, 다음 날로 옮기자고 할 때의 시각.
  final DateTime? nextDayStart;

  bool get lateNight => nextDayStart != null;

  @override
  List<ChangeChoice> get choices => [if (lateNight) ChangeChoice.nextDay, ChangeChoice.follow, ChangeChoice.keep];

  @override
  String get key => '${task.id}>${event.start.toIso8601String()}';
}

/// 붙어 있던 일정을 캘린더에서 찾을 수 없어요(지워졌거나 7일 밖으로 옮겨졌어요).
final class EventGone extends ScheduleChange {
  const EventGone(super.task);

  @override
  List<ChangeChoice> get choices => const [ChangeChoice.keep, ChangeChoice.delete];

  @override
  String get key => '${task.id}>gone';
}

enum ChangeChoice {
  /// 일정을 따라 같은 차이만큼 옮겨요.
  follow,

  /// 다음 날 집중 시간대로 옮기고 일정 연결은 끊어요.
  nextDay,

  /// 할 일 시각은 그대로 둬요. 옮겨진 일정에는 계속 붙어 있어요.
  keep,

  /// 할 일을 지워요.
  delete,
}

/// 여러 변경을 한 번에 비교하는 값. 비어 있으면 빈 글자예요.
String changesSignature(List<ScheduleChange> changes) => ([for (final c in changes) c.key]..sort()).join('|');

/// 이 시각부터는 늦은 밤이에요(포함).
const lateNightHour = 22;

/// 이 시각 전까지는 아직 밤이에요(새벽).
const earlyMorningHour = 5;

bool isLateNight(DateTime t) => t.hour >= lateNightHour || t.hour < earlyMorningHour;

/// 일정에 붙은 할 일과 지금 캘린더를 비교해서 바뀐 것을 찾아요.
///
/// [events]는 [from]~[to] 사이를 다시 읽은 일정이에요. 그 안에 있던 일정에 붙은,
/// 아직 안 한 할 일만 봐요. 일정을 이 목록에서 못 찾으면 [lookup]에서 한 번 더 찾아요
/// (7일 밖으로 옮겨진 일정). 거기도 없으면 없어진 것으로 봐요.
List<ScheduleChange> detectScheduleChanges({
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  required DateTime from,
  required DateTime to,
  required DateTime now,
  FocusWindow? focus,
  Map<String, CalendarEvent?> lookup = const {},
}) {
  final changes = <ScheduleChange>[];
  for (final t in tasks) {
    final link = t.link;
    final start = t.start;
    if (t.done || link == null || start == null) continue;
    if (link.eventStart.isBefore(from) || !link.eventStart.isBefore(to)) continue;
    // 일정도 할 일도 다 지난 건 묻지 않아요.
    if (link.eventStart.isBefore(now) && start.isBefore(now)) continue;

    final event = matchLinkedEvent(link, events) ?? lookup[link.eventId];
    if (event == null) {
      changes.add(EventGone(t));
      continue;
    }
    if (event.start == link.eventStart) continue;

    final followStart = event.start.add(start.difference(link.eventStart));
    final pushedLate = isLateNight(followStart) && followStart.isAfter(start);
    changes.add(
      EventMoved(
        t,
        event: event,
        followStart: followStart,
        nextDayStart: pushedLate ? nextDaySlot(followStart, original: start, focus: focus) : null,
      ),
    );
  }
  changes.sort((a, b) => a.task.start!.compareTo(b.task.start!));
  return changes;
}

/// 붙어 있던 일정을 찾아요.
///
/// 1. 같은 ID. 반복 일정이 아니면 옮겨져도 ID가 그대로예요.
/// 2. 반복 일정의 회차는 옮기면 ID가 바뀌어서, 같은 반복 일정 중 원래 시각과 12시간 안에서 가장 가까운 회차.
CalendarEvent? matchLinkedEvent(EventLink link, List<CalendarEvent> events) {
  for (final e in events) {
    if (e.id == link.eventId) return e;
  }
  if (!link.eventId.contains('@')) return null;
  CalendarEvent? best;
  Duration? bestGap;
  for (final e in events) {
    if (e.allDay || e.seriesId != link.seriesId) continue;
    final gap = e.start.difference(link.eventStart).abs();
    if (gap > const Duration(hours: 12)) continue;
    if (bestGap == null || gap < bestGap) {
      best = e;
      bestGap = gap;
    }
  }
  return best;
}

/// 늦은 밤으로 밀린 할 일을 옮길 다음 날 시각.
///
/// 집중 시간대가 있으면 그 시작 시각, 없으면 원래 할 일 시각(그것도 밤이면 오전 9시).
/// 새벽(0~5시)으로 밀렸으면 그날 아침이 "다음 날"이에요.
DateTime nextDaySlot(DateTime late, {required DateTime original, FocusWindow? focus}) {
  final base = late.hour < earlyMorningHour ? late : late.add(const Duration(days: 1));
  final day = DateTime(base.year, base.month, base.day);
  final f = focus;
  if (f != null && f.startHour >= earlyMorningHour && f.startHour < lateNightHour) {
    return DateTime(day.year, day.month, day.day, f.startHour);
  }
  if (!isLateNight(original)) {
    return DateTime(day.year, day.month, day.day, original.hour, original.minute);
  }
  return DateTime(day.year, day.month, day.day, 9);
}
