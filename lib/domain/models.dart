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

/// 준비하는 시험.
class ExamInfo {
  const ExamInfo({required this.name, required this.date});
  final String name;
  final DateTime date;
}

/// 타이머로 공부한 구간. [end]가 null이면 지금 재는 중이에요.
class StudySession {
  const StudySession({required this.id, required this.subjectId, this.taskId, required this.start, this.end});

  final int id;
  final String subjectId;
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

class StudyTask {
  const StudyTask({
    required this.id,
    required this.subjectId,
    required this.title,
    this.day,
    this.start,
    this.done = false,
    this.linkedEventId,
  });

  final String id;
  final String subjectId;
  final String title;

  /// 할 일이 속한 날(0시). 없으면 [start]의 날이에요.
  final DateTime? day;

  /// 시작 시각. 없으면 시간 정하지 않은 할 일.
  final DateTime? start;
  final bool done;

  /// 캘린더 일정에 붙은 할 일이면 그 일정의 ID.
  final String? linkedEventId;

  DateTime? get onDay {
    final d = day ?? start;
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  StudyTask copyWith({bool? done, String? title, String? subjectId, DateTime? start, bool clearStart = false}) =>
      StudyTask(
        id: id,
        subjectId: subjectId ?? this.subjectId,
        title: title ?? this.title,
        day: day,
        start: clearStart ? null : (start ?? this.start),
        done: done ?? this.done,
        linkedEventId: linkedEventId,
      );
}

class CalendarEvent {
  const CalendarEvent({required this.id, required this.title, required this.start, required this.end});

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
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
