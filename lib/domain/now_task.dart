import 'focus_window.dart';
import 'models.dart';

/// "지금 할 일" 고르기.
///
/// 1. 완료한 할 일과, 시작 시각이 캘린더 일정과 겹치는 할 일은 빼요.
/// 2. 지금이 집중 시간대면 오늘 목표 대비 가장 뒤처진 과목의 할 일을 먼저 골라요.
/// 3. 아니면 지금부터 가장 가까운 할 일, 그다음 시간 정하지 않은 할 일 순서예요.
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

  // 오늘 안 지난 것: 시작 시각이 지금보다 30분 이상 지나지 않은 할 일.
  final cutoff = now.subtract(const Duration(minutes: 30));
  bool upcoming(StudyTask t) => t.start == null || !t.start!.isBefore(cutoff);
  final candidates = open.where(upcoming).toList();
  final pool = candidates.isEmpty ? open : candidates;

  int byTime(StudyTask a, StudyTask b) {
    final sa = a.start, sb = b.start;
    if (sa == null && sb == null) return 0;
    if (sa == null) return 1;
    if (sb == null) return -1;
    return sa.compareTo(sb);
  }

  final inFocus = focus != null && focus.containsHour(now.hour);
  final sorted = [...pool]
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
