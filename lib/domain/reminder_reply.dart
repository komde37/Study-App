import 'quick_capture.dart';

/// 할 일 알림의 "연기"에 카톡 답장처럼 적은 말을 읽은 결과.
///
/// - 빈 답, "연기 · 미뤄 · 나중에": 버튼 연기와 같아요(다음 날 원래 시각 근처 빈 시간).
/// - "시작", "완료 · 끝 · 다 했어": 버튼 시작 · 완료와 같아요.
/// - "30분 뒤", "1시간 후", "한 시간 반 뒤", "10분만": 지금부터 그만큼 뒤로.
/// - "4시", "오후 5시 반", "17:30", "내일 9시", "금요일", "12월 5일", "12/5 9시": 빠르게 적기와 같은 말로
///   그 날 · 그 시각으로(지난 날짜는 내년).
///   날만 적으면 그 날 원래 시각 근처 빈 시간으로 옮겨요(버튼 연기와 같은 방식).
/// - "하루 뒤", "3일 뒤", "일주일 뒤": 그 날로(날만 적은 것과 같아요).
/// - 적은 시각이 이미 지났으면, 오전 · 오후를 안 적었고 12시간 뒤가 오늘 안이면 그 시각(8시 → 20시)이에요.
///   아니면 시각만 적었을 때는 다음 날 그 시각, 날까지 적었을 때("오늘 3시")는 지난 때라서 다시 물어요.
/// - 읽지 못한 말이 남으면("내일은 안 돼", "4시 말고 5시") 일부만 보고 옮기지 않아요.
/// - 그 밖에는 읽지 못한 답이에요. 아무것도 바꾸지 않고 다시 물어요.
sealed class ReminderReply {
  const ReminderReply();
}

final class ReplyNextDay extends ReminderReply {
  const ReplyNextDay();

  @override
  bool operator ==(Object other) => other is ReplyNextDay;

  @override
  int get hashCode => (ReplyNextDay).hashCode;

  @override
  String toString() => 'ReplyNextDay()';
}

final class ReplyStart extends ReminderReply {
  const ReplyStart();

  @override
  bool operator ==(Object other) => other is ReplyStart;

  @override
  int get hashCode => (ReplyStart).hashCode;

  @override
  String toString() => 'ReplyStart()';
}

final class ReplyDone extends ReminderReply {
  const ReplyDone();

  @override
  bool operator ==(Object other) => other is ReplyDone;

  @override
  int get hashCode => (ReplyDone).hashCode;

  @override
  String toString() => 'ReplyDone()';
}

/// [day](0시)로 옮겨요. [start]가 없으면 그 날 원래 시각 근처 빈 시간으로.
final class ReplyMove extends ReminderReply {
  const ReplyMove({required this.day, this.start});

  final DateTime day;
  final DateTime? start;

  @override
  bool operator ==(Object other) => other is ReplyMove && other.day == day && other.start == start;

  @override
  int get hashCode => Object.hash(day, start);

  @override
  String toString() => 'ReplyMove($day, $start)';
}

final class ReplyUnknown extends ReminderReply {
  const ReplyUnknown();

  @override
  bool operator ==(Object other) => other is ReplyUnknown;

  @override
  int get hashCode => (ReplyUnknown).hashCode;

  @override
  String toString() => 'ReplyUnknown()';
}

/// 이미 지난 때를 적은 답("오늘 3시"를 오후 4시에). 옮기지 않고 다시 물어요.
final class ReplyPast extends ReminderReply {
  const ReplyPast();

  @override
  bool operator ==(Object other) => other is ReplyPast;

  @override
  int get hashCode => (ReplyPast).hashCode;

  @override
  String toString() => 'ReplyPast()';
}

// 연기한다는 말과 부탁하는 말은 빼고 읽어요("연기 20분", "내일로 미뤄줘").
final _filler = RegExp(r'연기|미뤄\s?줘요?|미뤄\s?주세요|미뤄요?|미루기|미룰게요?|해\s?줘요?|해\s?주세요|부탁해요?');
final _later = RegExp(r'^(?:나중에|다음에)$');
final _start = RegExp(r'^(?:시작(?:함|해요?|하자|할게요?|했어요?)?|지금(?:\s?(?:시작|할게요?))?)$');
final _done = RegExp(r'^(?:(?:다\s?)?(?:완료(?:함|했어요?)?|끝(?:남|냈어요?|났어요?)?|했어요?|했음)|다\s?함)$');
const _koreanCount = {'한': 1, '두': 2, '세': 3, '네': 4, '다섯': 5};
final _duration = RegExp(
  r'^(?:(\d{1,2}|한|두|세|네|다섯)\s?시간(?:\s?(반))?)?\s?(?:(\d{1,3})\s?분)?(?:\s?만)?\s?(?:뒤|후|있다가|이따가?)?(?:에|로)?$',
);
// "12월 5일", "12/5"(뒤의 "로 · 에"까지).
final _date = RegExp(r'(?:^|\s)(\d{1,2})\s?(?:월\s?(\d{1,2})\s?일|/(\d{1,2}))(?:으?로|에)?(?=\s|$)');
// "하루 뒤", "하루만", "3일 뒤", "일주일 뒤". 숫자는 날짜(3일)와 헷갈리지 않게 "뒤 · 후"가 있어야 해요.
final _days = RegExp(r'^(?:(하루|이틀|사흘|일주일)(?:\s?만)?\s?(?:뒤|후)?|(\d{1,2})\s?일\s?(?:뒤|후))(?:에|으?로)?$');
const _dayCount = {'하루': 1, '이틀': 2, '사흘': 3, '일주일': 7};
final _dayWord = RegExp(r'오늘|내일|모레|요일|(?:이번|다음)\s?주');
// 날 · 시각을 읽고 남아도 되는 말("4시로", "금요일에 할게"). 다른 말이 남으면 다 읽은 게 아니에요.
final _rest = RegExp(r'^(?:(?:으?로|에|까지|쯤|할게요?|할래요?|하자|옮겨(?:\s?줘요?)?|바꿔(?:\s?줘요?)?)\s*)*$');
final _meridiem = RegExp(r'오전|오후|새벽|아침|저녁|밤|낮');

ReminderReply parseReminderReply(String reply, {required DateTime now}) {
  var t = reply.replaceAll(RegExp(r'[.!?~,]'), ' ').replaceAll(_filler, ' ');
  // "내일로", "금요일로": 날 말 뒤의 "(으)로"는 빼요.
  t = t.replaceAllMapped(RegExp(r'(오늘|내일|모레|요일)으?로(?=\s|$)'), (m) => m.group(1)!);
  t = t.replaceAll(RegExp(r'내일\s?모레'), '모레').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty || _later.hasMatch(t)) return const ReplyNextDay();
  if (_start.hasMatch(t)) return const ReplyStart();
  if (_done.hasMatch(t)) return const ReplyDone();

  final d = _duration.firstMatch(t);
  if (d != null && (d.group(1) != null || d.group(3) != null)) {
    final hours = d.group(1) == null ? 0 : (int.tryParse(d.group(1)!) ?? _koreanCount[d.group(1)]!);
    final minutes = hours * 60 + (d.group(2) == null ? 0 : 30) + int.parse(d.group(3) ?? '0');
    if (minutes == 0) return const ReplyUnknown();
    final at = DateTime(now.year, now.month, now.day, now.hour, now.minute + minutes);
    return ReplyMove(day: DateTime(at.year, at.month, at.day), start: at);
  }

  final today = DateTime(now.year, now.month, now.day);
  final n = _days.firstMatch(t);
  if (n != null) {
    final days = _dayCount[n.group(1)] ?? int.parse(n.group(2)!);
    return days == 0 ? const ReplyUnknown() : ReplyMove(day: DateTime(today.year, today.month, today.day + days));
  }
  // 날짜를 적었으면 그 날(지난 날짜면 내년)을 기준으로 나머지(시각)를 읽어요.
  DateTime? on;
  final date = _date.firstMatch(t);
  if (date != null) {
    final month = int.parse(date.group(1)!);
    final dayOfMonth = int.parse(date.group(2) ?? date.group(3)!);
    on = _calendarDate(now.year, month, dayOfMonth);
    if (on != null && on.isBefore(today)) on = _calendarDate(now.year + 1, month, dayOfMonth);
    if (on == null) return const ReplyUnknown();
    t = t.replaceRange(date.start, date.end, ' ').trim();
  }
  final c = parseCapture(t, today: on ?? today);
  // "내일은 안 돼", "4시 말고 5시"처럼 읽지 못한 말이 남으면, 읽은 데까지만 보고 옮기지 않고 다시 물어요.
  if (!_rest.hasMatch(c.text)) return const ReplyUnknown();
  final named = on != null || _dayWord.hasMatch(t);
  final start = c.start;
  if (start == null) {
    if (c.day.isAfter(today)) return ReplyMove(day: c.day);
    return c.day.isBefore(today) && !c.week ? const ReplyPast() : const ReplyUnknown();
  }
  ReplyMove at(DateTime s) => ReplyMove(day: DateTime(s.year, s.month, s.day), start: s);
  if (start.isAfter(now)) return at(start);

  // 적은 시각이 이미 지났어요. 오전 · 오후를 안 적은 오늘 시각이면 저녁으로 읽어요(8시 → 20시).
  final evening = start.add(const Duration(hours: 12));
  final plain = !_meridiem.hasMatch(t) && !t.contains(':');
  if (plain && c.day == today && start.hour < 12 && evening.isAfter(now)) return at(evening);
  // 날까지 적었으면("오늘 3시") 다른 날로 바꾸지 않고 다시 물어요. 시각만 적었으면 다음 날 그 시각이에요.
  if (named) return const ReplyPast();
  return at(DateTime(start.year, start.month, start.day + 1, start.hour, start.minute));
}

/// 달력에 있는 날짜만(2월 30일 같은 날은 null).
DateTime? _calendarDate(int year, int month, int day) {
  final d = DateTime(year, month, day);
  return d.month == month && d.day == day ? d : null;
}
