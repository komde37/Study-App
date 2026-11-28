import '../design/tokens.dart';

enum Trend { up, flat, down }

class Subject {
  const Subject({
    required this.id,
    required this.name,
    required this.palette,
    required this.dailyGoalMinutes,
  });

  final String id;
  final String name;
  final SubjectPalette palette;
  final int dailyGoalMinutes;
}

class StudyTask {
  const StudyTask({
    required this.id,
    required this.subjectId,
    required this.title,
    this.start,
    this.done = false,
    this.linkedEventId,
  });

  final String id;
  final String subjectId;
  final String title;

  /// 시작 시각. 없으면 시간 정하지 않은 할 일.
  final DateTime? start;
  final bool done;

  /// 캘린더 일정에 붙은 할 일이면 그 일정의 ID.
  final String? linkedEventId;

  StudyTask copyWith({bool? done}) => StudyTask(
        id: id,
        subjectId: subjectId,
        title: title,
        start: start,
        done: done ?? this.done,
        linkedEventId: linkedEventId,
      );
}

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
}

/// 하루치 건강 요약. 건강앱에서 읽은 값을 날마다 하나씩 저장해요.
class DailyHealth {
  const DailyHealth({
    this.sleepMinutes,
    this.workoutMinutes,
    this.steps,
    this.hrv,
  });

  final double? sleepMinutes;
  final double? workoutMinutes;
  final double? steps;

  /// iOS는 SDNN, 안드로이드는 RMSSD. 서로 비교하지 않고 내 평소와만 비교해요.
  final double? hrv;
}
