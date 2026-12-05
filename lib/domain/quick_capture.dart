/// 빠른 기록: 입력창 하나에 적은 한 줄을 할 일 · 일정 · 메모 · 생각으로 나눠요(불렛저널 방식).
///
/// - 맨 앞 기호로 종류를 정할 수 있어요: `•`/`*` 할 일, `○`/`@` 일정, `-`/`–` 메모, `!` 생각.
/// - "오늘 · 내일 · 모레 · (다음 주) 월요일"은 날짜로, "3시 · 오후 3시 반 · 15:30 · 3시~5시"는 시각으로 읽어요.
/// - 오전·오후 없이 1~6시라고 적으면 오후로 봐요(공부 계획에서 새벽 3시는 드물어서요). 읽은 결과는 입력창 아래에 보여 줘서 바로 고칠 수 있어요.
/// - 과목 이름이 들어 있으면 그 과목의 할 일로 봐요.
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
  const Capture({required this.text, required this.day, this.kind, this.start, this.end, this.subjectId});

  /// 날짜·시각·기호를 뺀 내용.
  final String text;

  /// 적은 날(날짜 말이 없으면 기준 날).
  final DateTime day;

  /// 기호로 정한 종류. 없으면 null(화면에서 고른 종류를 써요).
  final CaptureKind? kind;

  /// 시각. 없으면 null.
  final DateTime? start;

  /// "3시~5시"처럼 끝을 적었으면 끝 시각.
  final DateTime? end;

  /// 내용에 과목 이름이 있으면 그 과목.
  final String? subjectId;

  @override
  bool operator ==(Object other) =>
      other is Capture &&
      other.text == text &&
      other.day == day &&
      other.kind == kind &&
      other.start == start &&
      other.end == end &&
      other.subjectId == subjectId;

  @override
  int get hashCode => Object.hash(text, day, kind, start, end, subjectId);

  @override
  String toString() => 'Capture($kind, "$text", $day, $start~$end, $subjectId)';
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

final _symbol = RegExp(r'^\s*([•*○@\-–!])\s*');
final _relativeDay = RegExp(r'(^|\s)(오늘|내일|모레)(?=\s|$)');
final _weekday = RegExp(r'(^|\s)(다음\s?주\s?)?([월화수목금토일])요일(?=\s|$)');
final _clock = RegExp(r'(\d{1,2}):(\d{2})');
final _korean = RegExp(r'(오전|오후|아침|저녁|밤|낮)?\s?(\d{1,2})시(?:\s?(반|\d{1,2}분))?');
final _range = RegExp(r'\s*(?:~|-|–|부터)\s*');

/// [line]을 읽어요. [today]는 기준 날(0시가 아니어도 돼요), [subjects]는 (ID, 이름) 목록이에요.
Capture parseCapture(String line, {required DateTime today, List<(String, String)> subjects = const []}) {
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
  final rel = _relativeDay.firstMatch(rest);
  if (rel != null) {
    day = DateTime(base.year, base.month, base.day + const {'오늘': 0, '내일': 1, '모레': 2}[rel.group(2)]!);
    rest = _cut(rest, rel.start, rel.end);
  } else {
    final wd = _weekday.firstMatch(rest);
    if (wd != null) {
      final target = _weekdays.indexOf(wd.group(3)!) + 1;
      if (wd.group(2) != null) {
        // 다음 주 X요일: 다음 주 월요일부터 세요.
        final nextMonday = DateTime(base.year, base.month, base.day + 8 - base.weekday);
        day = DateTime(nextMonday.year, nextMonday.month, nextMonday.day + target - 1);
      } else {
        day = DateTime(base.year, base.month, base.day + (target - base.weekday) % 7);
      }
      rest = _cut(rest, wd.start, wd.end);
    }
  }

  DateTime? start;
  DateTime? end;
  final first = _time(rest, 0);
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
    if (end == null && rest.startsWith('에', cutEnd)) cutEnd += 1;
    rest = _cut(rest, matchStart, cutEnd);
  }

  String? subjectId;
  for (final (id, name) in subjects) {
    if (name.isNotEmpty && rest.contains(name)) {
      subjectId = id;
      break;
    }
  }

  return Capture(
    text: rest.replaceAll(RegExp(r'\s+'), ' ').trim(),
    day: day,
    kind: kind,
    start: start,
    end: end,
    subjectId: subjectId,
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
    final pm = switch (word) {
      '오후' || '저녁' || '밤' => true,
      '오전' || '아침' => false,
      '낮' => h < 6,
      // 오전·오후 없이 적은 시작은 1~6시만 오후로 봐요. 끝은 시작보다 이르면 오후로 봐요(3시~5시 → 15~17시, 11시~1시 → 11~13시).
      _ => after != null ? h <= after : (h >= 1 && h <= 6),
    };
    if (pm && h < 12) h += 12;
    if ((word == '오전' || word == '아침') && h == 12) h = 0;
  }
  if (h > 23 || m > 59) return null;
  return (h, m, match.start, match.end, meridiem);
}

String _cut(String s, int start, int end) => '${s.substring(0, start)} ${s.substring(end)}';
