/// 타이머로 기록한 집중 한 번.
class FocusSession {
  const FocusSession({
    required this.start,
    required this.minutes,
    this.subjectId = '',
  });

  final DateTime start;
  final int minutes;
  final String subjectId;
}

/// 집중 기록을 1시간 칸으로 나눠 시간대별 집중 분을 더해요.
/// 13:30부터 60분이면 13시에 30분, 14시에 30분이 들어가요.
Map<int, int> minutesByHour(Iterable<FocusSession> sessions) {
  final result = <int, int>{};
  for (final s in sessions) {
    var minuteOfDay = s.start.hour * 60 + s.start.minute;
    var left = s.minutes;
    while (left > 0 && minuteOfDay < 24 * 60) {
      final hour = minuteOfDay ~/ 60;
      final room = (hour + 1) * 60 - minuteOfDay;
      final take = left < room ? left : room;
      result[hour] = (result[hour] ?? 0) + take;
      left -= take;
      minuteOfDay += take;
    }
  }
  return result;
}

/// 집중이 가장 잘 되는 연속 시간대.
class FocusWindow {
  const FocusWindow(this.startHour, {this.length = 2});

  final int startHour;
  final int length;

  int get endHour => startHour + length;

  bool containsMinute(int minuteOfDay) =>
      minuteOfDay >= startHour * 60 && minuteOfDay < endHour * 60;

  bool containsHour(int hour) => hour >= startHour && hour < endHour;

  String get label => '$startHour–$endHour시';
}

/// 시간대별 합계에서 연속 [length]시간 합이 가장 큰 구간을 찾아요.
/// 합이 같으면 이른 시간대를 골라요. 기록이 없으면 null.
FocusWindow? bestFocusWindow(Map<int, int> byHour, {int length = 2}) {
  FocusWindow? best;
  var bestSum = 0;
  for (var h = 0; h + length <= 24; h++) {
    var sum = 0;
    for (var i = 0; i < length; i++) {
      sum += byHour[h + i] ?? 0;
    }
    if (sum > bestSum) {
      bestSum = sum;
      best = FocusWindow(h, length: length);
    }
  }
  return best;
}
