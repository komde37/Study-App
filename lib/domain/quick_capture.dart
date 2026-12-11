/// 빠른 기록: 입력창 하나에 적은 한 줄을 할 일 · 일정 · 메모 · 생각으로 나눠요(불렛저널 방식).
///
/// - 맨 앞 기호로 종류를 정할 수 있어요: `•`/`*` 할 일, `○`/`@` 일정, `-`/`–` 메모, `!` 생각.
/// - "오늘 · 내일 · 모레 · (이번 주 · 다음 주) 월요일"은 날짜로, "3시 · 오후 3시 반 · 15:30 · 3시~5시"는 시각으로 읽어요.
/// - "이번 주 · 다음 주"만 있고 요일 · 시각이 없으면 그 주의 날짜 없는 할 일(이번 주 할 일)이에요.
/// - 오전·오후 없이 1~6시라고 적으면 오후로 봐요(일정에서 새벽 3시는 드물어서요). 읽은 결과는 입력창 아래에 보여 줘서 바로 고칠 수 있어요.
/// - 분류 이름이 들어 있으면 그 분류의 할 일로 봐요.
library;

/// 기록 종류. [mark]는 불렛저널 기호예요.
enum CaptureKind {
  task('•', '할 일'),
  event('○', '일정'),
  note('–', '메모'),
  idea('!', '생각');

  const CaptureKind(this.mark, this.label);
  final String mark;
  final String label;
}

/// 한 줄을 읽은 결과.
class Capture {
  const Capture({
    required this.text,
    required this.day,
    this.kind,
    this.start,
    this.end,
    this.subjectId,
    this.week = false,
  });

  /// 날짜·시각·기호를 뺀 내용.
  final String text;

  /// 적은 날(날짜 말이 없으면 기준 날). [week]면 그 주 월요일.
  final DateTime day;

  /// "이번 주 · 다음 주"만 적었어요: 날을 정하지 않은 그 주의 할 일.
  final bool week;

  /// 기호로 정한 종류. 없으면 null(화면에서 고른 종류를 써요).
  final CaptureKind? kind;

  /// 시각. 없으면 null.
  final DateTime? start;

  /// "3시~5시"처럼 끝을 적었으면 끝 시각.
  final DateTime? end;

  /// 내용에 분류 이름이 있으면 그 분류.
  final String? subjectId;

  @override
  bool operator ==(Object other) =>
      other is Capture &&
      other.text == text &&
      other.day == day &&
      other.kind == kind &&
      other.start == start &&
      other.end == end &&
      other.subjectId == subjectId &&
      other.week == week;

  @override
  int get hashCode => Object.hash(text, day, kind, start, end, subjectId, week);

  @override
  String toString() => 'Capture($kind, "$text", $day${week ? ' 주' : ''}, $start~$end, $subjectId)';
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

final _symbol = RegExp(r'^\s*([•*○@\-–!])\s*');
// 날 말 뒤에 흔히 붙는 조사("금요일에", "내일까지", "이번 주는")는 날 말과 함께 빼요.
const _particle = r'(?:에|까지|은|는)?(?=\s|$)';
final _relativeDay = RegExp(r'(^|\s)(오늘|내일|모레)' + _particle);
final _weekday = RegExp(r'(^|\s)((다음|이번)\s?주(?:는|에)?\s?)?([월화수목금토일])요일' + _particle);
final _week = RegExp(r'(^|\s)(이번|다음)\s?주' + _particle);
final _clock = RegExp(r'(\d{1,2}):(\d{2})');
// "1시간 운동"의 "1시"는 시각이 아니라 걸리는 시간이에요.
final _korean = RegExp(r'(오전|오후|새벽|아침|저녁|밤|낮)?\s?(\d{1,2})시(?!간)(?:\s?(반|\d{1,2}분))?');
final _range = RegExp(r'\s*(?:~|-|–|부터)\s*');
final _afterTime = RegExp(r'(?:쯤|경)?(?:에|까지|부터)?');

/// [line]을 읽어요. [today]는 기준 날(0시가 아니어도 돼요), [subjects]는 (ID, 이름) 목록이에요.
/// [defaultKind]는 맨 앞 기호가 없을 때의 종류(적기 창에서 고른 것)예요.
Capture parseCapture(
  String line, {
  required DateTime today,
  List<(String, String)> subjects = const [],
  CaptureKind defaultKind = CaptureKind.task,
}) {
  var rest = line.trim();
  final base = DateTime(today.year, today.month, today.day);

  CaptureKind? kind;
  final sym = _symbol.firstMatch(rest);
  if (sym != null) {
    kind = switch (sym.group(1)) {
      '•' || '*' => CaptureKind.task,
      '○' || '@' => CaptureKind.event,
      '!' => CaptureKind.idea,
      _ => CaptureKind.note,
    };
    rest = rest.substring(sym.end);
  }

  var day = base;
  var dated = false;
  final rel = _relativeDay.firstMatch(rest);
  if (rel != null) {
    dated = true;
    day = DateTime(base.year, base.month, base.day + const {'오늘': 0, '내일': 1, '모레': 2}[rel.group(2)]!);
    rest = _cut(rest, rel.start, rel.end);
  } else {
    final wd = _weekday.firstMatch(rest);
    if (wd != null) {
      dated = true;
      final target = _weekdays.indexOf(wd.group(4)!) + 1;
      if (wd.group(3) != null) {
        // 다음 주 X요일: 다음 주 월요일부터 세요. 이번 주 X요일: 이번 주 그 요일(지났어도).
        final monday = DateTime(base.year, base.month, base.day + 1 - base.weekday + (wd.group(3) == '다음' ? 7 : 0));
        day = DateTime(monday.year, monday.month, monday.day + target - 1);
      } else {
        day = DateTime(base.year, base.month, base.day + (target - base.weekday) % 7);
      }
      rest = _cut(rest, wd.start, wd.end);
    }
  }

  // "이번 주 · 다음 주"(요일 없이): 그 주 월요일에 날짜 없는 할 일로. 날을 정하지 않은 주는 할 일에만 있어서,
  // 일정 · 메모 · 생각이면 이 말을 제목에 그대로 두고 기준 날에 적어요(지난 월요일로 가지 않게).
  var week = false;
  if (!dated && (kind ?? defaultKind) == CaptureKind.task) {
    final w = _week.firstMatch(rest);
    if (w != null) {
      final monday = DateTime(base.year, base.month, base.day - base.weekday + 1);
      day = w.group(2) == '다음' ? DateTime(monday.year, monday.month, monday.day + 7) : monday;
      week = true;
      rest = _cut(rest, w.start, w.end);
    }
  }

  DateTime? start;
  DateTime? end;
  final first = week ? null : _time(rest, 0);
  if (first != null) {
    final (h, m, matchStart, matchEnd, meridiem) = first;
    start = DateTime(day.year, day.month, day.day, h, m);
    var cutEnd = matchEnd;
    // "3시~5시", "3시부터 5시까지", "15:00-17:00"
    final sep = _range.matchAsPrefix(rest, matchEnd);
    if (sep != null) {
      final second = _time(rest, sep.end, meridiemHint: meridiem, after: h);
      if (second != null && second.$3 == sep.end) {
        final (h2, m2, _, end2, _) = second;
        final e = DateTime(day.year, day.month, day.day, h2, m2);
        if (e.isAfter(start)) {
          end = e;
          cutEnd = end2;
          if (rest.startsWith('까지', cutEnd)) cutEnd += 2;
        }
      }
    }
    // "밤 12시"처럼 다음 날로 넘어간 시각이면 그 날의 일이에요.
    final startDay = DateTime(start.year, start.month, start.day);
    if (startDay != day) day = startDay;
    // "3시에 학원", "3시까지 보고서", "3시부터", "3시쯤(에)", "3시경": 붙은 말은 제목에서 빼요(시각은 그대로 시작 시각).
    if (end == null) cutEnd = _afterTime.matchAsPrefix(rest, cutEnd)!.end;
    rest = _cut(rest, matchStart, cutEnd);
  }

  // 이름이 겹치면("영어" · "영어회화") 가장 길게 맞는 분류예요. 길이가 같으면 목록 앞쪽.
  String? subjectId;
  var matched = 0;
  for (final (id, name) in subjects) {
    if (name.length > matched && rest.contains(name)) {
      subjectId = id;
      matched = name.length;
    }
  }

  return Capture(
    text: rest.replaceAll(RegExp(r'\s+'), ' ').trim(),
    day: day,
    kind: kind,
    start: start,
    end: end,
    subjectId: subjectId,
    week: week,
  );
}

/// [from]부터 처음 나오는 시각: (시, 분, 시작 위치, 끝 위치, 오전·오후 말).
(int, int, int, int, String?)? _time(String s, int from, {String? meridiemHint, int? after}) {
  final clock = _clock.allMatches(s, from).firstOrNull;
  final korean = _korean.allMatches(s, from).firstOrNull;
  final match = switch ((clock, korean)) {
    (null, null) => null,
    (final c?, null) => c,
    (null, final k?) => k,
    (final c?, final k?) => c.start <= k.start ? c : k,
  };
  if (match == null) return null;
  int h;
  int m;
  String? meridiem;
  if (match.pattern == _clock) {
    h = int.parse(match.group(1)!);
    m = int.parse(match.group(2)!);
  } else {
    h = int.parse(match.group(2)!);
    final minute = match.group(3);
    m = minute == null ? 0 : (minute == '반' ? 30 : int.parse(minute.substring(0, minute.length - 1)));
    meridiem = match.group(1);
    final word = meridiem ?? meridiemHint;
    if (word == '밤' && (h == 12 || h < 6)) {
      // "밤 12시", "밤 1시"는 그 날 밤을 넘긴 시각이에요(다음 날 0시 · 1시). 24시 넘게 돌려주면 다음 날이 돼요.
      h = h == 12 ? 24 : h + 24;
    } else {
      final pm = switch (word) {
        '오후' || '저녁' || '밤' => true,
        '오전' || '새벽' || '아침' => false,
        '낮' => h < 6,
        // 오전·오후 없이 적은 시작은 1~6시만 오후로 봐요. 끝은 시작보다 이르면 오후로 봐요(3시~5시 → 15~17시, 11시~1시 → 11~13시).
        _ => after != null ? h <= after : (h >= 1 && h <= 6),
      };
      if (pm && h < 12) h += 12;
      if ((word == '오전' || word == '새벽' || word == '아침') && h == 12) h = 0;
      if (h > 23) return null;
    }
  }
  if (h > 29 || m > 59 || (match.pattern == _clock && h > 23)) return null;
  return (h, m, match.start, match.end, meridiem);
}

String _cut(String s, int start, int end) => '${s.substring(0, start)} ${s.substring(end)}';
