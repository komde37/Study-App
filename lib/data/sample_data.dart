import '../design/tokens.dart';
import '../domain/models.dart';

/// 1단계용 가짜 데이터. 실제 건강앱·캘린더 연결은 2·5단계에서 바꿔 끼워요.
/// 값은 홈 타일 시안과 같아요.
class SampleData {
  SampleData({DateTime? today})
      : today = today ?? DateTime(2026, 11, 28, 14, 10);

  final DateTime today;

  DateTime at(int hour, [int minute = 0]) =>
      DateTime(today.year, today.month, today.day, hour, minute);

  String get examName => '9급 공무원 일반행정';
  DateTime get examDate => DateTime(2027, 3, 20);

  late final subjects = const [
    Subject(id: 'law', name: '행정법', palette: SubjectPalettes.purple, dailyGoalMinutes: 120),
    Subject(id: 'eng', name: '영어', palette: SubjectPalettes.blue, dailyGoalMinutes: 90),
    Subject(id: 'kor', name: '국어', palette: SubjectPalettes.red, dailyGoalMinutes: 60),
    Subject(id: 'his', name: '한국사', palette: SubjectPalettes.mono, dailyGoalMinutes: 60),
  ];

  late final tasks = [
    StudyTask(id: 'e1', subjectId: 'eng', title: '영어 단어 Day 23', start: at(10), done: true),
    StudyTask(id: 'k1', subjectId: 'kor', title: '문법 강의 7강', start: at(12), done: true),
    StudyTask(id: 'h1', subjectId: 'his', title: '근현대사 3강', start: at(9), done: true),
    StudyTask(id: 'a1', subjectId: 'law', title: '행정법 기출 2회독', start: at(14)),
    StudyTask(id: 'a2', subjectId: 'law', title: '판례 요약 30개', start: at(15, 40)),
    StudyTask(id: 'e2', subjectId: 'eng', title: '독해 지문 5개', start: at(16, 30)),
    StudyTask(
      id: 'k2',
      subjectId: 'kor',
      title: '오답 정리',
      start: at(22, 30),
      linkedEventId: 'job',
    ),
  ];

  late final events = [
    CalendarEvent(id: 'job', title: '편의점 알바', start: at(18), end: at(22)),
  ];

  /// 오늘 과목별 공부한 시간(분).
  late final studiedMinutes = const {'law': 42, 'eng': 45, 'kor': 30, 'his': 60};

  /// 최근 4주 타이머 기록을 시간대별로 합친 값(분).
  late final focusMinutesByHour = const [
    0, 0, 0, 0, 0, 0, 0, 0, //
    90, 160, 240, 210, 120, 260, 420, 380, //
    250, 140, 60, 90, 150, 110, 40, 0,
  ];

  /// 이번 주(월~일) 날마다 목표 대비 달성률.
  late final weekProgress = const [1.0, 0.8, 1.0, 0.45, 0.9, 0.4, 0.0];

  late final todayHealth = const DailyHealth(
    sleepMinutes: 430,
    workoutMinutes: 35,
    steps: 6240,
    hrv: 52,
  );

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
