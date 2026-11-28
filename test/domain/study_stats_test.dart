import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/study_stats.dart';

void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  StudySession s(String subject, DateTime start, DateTime? end) =>
      StudySession(id: 0, subjectId: subject, start: start, end: end);

  test('오늘 과목별 공부 시간: 자정을 넘긴 기록은 오늘 몫만, 재는 중이면 지금까지', () {
    final sessions = [
      s('law', t(27, 23, 30), t(28, 0, 30)),
      s('law', t(28, 9), t(28, 10)),
      s('eng', t(28, 13, 40), null),
    ];
    final m = studiedMinutesOn(DateTime(2026, 11, 28), sessions, t(28, 14, 10));
    expect(m, {'law': 90, 'eng': 30});
  });

  test('집중 시간대용 시간별 합계는 최근 28일만', () {
    final sessions = [
      s('law', t(28, 14, 30), t(28, 15, 30)),
      s('law', DateTime(2026, 10, 31, 14), DateTime(2026, 10, 31, 16)), // 10월 31일: 28일(11월 1~28일) 밖
    ];
    final m = focusMinutesByHour(sessions, t(28, 20));
    expect(m[14], 30);
    expect(m[15], 30);
    expect(m.reduce((a, b) => a + b), 60);
  });

  test('주간 달성률: 목표 대비, 넘으면 1, 아직 안 온 날은 0', () {
    final sessions = [
      s('law', t(23, 9), t(23, 12)), // 월 180분
      s('law', t(24, 9), t(24, 10)), // 화 60분
    ];
    final p = weekProgress(sessions, DateTime(2026, 11, 23), 120, t(24, 20));
    expect(p[0], 1.0);
    expect(p[1], 0.5);
    expect(p.sublist(2), everyElement(0.0));
  });

  test('주 시작은 월요일', () {
    expect(weekStartOf(t(28, 14)), DateTime(2026, 11, 23)); // 토
    expect(weekStartOf(t(23, 0)), DateTime(2026, 11, 23)); // 월
    expect(weekStartOf(t(29, 23)), DateTime(2026, 11, 23)); // 일
  });

  test('주간 달성률: 컨디션 제안으로 바꾼 날은 바꾼 목표로', () {
    final sessions = [
      s('law', t(23, 9), t(23, 10)), // 월 60분
      s('law', t(24, 9), t(24, 10)), // 화 60분
    ];
    final p = weekProgress(
      sessions,
      DateTime(2026, 11, 23),
      120,
      t(24, 20),
      adjustByDay: {DateTime(2026, 11, 24): -60, DateTime(2026, 11, 23): 30},
    );
    expect(p[0], 0.4); // 60 / 150
    expect(p[1], 1.0); // 60 / 60
  });
}
