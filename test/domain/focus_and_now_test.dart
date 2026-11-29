import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/domain/dates.dart';
import 'package:suheom_planner/domain/focus_window.dart';
import 'package:suheom_planner/domain/models.dart';
import 'package:suheom_planner/domain/now_task.dart';

void main() {
  group('집중 시간대', () {
    test('세션을 1시간 칸으로 나눠 더해요', () {
      final byHour = minutesByHour([
        FocusSession(start: DateTime(2026, 11, 28, 13, 30), minutes: 60),
        FocusSession(start: DateTime(2026, 11, 27, 14, 0), minutes: 45),
      ]);
      expect(byHour, {13: 30, 14: 75});
    });

    test('연속 2시간 합이 가장 큰 구간', () {
      const byHour = {9: 120, 10: 200, 11: 280, 12: 240, 13: 160, 14: 320, 15: 360, 16: 280};
      final w = bestFocusWindow(byHour)!;
      expect(w.startHour, 14);
      expect(w.label, '14–16시');
    });

    test('합이 같으면 이른 시간대, 기록이 없으면 null', () {
      expect(bestFocusWindow({9: 60, 10: 60, 20: 60, 21: 60})!.startHour, 9);
      expect(bestFocusWindow({}), isNull);
    });
  });

  group('지금 할 일', () {
    const tasks = [
      StudyTask(id: 'e1', subjectId: 'eng', title: '단어', startMinute: 480, done: true),
      StudyTask(id: 'a1', subjectId: 'law', title: '기출', startMinute: 840, durationMinutes: 90),
      StudyTask(id: 'e2', subjectId: 'eng', title: '독해', startMinute: 900),
      StudyTask(id: 'x1', subjectId: 'kor', title: '알바와 겹침', startMinute: 1110),
    ];
    const events = [CalendarEvent(id: 'ev', title: '알바', startMinute: 1080, endMinute: 1320)];
    const progress = {'law': 0.35, 'eng': 0.2, 'kor': 0.5};

    test('집중 시간대가 아니면 지금 이후 가장 가까운 할 일', () {
      final pick = pickNowTask(
        tasks: tasks,
        events: events,
        nowMinute: 720,
        focus: const FocusWindow(14),
        subjectProgress: progress,
      )!;
      expect(pick.task.id, 'a1');
      expect(pick.byFocus, isFalse);
    });

    test('집중 시간대면 가장 뒤처진 과목을 먼저', () {
      final pick = pickNowTask(
        tasks: tasks,
        events: events,
        nowMinute: 850,
        focus: const FocusWindow(14),
        subjectProgress: progress,
      )!;
      expect(pick.task.id, 'e2');
      expect(pick.byFocus, isTrue);
    });

    test('캘린더 일정과 겹치는 할 일은 빼요', () {
      final pick = pickNowTask(tasks: tasks, events: events, nowMinute: 1000)!;
      expect(pick.task.id, isNot('x1'));
    });

    test('모두 지난 시각이면 가장 이른 미완료 할 일, 다 끝냈으면 null', () {
      expect(pickNowTask(tasks: tasks, events: events, nowMinute: 1430)!.task.id, 'a1');
      expect(
        pickNowTask(tasks: [tasks.first], events: events, nowMinute: 600),
        isNull,
      );
    });
  });

  group('날짜', () {
    test('D-day와 한국어 날짜', () {
      expect(ddayLabel(daysUntil(DateTime(2026, 11, 28, 23, 59), DateTime(2027, 3, 20))), 'D-112');
      expect(ddayLabel(0), 'D-DAY');
      expect(ddayLabel(-3), 'D+3');
      expect(koreanDateLabel(DateTime(2026, 11, 28)), '11월 28일 토요일');
      expect(mondayOf(DateTime(2026, 11, 29)), DateTime(2026, 11, 23));
      expect(hhmm(14 * 60), '14:00');
    });
  });
}
