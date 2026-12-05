import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/widgets/time_wheel.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 5단계 확인: 폰 캘린더에서 일정을 옮긴 뒤 앱을 열면 일정 변경 화면이 떠요.
void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  final now = t(28, 9);

  Future<void> setUpView(WidgetTester tester, [Size size = const Size(390, 844)]) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  CalendarEvent lesson(DateTime start) =>
      CalendarEvent(id: 'ev1', title: '학원 수업', start: start, end: start.add(const Duration(hours: 2)));

  /// 행정법 과목 하나, 14시 수업에 붙은 16:30 복습 하나.
  Future<(AppDatabase, FakeCalendarSource)> seed(WidgetTester tester) async {
    final db = memoryDb();
    addTearDown(db.close);
    final calendar = FakeCalendarSource(events: [lesson(t(28, 14))]);
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      final law = await repo.addSubject(name: '행정법');
      await repo.setExam('9급', DateTime(2027, 3, 20));
      await repo.addTask(
        subjectId: law.id,
        title: '수업 복습',
        day: DateTime(2026, 11, 28),
        start: t(28, 16, 30),
        link: EventLink.to(lesson(t(28, 14))),
      );
    });
    return (db, calendar);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('일정이 옮겨진 뒤 앱을 열면 변경 화면이 뜨고, 고른 대로 할 일을 옮겨요', (tester) async {
    for (final size in const [Size(390, 844), Size(360, 740)]) {
      await setUpView(tester, size);
      final (db, calendar) = await seed(tester);
      calendar.events = [lesson(t(28, 15))];
      final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
      await tester.runAsync(c.refresh);
      await tester.pumpWidget(StudyPlannerApp(controller: c));
      await tester.pumpAndSettle();

      expect(find.text('일정이 바뀌었어요'), findsOneWidget);
      expect(find.text('수업 복습'), findsOneWidget);
      expect(find.text('학원 수업 14:00 → 15:00'), findsOneWidget);
      // 기본은 따라가기(17:30). 고른 타일은 선택 상태예요.
      expect(find.bySemanticsLabel('오늘 17:30 따라가기'), findsOneWidget);
      expect(find.bySemanticsLabel('오늘 16:30 그대로'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');

      await tester.tap(find.text('고른 대로 바꾸기'));
      await settle(tester);
      expect(find.text('일정이 바뀌었어요'), findsNothing);
      expect(c.data.tasks.single.start, t(28, 17, 30));
      expect(find.textContaining('일정 변경'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('그대로를 고르면 시각은 그대로예요', (tester) async {
    await setUpView(tester);
    final (db, calendar) = await seed(tester);
    calendar.events = [lesson(t(28, 15))];
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('오늘 16:30 그대로'));
    await tester.pump();
    await tester.tap(find.text('고른 대로 바꾸기'));
    await settle(tester);
    expect(c.data.tasks.single.start, t(28, 16, 30));
    expect(c.changes, isEmpty);
  });

  testWidgets('나중에를 누르면 홈 머리의 일정 변경 알약으로 다시 열 수 있어요', (tester) async {
    await setUpView(tester);
    final (db, calendar) = await seed(tester);
    calendar.events = [lesson(t(28, 15))];
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('나중에'));
    await tester.pumpAndSettle();
    expect(find.text('일정이 바뀌었어요'), findsNothing);
    expect(find.text('일정 변경 1'), findsOneWidget);

    // 다시 읽어도 같은 변경이면 저절로 다시 뜨지 않아요.
    await tester.runAsync(c.refresh);
    await tester.pumpAndSettle();
    expect(find.text('일정이 바뀌었어요'), findsNothing);

    await tester.tap(find.text('일정 변경 1'));
    await tester.pumpAndSettle();
    expect(find.text('일정이 바뀌었어요'), findsOneWidget);
  });

  testWidgets('홈 일정에 캘린더 일정이 보이고, 연결 전에는 불러오기 안내가 있어요', (tester) async {
    await setUpView(tester);
    final (db, calendar) = await seed(tester);
    calendar.state = CalendarAccess.notAsked;
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    final lesson = find.bySemanticsLabel(RegExp('^캘린더 일정 학원 수업, 14:00부터 16:00까지'));
    expect(lesson, findsNothing);
    await tester.tap(find.bySemanticsLabel('캘린더 일정 불러오기'));
    await settle(tester);
    expect(calendar.requests, 1);
    expect(lesson, findsOneWidget);
    expect(find.bySemanticsLabel('캘린더 일정 불러오기'), findsNothing);
  });

  testWidgets('할 일을 추가할 때 그날 일정에 붙이면 시각이 일정 시작으로 맞춰져요', (tester) async {
    await setUpView(tester);
    final db = memoryDb();
    addTearDown(db.close);
    final calendar = FakeCalendarSource(events: [lesson(t(28, 14))]);
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '행정법');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '수업 예습');
    await tester.pump();
    expect(find.text('캘린더 일정에 붙이기'), findsOneWidget);
    await tester.tap(find.text('14:00 학원 수업'));
    await tester.pump();
    expect(find.text('일정이 옮겨지면 이 할 일도 옮길지 물어봐요'), findsOneWidget);
    // 시·분 바퀴가 일정 시작(14:00)으로 열려요.
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(TimeWheel), matching: find.text('14')), findsWidgets);
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await settle(tester);

    final task = c.data.tasks.single;
    expect(task.start, t(28, 14));
    expect(task.link!.eventId, 'ev1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('일정 이름이 길어도 할 일 창이 넘치지 않아요', (tester) async {
    await setUpView(tester, const Size(360, 740));
    final db = memoryDb();
    addTearDown(db.close);
    const long = '2026년 국가직 9급 공무원 공개경쟁채용 필기시험 대비 전 과목 실전 모의고사 (강남 본원 3층 대강의실)';
    final calendar = FakeCalendarSource(
      events: [CalendarEvent(id: 'ev9', title: long, start: t(28, 14), end: t(28, 16))],
    );
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '행정법');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    expect(find.text('캘린더 일정에 붙이기'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('14:00 $long'));
    await tester.pump();
    expect(find.text('일정이 옮겨지면 이 할 일도 옮길지 물어봐요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
