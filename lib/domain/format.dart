/// 화면에 보이는 숫자·날짜 형식. intl 없이 한국어 고정이에요.
abstract final class Fmt {
  static const _weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];

  /// 11월 28일 토요일
  static String dateLong(DateTime d) => '${d.month}월 ${d.day}일 ${_weekdays[d.weekday - 1]}';

  /// 월요일
  static String weekday(DateTime d) => _weekdays[d.weekday - 1];

  /// "수".
  static String weekdayShort(DateTime d) => _weekdays[d.weekday - 1].substring(0, 1);

  /// 옮긴 할 일의 처음 날과 지금 날: "수 → 목".
  static String moved(DateTime from, DateTime to) => '${weekdayShort(from)} → ${weekdayShort(to)}';

  /// 14:00
  static String time(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// 수면 430분 → 7:10
  static String hoursMinutes(double minutes) {
    final m = minutes.round();
    return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// 운동 35분 → 35분, 95분 → 1시간 35분
  static String duration(double minutes) {
    final m = minutes.round();
    if (m < 60) return '$m분';
    final rest = m % 60;
    return rest == 0 ? '${m ~/ 60}시간' : '${m ~/ 60}시간 $rest분';
  }

  /// 걸음 6240 → 6.2k, 860 → 860
  static String steps(double steps) {
    final s = steps.round();
    if (s < 1000) return '$s';
    final k = s / 1000;
    return '${k >= 10 ? k.round() : (k * 10).round() / 10}k';
  }

  /// 시험까지 남은 날. 시험 당일은 D-day.
  static String dday(DateTime today, DateTime exam) {
    // 일광 절약 시간이 있는 곳에서도 하루가 23시간으로 세지지 않게 UTC 날짜로 빼요.
    final a = DateTime.utc(today.year, today.month, today.day);
    final b = DateTime.utc(exam.year, exam.month, exam.day);
    final diff = b.difference(a).inDays;
    if (diff == 0) return 'D-day';
    return diff > 0 ? 'D-$diff' : 'D+${-diff}';
  }

  /// 타이머: "12:05"(분:초) 또는 "1:02:05"(시:분:초).
  static String elapsed(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final h = total ~/ 3600, m = (total % 3600) ~/ 60, s = total % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// "오늘 일정", "내일 일정", "11월 30일 일정"에 쓰는 날 이름.
  static String dayName(DateTime day, DateTime today) {
    final d = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    return switch (d) {
      0 => '오늘',
      1 => '내일',
      -1 => '어제',
      _ => '${day.month}월 ${day.day}일',
    };
  }

  /// 일정 시간: 둘 다 정각이면 "18–22시", 아니면 "18:30–22:00". 종일 일정은 "종일". 자정에 끝나면 "22–24시".
  ///
  /// [day]를 주면 그날 밖으로 이어지는 일정은 그날 몫만 말해요: 전날부터 이어지면 "~9시",
  /// 다음 날로 넘어가면 "23시~", 그날을 통째로 덮으면 "종일".
  static String span(DateTime start, DateTime end, {bool allDay = false, DateTime? day}) {
    if (allDay) return '종일';
    String at(DateTime t) => t.minute == 0 ? '${t.hour}시' : time(t);
    if (day != null) {
      final from = DateTime(day.year, day.month, day.day);
      final to = DateTime(day.year, day.month, day.day + 1);
      final before = start.isBefore(from);
      if (before && !end.isBefore(to)) return '종일';
      if (before) return '~${at(end)}';
      if (end.isAfter(to)) return '${at(start)}~';
    }
    // 자정에 끝나면 0시 대신 24시로 써요.
    final endHour = end.hour == 0 && end.minute == 0 && end.isAfter(start) ? 24 : end.hour;
    if (start.minute == 0 && end.minute == 0) return '${start.hour}–$endHour시';
    return '${time(start)}–${endHour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
  }

  /// 오늘이면 "14:00", 아니면 "내일 9:00", "12월 1일 9:00".
  static String when(DateTime t, DateTime today) {
    final day = DateTime(t.year, t.month, t.day);
    final clock = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    final name = dayName(day, today);
    return name == '오늘' ? clock : '$name $clock';
  }
}
