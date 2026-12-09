import '../domain/models.dart';

/// 1단계용 가짜 데이터. 실제 건강앱·캘린더 연결은 2·5단계에서 바꿔 끼워요.
/// 값은 홈 타일 시안과 같아요.
class SampleData {
  SampleData({DateTime? today}) : today = today ?? DateTime(2026, 11, 28, 14, 10);

  final DateTime today;

  DateTime at(int hour, [int minute = 0]) => DateTime(today.year, today.month, today.day, hour, minute);

  /// 다가오는 날(D-day). 예전 이름 그대로 exam이에요.
  String get examName => '제주 여행';
  DateTime get examDate => DateTime(2027, 3, 20);

  /// 분류는 사용자가 만드는 이름표예요. 공부는 여러 분류 중 하나일 뿐이에요.
  late final subjects = const [
    Subject(id: 'work', name: '업무', paletteIndex: 0, dailyGoalMinutes: 120),
    Subject(id: 'life', name: '개인', paletteIndex: 1, dailyGoalMinutes: 0),
    Subject(id: 'gym', name: '운동', paletteIndex: 2, dailyGoalMinutes: 60),
    Subject(id: 'study', name: '공부', paletteIndex: 3, dailyGoalMinutes: 60),
  ];

  late final tasks = [
    StudyTask(id: 'g1', subjectId: 'gym', title: '아침 스트레칭', start: at(9), done: true),
    StudyTask(id: 'l1', subjectId: 'life', title: '은행 서류 제출', start: at(10), done: true),
    StudyTask(id: 's1', subjectId: 'study', title: '영어 단어 30개', start: at(12), done: true),
    StudyTask(id: 'w1', subjectId: 'work', title: '분기 보고서 초안', start: at(14)),
    StudyTask(id: 'w2', subjectId: 'work', title: '회의 자료 정리', start: at(15, 40)),
    StudyTask(id: 'n1', title: '택배 반품 접수', start: at(16, 30)),
    StudyTask(
      id: 'l2',
      subjectId: 'life',
      title: '내일 여행 짐 싸기',
      start: at(21, 30),
      link: EventLink(eventId: 'dinner', eventStart: at(18), eventTitle: '저녁 약속'),
    ),
  ];

  late final events = [CalendarEvent(id: 'dinner', title: '저녁 약속', start: at(18), end: at(21))];

  /// 오늘 분류별로 타이머로 잰 시간(분).
  late final studiedMinutes = const {'work': 42, 'gym': 45, 'study': 30};

  /// 최근 4주 타이머 기록을 시간대별로 합친 값(분).
  late final focusMinutesByHour = const [
    0, 0, 0, 0, 0, 0, 0, 0, //
    90, 160, 240, 210, 120, 260, 420, 380, //
    250, 140, 60, 90, 150, 110, 40, 0,
  ];

  late final todayHealth = const DailyHealth(sleepMinutes: 430, workoutMinutes: 35, steps: 6240, hrv: 52);

  /// 최근 28일 기록. 평소 수면 6시간 30분, 운동 35분, 걸음 7,000, HRV 45 근처.
  late final healthHistory = List.generate(28, (i) {
    final wobble = (i % 5) - 2; // -2..2
    return DailyHealth(
      sleepMinutes: 390 + wobble * 10,
      workoutMinutes: 35 + wobble * 3,
      steps: 7000 + wobble * 400,
      hrv: 45 + wobble.toDouble(),
    );
  });
}
