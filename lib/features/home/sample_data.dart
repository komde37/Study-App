import '../../domain/models.dart';

/// 2단계(건강앱·캘린더 연결) 전까지 쓰는 예시 값이에요.
/// 할 일·과목·집중 기록은 이제 기기 DB(lib/data)에 저장돼요.
class HealthSample {
  /// 지난 28일 건강 기록(예시). 오래된 날부터.
  final List<DailyHealth> history = List.generate(
    28,
    (_) => const DailyHealth(
      sleepMinutes: 390,
      exerciseMinutes: 32,
      steps: 7500,
      hrv: 42,
    ),
  );

  /// 오늘 값: 어젯밤 수면, 어제 운동, 오늘 걸음, 오늘 아침 HRV(예시).
  final DailyHealth today = const DailyHealth(
    sleepMinutes: 430,
    exerciseMinutes: 35,
    steps: 6200,
    hrv: 53,
  );

  /// 캘린더 연결 전 예시 일정. 예시 데이터를 지우면 함께 사라져요.
  final List<CalendarEvent> sampleEvents = const [
    CalendarEvent(
      id: 'ev',
      title: '알바 18–22시',
      startMinute: 18 * 60,
      endMinute: 22 * 60,
    ),
  ];
}
