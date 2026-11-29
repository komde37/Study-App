import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/domain/focus_window.dart';
import 'package:suheom_planner/domain/study_stats.dart';

void main() {
  final sessions = [
    FocusSession(start: DateTime(2026, 11, 23, 9), minutes: 180, subjectId: 'law'),
    FocusSession(start: DateTime(2026, 11, 23, 14), minutes: 180, subjectId: 'eng'),
    FocusSession(start: DateTime(2026, 11, 25, 10), minutes: 90, subjectId: 'law'),
    FocusSession(start: DateTime(2026, 11, 28, 8), minutes: 40, subjectId: 'eng'),
  ];

  test('그날 공부한 분을 더해요', () {
    expect(studyMinutesOn(sessions, DateTime(2026, 11, 23)), 360);
    expect(studyMinutesOn(sessions, DateTime(2026, 11, 24)), 0);
  });

  test('주간 링은 하루 목표 대비 비율이고 1을 넘지 않아요', () {
    final week = weekProgress(sessions, DateTime(2026, 11, 23), 180);
    expect(week, [1.0, 0.0, 0.5, 0.0, 0.0, 40 / 180, 0.0]);
    expect(weekProgress(sessions, DateTime(2026, 11, 23), 0), List.filled(7, 0.0));
  });

  test('과목별 진행은 그 과목 목표 대비, 목표 0이면 1', () {
    final p = subjectProgress(sessions, DateTime(2026, 11, 23), {'law': 120, 'eng': 360, 'his': 0});
    expect(p, {'law': 1.0, 'eng': 0.5, 'his': 1.0});
  });
}
