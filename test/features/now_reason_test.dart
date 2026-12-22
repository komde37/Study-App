import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/features/home/now_reason.dart';

import '../support/fake_health_source.dart';

/// "지금 할 일" 아래 이유 줄: 폰 안의 문장 틀과, "AI로 쓰기" 때 서버로 보내는 값.
void main() {
  final wed = DateTime(2026, 12, 2);
  late DateTime now;
  late HomeController c;
  late StudyRepository repo;
  late String law;

  Future<void> seed({bool focusHistory = false, List<CalendarEvent> events = const []}) async {
    final db = memoryDb();
    addTearDown(db.close);
    repo = StudyRepository(db);
    c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(wed, sleepMinutes: 420, hrv: 60)),
      clock: () => now,
      db: db,
      calendar: FakeCalendarSource(events: events),
    );
    await repo.setExam('9급 공무원 행정직', DateTime(2027, 3, 20));
    law = (await repo.addSubject(name: '행정법', dailyGoalMinutes: 120)).id;
    await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
    if (focusHistory) {
      // 지난 엿새 동안 14~16시에 공부했어요 → 집중 시간대 14–16시.
      for (var i = 1; i <= 6; i++) {
        await repo.startTimer(subjectId: law, now: DateTime(2026, 12, 2 - i, 14));
        await repo.stopTimer(DateTime(2026, 12, 2 - i, 16));
      }
    }
  }

  StudyTask nowTask() => c.data.nowTask(c.data.tasks)!;

  test('가장 가까운 시각의 할 일: 그 시각을 말해요', () async {
    now = DateTime(2026, 12, 2, 10, 10);
    await seed();
    await repo.addTask(subjectId: law, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 11));
    await c.refresh();
    expect(templateReason(c.data, nowTask()), '11:00에 시작하는 가장 가까운 할 일이에요');

    now = DateTime(2026, 12, 2, 11, 20);
    await c.refresh();
    expect(templateReason(c.data, nowTask()), '11:00에 시작하기로 한 할 일이에요');

    now = DateTime(2026, 12, 2, 13);
    await c.refresh();
    expect(templateReason(c.data, nowTask()), '11:00에 하려던 할 일이 아직 남았어요');
  });

  test('시각을 정한 할 일이 없으면 시간 없이 적은 할 일부터라고 말해요', () async {
    now = DateTime(2026, 12, 2, 10, 10);
    await seed();
    await repo.addTask(subjectId: law, title: '판례 정리', day: wed);
    await c.refresh();
    expect(templateReason(c.data, nowTask()), '시각을 정한 남은 할 일이 없어서, 시간 없이 적은 할 일부터예요');
  });

  test('집중 시간대에는 그 시간대와 분류의 오늘 목표 대비 집중한 양을 말해요', () async {
    now = DateTime(2026, 12, 2, 14, 10);
    await seed(focusHistory: true);
    await repo.addTask(subjectId: law, title: '판례 정리', day: wed);
    await c.refresh();
    expect(c.data.focus?.label, '14–16시');
    expect(templateReason(c.data, nowTask()), '집중이 잘 되는 14–16시예요. 오늘 행정법 목표의 0%를 했어요');
  });

  test('보내는 값: 서버가 받는 모양 그대로, 건강 기록 · 일정 제목 · 시험 이름은 없어요', () async {
    now = DateTime(2026, 12, 2, 14, 10);
    await seed(
      focusHistory: true,
      events: [
        CalendarEvent(id: 'e', title: '병원 예약', start: DateTime(2026, 12, 2, 15, 40), end: DateTime(2026, 12, 2, 16)),
      ],
    );
    await repo.addTask(subjectId: law, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 14, 30));
    await c.refresh();

    final input = reasonInput(c.data, nowTask());
    expect(input, {
      'now': '14:10',
      'weekday': '수',
      'task': {'subject': '행정법', 'title': '판례 정리', 'start': '14:30'},
      'subjects': [
        {'name': '행정법', 'doneMin': 0, 'goalMin': c.data.todayGoalOf(c.data.subjects.first)},
        {'name': '영어', 'doneMin': 0, 'goalMin': c.data.todayGoalOf(c.data.subjects.last)},
      ],
      'focus': {'start': '14:00', 'end': '16:00', 'inside': true},
      'examDaysLeft': 108,
      'nextEventMin': 90,
    });
    final text = input.toString();
    for (final secret in ['병원', '9급', '공무원', 'hrv', 'sleep', 'condition']) {
      expect(text.contains(secret), isFalse, reason: secret);
    }
  });

  test('보내는 글에는 줄바꿈 같은 제어 문자가 없어요(서버는 받지 않아요)', () async {
    now = DateTime(2026, 12, 2, 10);
    await seed();
    await repo.addTask(subjectId: law, title: '판례\n정리\t2회독', day: wed);
    await c.refresh();
    final task = reasonInput(c.data, nowTask())['task']! as Map;
    expect(task['title'], '판례 정리 2회독');
  });

  test('분류 없는 할 일은 "분류 없음"으로 보내요(서버는 빈 분류를 받지 않아요)', () async {
    now = DateTime(2026, 12, 2, 10);
    await seed();
    await repo.addTask(title: '장보기', day: wed, start: DateTime(2026, 12, 2, 9, 30));
    await c.refresh();
    final task = reasonInput(c.data, c.data.tasks.firstWhere((t) => t.title == '장보기'))['task']! as Map;
    expect(task['subject'], '분류 없음');
    expect(task['title'], '장보기');
  });
}
