import 'focus_window.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// 그날 공부한 분(타이머 기록 합계).
int studyMinutesOn(Iterable<FocusSession> sessions, DateTime day) => sessions
    .where((s) => _sameDay(s.start, day))
    .fold(0, (sum, s) => sum + s.minutes);

/// 주간 날짜 링: 월~일 각 날의 공부 시간 / 하루 목표(0~1).
List<double> weekProgress(
  Iterable<FocusSession> sessions,
  DateTime monday,
  int dailyGoalMinutes,
) => List.generate(7, (i) {
  if (dailyGoalMinutes <= 0) return 0.0;
  final day = DateTime(monday.year, monday.month, monday.day + i);
  return (studyMinutesOn(sessions, day) / dailyGoalMinutes).clamp(0.0, 1.0);
});

/// 과목별 진행: 오늘 그 과목 공부 시간 / 과목 하루 목표(0~1).
/// 목표가 0인 과목은 1(다 했음)로 봐요.
Map<String, double> subjectProgress(
  Iterable<FocusSession> sessions,
  DateTime day,
  Map<String, int> goalMinutesBySubject,
) {
  final studied = <String, int>{};
  for (final s in sessions) {
    if (_sameDay(s.start, day)) {
      studied[s.subjectId] = (studied[s.subjectId] ?? 0) + s.minutes;
    }
  }
  return {
    for (final e in goalMinutesBySubject.entries)
      e.key: e.value <= 0
          ? 1.0
          : ((studied[e.key] ?? 0) / e.value).clamp(0.0, 1.0),
  };
}
