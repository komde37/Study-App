const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// 날짜만 보고 센 남은 날 수(시각은 무시).
int daysUntil(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// D-112, D-DAY, D+3.
String ddayLabel(int days) {
  if (days > 0) return 'D-$days';
  if (days == 0) return 'D-DAY';
  return 'D+${-days}';
}

/// 11월 28일 토요일.
String koreanDateLabel(DateTime d) =>
    '${d.month}월 ${d.day}일 ${_weekdays[d.weekday - 1]}요일';

/// [d]가 들어 있는 주의 월요일(자정).
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// 자정부터 센 분을 14:00 형태로.
String hhmm(int minuteOfDay) {
  final h = (minuteOfDay ~/ 60).toString().padLeft(2, '0');
  final m = (minuteOfDay % 60).toString().padLeft(2, '0');
  return '$h:$m';
}
