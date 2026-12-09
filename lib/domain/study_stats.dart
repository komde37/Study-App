import 'models.dart';

/// 타이머 기록으로 계산하는 값들. 화면과 데이터베이스 없이 테스트할 수 있게 따로 둬요.

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime _nextDay(DateTime d) => DateTime(d.year, d.month, d.day + 1);

/// [day] 하루 동안 분류별로 잰 분(반올림). 분류 없이 잰 기록은 빼요.
Map<String, int> studiedMinutesOn(DateTime day, List<StudySession> sessions, DateTime now) {
  final from = _day(day);
  final to = _nextDay(from);
  final totals = <String, double>{};
  for (final s in sessions) {
    final m = s.minutesWithin(from, to, now);
    final id = s.subjectId;
    if (m > 0 && id != null) totals[id] = (totals[id] ?? 0) + m;
  }
  return {for (final e in totals.entries) e.key: e.value.round()};
}

/// 최근 [days]일(오늘 포함) 공부 시간을 시간대(0~23시)별로 합친 분. 집중 시간대 계산에 써요.
List<int> focusMinutesByHour(List<StudySession> sessions, DateTime now, {int days = 28}) {
  final today = _day(now);
  final first = DateTime(today.year, today.month, today.day - (days - 1));
  final totals = List<double>.filled(24, 0);
  for (var d = first; !d.isAfter(today); d = _nextDay(d)) {
    for (var h = 0; h < 24; h++) {
      final from = DateTime(d.year, d.month, d.day, h);
      final to = DateTime(d.year, d.month, d.day, h + 1);
      for (final s in sessions) {
        totals[h] += s.minutesWithin(from, to, now);
      }
    }
  }
  return [for (final m in totals) m.round()];
}

/// [weekStart](월요일)부터 7일, 날마다 공부 시간 / 하루 목표(0~1). 아직 오지 않은 날은 0.
///
/// [adjustByDay]는 컨디션 제안을 받아들여 그날만 늘리거나 줄인 분이에요.
List<double> weekProgress(
  List<StudySession> sessions,
  DateTime weekStart,
  int dailyGoalMinutes,
  DateTime now, {
  Map<DateTime, int> adjustByDay = const {},
}) {
  final start = _day(weekStart);
  return [
    for (var i = 0; i < 7; i++)
      () {
        final d = DateTime(start.year, start.month, start.day + i);
        final goal = dailyGoalMinutes + (adjustByDay[d] ?? 0);
        if (d.isAfter(now) || goal <= 0) return 0.0;
        final total = sessions.fold<double>(0, (sum, s) => sum + s.minutesWithin(d, _nextDay(d), now));
        return (total / goal).clamp(0.0, 1.0);
      }(),
  ];
}

/// 월요일 0시.
DateTime weekStartOf(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - 1));
