import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:study_planner/app/background.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/schedule_changes.dart';
import 'package:study_planner/features/edit/task_sheet.dart';

import '../support/fake_health_source.dart';

void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  final today = DateTime(2026, 11, 28);
  var now = t(28, 9);

  late AppDatabase db;
  late FakeCalendarSource calendar;
  late FakeReminders reminders;
  late HomeController c;
  late String lawId;

  CalendarEvent lesson(DateTime start, {String id = 'ev1'}) =>
      CalendarEvent(id: id, title: '학원 수업', start: start, end: start.add(const Duration(hours: 2)));

  setUp(() async {
    now = t(28, 9);
    db = memoryDb();
    calendar = FakeCalendarSource(events: [lesson(t(28, 14))]);
    reminders = FakeReminders();
    c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar, reminders: reminders);
    lawId = (await StudyRepository(db).addSubject(name: '행정법')).id;
    await c.refresh();
  });
  tearDown(() => db.close());

  /// 14시 수업 끝나고 16:30 복습(일정 시작보다 150분 뒤).
  Future<StudyTask> addReview() async {
    await c.saveTask(
      day: today,
      draft: TaskDraft(
        title: '수업 복습',
        subjectId: lawId,
        time: const TimeOfDay(hour: 16, minute: 30),
        link: EventLink.to(c.data.linkableEventsOn(today).single),
      ),
    );
    return c.data.tasks.single;
  }

  test('캘린더 일정을 읽어 홈 일정에 넣어요', () {
    expect(c.calendarAccess, CalendarAccess.granted);
    expect(c.data.calendarPrompt, isNull);
    expect(c.data.eventsOn(today).single.title, '학원 수업');
    expect(c.data.eventsOn(DateTime(2026, 11, 29)), isEmpty);
    // 이번 주 월요일부터 다음 주 일요일까지 읽어요(변경 확인 범위 오늘+7일도 이 안이에요).
    expect(calendar.reads.last, (DateTime(2026, 11, 23), DateTime(2026, 12, 7)));
    expect(c.data.eventsOn(DateTime(2026, 12, 6)), isEmpty);
  });

  test('아직 묻지 않았으면 안내를 보이고, 누르면 권한을 묻고 바로 읽어요', () async {
    calendar.state = CalendarAccess.notAsked;
    await c.refresh();
    expect(c.data.calendarPrompt, '캘린더 일정 불러오기');
    expect(c.data.events, isEmpty);
    await c.connectCalendar();
    expect(calendar.requests, 1);
    expect(c.data.calendarPrompt, isNull);
    expect(c.data.events, hasLength(1));
  });

  test('거절했으면 설정 화면을 열어요', () async {
    calendar.state = CalendarAccess.denied;
    await c.refresh();
    expect(c.data.calendarPrompt, '캘린더 권한 켜기');
    await c.connectCalendar();
    expect(calendar.settingsOpened, 1);
    expect(calendar.requests, 0);
  });

  test('일정에 붙인 할 일: 일정이 늦춰지면 바뀐 것으로 보이고, 따라가기를 고르면 같이 옮겨요', () async {
    final task = await addReview();
    expect(task.link!.eventStart, t(28, 14));
    expect(c.changes, isEmpty);

    calendar.events = [lesson(t(28, 15))];
    await c.refresh();
    final moved = c.changes.single as EventMoved;
    expect(moved.followStart, t(28, 17, 30));
    expect(c.data.changeCount, 1);

    await c.applyChanges(const {});
    final after = c.data.tasks.single;
    expect(after.start, t(28, 17, 30));
    expect(after.link!.eventStart, t(28, 15));
    expect(c.changes, isEmpty);
    await c.refresh();
    expect(c.changes, isEmpty, reason: '고른 뒤에는 같은 변경을 다시 묻지 않아요');
  });

  test('그대로 두기: 시각은 그대로, 새 일정 시각 기준으로 다시 붙어요', () async {
    final task = await addReview();
    calendar.events = [lesson(t(28, 15))];
    await c.refresh();
    await c.applyChanges({task.id: ChangeChoice.keep});
    final after = c.data.tasks.single;
    expect(after.start, t(28, 16, 30));
    expect(after.link!.eventStart, t(28, 15));
    await c.refresh();
    expect(c.changes, isEmpty);
  });

  test('늦은 밤으로 밀리면 다음 날로 옮기는 게 기본이고, 옮기면 연결은 끊어요', () async {
    final task = await addReview();
    calendar.events = [lesson(t(28, 20))];
    await c.refresh();
    final moved = c.changes.single as EventMoved;
    expect(moved.choices.first, ChangeChoice.nextDay);

    await c.applyChanges(const {});
    final rows = await StudyRepository(db).tasksBetween(today, DateTime(2026, 11, 30));
    final after = rows.singleWhere((x) => x.id == task.id);
    expect(after.onDay, DateTime(2026, 11, 29));
    // 집중 시간대 기록이 없어서 다음 날 원래 시각(16:30)으로.
    expect(after.start, t(29, 16, 30));
    expect(after.link, isNull);
  });

  test('일정이 없어졌을 때 지우기를 고르면 할 일을 지워요', () async {
    final task = await addReview();
    calendar.events = [];
    await c.refresh();
    expect(c.changes.single, isA<EventGone>());
    await c.applyChanges({task.id: ChangeChoice.delete});
    expect(c.data.tasks, isEmpty);
  });

  test('일정이 없어졌을 때 그대로 두면 연결만 끊어요', () async {
    await addReview();
    calendar.events = [];
    await c.refresh();
    await c.applyChanges(const {});
    expect(c.data.tasks.single.link, isNull);
    expect(c.data.tasks.single.start, t(28, 16, 30));
  });

  test('시간 없이로 바꾸면 일정 연결도 없어져요', () async {
    final task = await addReview();
    await c.saveTask(
      existing: task,
      day: today,
      draft: TaskDraft(title: task.title, subjectId: lawId, link: task.link),
    );
    expect(c.data.tasks.single.start, isNull);
    expect(c.data.tasks.single.link, isNull);
  });

  test('시각이 있는 할 일은 알림을 예약하고, 알림 권한은 처음 한 번만 물어봐요', () async {
    final task = await addReview();
    expect(reminders.permissionRequests, 1);
    expect(reminders.scheduled.single.at, t(28, 16, 30));
    expect(reminders.scheduled.single.title, '수업 복습');

    await c.saveTask(
      day: today,
      draft: TaskDraft(title: '단어', subjectId: lawId, time: const TimeOfDay(hour: 11, minute: 0)),
    );
    expect(reminders.permissionRequests, 1);
    expect([for (final r in reminders.scheduled) r.title], ['단어', '수업 복습']);

    await c.setTaskDone(task.id, true);
    expect([for (final r in reminders.scheduled) r.title], ['단어']);

    // 계획이 그대로면 다시 예약하지 않아요.
    final calls = reminders.replaceCalls;
    await c.refresh();
    expect(reminders.replaceCalls, calls);
  });

  test('시간 없는 할 일만 있으면 알림 권한을 묻지 않아요', () async {
    await c.saveTask(
      day: today,
      draft: TaskDraft(title: '단어', subjectId: lawId),
    );
    expect(reminders.permissionRequests, 0);
    expect(reminders.scheduled, isEmpty);
  });

  test('알림 권한을 거절하면 알림이 꺼져 있다고 알리고, 누르면 설정 화면을 열어요', () async {
    reminders
      ..on = false
      ..allowOnRequest = false;
    await c.refresh();
    // 울릴 알림이 없으면 꺼져 있어도 알리지 않아요.
    expect(c.data.remindersOff, isFalse);

    await addReview();
    expect(reminders.permissionRequests, 1);
    expect(c.data.remindersOff, isTrue);

    // 이미 물어봤으니 권한 창 대신 설정 화면으로 가요.
    await c.turnOnReminders();
    expect(reminders.permissionRequests, 1);
    expect(calendar.settingsOpened, 1);

    // 설정에서 켜고 돌아오면 앱이 다시 읽으면서 안내가 사라져요.
    reminders.on = true;
    await c.refresh();
    expect(c.data.remindersOff, isFalse);
  });

  test('처음 묻는 권한 창에서 허용하면 안내 없이 지나가요', () async {
    reminders.on = false;
    await addReview();
    expect(reminders.permissionRequests, 1);
    expect(c.data.remindersOff, isFalse);
  });

  test('아직 묻지 않았는데 꺼져 있으면 안내를 눌렀을 때 권한 창부터 띄워요', () async {
    // 다른 기기에서 옮겨 온 데이터처럼 시각이 있는 할 일이 이미 있는 경우.
    await StudyRepository(db).addTask(subjectId: lawId, title: '단어', day: today, start: t(28, 11));
    reminders.on = false;
    await c.refresh();
    expect(c.data.remindersOff, isTrue);
    expect(reminders.permissionRequests, 0);

    await c.turnOnReminders();
    expect(reminders.permissionRequests, 1);
    expect(calendar.settingsOpened, 0);
    expect(c.data.remindersOff, isFalse);
  });

  test('알림이 켜졌는지 확인하다 실패해도 예약은 해요', () async {
    reminders.failEnabled = true;
    await addReview();
    expect(reminders.scheduled.single.title, '수업 복습');
    expect(c.data.remindersOff, isFalse);
  });

  test('알림이 켜졌는지 알 수 없으면 안내하지 않아요', () async {
    reminders.on = null;
    await addReview();
    reminders.on = null;
    await c.refresh();
    expect(c.data.remindersOff, isFalse);
  });

  test('백그라운드 확인: 바뀐 일정은 한 번만 알리고, 알림 예약은 다시 채워요', () async {
    await addReview();
    calendar.events = [lesson(t(28, 15))];
    final bg = FakeReminders();
    final repo = StudyRepository(db);

    await runBackgroundCheck(calendar: calendar, study: repo, reminders: bg, now: now);
    expect(bg.changedShown, [1]);
    expect(bg.scheduled.single.at, t(28, 16, 30), reason: '할 일 시각은 앱에서 고르기 전까지 그대로예요');

    await runBackgroundCheck(calendar: calendar, study: repo, reminders: bg, now: now);
    expect(bg.changedShown, [1], reason: '같은 변경은 두 번 알리지 않아요');

    calendar.events = [lesson(t(28, 16))];
    await runBackgroundCheck(calendar: calendar, study: repo, reminders: bg, now: now);
    expect(bg.changedShown, [1, 1]);
  });

  test('백그라운드 확인: 캘린더 권한이 없으면 알림 예약만 해요', () async {
    await c.saveTask(
      day: today,
      draft: TaskDraft(title: '단어', subjectId: lawId, time: const TimeOfDay(hour: 11, minute: 0)),
    );
    calendar.state = CalendarAccess.denied;
    final bg = FakeReminders();
    await runBackgroundCheck(calendar: calendar, study: StudyRepository(db), reminders: bg, now: now);
    expect(bg.changedShown, isEmpty);
    expect(bg.scheduled.single.title, '단어');
  });

  test('캘린더를 읽다 실패하면 앱은 계속 쓰고 마지막 일정을 그대로 보여 줘요', () async {
    calendar.state = CalendarAccess.granted;
    final broken = _ThrowingCalendar(calendar);
    final c2 = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: broken, reminders: reminders);
    await c2.refresh();
    expect(c2.data.events, isEmpty);
    expect(c2.loaded, isTrue);
  });
}

class _ThrowingCalendar extends FakeCalendarSource {
  _ThrowingCalendar(FakeCalendarSource base) : super(state: base.state, events: base.events);

  @override
  Future<List<CalendarEvent>> read(DateTime start, DateTime end) => Future.error(StateError('캘린더 앱 오류'));
}
