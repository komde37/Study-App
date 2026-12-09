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

/// [day] 하루 동안 타이머로 잰 분(반올림): 분류가 있든 없든 모두 더해요("오늘 집중").
int focusedMinutesOn(DateTime day, List<StudySession> sessions, DateTime now) {
  final from = _day(day);
  final to = _nextDay(from);
  return sessions.fold<double>(0, (sum, s) => sum + s.minutesWithin(from, to, now)).round();
}

/// 최근 [days]일(오늘 포함) 타이머로 잰 시간을 시간대(0~23시)별로 합친 분. 집중 시간대 계산에 써요.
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

/// 월요일 0시.
DateTime weekStartOf(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - 1));
