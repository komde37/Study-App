/// 집중 시간대: 최근 4주 타이머 기록을 시간(0~23시)별로 합친 뒤
/// 합이 가장 큰 연속 [length]시간을 찾아요.
class FocusWindow {
  const FocusWindow(this.startHour, this.endHour);

  final int startHour;

  /// 끝 시각(그 시각은 포함하지 않음).
  final int endHour;

  bool containsHour(int hour) => hour >= startHour && hour < endHour;

  String get label => '$startHour–$endHour시';

  @override
  bool operator ==(Object other) =>
      other is FocusWindow &&
      other.startHour == startHour &&
      other.endHour == endHour;

  @override
  int get hashCode => Object.hash(startHour, endHour);
}

/// 기록이 하나도 없으면 null. 합이 같으면 더 이른 시간대를 골라요.
FocusWindow? bestFocusWindow(List<int> minutesByHour, {int length = 2}) {
  if (minutesByHour.length != 24) {
    throw ArgumentError.value(minutesByHour.length, 'minutesByHour', '24개여야 해요');
  }
  if (length < 1 || length > 24) {
    throw ArgumentError.value(length, 'length');
  }
  if (minutesByHour.every((m) => m <= 0)) return null;

  var bestStart = 0;
  var bestSum = -1;
  for (var start = 0; start + length <= 24; start++) {
    var sum = 0;
    for (var h = start; h < start + length; h++) {
      sum += minutesByHour[h];
    }
    if (sum > bestSum) {
      bestSum = sum;
      bestStart = start;
    }
  }
  return FocusWindow(bestStart, bestStart + length);
}
