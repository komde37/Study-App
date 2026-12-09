import '../design/tokens.dart';

enum Trend { up, flat, down }

class Subject {
  const Subject({required this.id, required this.name, required this.paletteIndex, required this.dailyGoalMinutes});

  final String id;
  final String name;

  /// 과목 색 목록([SubjectPalettes.all])의 순서. 과목이 많으면 돌려 써요.
  final int paletteIndex;
  final int dailyGoalMinutes;

  SubjectPalette get palette => SubjectPalettes.all[paletteIndex % SubjectPalettes.all.length];

  Subject copyWith({String? name, int? paletteIndex, int? dailyGoalMinutes}) => Subject(
    id: id,
    name: name ?? this.name,
    paletteIndex: paletteIndex ?? this.paletteIndex,
    dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
  );
}

/// 다가오는 날(디데이) 하나: 발표, 여행, 시험, 마감처럼 손꼽아 기다리는 날. 정하지 않아도 돼요.
/// (예전 이름 그대로 저장해요: 설정 키 exam.name · exam.date.)
class ExamInfo {
  const ExamInfo({required this.name, required this.date});
  final String name;
  final DateTime date;

  /// 화면에 보이는 이름. 이름을 비워 두고 날짜만 정했으면 "다가오는 날"이에요.
  String get label => name.trim().isEmpty ? '다가오는 날' : name.trim();
}

/// 타이머로 잰 구간. [end]가 null이면 지금 재는 중이에요.
class StudySession {
  const StudySession({required this.id, this.subjectId, this.taskId, required this.start, this.end});

  final int id;

  /// 분류. 분류 없는 할 일로 쟀으면 null.
  final String? subjectId;
  final String? taskId;
  final DateTime start;
  final DateTime? end;

  bool get running => end == null;

  /// [from]~[to]와 겹치는 분. 재는 중이면 [now]까지로 봐요.
  double minutesWithin(DateTime from, DateTime to, DateTime now) {
    final e = end ?? now;
    final s0 = start.isAfter(from) ? start : from;
    final e0 = e.isBefore(to) ? e : to;
    if (!e0.isAfter(s0)) return 0;
    return e0.difference(s0).inSeconds / 60;
  }
}

/// 할 일의 상태(불렛저널 기호). 완료(×)는 [StudyTask.done], 연기(>)는 [StudyTask.movedFrom]으로 따로 알아요.
enum TaskState {
  /// 진행 중(•). 시간표 · 알림 · 지금 할 일에 나와요.
  open(null),

  /// 보류(<): 날짜를 정하지 않고 보류함에 넣어 둬요. 시간표 · 알림에서 빠져요.
  held('hold'),

  /// 제외(–): 하지 않기로 했어요. 그날 회고에 줄 그어 남고, 시간표 · 알림에서 빠져요.
  dropped('drop'),

  /// 이번 주 할 일: 날을 정하지 않은 그 주의 일([StudyTask.day]는 그 주 월요일). 캘린더 탭 "이번 주 할 일"에 있어요.
  week('week');

  const TaskState(this.stored);

  /// 데이터베이스 · 서버에 저장하는 값.
  final String? stored;

  /// 모르는 값(새 판 앱이 쓴 것)은 진행 중으로 봐요.
  static TaskState parse(String? v) => values.where((s) => s.stored == v).firstOrNull ?? open;
}

class StudyTask {
  const StudyTask({
    required this.id,
    this.subjectId,
    required this.title,
    this.day,
    this.start,
    this.done = false,
    this.link,
    this.movedFrom,
    this.state = TaskState.open,
  });

  final String id;

  /// 분류(예: 업무 · 개인 · 공부). 고르지 않았으면 null이에요. 할 일은 무엇이든 적을 수 있어요.
  final String? subjectId;
  final String title;

  /// 할 일이 속한 날(0시). 없으면 [start]의 날이에요.
  final DateTime? day;

  /// 시작 시각. 없으면 시간 정하지 않은 할 일.
  final DateTime? start;
  final bool done;

  /// 캘린더 일정에 붙은 할 일이면 그 일정. 일정이 옮겨지면 같이 옮길지 물어봐요.
  final EventLink? link;

  /// 연기해서 다른 날로 옮긴 할 일이면 처음 날(0시). 여러 번 옮겨도 처음 날 그대로예요(주간 기록 "수 → 목").
  final DateTime? movedFrom;

  /// 보류 · 제외. 보통은 [TaskState.open].
  final TaskState state;

  DateTime? get onDay {
    final d = day ?? start;
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  StudyTask copyWith({
    bool? done,
    String? title,
    String? subjectId,
    bool clearSubject = false,
    DateTime? day,
    DateTime? start,
    bool clearStart = false,
    EventLink? link,
    bool clearLink = false,
    TaskState? state,
  }) => StudyTask(
    id: id,
    subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
    title: title ?? this.title,
    day: day ?? this.day,
    start: clearStart ? null : (start ?? this.start),
    done: done ?? this.done,
    link: clearLink ? null : (link ?? this.link),
    movedFrom: movedFrom,
    state: state ?? this.state,
  );

  /// [day]의 [start](null이면 시간 없이)로 옮겨요. 다른 날로 가면 처음 날을 기억하고 캘린더 일정 연결은 끊어요.
  StudyTask moveTo({required DateTime day, DateTime? start}) {
    final d = DateTime(day.year, day.month, day.day);
    final from = onDay;
    final changesDay = from != d;
    // 처음 날로 돌아오면 옮긴 기록도 지워요.
    final origin = movedFrom ?? from;
    return StudyTask(
      id: id,
      subjectId: subjectId,
      title: title,
      day: d,
      start: start,
      done: done,
      link: changesDay ? null : link,
      movedFrom: changesDay ? (origin == d ? null : origin) : movedFrom,
      state: state,
    );
  }
}

/// 할 일과 캘린더 일정의 연결.
///
/// 할 일 시각은 "일정 시작 기준 몇 분 전·후"로 따라가요. 그 값은 따로 저장하지 않고
/// 할 일 시작 시각과 [eventStart]의 차이로 계산해요. 그래서 할 일 시각을 고치면 같이 바뀌어요.
class EventLink {
  const EventLink({required this.eventId, required this.eventStart, required this.eventTitle});

  factory EventLink.to(CalendarEvent e) => EventLink(eventId: e.id, eventStart: e.start, eventTitle: e.title);

  /// 일정 하나(반복 일정이면 그 회차)의 ID.
  final String eventId;

  /// 마지막으로 확인한 일정 시작 시각.
  final DateTime eventStart;
  final String eventTitle;

  /// 반복 일정의 회차 ID는 "일정ID@시각" 꼴이라, 회차가 옮겨지면 바뀌어요. 앞부분은 그대로예요.
  String get seriesId => seriesIdOf(eventId);

  /// 할 일 시각이 일정 시작보다 몇 분 뒤인지(앞이면 음수).
  Duration? offsetOf(StudyTask t) => t.start?.difference(eventStart);
}

String seriesIdOf(String eventId) {
  final at = eventId.indexOf('@');
  return at < 0 ? eventId : eventId.substring(0, at);
}

/// 빠른 기록의 종류(불렛저널). 할 일은 [StudyTask]예요.
enum NoteKind {
  /// 앱에서 적은 일정. 고정 약속이라 다시 배치할 때 피해요.
  event('○', '일정'),
  note('–', '메모'),
  idea('!', '생각'),

  /// 하루 회고. 하루에 하나예요.
  review('', '회고'),

  /// 주간 회고. 한 주에 하나이고, day는 그 주 월요일이에요.
  weekReview('', '주간 회고'),

  /// 습관(해빗 트래커의 한 줄). body는 이름, day는 만든 날이에요.
  habit('', '습관'),

  /// 습관을 한 날. body는 습관 ID, day는 한 날이에요. ID가 [Note.habitCheckId]로 정해져서 두 폰에서 같은 칸은 하나로 모여요.
  habitCheck('', '습관 한 날');

  /// 회고(하루 · 주간)는 시간표 · 메모 목록에 나오지 않아요.
  bool get isReview => this == review || this == weekReview;

  /// 시간표 아래 "메모"에 보이는 종류(메모 · 생각 · 시각 없이 적은 일정).
  bool get isEntry => this == event || this == note || this == idea;

  const NoteKind(this.mark, this.label);
  final String mark;
  final String label;
}

/// 빠른 기록 하나.
class Note {
  const Note({required this.id, required this.day, required this.kind, required this.body, this.start, this.end});

  final String id;

  /// 적은 날(0시).
  final DateTime day;
  final NoteKind kind;
  final String body;

  /// 일정의 시작과 끝. 끝이 없으면 1시간으로 봐요.
  final DateTime? start;
  final DateTime? end;

  /// 앱에서 적은 일정이면 시간표·빈 시간 계산에 쓰는 일정 모양. id는 "note:" + 기록 ID예요.
  CalendarEvent? get asEvent {
    final s = start;
    if (kind != NoteKind.event || s == null) return null;
    return CalendarEvent(id: '$appEventPrefix$id', title: body, start: s, end: end ?? s.add(const Duration(hours: 1)));
  }

  static const appEventPrefix = 'note:';

  /// 하루 회고 기록의 ID. 두 폰에서 같은 날 회고를 적어도 한 줄로 모여요.
  static String reviewId(String dayKey) => 'review.$dayKey';

  /// 주간 회고 기록의 ID([weekKey]는 그 주 월요일). 두 폰에서 적어도 한 줄로 모여요.
  static String weekReviewId(String weekKey) => 'weekreview.$weekKey';

  /// 습관을 한 날 기록의 ID(서버 ID 길이 40자 안).
  static String habitCheckId(String habitId, String dayKey) => 'hc.$dayKey.$habitId';
}

/// 휴대폰 캘린더의 일정 하나. 반복 일정은 회차마다 하나씩이에요.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
  });

  /// 회차 ID. 반복 일정이 아니면 일정 ID와 같아요.
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;

  /// 종일 일정. 할 일을 붙일 수 없고, 지금 할 일과 겹치는지도 보지 않아요.
  final bool allDay;

  String get seriesId => seriesIdOf(id);

  /// 앱의 빠른 기록에서 온 일정인지(휴대폰 캘린더 일정이 아니라서 할 일을 붙이지 않아요).
  bool get fromApp => id.startsWith(Note.appEventPrefix);

  /// [t]에 이 일정으로 바쁜지("지금 할 일"에서 겹치는 할 일을 뺄 때 써요).
  /// 종일 일정과 24시간 넘게 이어지는 일정(여행, 캠프)은 바쁜 시간으로 보지 않아요.
  bool contains(DateTime t) =>
      !allDay && end.difference(start) < const Duration(hours: 24) && !t.isBefore(start) && t.isBefore(end);

  /// [day](0시)와 겹치는지.
  bool touches(DateTime day) {
    final from = DateTime(day.year, day.month, day.day);
    final to = DateTime(day.year, day.month, day.day + 1);
    if (start == from) return true;
    return start.isBefore(to) && end.isAfter(from);
  }
}

/// 하루치 건강 요약. 건강앱에서 읽은 값을 날마다 하나씩 저장해요.
class DailyHealth {
  const DailyHealth({this.sleepMinutes, this.workoutMinutes, this.steps, this.hrv});

  final double? sleepMinutes;
  final double? workoutMinutes;
  final double? steps;

  /// iOS는 SDNN, 안드로이드는 RMSSD. 서로 비교하지 않고 내 평소와만 비교해요.
  final double? hrv;
}
