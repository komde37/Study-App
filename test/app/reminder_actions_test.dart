import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/reminders/reminder_actions.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/reminders.dart';
import 'package:study_planner/domain/replan.dart' show TaskMove;

import '../support/fake_health_source.dart';

/// 알림의 시작 · 연기 · 완료 버튼(앱을 열지 않고 처리하는 쪽).
///
/// 기준: 2026-12-02 수요일 15:55, 16시 "판례 정리" 알림이 곧 울려요.
/// 목요일에는 휴대폰 캘린더에 학원(15~17시), 앱에서 적은 스터디(17~18시)가 있어요.
void main() {
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);
  final now = DateTime(2026, 12, 2, 15, 55);
  late AppDatabase db;
  late StudyRepository study;
  late FakeCalendarSource calendar;
  late FakeReminders reminders;
  late String lawId;
  late String taskId;

  setUp(() async {
    db = memoryDb();
    study = StudyRepository(db);
    calendar = FakeCalendarSource(
      events: [
        CalendarEvent(id: 'academy', title: '학원', start: DateTime(2026, 12, 3, 15), end: DateTime(2026, 12, 3, 17)),
      ],
    );
    reminders = FakeReminders();
    lawId = (await study.addSubject(name: '행정법', dailyGoalMinutes: 120)).id;
    taskId = await study.addTask(subjectId: lawId, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 16));
    await study.addNote(
      kind: NoteKind.event,
      day: thu,
      body: '스터디',
      start: DateTime(2026, 12, 3, 17),
      end: DateTime(2026, 12, 3, 18),
    );
  });
  tearDown(() => db.close());

  Future<StudyTask> reload() async => (await study.load(now)).tasks.firstWhere((t) => t.id == taskId);

  Future<TaskMove?> press(ReminderAction action, {String? id, String? reply}) => applyReminderAction(
    action: action,
    taskId: id ?? taskId,
    study: study,
    calendar: calendar,
    reminders: reminders,
    now: now,
    reply: reply,
  );

  test('알림 버튼 ID는 안드로이드와 iOS가 같고, 모르는 ID는 무시해요', () {
    expect(
      [for (final a in ReminderAction.values) (a.id, a.label)],
      [('start', '시작'), ('postpone', '연기'), ('done', '완료')],
    );
    expect(ReminderAction.fromId('postpone'), ReminderAction.postpone);
    expect(ReminderAction.fromId(null), isNull);
    expect(ReminderAction.fromId('snooze'), isNull);
  });

  test('알림에는 어느 할 일인지 담겨 있어요(버튼을 누르면 그 할 일을 찾아요)', () {
    final planned = planReminders(
      tasks: [StudyTask(id: 't1', subjectId: 's', title: '단어', start: DateTime(2026, 12, 2, 16))],
      subjectOf: (_) => null,
      now: now,
    );
    expect(planned.single.taskId, 't1');
  });

  test('연기: 다음 날 고정 약속(캘린더 · 앱 일정)을 피한 가장 가까운 빈 시간으로, 알림도 그 시각으로', () async {
    final move = await press(ReminderAction.postpone);
    // 목 16시는 학원, 17시는 스터디. 2시간 차이로 같으면 이른 쪽 14시.
    expect(move?.start, DateTime(2026, 12, 3, 14));
    final t = await reload();
    expect((t.onDay, t.start, t.movedFrom, t.done), (thu, DateTime(2026, 12, 3, 14), wed, false));
    expect(reminders.scheduled.map((r) => (r.taskId, r.at)), [(taskId, DateTime(2026, 12, 3, 14))]);
  });

  test('연기: 캘린더 권한이 없어도 앱 일정과 다른 할 일은 피해요', () async {
    calendar.state = CalendarAccess.denied;
    await study.addTask(subjectId: lawId, title: '기출', day: thu, start: DateTime(2026, 12, 3, 16));
    await press(ReminderAction.postpone);
    // 16시는 다른 할 일(16~17시), 17시는 스터디 → 15시(학원은 모르니 비어 있다고 봐요).
    expect((await reload()).start, DateTime(2026, 12, 3, 15));
  });

  test('완료: 완료로 표시하고 그 알림은 지워요', () async {
    await press(ReminderAction.done);
    expect((await reload()).done, isTrue);
    expect(reminders.scheduled, isEmpty);
  });

  test('시작: 그 할 일로 타이머를 재요', () async {
    await press(ReminderAction.start);
    final running = (await study.load(now)).running;
    expect((running?.subjectId, running?.taskId, running?.start), (lawId, taskId, now));
  });

  test('이미 끝낸 할 일이나 지운 할 일이면 아무것도 바꾸지 않고 알림만 다시 잡아요', () async {
    await study.setTaskDone(taskId, true);
    expect(await press(ReminderAction.postpone), isNull);
    expect((await reload()).onDay, wed);
    expect(await press(ReminderAction.done, id: 'gone'), isNull);
    expect(reminders.replaceCalls, 2);
  });

  test('앱이 켜져 있을 때 누른 버튼은 컨트롤러가 처리하고 화면에도 바로 보여요', () async {
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted),
      clock: () => now,
      db: db,
      calendar: calendar,
      reminders: reminders,
    );
    await c.refresh();
    await c.handleReminderAction(ReminderAction.postpone, taskId);
    final t = c.data.tasks.firstWhere((t) => t.id == taskId);
    expect((t.onDay, t.start), (thu, DateTime(2026, 12, 3, 14)));
    expect(c.data.movedThisWeek.map((t) => t.title), ['판례 정리']);
  });

  group('연기에 답장처럼 적기', () {
    test('"30분 뒤": 지금부터 30분 뒤로 옮기고, 그 시각에 다시 울리고, 어떻게 했는지 알려 줘요', () async {
      final move = await press(ReminderAction.postpone, reply: '30분 뒤');
      expect(move?.start, DateTime(2026, 12, 2, 16, 25));
      final t = await reload();
      expect((t.onDay, t.start, t.movedFrom), (wed, DateTime(2026, 12, 2, 16, 25), null));
      expect(reminders.scheduled.map((r) => (r.taskId, r.at)), [(taskId, DateTime(2026, 12, 2, 16, 25))]);
      expect(reminders.replyResults, [(taskId, '판례 정리', '옮겼어요 · 16:25', false)]);
    });

    test('"내일 9시": 적은 그 시각으로', () async {
      await press(ReminderAction.postpone, reply: '내일 9시');
      final t = await reload();
      expect((t.onDay, t.start, t.movedFrom), (thu, DateTime(2026, 12, 3, 9), wed));
      expect(reminders.replyResults.last.$3, '옮겼어요 · 내일 9:00');
    });

    test('"목요일": 날만 적으면 그 날 원래 시각 근처 빈 시간으로(버튼 연기와 같은 방식)', () async {
      await press(ReminderAction.postpone, reply: '목요일로 미뤄줘');
      // 목 16시는 학원, 17시는 스터디 → 14시.
      expect((await reload()).start, DateTime(2026, 12, 3, 14));
      expect(reminders.replyResults.last.$3, '옮겼어요 · 내일 14:00');
    });

    test('"완료" · "시작"을 적어도 버튼과 같아요', () async {
      await press(ReminderAction.postpone, reply: '시작');
      final running = (await study.load(now)).running;
      expect(running?.taskId, taskId);
      expect(reminders.replyResults.last.$3, '타이머를 시작했어요');

      await study.stopTimer(now.add(const Duration(minutes: 1)));
      await press(ReminderAction.postpone, reply: '다 했어');
      expect((await reload()).done, isTrue);
      expect(reminders.replyResults.last.$3, '완료로 표시했어요');
    });

    test('빈 답은 버튼 연기와 같아요(확인 알림 없이). "연기"라고 적으면 같은 자리로 옮기고 답해 줘요', () async {
      await press(ReminderAction.postpone, reply: '  ');
      expect((await reload()).start, DateTime(2026, 12, 3, 14));
      expect(reminders.replyResults, isEmpty);

      await press(ReminderAction.postpone, reply: '연기');
      // 목 14시 → 금 같은 시각.
      expect((await reload()).start, DateTime(2026, 12, 4, 14));
      expect(reminders.replyResults.single.$3, startsWith('옮겼어요 · '));
    });

    test('이미 지난 때를 적으면 옮기지 않고, 지났다고 알리며 다시 물어요', () async {
      final before = await reload();
      expect(await press(ReminderAction.postpone, reply: '오늘 3시'), isNull);
      expect((await reload()).start, before.start);
      expect(reminders.replyResults.single.$3, startsWith('"오늘 3시" — 이미 지난 때예요'));
      expect(reminders.replyResults.single.$4, isTrue);
    });

    test('읽지 못한 답이면 아무것도 바꾸지 않고, 버튼이 있는 알림으로 다시 물어요', () async {
      expect(await press(ReminderAction.postpone, reply: '저녁에'), isNull);
      final t = await reload();
      expect((t.onDay, t.start), (wed, DateTime(2026, 12, 2, 16)));
      expect(reminders.replyResults.single, (taskId, '판례 정리', '"저녁에" — 읽지 못했어요. 예: 30분 뒤 · 4시 · 내일 · 완료', true));
    });

    test('앱이 켜져 있을 때 적은 답도 컨트롤러가 같은 규칙으로 처리해요', () async {
      final c = controllerWith(
        FakeHealthSource(state: HealthAccess.granted),
        clock: () => now,
        db: db,
        calendar: calendar,
        reminders: reminders,
      );
      await c.refresh();
      await c.handleReminderAction(ReminderAction.postpone, taskId, '1시간 뒤');
      expect(c.data.tasks.firstWhere((t) => t.id == taskId).start, DateTime(2026, 12, 2, 16, 55));
    });
  });
}
