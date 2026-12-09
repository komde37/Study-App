import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/reminders.dart';

void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  const law = Subject(id: 'law', name: '행정법', paletteIndex: 0, dailyGoalMinutes: 60);
  Subject? subjectOf(String? id) => id == 'law' ? law : null;

  StudyTask task(String id, DateTime? start, {bool done = false, String subjectId = 'law'}) =>
      StudyTask(id: id, subjectId: subjectId, title: '할 일 $id', start: start, done: done);

  test('가까운 3일 안에 시작할, 안 한 할 일만 시작 시각에 알려요', () {
    final plan = planReminders(
      tasks: [
        task('later', t(28, 15)),
        task('soon', t(28, 10)),
        task('past', t(28, 8)),
        task('done', t(28, 11), done: true),
        task('notime', null),
        task('far', t(31, 10)),
      ],
      subjectOf: subjectOf,
      now: t(28, 9),
    );
    expect([for (final r in plan) r.title], ['할 일 soon', '할 일 later']);
    expect(plan.first.at, t(28, 10));
    expect(plan.first.body, '행정법 · 10:00에 시작해요');
  });

  test('과목을 못 찾으면 시각만 써요', () {
    final plan = planReminders(
      tasks: [task('x', t(28, 10), subjectId: 'gone')],
      subjectOf: subjectOf,
      now: t(28, 9),
    );
    expect(plan.single.body, '10:00에 시작해요');
  });

  test('iOS 예약 수 제한 때문에 60개까지만', () {
    final many = [for (var i = 0; i < 80; i++) task('t$i', t(28, 10).add(Duration(minutes: i)))];
    final plan = planReminders(tasks: many, subjectOf: subjectOf, now: t(28, 9));
    expect(plan, hasLength(maxPlannedReminders));
    expect(plan.last.title, '할 일 t59');
  });

  test('알림 번호는 할 일마다 늘 같고, 일정 변경 알림 번호와 겹치지 않아요', () {
    expect(reminderIdOf('abc'), reminderIdOf('abc'));
    expect(reminderIdOf('abc'), isNot(reminderIdOf('abd')));
    for (var i = 0; i < 2000; i++) {
      final id = reminderIdOf('task$i');
      expect(id, greaterThan(scheduleChangedNotificationId));
      expect(id, lessThanOrEqualTo(0x7fffffff));
    }
  });
}
