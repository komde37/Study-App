import 'package:material_ui/material_ui.dart';

import '../../domain/focus_window.dart';
import '../../domain/models.dart';

/// 과목 이름과 색(개발 준비서 "디자인 토큰"의 과목 색).
class SubjectStyle {
  const SubjectStyle({
    required this.id,
    required this.name,
    required this.color,
    required this.onColorSub,
  });

  final String id;
  final String name;

  /// 과목 색. 체크박스, 지금 할 일 타일 바탕에 써요.
  final Color color;

  /// 과목 색 바탕 위의 보조 글자 색.
  final Color onColorSub;
}

const subjects = <String, SubjectStyle>{
  'law': SubjectStyle(id: 'law', name: '행정법', color: Color(0xFF7C3AAE), onColorSub: Color(0xFFEBDDF7)),
  'eng': SubjectStyle(id: 'eng', name: '영어', color: Color(0xFF2F5BD8), onColorSub: Color(0xFFE3EAFB)),
  'kor': SubjectStyle(id: 'kor', name: '국어', color: Color(0xFFB4232A), onColorSub: Color(0xFFFBE3E4)),
  'his': SubjectStyle(id: 'his', name: '한국사', color: Color(0xFF111111), onColorSub: Color(0xFFD4D4D8)),
};

/// 1단계(뼈대와 홈 화면)용 예시 데이터예요.
/// 2단계에서 건강앱·캘린더·기기 DB를 연결하면 이 파일을 실제 데이터로 바꿔요.
class HomeSampleData {
  HomeSampleData(this.now);

  final DateTime now;

  /// 시험일(예시).
  final DateTime examDate = DateTime(2027, 3, 20);

  final List<StudyTask> tasks = const [
    StudyTask(id: 'e1', subjectId: 'eng', title: '영어 단어 Day 23', startMinute: 8 * 60, durationMinutes: 40, done: true),
    StudyTask(id: 'k1', subjectId: 'kor', title: '문법 강의 7강', startMinute: 10 * 60, done: true),
    StudyTask(id: 'h1', subjectId: 'his', title: '근현대사 3강', startMinute: 11 * 60, done: true),
    StudyTask(id: 'a1', subjectId: 'law', title: '행정법 기출 2회독', startMinute: 14 * 60, durationMinutes: 90),
    StudyTask(id: 'a2', subjectId: 'law', title: '판례 요약 30개', startMinute: 16 * 60),
    StudyTask(id: 'e2', subjectId: 'eng', title: '독해 지문 5개', startMinute: 22 * 60 + 30, durationMinutes: 40),
    StudyTask(id: 'k2', subjectId: 'kor', title: '오답 정리', startMinute: 23 * 60 + 10, durationMinutes: 40),
  ];

  final List<CalendarEvent> events = const [
    CalendarEvent(id: 'ev', title: '알바 18–22시', startMinute: 18 * 60, endMinute: 22 * 60),
  ];

  /// 오늘 과목별 진행(공부한 시간 / 과목 목표 시간). "지금 할 일" 고를 때 써요.
  final Map<String, double> subjectProgress = const {
    'law': 0.35,
    'eng': 0.5,
    'kor': 0.5,
    'his': 1.0,
  };

  /// 최근 4주 시간대별 집중 분(타이머 기록 합계, 예시).
  final Map<int, int> focusByHour = const {
    9: 120, 10: 200, 11: 280, 12: 240, 13: 160, 14: 320,
    15: 360, 16: 280, 17: 160, 18: 200, 19: 120, 20: 80,
  };

  /// 지난 28일 건강 기록(예시). 오래된 날부터.
  final List<DailyHealth> healthHistory = List.generate(
    28,
    (_) => const DailyHealth(sleepMinutes: 390, exerciseMinutes: 32, steps: 7500, hrv: 42),
  );

  /// 오늘 값: 어젯밤 수면, 어제 운동, 오늘 걸음, 오늘 아침 HRV(예시).
  final DailyHealth healthToday =
      const DailyHealth(sleepMinutes: 430, exerciseMinutes: 35, steps: 6200, hrv: 53);

  /// 이번 주 월~일 중 지난 날들의 달성률(예시). 오늘은 할 일 완료 비율로 계산해요.
  final List<double> pastWeekProgress = const [1.0, 0.8, 1.0, 0.45, 0.9, 0.4, 0.7];

  FocusWindow? get focusWindow => bestFocusWindow(focusByHour);
}
