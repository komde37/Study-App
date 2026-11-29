/// 홈 화면 계산에 쓰는 데이터 모양이에요. Flutter에 의존하지 않아서 단위 테스트가 빨라요.
library;

/// 평소 기준과 비교한 방향.
enum Trend { up, flat, down }

/// 하루치 건강 요약값. 건강앱(HealthKit / Health Connect)에서 읽어 기기에 저장할 값과 같은 모양이에요.
class DailyHealth {
  const DailyHealth({
    required this.sleepMinutes,
    required this.exerciseMinutes,
    required this.steps,
    this.hrv,
  });

  final int sleepMinutes;
  final int exerciseMinutes;
  final int steps;

  /// 심박변이도(HRV). 워치가 없으면 null이에요.
  final double? hrv;
}

/// 과목에 딸린 할 일 하나.
class StudyTask {
  const StudyTask({
    required this.id,
    required this.subjectId,
    required this.title,
    required this.startMinute,
    this.durationMinutes = 60,
    this.done = false,
  });

  final String id;
  final String subjectId;
  final String title;

  /// 자정부터 센 분이에요. 14:00이면 840.
  final int startMinute;
  final int durationMinutes;
  final bool done;

  int get endMinute => startMinute + durationMinutes;

  StudyTask copyWith({bool? done}) => StudyTask(
        id: id,
        subjectId: subjectId,
        title: title,
        startMinute: startMinute,
        durationMinutes: durationMinutes,
        done: done ?? this.done,
      );
}

/// 폰 캘린더에서 읽은 일정 하나(알바, 약속 등).
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startMinute,
    required this.endMinute,
  });

  final String id;
  final String title;
  final int startMinute;
  final int endMinute;
}
