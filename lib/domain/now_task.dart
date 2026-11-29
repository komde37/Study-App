import 'focus_window.dart';
import 'models.dart';

/// "지금 할 일" 타일에 띄울 할 일과, 집중 시간대 규칙으로 골랐는지 여부.
class NowPick {
  const NowPick(this.task, {required this.byFocus});

  final StudyTask task;
  final bool byFocus;
}

/// 개발 준비서의 "지금 할 일" 규칙이에요.
///
/// 1. 캘린더 일정과 겹치는 할 일과 끝낸 할 일은 빼요.
/// 2. 지금이 집중 시간대면 목표 대비 가장 뒤처진 과목([subjectProgress]가 가장 낮은 과목)을 먼저.
/// 3. 아니면 지금 이후(진행 중 포함) 가장 가까운 할 일.
/// 4. 남은 게 모두 지난 시각이면 가장 이른 미완료 할 일.
NowPick? pickNowTask({
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  required int nowMinute,
  FocusWindow? focus,
  Map<String, double> subjectProgress = const {},
}) {
  bool overlapsEvent(StudyTask t) => events.any(
    (e) => t.startMinute < e.endMinute && e.startMinute < t.endMinute,
  );

  final candidates = tasks.where((t) => !t.done && !overlapsEvent(t)).toList()
    ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  if (candidates.isEmpty) return null;

  final remaining = candidates.where((t) => t.endMinute > nowMinute).toList();

  if (focus != null &&
      focus.containsMinute(nowMinute) &&
      remaining.isNotEmpty) {
    final byProgress = [...remaining]
      ..sort((a, b) {
        final pa = subjectProgress[a.subjectId] ?? 1.0;
        final pb = subjectProgress[b.subjectId] ?? 1.0;
        final c = pa.compareTo(pb);
        return c != 0 ? c : a.startMinute.compareTo(b.startMinute);
      });
    return NowPick(byProgress.first, byFocus: true);
  }

  if (remaining.isNotEmpty) return NowPick(remaining.first, byFocus: false);
  return NowPick(candidates.first, byFocus: false);
}
